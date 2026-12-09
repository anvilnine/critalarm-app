import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:critalarm/app/challenge_flag_sync.dart';
import 'package:critalarm/app/connect_link_host.dart';
import 'package:critalarm/app/di.dart';
import 'package:critalarm/app/di/register_in_app_messages.dart';
import 'package:critalarm/app/incoming_audio_bindings.dart';
import 'package:critalarm/app/l10n/easy_localization_language_host.dart';
import 'package:critalarm/app/local_reminder_bindings.dart';
import 'package:critalarm/app/push_bindings.dart';
import 'package:critalarm/app/quick_action_bindings.dart';
import 'package:critalarm/app/route_top.dart';
import 'package:critalarm/app/router.dart';
import 'package:critalarm/app/shell/app_ambient_shell.dart';
import 'package:critalarm/app/shell/shell_branches.dart';
import 'package:critalarm/app/sound_lock_sync.dart';
import 'package:critalarm/app/state/incidents_cubit.dart';
import 'package:critalarm/app/state/topics_cubit.dart';
import 'package:critalarm/app/widget_sync.dart';
import 'package:critalarm/core/access/feature_decision.dart';
import 'package:critalarm/core/account/account_identity_changes.dart';
import 'package:critalarm/core/account/plan_changes.dart';
import 'package:critalarm/core/alarm/alarm_focus.dart';
import 'package:critalarm/core/alarm/incident_alarm_controller.dart';
import 'package:critalarm/core/alarm/live_activity_token_registry.dart';
import 'package:critalarm/core/api/api_build_mode.dart';
import 'package:critalarm/core/app_icon/app_icon_guard.dart';
import 'package:critalarm/core/device/device_form.dart';
import 'package:critalarm/core/device/fold_division_switches.dart';
import 'package:critalarm/core/device/fold_scope.dart';
import 'package:critalarm/core/platform/platform_capabilities.dart';
import 'package:critalarm/core/push/push_host.dart';
import 'package:critalarm/core/sound/incoming_audio.dart';
import 'package:critalarm/core/sound/sound_host.dart';
import 'package:critalarm/core/sound/sound_import.dart';
import 'package:critalarm/core/storage/device_identity_store.dart';
import 'package:critalarm/core/store/services/store_links.dart';
import 'package:critalarm/core/telemetry/local_reminder_analytics.dart';
import 'package:critalarm/design/components/floating_tab_bar.dart';
import 'package:critalarm/design/size_class.dart';
import 'package:critalarm/design_system/theme.dart';
import 'package:critalarm/features/account/domain/repositories/account_repository.dart';
import 'package:critalarm/features/challenges/domain/challenge_gate.dart';
import 'package:critalarm/features/feature_guides/presentation/cubits/feature_guide_cubit.dart';
import 'package:critalarm/features/feature_guides/presentation/cubits/feature_guide_state.dart';
import 'package:critalarm/features/feature_guides/presentation/feature_guide_host.dart';
import 'package:critalarm/features/feedback/domain/feedback_links.dart';
import 'package:critalarm/features/feedback/presentation/open_feedback_form.dart';
import 'package:critalarm/features/in_app_notices/domain/repositories/in_app_notice_repository.dart';
import 'package:critalarm/features/incidents/domain/alarm_style/alarm_style_gate.dart';
import 'package:critalarm/features/incidents/presentation/alarm_style/own_alarm_look_keeper.dart';
import 'package:critalarm/features/incidents/presentation/cubits/critical_alarm_cubit.dart';
import 'package:critalarm/features/incidents/presentation/cubits/critical_alarm_state.dart';
import 'package:critalarm/features/language/presentation/language_cubit.dart';
import 'package:critalarm/features/local_reminders/domain/local_reminder_plan_trigger.dart';
import 'package:critalarm/features/local_reminders/domain/local_reminder_scheduler.dart';
import 'package:critalarm/features/onboarding/domain/connect/background_connect.dart';
import 'package:critalarm/features/onboarding/domain/usecases/device_token_registry.dart';
import 'package:critalarm/features/paywall/domain/lock_source.dart';
import 'package:critalarm/features/paywall/presentation/paywall_door.dart';
import 'package:critalarm/features/pro_pack/domain/pro_pack_access.dart';
import 'package:critalarm/features/settings/domain/entities/app_theme_mode.dart';
import 'package:critalarm/features/settings/domain/entities/appearance_settings.dart';
import 'package:critalarm/features/settings/domain/usecases/auto_delete_history_usecase.dart';
import 'package:critalarm/features/settings/presentation/cubits/appearance_cubit.dart';
import 'package:critalarm/features/settings/presentation/cubits/theme_cubit.dart';
import 'package:critalarm/features/settings/presentation/theme_mode_mapper.dart';
import 'package:critalarm/features/weekly_check/domain/weekly_check_monitor.dart';
import 'package:critalarm/gen/locale_keys.g.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

class CritAlarmApp extends StatefulWidget {
  const CritAlarmApp({required this.initialLocation, super.key});

  final String initialLocation;

  @override
  State<CritAlarmApp> createState() => _CritAlarmAppState();
}

class _CritAlarmAppState extends State<CritAlarmApp>
    with WidgetsBindingObserver {
  late final GoRouter _router = buildRouter(
    initialLocation: widget.initialLocation,
  );

  /// An iPhone tells an unfolded iPhone Fold from an iPad. A device that
  /// is rendered as an iPhone Duo counts as one for layout too, which is
  /// worked out under the fold scope.
  late final bool _isIphone =
      getIt.isRegistered<DeviceForm>() && getIt<DeviceForm>().isIphone;

  /// The developer switches of the fold division. Null in a store build and
  /// on a platform where no hinge can exist.
  late final DevFoldDivisionSwitches? _foldSwitches =
      getIt.isRegistered<DevFoldDivisionSwitches>()
      ? getIt<DevFoldDivisionSwitches>()
      : null;

  /// Taps, foreground pushes and the resume reload. A notification tapped
  /// while the app is already running does not go through the initial route,
  /// so the platform hands the route over here.
  late final AppPushBindings _push = AppPushBindings(
    getIt<PushHost>(),
    getIt<IncidentsCubit>(),
    getIt<TopicsCubit>(),
    _router.go,
    () => topPathOf(_router.routerDelegate.currentConfiguration),
    (incidentId) => CriticalAlarmCubit.current?.select(incidentId),
    getIt<AlarmFocus>(),
  );

  /// Reminder taps. They route through the same router as everything else,
  /// by [_openPath].
  late final LocalReminderBindings _reminders = LocalReminderBindings(
    scheduler: getIt<LocalReminderScheduler>(),
    notices: getIt<InAppNoticeRepository>(),
    readHoldsHosted: () => getIt<AccountRepository>().readHoldsHosted(),
    focus: getIt<AlarmFocus>(),
    navigate: _openPath,
    openUrl: (url) async {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    },
    openStoreReview: () => getIt<StoreLinks>().listing(),
    openFeedbackForm: _openFeedbackForm,
    analytics: getIt<LocalReminderAnalytics>(),
  );

  StreamSubscription<LanguageState>? _languageSub;

  late final QuickActionBindings _quickActions = QuickActionBindings(
    topics: getIt<TopicsCubit>(),
    navigate: _openPath,
    localeChanges: getIt<LanguageCubit>().stream.map<void>((_) {}),
    analytics: getIt<LocalReminderAnalytics>(),
    isAvailable: getIt<PlatformCapabilities>().hasQuickActions,
  );

  /// The rule `openAppPath` follows, without a shell context: a path on
  /// another tab is a `go` so the tab bar moves with the user. Everything
  /// else is a push, so the confirm screen and the paywall close back to
  /// where the user was.
  void _openPath(String tapped) => unawaited(_openResolvedPath(tapped));

  Future<void> _openResolvedPath(String tapped) async {
    // A reminder or a widget tap names the raw paywall path. This is where
    // it learns which paywall that is and which layout it opens.
    final path = await resolvePaywallLocationWhenReady(tapped);
    if (!mounted) return;
    final from = _router.routerDelegate.currentConfiguration.uri.toString();
    if (opensWithGo(path, from: from)) {
      _router.go(path);
    } else {
      unawaited(_router.push<void>(path));
    }
  }

  /// The same form the Help "Send feedback" row opens. The app is already
  /// open by the time this runs, then it hands off to the in-app browser.
  Future<void> _openFeedbackForm(String source) async {
    await openFeedbackForm(
      base: FeedbackLinks.feedbackFormUrl,
      source: source,
      locale: PlatformDispatcher.instance.locale.toLanguageTag(),
      mode: LaunchMode.inAppBrowserView,
    );
  }

  /// Shows snackbars from outside any screen, such as a shared file that
  /// could not be opened.
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  /// "Share to Crit Alarm" from Voice Memos, Files and other apps. The file
  /// opens in the cropper, the same one "Pick a file" uses.
  late final AppIncomingAudioBindings _incomingAudio = AppIncomingAudioBindings(
    incoming: getIt<IncomingAudio>(),
    host: getIt<SoundHost>(),
    routeChanges: _router.routerDelegate,
    incidentChanges: getIt<IncidentsCubit>().stream,
    open: _openCropper,
    openPaywall: _openSoundPaywall,
    showMessage: (message) {
      // A failed audio share never talks over an alarm.
      if (getIt<AlarmFocus>().on) return;
      _messenger.currentState
        ?..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(message),
            // Above the floating tab bar, which would cover it otherwise.
            behavior: SnackBarBehavior.floating,
            margin: const EdgeInsets.fromLTRB(
              16,
              0,
              16,
              AppFloatingTabBar.height + AppFloatingTabBar.edgeGap + 8,
            ),
          ),
        );
    },
  );

  /// A share that lands while a cropper is already open replaces it, so the
  /// user never has two croppers stacked. The one replaced deletes its own
  /// copy as it closes.
  void _openCropper(PickedSoundFile file) {
    final top = _router.routerDelegate.currentConfiguration.last.route;
    final onCropper = top.name == AppRoute.soundCrop;
    unawaited(
      onCropper
          ? _router.pushReplacementNamed(AppRoute.soundCrop, extra: file)
          : _router.pushNamed(AppRoute.soundCrop, extra: file),
    );
  }

  /// A file shared in while own sounds are locked. The file is already
  /// deleted, and this opens the paywall the sound list would. Never over
  /// an alarm, and never a second one over a paywall that is already up.
  void _openSoundPaywall(FeatureDecision decision) {
    if (getIt<AlarmFocus>().on) return;
    final location = paywallLocationFor(decision, LockSource.sounds);
    if (location == null) return;
    openPaywallOnce(_router, location);
  }

  StreamSubscription<FeatureGuideState>? _guideSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(getIt<LanguageCubit>().synchronizeNative());
    _languageSub = getIt<LanguageCubit>().stream.listen((_) {
      getIt<TopicsCubit>().refreshTranslations();
      getIt<IncidentsCubit>().refreshTranslations();
    });
    _push.start();
    _reminders.start();
    // Sign-in, sign-out, a linked provider and an account delete all bump
    // this. Re-plan from what is left right away.
    appAccountIdentityChanges
      ..addListener(_replan)
      ..addListener(_checkAccountNotes);
    // A registration saved or an identity reset is the account changing
    // under the notes the paid features keep.
    getIt<DeviceIdentityStore>().changes.addListener(_checkAccountNotes);
    appPlanChanges.addListener(_replan);
    // Planning waits while a Feature Guide is up, so plan the
    // moment one ends rather than on the next resume.
    _guideSub = getIt<FeatureGuideCubit>().stream
        .where((guide) => !guide.isActive)
        .listen((_) => _replan());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Plan once the first frame is up, so launch never waits on it.
      _replan();
      _checkAppIcon();
      _stopRingsHandledElsewhere();
    });
    // Firebase In-App Messaging campaigns open on the root navigator, which
    // is mounted once the first frame is up. A callback of its own, so a
    // failure in the planning above cannot keep it from starting.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(
        startInAppMessages(
          getIt,
          navigatorKey: _router.routerDelegate.navigatorKey,
          routeChanges: _router.routerDelegate,
          currentPath: () =>
              topPathOf(_router.routerDelegate.currentConfiguration),
        ),
      ),
    );
    _incomingAudio.start();
    getIt<WidgetSync>().start();
    getIt<SoundLockSync>().start();
    // Made now, so it knows the plan was read before an alarm asks it.
    getIt<ChallengeGate>();
    getIt<ChallengeFlagSync>().start();
    // Made now too, and it notes each sure answer about the plan.
    getIt<AlarmStyleGate>().start();
    // The own photo is decoded now, ahead of any alarm: the alarm screen
    // never reads a file or decodes while it rings.
    unawaited(getIt<OwnAlarmLookKeeper>().start());
    _autoDelete();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    getIt<EasyLocalizationLanguageHost>().attach(context);
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    unawaited(getIt<LanguageCubit>().followSystemLocale());
  }

  @override
  void dispose() {
    getIt<EasyLocalizationLanguageHost>().detach();
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_push.dispose());
    unawaited(_reminders.dispose());
    unawaited(_quickActions.dispose());
    unawaited(_languageSub?.cancel());
    appAccountIdentityChanges
      ..removeListener(_replan)
      ..removeListener(_checkAccountNotes);
    getIt<DeviceIdentityStore>().changes.removeListener(_checkAccountNotes);
    appPlanChanges.removeListener(_replan);
    unawaited(_guideSub?.cancel());
    unawaited(_incomingAudio.dispose());
    unawaited(getIt<WidgetSync>().dispose());
    unawaited(getIt<SoundLockSync>().dispose());
    unawaited(getIt<ChallengeFlagSync>().dispose());
    unawaited(getIt<AlarmStyleGate>().dispose());
    super.dispose();
  }

  /// The own sounds lock, the challenge flags and the note the alarm looks
  /// keep each belong to one account, so they are read again when the
  /// account changes. Each check starts by taking away what was written
  /// for another account.
  void _checkAccountNotes() {
    unawaited(getIt<SoundLockSync>().check());
    unawaited(getIt<ChallengeFlagSync>().check());
    unawaited(getIt<AlarmStyleGate>().check());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    unawaited(_push.onResumed());
    getIt<WidgetSync>().forget();
    unawaited(_reminders.onResumed());
    _replan();
    unawaited(_incomingAudio.onResumed());
    // A plan that could not be read at a background launch can be read now.
    unawaited(getIt<SoundLockSync>().check());
    unawaited(getIt<ChallengeFlagSync>().check());
    unawaited(getIt<AlarmStyleGate>().check());
    unawaited(_retryFailedLaunchCalls());
    _stopRingsHandledElsewhere();
    // The alarm screen, if it is up and ringing, asks about its own
    // incident. The sweep above leaves that one to it.
    unawaited(CriticalAlarmCubit.current?.recheck());
    // Coming back to the front is when wifi was just turned on, or a system
    // permission prompt was just answered: a connect still waiting tries now.
    unawaited(getIt<BackgroundConnect>().retryNow());
    _autoDelete();
    _checkAppIcon();
  }

  /// A ring left on this phone for an incident another device already
  /// answered stops here, on launch and on every resume. The alarm screen
  /// checks the incident it shows itself, so it is left to do that and to
  /// say why the phone went quiet.
  void _stopRingsHandledElsewhere() {
    unawaited(
      getIt<IncidentAlarmController>().stopRingsHandledElsewhere(
        skip: (incidentId) {
          final screen = CriticalAlarmCubit.current;
          if (screen == null || screen.isClosed) return false;
          // Still loading: it is about to check its own incident.
          if (screen.state.status == CriticalAlarmStatus.loading) return true;
          return screen.state.incident?.id == incidentId;
        },
      ),
    );
  }

  /// A Pro icon goes back to the default once Pro has ended, including an
  /// end that happened while the app was closed.
  void _checkAppIcon() => unawaited(getIt<AppIconGuard>().check());

  /// Device registration, the Live Activity token upload and the incident
  /// reconcile each retry themselves on launch. If one still failed after
  /// every retry, this gives it one more try on the next resume instead of
  /// waiting for the next cold start. Device registration also sends the
  /// unchanged token again here when a day has passed since the last call.
  Future<void> _retryFailedLaunchCalls() async {
    if (!buildUsesMockApi && getIt<PlatformCapabilities>().canRegisterPush) {
      unawaited(getIt<DeviceTokenRegistry>().onResumed());
      unawaited(getIt<LiveActivityTokenRegistry>().retryIfPending());
    }
    unawaited(getIt<IncidentAlarmController>().retryIfPending());
    // The account's packs, at most once a minute (api.md §4.2).
    unawaited(getIt<ProPackAccess>().refresh());
    // What the relay says about the weekly check, at most once a minute.
    // This is also how the phone learns its `notice_after` (api.md §4.5).
    unawaited(getIt<WeeklyCheckMonitor>().refresh());
  }

  /// Drops alarms the user asked the phone to stop keeping. Does nothing
  /// until they set "Delete alarms after", which defaults to Never.
  void _autoDelete() => unawaited(getIt<AutoDeleteHistoryUsecase>()());

  /// Every open and resume re-plans: time zone, switches, topics and
  /// incidents may all have changed while the app was away.
  void _replan() => unawaited(getIt<LocalReminderPlanTrigger>().run());

  @override
  Widget build(BuildContext context) {
    // Incidents and topics are provided above the router, so every route sees
    // the same two cubits. `.value`, because they are singletons that outlive
    // this widget and must not be closed with it.
    return MultiBlocProvider(
      providers: [
        BlocProvider<IncidentsCubit>.value(value: getIt<IncidentsCubit>()),
        BlocProvider<TopicsCubit>.value(value: getIt<TopicsCubit>()),
        BlocProvider<ThemeCubit>(
          create: (_) {
            final cubit = getIt<ThemeCubit>();
            unawaited(cubit.load());
            return cubit;
          },
        ),
        BlocProvider<AppearanceCubit>(
          create: (_) {
            final cubit = getIt<AppearanceCubit>();
            unawaited(cubit.load());
            return cubit;
          },
        ),
      ],
      child: BlocBuilder<ThemeCubit, AppThemeMode>(
        builder: (context, mode) => MaterialApp.router(
          onGenerateTitle: (context) => LocaleKeys.app_title.tr(),
          theme: buildLightTheme(),
          darkTheme: buildDarkTheme(),
          themeMode: mode.toThemeMode(),
          localizationsDelegates: context.localizationDelegates,
          supportedLocales: context.supportedLocales,
          locale: context.locale,
          routerConfig: _router,
          scaffoldMessengerKey: _messenger,
          builder: (context, child) => _AppearanceScope(
            child: _OnTranslationsLoaded(
              onLoaded: _quickActions.start,
              // A folding iPhone's fold joins `MediaQuery` here, since
              // Flutter reports none on iOS. An Android foldable's own
              // list goes through as the engine gave it, unless a developer
              // switch has it render the app as an iPhone Duo.
              child: AppFoldScope(
                switches: _foldSwitches,
                // Under the fold scope, which knows whether the app is
                // rendered as an iPhone Duo. Always there, so the tree
                // keeps its shape.
                child: Builder(
                  builder: (context) => AppDeviceScope(
                    isIphone: layoutIsIphone(
                      isIphone: _isIphone,
                      isRenderedAsIphone: AppFoldScope.isRenderedAsIphoneOf(
                        context,
                      ),
                    ),
                    child: FeatureGuideHost(
                      router: _router,
                      child: ConnectLinkHost(
                        router: _router,
                        child: AppAmbientShell(
                          router: _router,
                          child: child ?? const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Calls [onLoaded] once, the first time it is built.
///
/// The quick action titles go through tr(). The translations load from disk
/// in the background, and a post-frame callback can fire before they finish,
/// which makes iOS store the raw keys. MaterialApp's builder sits inside its
/// Localizations widget, and that widget builds nothing until the
/// translations are loaded, so by the time this runs tr() works.
class _OnTranslationsLoaded extends StatefulWidget {
  const _OnTranslationsLoaded({required this.onLoaded, required this.child});

  final VoidCallback onLoaded;
  final Widget child;

  @override
  State<_OnTranslationsLoaded> createState() => _OnTranslationsLoadedState();
}

class _OnTranslationsLoadedState extends State<_OnTranslationsLoaded> {
  @override
  void initState() {
    super.initState();
    widget.onLoaded();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Applies the Appearance choices to everything below it.
///
/// Reduce motion goes into [MediaQueryData.disableAnimations], which every
/// `context.motion` and `context.reduceMotion` already reads, so it can only
/// add to the OS setting, never switch it off. Haptics are applied by
/// AppearanceCubit itself.
class _AppearanceScope extends StatelessWidget {
  const _AppearanceScope({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AppearanceCubit, AppearanceSettings>(
      builder: (context, settings) {
        if (!settings.reduceMotion) return child;
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child,
        );
      },
    );
  }
}
