import 'dart:async';

import 'package:critalarm/app/di.dart';
import 'package:critalarm/app/router.dart';
import 'package:critalarm/core/access/app_feature.dart';
import 'package:critalarm/core/sound/alarm_sound.dart';
import 'package:critalarm/core/sound/sound_assignments.dart';
import 'package:critalarm/core/sound/sound_import.dart';
import 'package:critalarm/design/design.dart';
import 'package:critalarm/design/size_class.dart';
import 'package:critalarm/features/paywall/domain/lock_source.dart';
import 'package:critalarm/features/paywall/presentation/widgets/access_lock.dart';
import 'package:critalarm/features/settings/domain/personalize/sound_hero_rules.dart';
import 'package:critalarm/features/settings/presentation/cubits/sound_picker_cubit.dart';
import 'package:critalarm/features/settings/presentation/cubits/sound_picker_state.dart';
import 'package:critalarm/features/settings/presentation/personalize/sound/sound_hero.dart';
import 'package:critalarm/features/settings/presentation/personalize/sound/sound_sheet.dart';
import 'package:critalarm/features/settings/presentation/widgets/settings_pane.dart';
import 'package:critalarm/gen/locale_keys.g.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

/// Pick the sound an alarm rings with.
///
/// Opened twice: from settings with no topic, which sets the default, and
/// from topic detail with a topic name, which sets that topic only. The
/// choice never leaves the device.
///
/// It is the Sound pass of Personalize: the page's blue ground, the wave of
/// the sound that rings, and the list on a white sheet. A choice is saved the
/// moment it is made, so the back ring is the only way out.
///
/// Beside the Settings rows, in the detail pane, there is no way out to
/// draw: the pass is a blue card in the pane, under the pane's own title.
class SoundPickerScreen extends StatelessWidget {
  const SoundPickerScreen({super.key, this.topicName});

  final String? topicName;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) {
        final cubit = getIt<SoundPickerCubit>();
        unawaited(cubit.load(topicName: topicName));
        return cubit;
      },
      child: const _SoundPickerView(),
    );
  }
}

class _SoundPickerView extends StatefulWidget {
  const _SoundPickerView();

  static String errorMessage(String code) => switch (code) {
    'sourceTooLong' => LocaleKeys.sound_picker_error_source_too_long.tr(),
    'tooLarge' => LocaleKeys.sound_picker_error_too_large.tr(
      namedArgs: {
        'megabytes': '${SoundImportLimits.maxSourceBytes ~/ (1024 * 1024)}',
      },
    ),
    'unsupportedFormat' => LocaleKeys.sound_picker_error_unsupported.tr(),
    'unreadable' => LocaleKeys.sound_picker_error_unreadable.tr(),
    _ => LocaleKeys.sound_picker_error_copy_failed.tr(),
  };

  /// Pick a file, crop it, then read the list again. The cropper pops with
  /// a future for a save that may still be running, so a sound saved after
  /// the user left the cropper still shows up.
  static Future<void> _pickAndCrop(BuildContext context) async {
    final cubit = context.read<SoundPickerCubit>();
    await cubit.stopPreview();
    if (!context.mounted) return;
    if (await _heldBack(context)) return;
    final file = await cubit.pickFile();
    if (file == null || !context.mounted) return;
    final result = await context.pushNamed<Object?>(
      AppRoute.soundCrop,
      extra: file,
    );
    await cubit.reloadAfterCrop(result is Future<void> ? result : null);
  }

  /// Record a clip, crop it, then read the list again. The recorder turns
  /// into the cropper inside its own route and pops the way the cropper
  /// does, with a future for a save that may still be running.
  static Future<void> _recordAndCrop(BuildContext context) async {
    final cubit = context.read<SoundPickerCubit>();
    await cubit.stopPreview();
    if (!context.mounted) return;
    if (await _heldBack(context)) return;
    if (!context.mounted) return;
    final result = await context.pushNamed<Object?>(AppRoute.soundRecord);
    if (result is Future<void>) await cubit.reloadAfterCrop(result);
  }

  /// The gate in front of every way to add or pick an own sound. These are
  /// the acts that keep or use one, so the rule is `keep`: with own sounds
  /// locked it opens the paywall and answers true, and the caller does
  /// nothing else. Open, it answers false and the caller goes ahead.
  ///
  /// It waits for the plan to be read first, so a tap right after a cold
  /// start never shows a paywall to someone who holds Pro.
  static Future<bool> _heldBack(BuildContext context) async {
    // Brings the picker's own copy of the decision up to the read plan, so a
    // row drawn before the read is drawn true.
    await context.read<SoundPickerCubit>().ownSoundsOnceReady();
    if (!context.mounted) return true;
    final isFree = await keepOrOpenPaywall(
      context,
      AppFeature.ownSounds,
      LockSource.sounds,
    );
    return !isFree;
  }

  /// The sound or the draw that really rings for this screen's choice:
  /// the saved one, or what stands in for a locked one.
  static AlarmSound? ringingSound(SoundPickerState state) =>
      state.soundById(state.ringingSoundId);

  @override
  State<_SoundPickerView> createState() => _SoundPickerViewState();
}

class _SoundPickerViewState extends State<_SoundPickerView>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  /// Where the preview has got. The platform does not report where playback
  /// is, so the playhead, the row's ring and its bars run off the sound's
  /// length, and the cubit clears the preview when the platform says it ended.
  late final AnimationController _progress = AnimationController(vsync: this);
  final ScrollController _scroll = ScrollController();

  /// Whether the page was on screen at the last check. See
  /// [didChangeDependencies].
  bool _isShowing = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  /// A preview loops until it is stopped, so it stops when the app leaves
  /// the screen too. iOS would keep playing it in the background.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive) {
      return;
    }
    unawaited(context.read<SoundPickerCubit>().stopPreview());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A playing preview stops once the page is off screen: covered by a
    // pushed page (the cropper, the recorder), or, in the Settings detail
    // pane, kept alive behind another tab. Tickers go quiet in both cases.
    final showing = TickerMode.valuesOf(context).enabled;
    if (_isShowing && !showing) {
      unawaited(context.read<SoundPickerCubit>().stopPreview());
    }
    _isShowing = showing;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _progress.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Starts the playhead for the sound now previewing, or rests it. The
  /// preview loops, so the playhead runs again from the start each pass.
  void _followPreview(SoundPickerState state) {
    final id = state.previewingSoundId;
    if (id == null) {
      _progress.reset();
      return;
    }
    final playing = state.allSounds.where((s) => s.id == id);
    final length = playing.isEmpty ? Duration.zero : playing.first.duration;
    _progress.duration = length > Duration.zero
        ? length
        : const Duration(seconds: 1);
    _progress.value = 0;
    unawaited(_progress.repeat());
  }

  void _leave(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  /// The wave, over the sheet.
  Widget _hero(
    BuildContext context, {
    required SoundPickerState state,
    required PassTone tone,
  }) {
    final playing = state.previewingSoundId;
    final shown = playing ?? state.ringingSoundId;
    List<double>? peaks;
    for (final sound in state.allSounds) {
      if (sound.id == shown) peaks = sound.peaks;
    }
    final isShort = AppSize.of(context).isShort;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        kPassSidePadding,
        20,
        kPassSidePadding,
        24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SoundHero(
            peaks: peaks,
            isPlaying: playing != null,
            progress: _progress,
            tone: tone,
            height: soundHeroHeightFor(isShort: isShort),
          ),
        ],
      ),
    );
  }

  /// The pass as a card in the Settings detail pane: the value and Play on
  /// the blue ground, the wave under them and the list on its white sheet,
  /// all in one rounded card under the pane's title. The pane draws no back
  /// ring and tints nothing outside the card.
  Widget _paneCard(
    BuildContext context, {
    required SoundPickerState state,
    required PassTone tone,
    required String value,
    required Widget circle,
  }) {
    return AppScreenScaffold(
      hasTabBar: false,
      scrollController: _scroll,
      // Named as the row beside it is: the pane only ever shows the
      // default sound, never one topic's.
      topBar: AppTopBar(
        title: LocaleKeys.settings_alarm_sound_row_title.tr(),
      ),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, Spacing.s2, 12, 16),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(kPassCardRadius),
              child: ColoredBox(
                color: tone.ground,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        kPassSidePadding,
                        kPassCardTopPadding,
                        14,
                        0,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(
                                value,
                                style: passValueStyle(
                                  tone.onGround,
                                  kPassValueMinSize,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          circle,
                        ],
                      ),
                    ),
                    _hero(context, state: state, tone: tone),
                    SoundSheet(
                      state: state,
                      progress: _progress,
                      heldBack: _SoundPickerView._heldBack,
                      onPickFile: _SoundPickerView._pickAndCrop,
                      onRecord: _SoundPickerView._recordAndCrop,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<SoundPickerCubit, SoundPickerState>(
      listenWhen: (was, now) =>
          (now.errorCode != null && was.errorCode == null) ||
          was.previewingSoundId != now.previewingSoundId,
      listener: (context, state) {
        _followPreview(state);
        if (state.errorCode == null) return;
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(
              content: Text(_SoundPickerView.errorMessage(state.errorCode!)),
            ),
          );
        context.read<SoundPickerCubit>().clearError();
      },
      builder: (context, state) {
        final colors = context.appColors;
        final cubit = context.read<SoundPickerCubit>();
        final tone = passToneFor(PassId.sound, colors);
        final scope = PassFrameScope.maybeOf(context);
        final ringing = _SoundPickerView.ringingSound(state);
        // Until the list is read, the header shows what the card it grew
        // from said, so the name does not blink out and back.
        final value = ringing?.name ?? scope?.origin?.value ?? '';
        final isPlaying = state.previewingSoundId != null;
        final stateKey = soundHeaderStateKey(isPlaying: isPlaying);
        final label = state.isPerTopic
            ? LocaleKeys.personalize_passes_sound_topic_label.tr(
                namedArgs: {'topic': state.topicName!},
              )
            : LocaleKeys.personalize_sound_title.tr();

        void togglePlay() {
          if (isPlaying) {
            unawaited(cubit.stopPreview());
          } else if (ringing != null && isRandomSoundId(ringing.id)) {
            // A draw has no file of its own: one sound from its pool plays.
            unawaited(cubit.previewRandom(ringing.id));
          } else if (ringing != null) {
            unawaited(cubit.togglePreview(ringing));
          }
        }

        final circle = SoundPlayCircle(
          isPlaying: isPlaying,
          playLabel: LocaleKeys.personalize_passes_sound_play.tr(),
          stopLabel: LocaleKeys.personalize_passes_sound_stop.tr(),
          onPressed: togglePlay,
        );

        final page = AppPassPage(
          tone: tone,
          label: label,
          value: value,
          state: stateKey?.tr(),
          controller: _scroll,
          onBack: () => _leave(context),
          trailing: circle,
          slivers: [
            SliverToBoxAdapter(
              child: _hero(context, state: state, tone: tone),
            ),
            SliverToBoxAdapter(
              child: SoundSheet(
                state: state,
                progress: _progress,
                heldBack: _SoundPickerView._heldBack,
                onPickFile: _SoundPickerView._pickAndCrop,
                onRecord: _SoundPickerView._recordAndCrop,
              ),
            ),
          ],
        );

        if (SettingsPaneScope.isIn(context)) {
          return _paneCard(
            context,
            state: state,
            tone: tone,
            value: value,
            circle: circle,
          );
        }

        // A Scaffold gives the error snack bar somewhere to show. The page
        // paints its own ground, so it shows nothing of its own.
        return Scaffold(backgroundColor: tone.ground, body: page);
      },
    );
  }
}
