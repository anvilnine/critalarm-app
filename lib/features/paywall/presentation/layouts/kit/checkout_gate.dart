import 'dart:async';

import 'package:critalarm/core/paywall/checkout_account.dart';
import 'package:critalarm/design/design.dart';
import 'package:critalarm/features/paywall/presentation/cubits/checkout_cubit.dart';
import 'package:critalarm/gen/locale_keys.g.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

/// Keeps the offer and its controls off screen until the phone can buy.
/// Back while connecting dismisses the page without declining an offer.
class CheckoutGate extends StatefulWidget {
  const CheckoutGate({
    required this.account,
    required this.onReady,
    required this.child,
    super.key,
  });

  final CheckoutAccount account;
  final Future<void> Function() onReady;
  final Widget child;

  @override
  State<CheckoutGate> createState() => _CheckoutGateState();
}

class _CheckoutGateState extends State<CheckoutGate> {
  late final CheckoutCubit _checkout;
  late final AppLifecycleListener _lifecycle;
  bool _current = false;

  @override
  void initState() {
    super.initState();
    _checkout = CheckoutCubit(widget.account, onReady: widget.onReady);
    _lifecycle = AppLifecycleListener(onStateChange: (_) => _update());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _current = ModalRoute.isCurrentOf(context) ?? true;
    _update();
  }

  void _update() {
    final state = WidgetsBinding.instance.lifecycleState;
    unawaited(
      _checkout.setActive(
        active:
            _current && (state == null || state == AppLifecycleState.resumed),
      ),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    unawaited(_checkout.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<CheckoutCubit, CheckoutStatus>(
        bloc: _checkout,
        builder: (context, state) {
          if (state == CheckoutStatus.ready) return widget.child;
          final failed = state == CheckoutStatus.unavailable;
          return AppScreenScaffold(
            hasTabBar: false,
            topBar: AppTopBar(
              leading: AppIconButton(
                glyph: GlyphType.back,
                ariaLabel: LocaleKeys.common_back.tr(),
                onPressed: () =>
                    context.canPop() ? context.pop() : context.go('/'),
              ),
            ),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
                sliver: SliverToBoxAdapter(
                  child: AppEmptyState(
                    title: failed
                        ? LocaleKeys.onboarding_connect_background_failed_title
                              .tr()
                        : LocaleKeys
                              .onboarding_connect_background_quiet_connecting
                              .tr(),
                    faceState: failed ? FaceState.worried : FaceState.working,
                    buttonLabel: failed ? LocaleKeys.common_retry.tr() : null,
                    onButtonPressed: failed ? _checkout.open : null,
                  ),
                ),
              ),
            ],
          );
        },
      );
}
