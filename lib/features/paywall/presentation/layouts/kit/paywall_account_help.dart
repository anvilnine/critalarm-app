import 'package:critalarm/app/di.dart';
import 'package:critalarm/core/access/feature_access.dart';
import 'package:critalarm/core/alarm/alarm_focus.dart';
import 'package:critalarm/core/api/api_build_mode.dart';
import 'package:critalarm/core/api/api_client.dart';
import 'package:critalarm/core/api/mock_api_client.dart';
import 'package:critalarm/core/paywall/paywall_build_mode.dart';
import 'package:critalarm/core/platform/platform_capabilities.dart';
import 'package:critalarm/core/platform/store_kind.dart';
import 'package:critalarm/design/design.dart';
import 'package:critalarm/features/account/domain/entities/identity_provider.dart';
import 'package:critalarm/features/account/domain/repositories/held_session.dart';
import 'package:critalarm/features/account/domain/repositories/identity_repository.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/demo_paywall_buy_cubit.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_buy_cubit.dart';
import 'package:critalarm/gen/locale_keys.g.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

bool _usesPlay(PlatformCapabilities platform, StoreKind store) =>
    !platform.isWeb &&
    platform.platform == TargetPlatform.android &&
    store == StoreKind.play;

enum PlayRestoreHelp { tryAgain, noPurchase }

/// An unreadable store and a store that found nothing need different advice.
/// Keeping an existing subscription is a renewal check, not a lost purchase.
PlayRestoreHelp? playRestoreHelp(
  PaywallBuyState state, {
  required PaywallBuyAction? action,
  required PlatformCapabilities platform,
  required StoreKind store,
}) {
  if (action != PaywallBuyAction.restore ||
      !state.canRestore ||
      state.isPaused ||
      state.keepsPlan ||
      !_usesPlay(platform, store)) {
    return null;
  }
  return switch (state.messageKey) {
    LocaleKeys.paywall_kit_failed => PlayRestoreHelp.tryAgain,
    LocaleKeys.paywall_kit_nothing_to_restore => PlayRestoreHelp.noPurchase,
    _ => null,
  };
}

bool get _hasAccounts {
  if (!getIt.isRegistered<FeatureAccess>()) return false;
  final access = getIt<FeatureAccess>();
  return access.serverMode != null && !access.isOwnServer;
}

/// A long message above the prices can cover the close button on a short
/// screen. Leave the original status in place when the sheet closes.
Future<void> showPlayRestoreHelp(
  BuildContext context,
  PaywallBuyState state, {
  required PaywallBuyAction? action,
}) async {
  if (action != PaywallBuyAction.restore ||
      !getIt.isRegistered<PlatformCapabilities>() ||
      !getIt.isRegistered<StoreKind>() ||
      ModalRoute.isCurrentOf(context) != true ||
      (getIt.isRegistered<AlarmFocus>() && getIt<AlarmFocus>().on)) {
    return;
  }
  final help = playRestoreHelp(
    state,
    action: action,
    platform: getIt<PlatformCapabilities>(),
    store: getIt<StoreKind>(),
  );
  if (help == null) return;
  final message = switch (help) {
    PlayRestoreHelp.tryAgain => LocaleKeys.paywall_kit_restore_play_retry.tr(),
    PlayRestoreHelp.noPurchase =>
      LocaleKeys.paywall_kit_restore_play_empty.tr(),
  };
  await _accountSheet(
    context,
    title: LocaleKeys.paywall_restore_purchases_button.tr(),
    body: help == PlayRestoreHelp.noPurchase && _hasAccounts
        ? '$message\n\n${LocaleKeys.paywall_kit_restore_same_sign_in.tr()}'
        : message,
  );
}

// An existing sign-in can move a phone off a paid guest account before its
// billing follows. Keep this choice in the offline paywall lab.
const bool previewsPurchaseSignIn =
    kDebugMode && buildUsesMockApi && buildSkipsPaywall && buildHasPaywallLab;

Future<bool> _isMockGuest() async {
  try {
    final api = getIt<ApiClient>();
    if (api is! MockApiClient || !_hasAccounts) return false;
    final identity = getIt<IdentityRepository>();
    if (!identity.supports(IdentityProvider.google) ||
        await identity.readIdentity() != null ||
        await getIt<HeldSession>().readOwnToken() != null) {
      return false;
    }
    // A signed-out phone can still be on an account with a sign-in.
    return (await api.listAccountIdentities()).isEmpty;
  } on Object catch (_) {
    return false;
  }
}

/// Called once by the Continue button after the mock purchase succeeds.
Future<bool> previewPurchaseSignIn(
  BuildContext context,
  PaywallBuyCubit buy,
) async {
  if (!previewsPurchaseSignIn ||
      buy is! DemoPaywallBuyCubit ||
      buy.isTryOut ||
      buy.startAs != null ||
      buy.lastAction != PaywallBuyAction.purchase ||
      buy.state.status != PaywallBuyStatus.done ||
      !_usesPlay(getIt<PlatformCapabilities>(), getIt<StoreKind>()) ||
      !await _isMockGuest() ||
      !context.mounted ||
      ModalRoute.isCurrentOf(context) != true ||
      getIt<AlarmFocus>().on) {
    return false;
  }
  final open = await _accountSheet(
    context,
    title: LocaleKeys.paywall_kit_purchase_sign_in_title.tr(),
    body: LocaleKeys.paywall_kit_purchase_sign_in_body.tr(),
    offerSignIn: true,
  );
  return open == true && !getIt<AlarmFocus>().on;
}

Future<bool?> _accountSheet(
  BuildContext context, {
  required String title,
  required String body,
  bool offerSignIn = false,
}) => showAppSheet<bool>(
  context: context,
  content: (sheet) {
    void close({bool signIn = false}) {
      if (ModalRoute.isCurrentOf(sheet) == true) {
        Navigator.of(sheet).pop(signIn);
      }
    }

    final colors = sheet.appColors;
    final height =
        MediaQuery.sizeOf(sheet).height -
        AppBottomSheet.chromeHeight(sheet) -
        MediaQuery.viewPaddingOf(sheet).top;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: height.clamp(0, double.infinity)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(title, style: AppTypography.title(colors.ink)),
                  ),
                  const SizedBox(height: Spacing.s2),
                  Text(body, style: AppTypography.small(colors.ink2)),
                ],
              ),
            ),
          ),
          const SizedBox(height: Spacing.s4),
          if (offerSignIn) ...[
            _SheetAction(
              label: LocaleKeys.notices_account_backup_button.tr(),
              onPressed: () => close(signIn: true),
            ),
            const SizedBox(height: Spacing.s2),
          ],
          _SheetAction(
            label: offerSignIn
                ? LocaleKeys.common_not_now.tr()
                : LocaleKeys.common_close.tr(),
            variant: offerSignIn
                ? AppButtonVariant.ghost
                : AppButtonVariant.primary,
            onPressed: close,
          ),
        ],
      ),
    );
  },
);

/// AppButton supplies the label, role and pointer handling. Keep the semantic
/// tap and keyboard focus on that same button.
class _SheetAction extends StatelessWidget {
  const _SheetAction({
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
  });

  final String label;
  final VoidCallback onPressed;
  final AppButtonVariant variant;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    onTap: onPressed,
    child: FocusableActionDetector(
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            onPressed();
            return null;
          },
        ),
      },
      child: Builder(
        builder: (context) => DecoratedBox(
          // Leave a gap around the pill so the focus ring stays visible on
          // the blue button and does not fill the transparent one.
          decoration: BoxDecoration(
            borderRadius: Radii.fullAll,
            boxShadow: Focus.of(context).hasPrimaryFocus
                ? [
                    BoxShadow(color: context.appColors.focus, spreadRadius: 5),
                    BoxShadow(
                      color: context.appColors.surface,
                      spreadRadius: 2,
                    ),
                  ]
                : null,
          ),
          child: AppButton(
            label: label,
            variant: variant,
            isFullWidth: true,
            onPressed: onPressed,
          ),
        ),
      ),
    ),
  );
}
