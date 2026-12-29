import 'dart:async';

import 'package:critalarm/app/di.dart';
import 'package:critalarm/core/alarm/alarm_focus.dart';
import 'package:critalarm/design/design.dart';
import 'package:critalarm/features/feedback/domain/device_report.dart';
import 'package:critalarm/features/feedback/domain/feedback_links.dart';
import 'package:critalarm/features/feedback/domain/repositories/device_report_repository.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_buy_cubit.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_layout_reporter.dart';
import 'package:critalarm/gen/locale_keys.g.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';

/// Picking another plan clears the error line but can leave a failed status.
/// A restore can also fail while the store has no plans to show.
bool canReportPurchase(
  PaywallBuyState state, {
  required PaywallBuyAction? action,
}) =>
    action != null &&
    state.messageKey != null &&
    paywallBuyOutcomeOf(state) == PaywallBuyOutcome.failed;

Uri paywallReportMail(DeviceReport report, PaywallBuyAction action) =>
    FeedbackLinks.reportMail(
      report,
      email: FeedbackLinks.supportEmail,
      // The operation tag lets support tell a restore from a purchase.
      subject:
          '${LocaleKeys.settings_help_report_subject.tr()} [${action.name}]',
      appAndPhoneOnly: true,
    );

/// The fallback address belongs to this failure and leaves with it.
class PaywallProblemReport extends StatefulWidget {
  const PaywallProblemReport({required this.color, super.key});

  final Color color;

  @override
  State<PaywallProblemReport> createState() => _PaywallProblemReportState();
}

class _PaywallProblemReportState extends State<PaywallProblemReport> {
  bool _opening = false;
  bool _showAddress = false;

  bool get _active =>
      mounted &&
      ModalRoute.isCurrentOf(context) == true &&
      !(getIt.isRegistered<AlarmFocus>() && getIt<AlarmFocus>().on);

  Future<void> _open() async {
    if (_opening || !_active) return;
    final buy = context.read<PaywallBuyCubit>();
    final state = buy.state;
    final action = buy.lastAction;
    if (action == null || !canReportPurchase(state, action: action)) return;
    _opening = true;
    try {
      final report = await getIt<DeviceReportRepository>().read(
        locale: context.locale.toLanguageTag(),
      );
      if (!_active || !identical(state, buy.state)) return;
      if (await launchUrl(
        paywallReportMail(report, action),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } on Exception {
      // Device details or a mail app may be unavailable.
    } finally {
      _opening = false;
    }
    if (!_active || !identical(state, buy.state)) return;
    if (!mounted) return;
    setState(() => _showAddress = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_showAddress) {
      return Semantics(
        liveRegion: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Spacing.s3),
          child: SelectableText(
            FeedbackLinks.supportEmail,
            textAlign: TextAlign.center,
            style: AppTypography.body(widget.color),
          ),
        ),
      );
    }
    return TextButton(
      onPressed: () => unawaited(_open()),
      style: TextButton.styleFrom(
        foregroundColor: widget.color,
        minimumSize: const Size(kMinTapTarget, kMinTapTarget),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            LocaleKeys.settings_help_report_row.tr(),
            textAlign: TextAlign.center,
            style: AppTypography.small(
              widget.color,
              fontSize: 13,
            ).copyWith(fontWeight: FontWeight.w700),
          ),
          Text(
            LocaleKeys.settings_help_report_sub.tr(),
            textAlign: TextAlign.center,
            style: AppTypography.body(widget.color, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
