import 'dart:async';

import 'package:critalarm/core/alarm/alarm_focus.dart';
import 'package:critalarm/core/diagnostics/quietly.dart';
import 'package:critalarm/core/platform/platform_capabilities.dart';
import 'package:critalarm/core/platform/store_kind.dart';
import 'package:critalarm/core/telemetry/firebase_telemetry_gate.dart';
import 'package:critalarm/core/telemetry/in_app_message_analytics.dart';
import 'package:critalarm/core/telemetry/telemetry_gate.dart';
import 'package:critalarm/core/usecase/usecase.dart';
import 'package:critalarm/features/in_app_messages/data/fiam_in_app_message_display.dart';
import 'package:critalarm/features/in_app_messages/domain/in_app_messages.dart';
import 'package:critalarm/features/in_app_messages/presentation/crit_in_app_message.dart';
import 'package:critalarm/features/onboarding/domain/connect/connect_sheet_rules.dart';
import 'package:critalarm/features/settings/domain/usecases/get_privacy_settings_usecase.dart';
import 'package:critalarm/gen/locale_keys.g.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/widgets.dart';
import 'package:get_it/get_it.dart';

/// Whether this build shows Firebase In-App Messaging campaigns.
///
/// The phones only, and only the Play and App Store builds. The Galaxy and
/// Huawei builds have no Firebase app of their own yet
/// (`android/app/build.gradle.kts`), so they start Firebase as the Play app
/// and would be sent the Play app's campaigns.
bool inAppMessagesAvailable({
  required PlatformCapabilities capabilities,
  required StoreKind store,
}) =>
    capabilities.hasInAppMessages &&
    (store == StoreKind.play || store == StoreKind.apple);

/// [InAppMessages], where this build shows campaigns. Nothing is registered
/// anywhere else, and [startInAppMessages] then does nothing.
void registerInAppMessages(
  GetIt getIt, {
  required PlatformCapabilities capabilities,
  required StoreKind store,
}) {
  if (!inAppMessagesAvailable(capabilities: capabilities, store: store)) {
    return;
  }
  getIt.registerLazySingleton<InAppMessages>(
    () {
      // The gate already knows whether this build may send analytics at
      // all (`telemetryAllowedFor`), so the rule is not written twice.
      final gate = getIt<TelemetryGate>();
      final focus = getIt<AlarmFocus>();
      return InAppMessages(
        collectionAllowed:
            gate is FirebaseTelemetryGate && gate.collectionAllowed,
        isAlarmOn: focus.on,
        alarmChanges: focus.stream,
      );
    },
    dispose: (messages) => messages.dispose(),
  );
}

/// Whether the screen at [path] holds campaigns back: onboarding (which is
/// also every first launch), every screen the connect sheet may not cover
/// (the paywall, the alarm and test ring, the lock screen), and the loudness
/// screen that opens over the alarm.
bool screenHoldsCampaigns(String path) =>
    path.startsWith('/onboarding') ||
    path.startsWith('/paywall') ||
    path == '/alarm-loudness' ||
    isConnectSheetBlockedPath(path);

/// Hands campaigns to the root navigator under [navigatorKey]. Call it once
/// the first frame is up: a campaign that arrives before the navigator is
/// mounted fails to show.
///
/// [routeChanges] fires when the screen on top changes, and [currentPath]
/// gives that screen's path, so campaigns wait while [screenHoldsCampaigns].
Future<void> startInAppMessages(
  GetIt getIt, {
  required GlobalKey<NavigatorState> navigatorKey,
  required Listenable routeChanges,
  required String Function() currentPath,
}) async {
  if (!getIt.isRegistered<InAppMessages>()) return;
  try {
    final messages = getIt<InAppMessages>();
    void onRoute() => unawaited(
      messages.screenChanged(
        holdsCampaigns: screenHoldsCampaigns(currentPath()),
      ),
    );
    onRoute();
    // Lives as long as the app, like the router it listens to.
    routeChanges.addListener(onRoute);
    final privacy = await getIt<GetPrivacySettingsUsecase>()(const NoParams());
    final analytics = InAppMessageAnalytics(getIt<TelemetryGate>());
    await messages.start(
      FiamInAppMessageDisplay(
        navigatorKey: navigatorKey,
        builder: CritInAppMessage.builderWith(
          onSurveyAnswer: (questionId, option) => unawaited(
            analytics.surveyAnswered(questionId: questionId, option: option),
          ),
        ),
        barrierLabel: LocaleKeys.common_close.tr(),
      ),
      isAnalyticsOn: privacy.getOrNull()?.analyticsEnabled ?? false,
    );
  } on Object catch (e) {
    // Campaigns are extra. A plugin that will not start never stops the app.
    noteQuiet('in_app_messages.start', e);
  }
}
