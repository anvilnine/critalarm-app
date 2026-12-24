import 'dart:async';

import 'package:critalarm/core/access/feature_decision.dart';
import 'package:critalarm/core/access/holding.dart';
import 'package:critalarm/core/sound/alarm_sound.dart';
import 'package:critalarm/core/sound/bundled_sounds.dart';
import 'package:critalarm/core/sound/sound_assignments.dart';
import 'package:critalarm/core/sound/sound_host.dart';
import 'package:critalarm/core/sound/sound_peaks_cache.dart';
import 'package:critalarm/features/settings/domain/repositories/sound_file_picker.dart';
import 'package:critalarm/features/settings/domain/usecases/delete_user_sound_usecase.dart';
import 'package:critalarm/features/settings/domain/usecases/import_sound_usecase.dart';
import 'package:critalarm/features/settings/presentation/cubits/sound_picker_cubit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'memory_alarm_sound_repository.dart';

class _FixedPicker implements SoundFilePicker {
  PickedSoundFile? next;
  final List<String> discarded = [];

  int asked = 0;

  @override
  Future<PickedSoundFile?> pickOne() async {
    asked++;
    return next;
  }

  @override
  Future<void> discard(String path) async => discarded.add(path);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(SoundHost.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late List<String> calls;
  late List<MethodCall> previewCalls;
  late int probedMs;
  const peaks = [0.25, 1.0];

  /// When set, reading peaks for a user sound waits on this.
  Completer<void>? holdUserPeaks;

  /// When set, reading peaks for a bundled sound waits on this.
  Completer<void>? holdBundledPeaks;
  late int bundledReads;

  /// Runs when the platform is asked what it can do.
  void Function()? whenCapabilitiesAsked;
  late Completer<void> userPeaksAsked;
  late MemoryAlarmSoundRepository repository;
  late _FixedPicker picker;
  late SoundPickerCubit cubit;
  late FeatureDecision ownSounds;
  late StreamController<Object?> ownSoundsChanges;

  int publishCount() =>
      calls.where((m) => m == 'publishSoundAssignments').length;

  const userSound = AlarmSound(
    id: 'user_1',
    name: 'Air horn',
    source: AlarmSoundSource.user,
    path: '/sounds/user_1.caf',
    duration: Duration(seconds: 4),
  );

  setUp(() async {
    calls = [];
    previewCalls = [];
    probedMs = 4000;
    holdUserPeaks = null;
    holdBundledPeaks = null;
    bundledReads = 0;
    whenCapabilitiesAsked = null;
    userPeaksAsked = Completer<void>();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'startPreview') previewCalls.add(call);
      if (call.method == 'capabilities') whenCapabilitiesAsked?.call();
      if (call.method == 'readPeaks') {
        final args = call.arguments as Map<Object?, Object?>;
        if (args['is_asset'] != true) {
          if (!userPeaksAsked.isCompleted) userPeaksAsked.complete();
          await holdUserPeaks?.future;
        } else {
          bundledReads++;
          await holdBundledPeaks?.future;
        }
        return peaks;
      }
      return switch (call.method) {
        'probeDuration' => probedMs,
        'importSound' => {'path': '/sounds/new.caf', 'duration_ms': probedMs},
        'capabilities' => <String, Object?>{},
        _ => true,
      };
    });
    repository = MemoryAlarmSoundRepository();
    picker = _FixedPicker();
    final host = SoundHost();
    ownSounds = const FeatureDecision.open();
    ownSoundsChanges = StreamController<Object?>.broadcast();
    cubit = SoundPickerCubit(
      repository,
      host,
      DeleteUserSoundUsecase(repository, host),
      picker,
      SoundPeaksCache(host),
      platform: TargetPlatform.iOS,
      readOwnSounds: () => ownSounds,
      ownSoundsChanges: ownSoundsChanges.stream,
    );
    await cubit.load();
    calls.clear();
  });

  tearDown(() async {
    await cubit.close();
    await ownSoundsChanges.close();
    messenger.setMockMethodCallHandler(channel, null);
  });

  group('own sounds locked', () {
    const locked = FeatureDecision.locked(Holding.pro);
    const file = PickedSoundFile(
      path: '/cache/a.mp3',
      name: 'a.mp3',
      sizeBytes: 4096,
    );

    Future<void> lock() async {
      ownSounds = locked;
      ownSoundsChanges.add(null);
      await Future<void>.delayed(Duration.zero);
    }

    test('the screen follows the decision', () async {
      expect(cubit.state.ownSoundsLocked, isFalse);
      await lock();
      expect(cubit.state.ownSoundsLocked, isTrue);
      expect(cubit.state.ownSounds, locked);

      ownSounds = const FeatureDecision.open();
      ownSoundsChanges.add(null);
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.ownSoundsLocked, isFalse);
    });

    test('Pick a file never opens the platform picker', () async {
      picker.next = file;
      await lock();
      expect(await cubit.pickFile(), isNull);
      expect(picker.asked, 0);
    });

    test('Pick a file works again once it is open', () async {
      picker.next = file;
      expect(await cubit.pickFile(), file);
      expect(picker.asked, 1);
    });

    test('an own sound stays listed and cannot be picked', () async {
      repository.sounds.add(userSound);
      await cubit.load();
      await lock();
      calls.clear();

      expect([for (final s in cubit.state.userSounds) s.id], [userSound.id]);
      expect(cubit.state.isLocked(userSound), isTrue);
      await cubit.select(userSound.id);
      expect(repository.assignments.defaultSoundId, BundledSounds.fallbackId);
      expect(cubit.state.selectedSoundId, BundledSounds.fallbackId);
      expect(publishCount(), 0);
    });

    test('a built-in sound can still be picked', () async {
      await lock();
      await cubit.select('submarine_dive_horn');
      expect(repository.assignments.defaultSoundId, 'submarine_dive_horn');
      expect(cubit.state.isLocked(cubit.state.bundled.first), isFalse);
    });

    test('a locked own default shows the fallback as ringing', () async {
      repository.sounds.add(userSound);
      await repository.setDefaultSoundId(userSound.id);
      await cubit.load();
      await lock();

      expect(cubit.state.selectedSoundId, userSound.id);
      expect(cubit.state.ringingSoundId, BundledSounds.fallbackId);
      expect(cubit.state.ringsSomethingElse, isTrue);
      // The lock changes what rings, never what is saved.
      expect(repository.assignments.defaultSoundId, userSound.id);
    });

    test('a locked own topic sound shows the default as ringing', () async {
      repository.sounds.add(userSound);
      await repository.setDefaultSoundId('submarine_dive_horn');
      await repository.setTopicSoundId('prod', userSound.id);
      await cubit.load(topicName: 'prod');
      await lock();

      expect(cubit.state.selectedSoundId, userSound.id);
      expect(cubit.state.ringingSoundId, 'submarine_dive_horn');
      expect(repository.assignments.soundIdFor('prod'), userSound.id);
    });

    test('open again, the same own sound rings with nothing redone', () async {
      repository.sounds.add(userSound);
      await repository.setTopicSoundId('prod', userSound.id);
      await cubit.load(topicName: 'prod');
      await lock();
      expect(cubit.state.ringingSoundId, isNot(userSound.id));

      ownSounds = const FeatureDecision.open();
      ownSoundsChanges.add(null);
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.ringingSoundId, userSound.id);
      expect(cubit.state.ringsSomethingElse, isFalse);
    });

    test('a tap on the stand-in sound keeps the saved own choice', () async {
      repository.sounds.add(userSound);
      await repository.setDefaultSoundId(userSound.id);
      await cubit.load();
      await lock();
      calls.clear();
      expect(cubit.state.ringingSoundId, BundledSounds.fallbackId);

      // The ticked row is the fallback. Tapping it changes nothing.
      await cubit.select(BundledSounds.fallbackId);
      expect(repository.assignments.defaultSoundId, userSound.id);
      expect(cubit.state.selectedSoundId, userSound.id);
      expect(publishCount(), 0);

      // So the own sound is back as soon as it is open again.
      ownSounds = const FeatureDecision.open();
      ownSoundsChanges.add(null);
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.ringingSoundId, userSound.id);
    });

    test('the same on a topic whose stand-in is the default', () async {
      repository.sounds.add(userSound);
      await repository.setDefaultSoundId('submarine_dive_horn');
      await repository.setTopicSoundId('prod', userSound.id);
      await cubit.load(topicName: 'prod');
      await lock();
      calls.clear();

      await cubit.select('submarine_dive_horn');
      expect(repository.assignments.soundIdFor('prod'), userSound.id);
      expect(repository.assignments.perTopic, {'prod': userSound.id});
      expect(publishCount(), 0);
    });

    test('a tap on a different built-in sound is a new pick', () async {
      repository.sounds.add(userSound);
      await repository.setDefaultSoundId(userSound.id);
      await cubit.load();
      await lock();
      calls.clear();

      await cubit.select('submarine_dive_horn');
      expect(repository.assignments.defaultSoundId, 'submarine_dive_horn');
      expect(cubit.state.selectedSoundId, 'submarine_dive_horn');
      expect(cubit.state.ringsSomethingElse, isFalse);
      expect(publishCount(), 1);
    });

    test('with nothing standing in, the ticked row saves as before', () async {
      await lock();
      calls.clear();
      await cubit.select(BundledSounds.fallbackId);
      expect(repository.assignments.defaultSoundId, BundledSounds.fallbackId);
      expect(publishCount(), 1);
    });

    test('a plan that could not be read locks nothing', () async {
      repository.sounds.add(userSound);
      await repository.setDefaultSoundId(userSound.id);
      await cubit.load();
      ownSounds = const FeatureDecision.unread(Holding.pro);
      ownSoundsChanges.add(null);
      await Future<void>.delayed(Duration.zero);

      expect(cubit.state.ownSoundsLocked, isFalse);
      expect(cubit.state.ringingSoundId, userSound.id);
      picker.next = file;
      expect(await cubit.pickFile(), file);
    });
  });

  test('the screen knows which platform it is on', () {
    expect(cubit.state.platform, TargetPlatform.iOS);
  });

  test('choosing a sound publishes the choices to the platform', () async {
    await cubit.select('submarine_dive_horn');
    expect(publishCount(), 1);
  });

  test('choosing a sound for a topic publishes too', () async {
    await cubit.load(topicName: 'prod');
    calls.clear();
    await cubit.select('submarine_dive_horn');
    expect(repository.assignments.soundIdFor('prod'), 'submarine_dive_horn');
    expect(publishCount(), 1);
  });

  test('the picker lists all 24 built-in sounds in catalogue order', () {
    expect(
      [for (final s in cubit.state.bundled) s.id],
      BundledSounds.ids,
    );
    expect(cubit.state.bundled, hasLength(24));
    expect(cubit.state.bundled.first.id, 'loop_ascend');
  });

  test('a fresh install has Endless climb picked', () async {
    expect(cubit.state.selectedSoundId, 'loop_ascend');
    expect(cubit.state.defaultSoundId, 'loop_ascend');
  });

  test('a preview asks the platform to loop', () async {
    final first = cubit.state.bundled.first;
    await cubit.togglePreview(first);
    final args = previewCalls.single.arguments as Map<Object?, Object?>;
    expect(args['loop'], isTrue);
  });

  test('a second tap on the playing row stops the loop', () async {
    final first = cubit.state.bundled.first;
    await cubit.togglePreview(first);
    calls.clear();
    await cubit.togglePreview(first);
    expect(calls, contains('stopPreview'));
    expect(cubit.state.previewingSoundId, isNull);
  });

  test('picking another sound stops the loop', () async {
    final playing = cubit.state.bundled.singleWhere(
      (s) => s.id == 'loop_dread',
    );
    await cubit.togglePreview(playing);
    calls.clear();
    await cubit.select('classic_siren');
    expect(calls, contains('stopPreview'));
    expect(cubit.state.previewingSoundId, isNull);
  });

  test('picking the sound that plays keeps it playing', () async {
    final playing = cubit.state.bundled.singleWhere(
      (s) => s.id == 'loop_dread',
    );
    await cubit.togglePreview(playing);
    calls.clear();
    await cubit.select('loop_dread');
    expect(calls, isNot(contains('stopPreview')));
    expect(cubit.state.previewingSoundId, 'loop_dread');
  });

  test('closing the picker stops the loop', () async {
    final first = cubit.state.bundled.first;
    await cubit.togglePreview(first);
    calls.clear();
    await cubit.close();
    expect(calls, contains('stopPreview'));
  });

  test('a loop previews from its bundled asset', () async {
    final loop = cubit.state.bundled.singleWhere((s) => s.id == 'loop_dread');
    expect(loop.seamlessLoop, isTrue);
    await cubit.togglePreview(loop);
    expect(cubit.state.previewingSoundId, 'loop_dread');
    final args = previewCalls.single.arguments as Map<Object?, Object?>;
    expect(args['path'], 'assets/sounds/loop_dread.m4a');
    expect(args['is_asset'], isTrue);
  });

  test('an emergency sound previews from its bundled asset', () async {
    final horn = cubit.state.bundled.singleWhere(
      (s) => s.id == 'emergency_sos_horn',
    );
    await cubit.togglePreview(horn);
    expect(cubit.state.previewingSoundId, 'emergency_sos_horn');
    final args = previewCalls.single.arguments as Map<Object?, Object?>;
    expect(args['path'], 'assets/sounds/emergency_sos_horn.m4a');
    expect(args['is_asset'], isTrue);
  });

  test('an emergency sound picked for a topic is stored by its id', () async {
    await cubit.load(topicName: 'prod');
    await cubit.select('emergency_sos_horn');
    expect(repository.assignments.soundIdFor('prod'), 'emergency_sos_horn');
    expect(cubit.state.selectedSoundId, 'emergency_sos_horn');
  });

  test(
    'an emergency sound picked as the default is stored by its id',
    () async {
      await cubit.select('emergency_alarm_bell');
      expect(repository.assignments.defaultSoundId, 'emergency_alarm_bell');
    },
  );

  test('deleting a sound publishes after the fallback has moved', () async {
    repository.sounds.add(userSound);
    await repository.setDefaultSoundId(userSound.id);
    await cubit.deleteUserSound(userSound.id);
    expect(repository.assignments.defaultSoundId, BundledSounds.fallbackId);
    expect(publishCount(), 1);
    expect(calls.last, 'publishSoundAssignments');
  });

  test('bundled rows get their peaks on load', () async {
    for (final sound in cubit.state.bundled) {
      expect(sound.peaks, peaks, reason: sound.id);
    }
  });

  group('before the plan has been read', () {
    const locked = FeatureDecision.locked(Holding.pro);
    const file = PickedSoundFile(
      path: '/cache/a.mp3',
      name: 'a.mp3',
      sizeBytes: 4096,
    );
    late Completer<FeatureDecision> read;
    late SoundPickerCubit early;

    setUp(() async {
      // What a cold start looks like: the plain decision says locked,
      // and the read that will say otherwise has not landed.
      ownSounds = locked;
      read = Completer<FeatureDecision>();
      final host = SoundHost();
      early = SoundPickerCubit(
        repository,
        host,
        DeleteUserSoundUsecase(repository, host),
        picker,
        SoundPeaksCache(host),
        platform: TargetPlatform.iOS,
        readOwnSounds: () => ownSounds,
        readOwnSoundsOnceReady: () => read.future,
        ownSoundsChanges: ownSoundsChanges.stream,
      );
      repository.sounds.add(userSound);
      await early.load();
    });

    tearDown(() => early.close());

    test('no row is drawn locked', () {
      expect(early.state.ownSoundsLocked, isFalse);
      expect(early.state.isLocked(userSound), isFalse);
    });

    test('a change event does not bring the early answer in', () async {
      ownSoundsChanges.add(null);
      await Future<void>.delayed(Duration.zero);
      expect(early.state.ownSoundsLocked, isFalse);
    });

    test('the gate waits, and a Pro holder is let through', () async {
      picker.next = file;
      PickedSoundFile? picked;
      var answered = false;
      unawaited(
        early.pickFile().then((value) {
          picked = value;
          answered = true;
        }),
      );
      await Future<void>.delayed(Duration.zero);
      expect(answered, isFalse);
      expect(picker.asked, 0);

      ownSounds = const FeatureDecision.open();
      read.complete(const FeatureDecision.open());
      await Future<void>.delayed(Duration.zero);
      expect(answered, isTrue);
      expect(picked, file);
      expect(early.state.ownSoundsLocked, isFalse);
    });

    test('picking an own sound waits, then saves for a Pro holder', () async {
      final saving = early.select(userSound.id);
      await Future<void>.delayed(Duration.zero);
      expect(repository.assignments.defaultSoundId, BundledSounds.fallbackId);

      ownSounds = const FeatureDecision.open();
      read.complete(const FeatureDecision.open());
      await saving;
      expect(repository.assignments.defaultSoundId, userSound.id);
    });

    test('once read as locked, the rows lock and the gate closes', () async {
      read.complete(locked);
      await Future<void>.delayed(Duration.zero);
      expect(early.state.ownSoundsLocked, isTrue);
      expect(await early.ownSoundsOnceReady(), locked);
      picker.next = file;
      expect(await early.pickFile(), isNull);
      expect(picker.asked, 0);
    });

    test('a read that fails locks nothing', () async {
      ownSounds = const FeatureDecision.open();
      read.completeError(StateError('no'));
      await Future<void>.delayed(Duration.zero);
      expect(early.state.ownSoundsLocked, isFalse);
      expect(
        await early.ownSoundsOnceReady(),
        const FeatureDecision.open(),
      );
    });
  });

  test('a lock read while the list loads is still there once it has '
      'loaded', () async {
    // The first trusted answer lands while the platform is still being
    // asked what it can do.
    const locked = FeatureDecision.locked(Holding.pro);
    ownSounds = locked;
    final read = Completer<FeatureDecision>();
    whenCapabilitiesAsked = () => read.complete(locked);
    final host = SoundHost();
    final warm = SoundPickerCubit(
      repository,
      host,
      DeleteUserSoundUsecase(repository, host),
      picker,
      SoundPeaksCache(host),
      platform: TargetPlatform.iOS,
      readOwnSounds: () => ownSounds,
      readOwnSoundsOnceReady: () => read.future,
      ownSoundsChanges: ownSoundsChanges.stream,
    );
    addTearDown(warm.close);
    repository.sounds.add(userSound);
    repository.assignments = repository.assignments.withDefault(userSound.id);
    await warm.load();

    expect(warm.state.ownSoundsLocked, isTrue);
    expect(warm.state.isLocked(userSound), isTrue);
    expect(warm.state.selectedSoundId, userSound.id);
    expect(warm.state.ringingSoundId, BundledSounds.fallbackId);
  });

  SoundPickerCubit freshCubit(SoundPeaksCache cache) {
    final host = SoundHost();
    return SoundPickerCubit(
      repository,
      host,
      DeleteUserSoundUsecase(repository, host),
      picker,
      cache,
      platform: TargetPlatform.iOS,
    );
  }

  test(
    'bundled peaks all show in one update once every read is done',
    () async {
      holdBundledPeaks = Completer<void>();
      bundledReads = 0;
      final fresh = freshCubit(SoundPeaksCache(SoundHost()));
      final states = <List<List<double>?>>[];
      final sub = fresh.stream.listen(
        (s) => states.add([for (final b in s.bundled) b.peaks]),
      );
      final loading = fresh.load();
      while (bundledReads < fresh.state.bundled.length) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(fresh.state.isLoadingPeaks, isTrue);
      holdBundledPeaks!.complete();
      await loading;
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();

      final withAnyPeaks = states.where((p) => p.any((e) => e != null));
      expect(withAnyPeaks.first, everyElement(peaks));
      expect(fresh.state.isLoadingPeaks, isFalse);
      await fresh.close();
    },
  );

  test('peaks read on an earlier open are there on the first frame', () async {
    final cache = SoundPeaksCache(SoundHost());
    final first = freshCubit(cache);
    await first.load();
    await first.close();

    final second = freshCubit(cache);
    final firstState = second.stream.first;
    final loading = second.load();
    final shown = await firstState;
    await loading;
    for (final sound in shown.bundled) {
      expect(sound.peaks, peaks, reason: sound.id);
    }
    await second.close();
  });

  Future<void> previewEnded(String path) async {
    await messenger.handlePlatformMessage(
      SoundHost.channelName,
      const StandardMethodCodec().encodeMethodCall(
        MethodCall('previewEnded', {'path': path}),
      ),
      (_) {},
    );
    await Future<void>.delayed(Duration.zero);
  }

  test('the platform ending a preview clears the playing row', () async {
    final first = cubit.state.bundled.first;
    await cubit.togglePreview(first);
    expect(cubit.state.previewingSoundId, first.id);

    await previewEnded(first.path);

    expect(cubit.state.previewingSoundId, isNull);
  });

  test('a late end for an older preview leaves the new one playing', () async {
    final first = cubit.state.bundled.first;
    final second = cubit.state.bundled[1];
    await cubit.togglePreview(first);
    await cubit.togglePreview(second);

    await previewEnded(first.path);

    expect(cubit.state.previewingSoundId, second.id);
  });

  test('old user sounds get their peaks filled in and saved', () async {
    repository.sounds.add(userSound);
    await cubit.load();
    expect(cubit.state.userSounds.single.peaks, peaks);
    expect(repository.sounds.single.peaks, peaks);
  });

  test('a sound deleted while its peaks are read stays deleted', () async {
    repository.sounds.add(userSound);
    holdUserPeaks = Completer<void>();
    final loading = cubit.load();
    await userPeaksAsked.future;

    await cubit.deleteUserSound(userSound.id);
    holdUserPeaks!.complete();
    await loading;

    expect(cubit.state.userSounds, isEmpty);
    expect(repository.sounds, isEmpty);
  });

  test('a picked file that passes the check goes on to the cropper', () async {
    picker.next = const PickedSoundFile(
      path: '/tmp/horn.mp3',
      name: 'horn.mp3',
      sizeBytes: 1024,
    );
    final file = await cubit.pickFile();
    expect(file, same(picker.next));
    expect(cubit.state.errorCode, isNull);
    expect(picker.discarded, isEmpty);
  });

  test('backing out of the picker gives nothing and no error', () async {
    expect(await cubit.pickFile(), isNull);
    expect(cubit.state.errorCode, isNull);
  });

  test('a picked file that fails the check is dropped with an error', () async {
    picker.next = const PickedSoundFile(
      path: '/tmp/film.mov',
      name: 'film.mov',
      sizeBytes: 1024,
    );
    expect(await cubit.pickFile(), isNull);
    expect(cubit.state.errorCode, 'unsupportedFormat');
    expect(picker.discarded, ['/tmp/film.mov']);
  });

  test('a picked file over 100 MB is dropped before any decode', () async {
    picker.next = const PickedSoundFile(
      path: '/tmp/big.mp3',
      name: 'big.mp3',
      sizeBytes: 101 * 1024 * 1024,
    );
    expect(await cubit.pickFile(), isNull);
    expect(cubit.state.errorCode, 'tooLarge');
    expect(calls, isNot(contains('probeDuration')));
  });

  test('after the cropper closes the list is read again', () async {
    repository.sounds.add(userSound);
    await cubit.reloadAfterCrop();
    expect(cubit.state.userSounds, [userSound]);
    expect(cubit.state.selectedSoundId, isNot(userSound.id));
    expect(publishCount(), 1);
  });

  test('a save that finishes after the cropper closed still shows', () async {
    final save = Completer<void>();
    final reload = cubit.reloadAfterCrop(save.future);
    repository.sounds.add(userSound);
    save.complete();
    await reload;
    expect(cubit.state.userSounds, [userSound]);
  });

  group('the two draws', () {
    const locked = FeatureDecision.locked(Holding.pro);

    Future<void> lock() async {
      ownSounds = locked;
      ownSoundsChanges.add(null);
      await Future<void>.delayed(Duration.zero);
    }

    List<String> previewedPaths() => [
      for (final call in previewCalls)
        (call.arguments as Map<Object?, Object?>)['path']! as String,
    ];

    String pathOf(String id) =>
        cubit.state.allSounds.singleWhere((s) => s.id == id).path;

    test('the draw from any sound is picked like a sound, for the default '
        'and for one topic', () async {
      await cubit.select(randomAnySoundId);
      expect(repository.assignments.defaultSoundId, randomAnySoundId);
      expect(cubit.state.ringingSoundId, randomAnySoundId);
      expect(cubit.state.ringsSomethingElse, isFalse);
      expect(publishCount(), 1);

      await cubit.load(topicName: 'prod');
      await cubit.select(randomAnySoundId);
      expect(repository.assignments.perTopic, {'prod': randomAnySoundId});
    });

    test('a heart likes a sound, a second tap takes it back, and the '
        'choice stays', () async {
      await cubit.toggleLiked('classic_siren');
      expect(cubit.state.liked, {'classic_siren'});
      expect(repository.assignments.liked, {'classic_siren'});
      expect(publishCount(), 1);
      expect(cubit.state.selectedSoundId, BundledSounds.fallbackId);

      await cubit.toggleLiked('classic_siren');
      expect(cubit.state.liked, isEmpty);
      expect(repository.assignments.liked, isEmpty);
    });

    test('the liked draw takes no pick until a sound is liked', () async {
      expect(cubit.state.canPickLikedDraw, isFalse);
      await cubit.select(randomLikedSoundId);
      expect(repository.assignments.defaultSoundId, BundledSounds.fallbackId);
      expect(publishCount(), 0);

      await cubit.toggleLiked('classic_siren');
      expect(cubit.state.canPickLikedDraw, isTrue);
      await cubit.select(randomLikedSoundId);
      expect(repository.assignments.defaultSoundId, randomLikedSoundId);
      expect(cubit.state.ringingSoundId, randomLikedSoundId);
    });

    test('locked: liking is still open, and the liked draw takes no '
        'pick', () async {
      await lock();
      await cubit.toggleLiked('classic_siren');
      expect(cubit.state.liked, {'classic_siren'});

      await cubit.select(randomLikedSoundId);
      expect(repository.assignments.defaultSoundId, BundledSounds.fallbackId);
      // The draw from any sound is free.
      await cubit.select(randomAnySoundId);
      expect(repository.assignments.defaultSoundId, randomAnySoundId);
    });

    test('a saved liked draw that gets locked rings as any sound, and a '
        'tap on that stand-in keeps the saved choice', () async {
      await cubit.toggleLiked('classic_siren');
      await cubit.select(randomLikedSoundId);
      await lock();

      expect(cubit.state.selectedSoundId, randomLikedSoundId);
      expect(cubit.state.ringingSoundId, randomAnySoundId);
      expect(cubit.state.ringsSomethingElse, isTrue);

      await cubit.select(randomAnySoundId);
      expect(repository.assignments.defaultSoundId, randomLikedSoundId);
    });

    test('previewing the liked draw plays only liked sounds, and never '
        'the same one twice in a row', () async {
      await cubit.toggleLiked('classic_siren');
      await cubit.toggleLiked('loop_dread');
      final likedPaths = {pathOf('classic_siren'), pathOf('loop_dread')};

      for (var i = 0; i < 12; i++) {
        await cubit.previewRandom(randomLikedSoundId);
      }

      final paths = previewedPaths();
      expect(paths, hasLength(12));
      expect(paths.toSet(), likedPaths);
      for (var i = 1; i < paths.length; i++) {
        expect(paths[i], isNot(paths[i - 1]), reason: 'draw $i');
      }
      // The row that started it shows as playing, on the sound it drew.
      expect(cubit.state.randomPreviewId, randomLikedSoundId);
      expect(likedPaths, contains(pathOf(cubit.state.previewingSoundId!)));
      final args = previewCalls.last.arguments as Map<Object?, Object?>;
      expect(args['loop'], isTrue);
    });

    test('previewing a draw never plays a locked own sound', () async {
      repository.sounds.add(userSound);
      await cubit.load();
      await cubit.toggleLiked(userSound.id);
      await lock();

      for (var i = 0; i < 40; i++) {
        await cubit.previewRandom(randomLikedSoundId);
        await cubit.previewRandom(randomAnySoundId);
      }
      expect(previewedPaths(), isNot(contains(userSound.path)));
      expect(previewCalls, hasLength(80));
    });

    test('a row preview after a draw is no longer the draw playing', () async {
      await cubit.previewRandom(randomAnySoundId);
      expect(cubit.state.randomPreviewId, randomAnySoundId);

      // A row other than the one the draw landed on: that one would stop.
      final other = cubit.state.bundled.firstWhere(
        (s) => s.id != cubit.state.previewingSoundId,
      );
      await cubit.togglePreview(other);
      expect(cubit.state.randomPreviewId, isNull);
      expect(cubit.state.previewingSoundId, other.id);
    });

    test('deleting a liked own sound takes the like with it', () async {
      repository.sounds.add(userSound);
      await cubit.load();
      await cubit.toggleLiked(userSound.id);
      await cubit.toggleLiked('classic_siren');

      await cubit.deleteUserSound(userSound.id);
      expect(cubit.state.liked, {'classic_siren'});
      expect(repository.assignments.liked, {'classic_siren'});
    });
  });
}
