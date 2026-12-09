import 'dart:async';
import 'package:critalarm/app/app.dart';
import 'package:critalarm/app/di.dart';
import 'package:critalarm/app/initial_route_resolver.dart';
import 'package:critalarm/app/launch_sign_in.dart';
import 'package:critalarm/app/moved_phone_reset.dart';
import 'package:critalarm/app/state/held_rows.dart';
import 'package:critalarm/app/state/topics_cubit.dart';
import 'package:critalarm/core/access/feature_access.dart';
import 'package:critalarm/core/ack/ack_queue.dart';
import 'package:critalarm/core/alarm/incident_alarm_controller.dart';
import 'package:critalarm/core/alarm/live_activity_token_registry.dart';
import 'package:critalarm/core/api/api_build_mode.dart';
import 'package:critalarm/core/l10n/app_locales.dart';
import 'package:critalarm/core/platform/device_text.dart';
import 'package:critalarm/core/platform/device_word.dart';
import 'package:critalarm/core/platform/platform_capabilities.dart';
import 'package:critalarm/core/push/push_event_drain.dart';
import 'package:critalarm/core/push/push_host.dart';
import 'package:critalarm/core/sound/bundled_sounds.dart';
import 'package:critalarm/core/sound/sound_host.dart';
import 'package:critalarm/core/sound/sound_pack.dart';
import 'package:critalarm/core/telemetry/crash_hooks.dart';
import 'package:critalarm/core/telemetry/onboarding_funnel.dart';
import 'package:critalarm/core/telemetry/telemetry_gate.dart';
import 'package:critalarm/core/usecase/usecase.dart';
import 'package:critalarm/features/account/domain/usecases/sign_in_restore.dart';
import 'package:critalarm/features/in_app_notices/domain/cancel_question/cancel_answer_sender.dart';
import 'package:critalarm/features/onboarding/domain/connect/background_connect.dart';
import 'package:critalarm/features/onboarding/domain/real_ring/setup_test_ring.dart';
import 'package:critalarm/features/onboarding/domain/usecases/device_token_registry.dart';
import 'package:critalarm/features/onboarding/domain/usecases/end_setup_test_usecase.dart';
import 'package:critalarm/features/paywall/presentation/paywall_door.dart';
import 'package:critalarm/features/pro_pack/domain/pro_pack_access.dart';
import 'package:critalarm/features/reliability/domain/missed_alarm/missed_alarm_reader.dart';
import 'package:critalarm/features/reliability/domain/sources/system_update_source.dart';
import 'package:critalarm/features/settings/domain/repositories/alarm_sound_repository.dart';
import 'package:critalarm/features/settings/domain/usecases/get_privacy_settings_usecase.dart';
import 'package:critalarm/gen/assets.gen.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';

/// Registers the bundled font faces' OFL licenses so they surface in
/// Settings > Acknowledgements (`showLicensePage`). Bundled asset fonts need
/// this done by hand.
void _registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final entry in const {
      'Anton': 'assets/fonts/Anton-OFL.txt',
      'Archivo': 'assets/fonts/Archivo-OFL.txt',
      'Bricolage Grotesque': 'assets/fonts/BricolageGrotesque-OFL.txt',
      'Instrument Sans': 'assets/fonts/InstrumentSans-OFL.txt',
      'JetBrains Mono': 'assets/fonts/JetBrainsMono-OFL.txt',
    }.entries) {
      final text = await rootBundle.loadString(entry.value);
      yield LicenseEntryWithLineBreaks([entry.key], text);
    }
  });
}

/// Credits every sound in the downloadable packs in Settings >
/// Acknowledgements, whether or not this phone has downloaded them.
void _registerSoundPackCredits() {
  LicenseRegistry.addLicense(() async* {
    for (final pack in SoundPacks.all) {
      yield LicenseEntryWithLineBreaks([
        'Sound pack: ${pack.englishName}',
      ], pack.creditsText);
    }
  });
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Android 15 and later draw behind the system bars by default. This makes
  // older Android versions do the same, so every device gets one layout.
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  const pseudoRequested = bool.fromEnvironment('PSEUDO_LOCALE');
  final supportedLocales = localesForBuild(
    isDebug: kDebugMode,
    pseudoRequested: pseudoRequested,
  );
  // Load symbols before dependencies or push callbacks can format a date.
  for (final locale in supportedLocales) {
    await initializeDateFormatting(locale.toString());
  }
  _registerFontLicenses();
  _registerSoundPackCredits();
  await EasyLocalization.ensureInitialized();
  await configureDependencies();
  // From here on an error nothing caught is reported, if the user has crash
  // reporting on. The gate holds that answer and starts every launch at off,
  // so nothing leaves before the saved choice is put back below.
  if (getIt.isRegistered<TelemetryGate>()) {
    installCrashHooks(getIt<TelemetryGate>());
  }
  // An install that was restored onto another phone drops what named the
  // old one. Awaited, and first: everything below reads an identity, a
  // flag or the acknowledge queue. On a phone that has not moved this is
  // one question to the phone. An iPhone reinstalled on the same phone
  // then gets its sign-in back in the background, if its session is alive.
  await resetThenRestoreSignIn(
    reset: getIt<MovedPhoneReset>(),
    restore: getIt<SignInRestore>(),
  );
  // The iOS ACK action runs with no engine and writes straight to the queue
  // Dart drains. Listen before asking for the backlog, or the one waiting from
  // a cold launch is missed.
  final pushHost = getIt<PushHost>();
  pushHost.queuedAcks.listen((_) => unawaited(getIt<AckQueue>().flush()));

  // iOS reads alarm and notification sounds by name out of the app bundle or
  // Library/Sounds, and Flutter assets are in neither. This copies every
  // bundled sound somewhere the OS can find them. Android does nothing here.
  unawaited(
    getIt<SoundHost>().prepareBundledSounds(
      BundledSounds.catalogue(platform: defaultTargetPlatform),
    ),
  );
  // A choice on a sound that no longer ships, or no choice at all, is
  // saved as the fallback sound, so the native alarm reads the same thing.
  unawaited(_replaceRemovedSounds());

  if (kDebugMode) {
    // Needed to aim a real APNs push at this handset. `flutter run` prints
    // this; the matching NSLog in AppDelegate only shows up in Xcode.
    final apnsToken = await pushHost.apnsToken();
    if (apnsToken != null) debugPrint('CritAlarm: apns_token=$apnsToken');
  }

  // The gate starts with collection off every launch, so the saved choice has
  // to be put back before anything is reported.
  final privacy = await getIt<GetPrivacySettingsUsecase>()(const NoParams());
  final analyticsOn = privacy.getOrNull()?.analyticsEnabled ?? false;
  await getIt<TelemetryGate>().setAnalyticsEnabled(analyticsOn);
  // Setup events waiting for an answer are sent, deleted or aged out. With
  // analytics off and no answer this makes no analytics call at all.
  unawaited(getIt<OnboardingFunnel>().start(analyticsOn: analyticsOn));

  // A notification tapped while the app was closed opens its own screen. iOS
  // hands that route over on a channel; Android sets the platform route name.
  // The plan is read in the background from here on, so the copy of the
  // phone's alarms can use it at launch without waiting for it.
  unawaited(getIt<FeatureAccess>().ready);
  final tappedRoute = await pushHost.takePendingRoute();
  // A locked widget tapped while the app was closed names the raw paywall
  // path. This is where it learns which paywall that is (the widgets
  // decision picks the product) and which layout it opens.
  final initialLocation = await resolvePaywallLocationWhenReady(
    await getIt<InitialRouteResolver>()(deepLink: tappedRoute),
  );
  // Crash reporting is put back here as well, so a crash on a launch where
  // Settings is never opened still gets reported.
  final crashReportingOn = privacy.getOrNull()?.crashReportingEnabled ?? false;
  await getIt<TelemetryGate>().setCrashlyticsEnabled(crashReportingOn);

  // The missed alarm check keeps its own copy of those rows. It reads the
  // list on this line, before the drain below empties it.
  startMissedAlarmWatch();

  // Anything the native push handler recorded while Dart was asleep. Reported
  // only if the user turned analytics on.
  unawaited(getIt<PushEventDrain>().drain());
  unawaited(getIt<MissedAlarmReader>().record());

  // Acks queued offline go out as soon as the network is back.
  unawaited(getIt<AckQueue>().start());

  // A cancel answer that did not get through goes out once more per launch,
  // three launches at most. It waits on nothing and posts nothing.
  unawaited(getIt<CancelAnswerSender>().retryPending());

  // The first tool alarm's own acknowledged screen is owed once. If it was
  // acknowledged in an earlier run, that moment is over. Awaited, so no
  // alarm screen of this run can read the old record.
  try {
    await getIt<SetupTestRing>().settleFirstToolAtLaunch();
  } on Object catch (_) {
    // The phone would not save it. The alarm screen checks again itself.
  }

  // A setup test the server would not close last time would ring again as
  // a real alarm, so it is closed now that the app is open again.
  unawaited(getIt<EndSetupTestUsecase>().closeLeftovers());

  // A connect the last run left waiting, for a network that was not there,
  // is picked up again.
  unawaited(getIt<BackgroundConnect>().resumeSaved());

  // The Mac has no push token yet, so it has nothing to register and no Live
  // Activity tokens to send.
  if (!buildUsesMockApi && getIt<PlatformCapabilities>().canRegisterPush) {
    // api.md §4.2: register on launch, and again whenever the push token
    // rotates. Failures are retried on the next launch.
    unawaited(getIt<DeviceTokenRegistry>().start());

    // The Live Activity tokens go up the same way. A push-to-start token that
    // never arrives shows as "not ready" and is asked for again next launch.
    unawaited(getIt<LiveActivityTokenRegistry>().start());
  }

  // api.md §4.2: the account's packs, read from the relay on every launch.
  // The last answer is on the phone already, so nothing waits on this.
  unawaited(getIt<ProPackAccess>().refresh());

  // A phone that was updated since the last launch is stamped now, so the
  // reliability check counts tests from the real moment of the update.
  unawaited(getIt<SystemUpdateSource>().recordVersionAtLaunch());

  // The server is the truth on launch: any card still up for an incident it
  // has finished with comes down, and any alarm still set for one stops.
  final alarms = getIt<IncidentAlarmController>();
  unawaited(alarms.start());
  unawaited(alarms.reconcile());

  // The topic list the phone kept at the last answer, read before the first
  // frame so Home and the Topic screen open with the topics they already
  // know. It is a read from the local store; a store that is slow or will not
  // open costs the first frame at most this wait, and then the list loads
  // from the server as it always did.
  //
  // The alarms and messages the phone holds are read right behind it, inside
  // the same limit, so Home's rows, History and a topic's messages open with
  // them too. Each is a read of the phone's own archive for the account it is
  // on; nothing is asked of the server.
  //
  // An alarm's own screen as the first location skips the second read: the
  // alarm comes first, and the copy would only hold its first frame back.
  try {
    await (() async {
      await getIt<TopicsCubit>().loadHeld();
      if (!HeldRows.skipsLaunchAt(initialLocation)) {
        await getIt<HeldRows>().load();
      }
    })().timeout(const Duration(milliseconds: 800));
  } on Object catch (_) {
    // Never stops the app from opening. A read that ran out of time stops
    // at its next step instead of building rows under the first frames.
    getIt<HeldRows>().abandon();
  }

  runApp(
    EasyLocalization(
      supportedLocales: supportedLocales,
      // easy_localization uses startLocale only when no language is saved.
      // The Chinese start locale puts a zh_TW phone on Traditional, which its
      // own language-code match would not.
      startLocale:
          pseudoStartLocale(
            isDebug: kDebugMode,
            pseudoRequested: pseudoRequested,
          ) ??
          chinesePhoneStartLocale(
            WidgetsBinding.instance.platformDispatcher.locales,
            supportedLocales,
          ),
      fallbackLocale: const Locale('en'),
      path: Assets.translations.path,
      // Names this device (phone, iPad, tablet or computer) in every
      // string that talks about it.
      assetLoader: DeviceWordAssetLoader(getIt<DeviceWord>()),
      child: CritAlarmApp(initialLocation: initialLocation),
    ),
  );
}

/// Saves removed or unset sound choices as the fallback, then hands the
/// new choices to the iOS notification extension.
Future<void> _replaceRemovedSounds() async {
  try {
    if (await getIt<AlarmSoundRepository>().replaceRemovedSounds()) {
      await getIt<SoundHost>().publishSoundAssignments();
    }
  } on Object catch (e, s) {
    if (getIt.isRegistered<TelemetryGate>()) {
      unawaited(
        getIt<TelemetryGate>().recordError(
          e,
          s,
          reason: 'replace_removed_sounds',
        ),
      );
    }
  }
}
