import 'dart:math';

import 'package:critalarm/core/access/app_feature.dart';
import 'package:critalarm/core/access/feature_access.dart';
import 'package:critalarm/core/access/feature_decision.dart';
import 'package:critalarm/core/sound/alarm_sound.dart';
import 'package:critalarm/core/sound/bundled_sounds.dart';
import 'package:critalarm/core/sound/sound_assignments.dart';
import 'package:critalarm/core/sound/sound_import.dart';
import 'package:flutter/foundation.dart';

/// Every sound a person brought in themselves (a picked file, a recording,
/// a cropped clip, a file shared in) has an id that starts with this.
///
/// Android (`AlarmSoundStore.OWN_PREFIX`) and iOS
/// (`SharedSounds.ownSoundPrefix`) hold the same word. Keep the three in
/// step.
const String ownSoundIdPrefix = 'user_';

/// The prefs key of the one flag native code reads to know that own sounds
/// are locked. It sits next to the sound choices, and native reads it as
/// `flutter.alarm_sound_own_locked`. Native never works out a plan.
const String ownSoundsLockedKey = 'alarm_sound_own_locked';

/// The prefs key of the flag native code reads to know that the draw from
/// the liked sounds is locked. Native reads it as
/// `flutter.alarm_sound_liked_locked`. Pro opens the liked draw and own
/// sounds alike, so the two flags are written together from one answer
/// (`OwnSoundLockFlag`).
const String likedSoundsLockedKey = 'alarm_sound_liked_locked';

bool isOwnSoundId(String soundId) => soundId.startsWith(ownSoundIdPrefix);

/// Whether [decision] locks own sounds. Only a sure "locked" does: a
/// purchase being confirmed and a plan that could not be read both leave
/// own sounds as they are.
bool ownSoundsLockedBy(FeatureDecision decision) => decision is FeatureLocked;

/// The decision for own sounds, asked once the access layer has read the
/// plan and the saved server. Never throws: a plan that could not be read
/// comes back as [FeatureUnread], which locks nothing.
///
/// For a gate that decides once and does not listen for changes: a route
/// guard, a file shared in, the save itself. Asked before the layer is
/// ready, a plain `decide` can say "locked" to someone who holds Pro.
Future<FeatureDecision> ownSoundsOnceReady(FeatureAccess access) async {
  await access.ready;
  return access.decide(AppFeature.ownSounds);
}

/// Where a route that makes an own sound goes while they are locked, or
/// null to let it open. A deep link or a restored route lands on
/// [soundList], where the sounds show as locked and every way in opens
/// the paywall.
Future<String?> ownSoundsRouteRedirect(
  FeatureAccess access, {
  required String soundList,
}) async =>
    ownSoundsLockedBy(await ownSoundsOnceReady(access)) ? soundList : null;

/// What really rings, given what is saved and whether own sounds are
/// locked.
///
/// The saved choices are never changed by a lock. This is the one place in
/// Dart that says what a locked own sound turns into, and it always ends at
/// a sound that is not an own sound:
///
/// - Open: the saved choice rings, own sounds included.
/// - Locked, and the choice is not an own sound: the saved choice rings.
/// - Locked, and the choice is an own sound: the phone's default rings when
///   that is not an own sound itself, else the bundled classic siren.
///
/// Android (`AlarmSoundStore.resolveChain`) and iOS
/// (`SharedSounds.choicesToPublish`, `SharedSounds.fileName`) apply the same
/// rule from the flag. Native then still checks that the file is there.
///
/// A saved draw ([randomAnySoundId], [randomLikedSoundId]) is a choice like
/// any other and is handed back as it is, with one change: the liked draw
/// rings as the draw from any sound while it is locked or no sound is
/// liked. Pro opens own sounds and the liked draw alike, so
/// `ownSoundsLocked` says both.
abstract final class OwnSoundRule {
  /// The id that rings for [topicName], or for the default when it is null.
  static String ringingSoundId({
    required SoundAssignments saved,
    required bool ownSoundsLocked,
    String? topicName,
  }) {
    final chosen = topicName == null
        ? saved.defaultSoundId
        : saved.soundIdFor(topicName);
    if (chosen == randomLikedSoundId) {
      return _likedDrawAsRings(saved, ownSoundsLocked: ownSoundsLocked);
    }
    if (!ownSoundsLocked || !isOwnSoundId(chosen)) return chosen;
    return ringingDefaultId(saved: saved, ownSoundsLocked: ownSoundsLocked);
  }

  static String _likedDrawAsRings(
    SoundAssignments saved, {
    required bool ownSoundsLocked,
  }) => ownSoundsLocked || saved.liked.isEmpty
      ? randomAnySoundId
      : randomLikedSoundId;

  /// The id that rings for a topic with no choice of its own.
  static String ringingDefaultId({
    required SoundAssignments saved,
    required bool ownSoundsLocked,
  }) {
    final chosen = saved.defaultSoundId;
    if (chosen == randomLikedSoundId) {
      return _likedDrawAsRings(saved, ownSoundsLocked: ownSoundsLocked);
    }
    if (!ownSoundsLocked || !isOwnSoundId(chosen)) return chosen;
    return BundledSounds.fallbackId;
  }

  /// [saved] as it rings: every topic and the default run through
  /// [ringingSoundId]. A new value, so [saved] stays as it was.
  static SoundAssignments ringing({
    required SoundAssignments saved,
    required bool ownSoundsLocked,
  }) => SoundAssignments(
    defaultSoundId: ringingDefaultId(
      saved: saved,
      ownSoundsLocked: ownSoundsLocked,
    ),
    perTopic: {
      for (final topic in saved.perTopic.keys)
        topic: ringingSoundId(
          saved: saved,
          ownSoundsLocked: ownSoundsLocked,
          topicName: topic,
        ),
    },
    liked: saved.liked,
  );
}

/// The two draws as entries a screen can look up by id, so a saved draw
/// has a name wherever a sound name shows. They have no file: a preview
/// plays a sound drawn with [RandomSoundRule].
///
/// [nameOf] hands in the names in the user's language, as it does for the
/// bundled sounds.
List<AlarmSound> randomSoundEntries({String Function(String id)? nameOf}) => [
  for (final id in const [randomAnySoundId, randomLikedSoundId])
    AlarmSound(
      id: id,
      name:
          nameOf?.call(id) ??
          (id == randomAnySoundId ? 'Random' : 'Random: liked'),
      source: AlarmSoundSource.bundled,
      path: '',
      duration: Duration.zero,
    ),
];

/// Which sound a saved draw plays in the app's own preview.
///
/// The alarm itself draws in native code when it starts to ring, with no
/// Dart running. This is the same rule for the preview on the sound page,
/// with the random handed in so it can be tested:
///
/// - The pool for [randomAnySoundId] is every sound the phone can ring,
///   without own sounds while they are locked.
/// - The pool for [randomLikedSoundId] is the liked sounds among those.
///   Locked, or with none of them left, it is the pool for any sound, so
///   something always plays.
/// - With two or more sounds in the pool, the last one drawn is left out.
abstract final class RandomSoundRule {
  /// The ids [choiceId] draws from, in the order of [soundIds].
  ///
  /// [soundIds] is every sound the phone can ring right now. The caller
  /// leaves out a sound whose file is gone or that the platform cannot
  /// ring.
  static List<String> pool({
    required String choiceId,
    required Iterable<String> soundIds,
    required Set<String> liked,
    required bool ownSoundsLocked,
    required bool likedLocked,
  }) {
    final any = <String>{
      for (final id in soundIds)
        if (!isRandomSoundId(id) && !(ownSoundsLocked && isOwnSoundId(id))) id,
    }.toList(growable: false);
    if (choiceId != randomLikedSoundId || likedLocked) return any;
    final fromLiked = any.where(liked.contains).toList(growable: false);
    return fromLiked.isEmpty ? any : fromLiked;
  }

  /// One id out of [pool], or null when it is empty. [lastId] is what was
  /// drawn before, and is not drawn again while the pool holds another.
  static String? draw({
    required List<String> pool,
    required Random random,
    String? lastId,
  }) {
    if (pool.isEmpty) return null;
    final from = pool.length < 2
        ? pool
        : pool.where((id) => id != lastId).toList(growable: false);
    return from[random.nextInt(from.length)];
  }

  /// [pool] and [draw] over the sounds a screen holds. A sound too long
  /// for the platform to ring is left out, as it is at ring time.
  static AlarmSound? drawSound({
    required String choiceId,
    required List<AlarmSound> sounds,
    required Set<String> liked,
    required bool ownSoundsLocked,
    required bool likedLocked,
    required TargetPlatform platform,
    required Random random,
    String? lastId,
  }) {
    final ringable = [
      for (final sound in sounds)
        if (!SoundImportLimits.tooLongToRing(platform, sound.duration)) sound,
    ];
    final id = draw(
      pool: pool(
        choiceId: choiceId,
        soundIds: ringable.map((sound) => sound.id),
        liked: liked,
        ownSoundsLocked: ownSoundsLocked,
        likedLocked: likedLocked,
      ),
      random: random,
      lastId: lastId,
    );
    for (final sound in ringable) {
      if (sound.id == id) return sound;
    }
    return null;
  }
}
