import 'dart:async';

import 'package:critalarm/app/di.dart';
import 'package:critalarm/app/router.dart';
import 'package:critalarm/core/alarm/alarm_focus.dart';
import 'package:critalarm/core/paywall/paywall_ask.dart';
import 'package:critalarm/core/telemetry/local_reminder_analytics.dart';
import 'package:critalarm/features/in_app_notices/domain/repositories/in_app_notice_repository.dart';
import 'package:critalarm/features/paywall/domain/paywall_lead_facts.dart';
import 'package:critalarm/features/paywall/presentation/paywall_door.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Opens the Cloud paywall at a moment that earned the ask, and records how it
/// was left.
///
/// Opening it is what starts the quiet period, not anything the person does on
/// it. The system back, a tap outside a sheet and a purchase answer nothing.
/// The close cross is "Not now": it counts, and the second one turns the ask
/// off for good. "Remind me later" also waits 30 days but never counts, and
/// with Offers on the ask comes back as a notification instead.
///
/// Ask `ProAskRules.shouldAsk` before calling this. It answers false when
/// nothing was opened: an alarm is ringing, or a paywall is up already.
/// [facts] is the count and topic name of the refused create.
Future<bool> showProAsk({
  required BuildContext context,
  required InAppNoticeRepository repository,
  required HostedAskTrigger trigger,
  PaywallLeadFacts? facts,
}) async {
  if (getIt.isRegistered<AlarmFocus>() && getIt<AlarmFocus>().on) return false;
  final router = GoRouter.of(context);
  if (paywallIsOnTop(router)) return false;
  final analytics = getIt.isRegistered<LocalReminderAnalytics>()
      ? getIt<LocalReminderAnalytics>()
      : null;
  unawaited(repository.markProAsked());
  unawaited(analytics?.hostedAskShown(trigger: trigger));
  final answer = await router.push<PaywallAskAnswer>(
    proAskPaywallLocation(trigger, facts: facts),
  );
  recordProAskAnswer(answer, repository: repository, analytics: analytics);
  return true;
}

/// Writes down how an ask's paywall was left. Null, a close that answers
/// nothing, writes nothing.
void recordProAskAnswer(
  PaywallAskAnswer? answer, {
  required InAppNoticeRepository repository,
  LocalReminderAnalytics? analytics,
}) {
  switch (answer) {
    case PaywallAskAnswer.notNow:
      unawaited(
        analytics?.proAskAnswered(answer: LocalReminderAnalytics.notNow),
      );
      unawaited(repository.dismissProAsk());
    case PaywallAskAnswer.remindLater:
      unawaited(
        analytics?.proAskAnswered(answer: LocalReminderAnalytics.remindLater),
      );
      unawaited(repository.remindProAskLater());
    case null:
      break;
  }
}
