import 'package:critalarm/core/diagnostics/quietly.dart';
import 'package:critalarm/core/telemetry/telemetry_gate.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';

/// Firebase implementation of [TelemetryGate].
///
/// Handles analytics, crashlytics, and remote configuration
/// using official Firebase plugins.
/// Collection is strictly disabled at startup and enabled only
/// via explicit user opt-in.
///
/// [collectionAllowed] false (a debug, profile or desk build, or a web page
/// off the production host, see `telemetryAllowedFor`) means analytics and
/// crash reports stay off for the whole run, whatever the user's switch
/// says. Remote Config still works.
class FirebaseTelemetryGate implements TelemetryGate {
  FirebaseTelemetryGate({
    this.app,
    this.options,
    this.analytics,
    this.crashlytics,
    this.remoteConfig,
    this.collectionAllowed = true,
    this.isWeb = false,
    this.fixesAlarmBar = false,
  });

  /// Whether this run always shows the alarm bar `a`, whatever Remote
  /// Config says: on web and on the Mac, where the test does not run.
  final bool fixesAlarmBar;

  final FirebaseApp? app;
  final FirebaseOptions? options;

  /// Whether this run may send analytics and crash reports at all.
  final bool collectionAllowed;

  /// Web, where asking for the analytics instance starts the JavaScript SDK
  /// and its first request to Google.
  final bool isWeb;
  FirebaseAnalytics? analytics;
  FirebaseCrashlytics? crashlytics;
  FirebaseRemoteConfig? remoteConfig;

  static const Duration defaultFetchTimeout = Duration(seconds: 10);
  static const Duration minimumFetchInterval = Duration(hours: 1);
  static const String onboardingFlowKey = 'onboarding_flow';
  static const String onboardingOfferKey = 'onboarding_offer';
  static const String alarmBarKey = 'alarm_bar';

  /// The user property that carries [alarmBar], so ring and acknowledge
  /// events can be split by it.
  static const String alarmBarProperty = 'alarm_bar';

  static const Map<String, dynamic> remoteConfigDefaults = {
    onboardingFlowKey: '',
    onboardingOfferKey: '',
    alarmBarKey: '',
  };

  bool _isInitialized = false;
  bool _analyticsEnabled = false;
  bool _crashlyticsEnabled = false;

  bool get isInitialized => _isInitialized;
  bool get isAnalyticsEnabled => _analyticsEnabled;
  bool get isCrashlyticsEnabled => _crashlyticsEnabled;

  @override
  Future<void> initialize() async {
    try {
      if (app == null && Firebase.apps.isEmpty) {
        try {
          await Firebase.initializeApp(options: options);
        } on Object catch (_) {
          // Safe initialization: missing config or test environment
        }
      }

      final hasApp = app != null || Firebase.apps.isNotEmpty;
      if (!collectionAllowed && isWeb) {
        // On web the first call on the analytics instance loads gtag.js
        // and fetches the analytics config, before collection can be
        // switched off. So in a run that may not send, it is never made.
        analytics = null;
        crashlytics = null;
      }
      if (analytics == null && hasApp && (collectionAllowed || !isWeb)) {
        try {
          analytics = app != null
              ? FirebaseAnalytics.instanceFor(app: app!)
              : FirebaseAnalytics.instance;
        } on Object catch (e) {
          noteQuiet('firebase_telemetry_gate.analytics', e);
        }
      }

      if (crashlytics == null && hasApp && (collectionAllowed || !isWeb)) {
        try {
          crashlytics = FirebaseCrashlytics.instance;
        } on Object catch (e) {
          noteQuiet('firebase_telemetry_gate.crashlytics', e);
        }
      }

      if (remoteConfig == null && hasApp) {
        try {
          remoteConfig = app != null
              ? FirebaseRemoteConfig.instanceFor(app: app!)
              : FirebaseRemoteConfig.instance;
        } on Object catch (e) {
          noteQuiet('firebase_telemetry_gate.remoteConfig', e);
        }
      }

      // By default, collection is DISABLED at startup. On a phone this is
      // also saved by the SDK, so a run that may not send clears an "on"
      // an earlier build left behind.
      await analytics?.setAnalyticsCollectionEnabled(false);
      await crashlytics?.setCrashlyticsCollectionEnabled(false);
      _analyticsEnabled = false;
      _crashlyticsEnabled = false;
      if (!collectionAllowed) {
        // Nothing past this point may reach either SDK.
        analytics = null;
        crashlytics = null;
      }

      // Sets Remote Config settings (1 hour minimum fetch interval)
      await remoteConfig?.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: defaultFetchTimeout,
          minimumFetchInterval: minimumFetchInterval,
        ),
      );

      // Sets Remote Config defaults
      await remoteConfig?.setDefaults(remoteConfigDefaults);

      // Attempt to fetch and activate remote config values
      try {
        await remoteConfig?.fetchAndActivate();
      } on Object catch (_) {
        // Fall back to defaults on fetch failure or offline
      }

      _isInitialized = true;
    } on Object catch (_) {
      // Safe initialization: handle gracefully without crashing
    }
  }

  @override
  Future<void> setAnalyticsEnabled(bool enabled) async {
    if (!collectionAllowed) {
      _analyticsEnabled = false;
      return;
    }
    _analyticsEnabled = enabled;
    try {
      if (enabled) {
        await analytics?.setAnalyticsCollectionEnabled(true);
        await analytics?.setUserProperty(
          name: alarmBarProperty,
          value: alarmBar,
        );
      } else {
        await analytics?.setAnalyticsCollectionEnabled(false);
        await analytics?.resetAnalyticsData();
      }
    } on Object catch (_) {
      // Gracefully handle missing or failed platform channel
    }
  }

  @override
  Future<void> setCrashlyticsEnabled(bool enabled) async {
    if (!collectionAllowed) {
      _crashlyticsEnabled = false;
      return;
    }
    _crashlyticsEnabled = enabled;
    try {
      if (enabled) {
        await crashlytics?.setCrashlyticsCollectionEnabled(true);
      } else {
        await crashlytics?.setCrashlyticsCollectionEnabled(false);
      }
    } on Object catch (_) {
      // Gracefully handle missing or failed platform channel
    }
  }

  @override
  Future<void> recordError(
    Object error,
    StackTrace? stack, {
    bool fatal = false,
    String? reason,
  }) async {
    // Checked here and not left to the plugin. With collection off the
    // plugin still keeps the report on the phone and sends it the day
    // collection is switched on.
    if (!_crashlyticsEnabled) return;
    try {
      await crashlytics?.recordError(
        ReportedError(error),
        stack,
        reason: reason,
        fatal: fatal,
      );
    } on Object catch (_) {
      // Reporting a failure must never be a second failure.
    }
  }

  @override
  Future<void> logEvent(String name, [Map<String, Object?>? parameters]) async {
    if (!_analyticsEnabled) return;
    try {
      await analytics?.logEvent(
        name: name,
        parameters: parameters == null
            ? null
            : {
                for (final entry in parameters.entries)
                  if (entry.value != null) entry.key: entry.value!,
              },
      );
    } on Object catch (_) {
      // Analytics is best-effort; a failed send never breaks the alarm path.
    }
  }

  @override
  String get onboardingFlowJson {
    try {
      return remoteConfig?.getString(onboardingFlowKey) ?? '';
    } on Object catch (_) {
      return '';
    }
  }

  @override
  String get alarmBar {
    if (fixesAlarmBar || !_analyticsEnabled) return 'a';
    try {
      final value = remoteConfig?.getString(alarmBarKey) ?? '';
      return value.trim().toLowerCase() == 'b' ? 'b' : 'a';
    } on Object catch (_) {
      return 'a';
    }
  }

  @override
  String get onboardingOfferJson {
    try {
      return remoteConfig?.getString(onboardingOfferKey) ?? '';
    } on Object catch (_) {
      return '';
    }
  }
}

/// What crash reporting is handed in place of the error itself: its type and
/// nothing else. The plugin sends `toString()` as the report's message, and
/// the message of a real error can quote a server answer or an address.
class ReportedError {
  ReportedError(Object error) : type = error.runtimeType.toString();

  final String type;

  @override
  String toString() => type;
}
