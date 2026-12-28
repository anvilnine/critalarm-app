import 'dart:async';

import 'package:critalarm/features/paywall/domain/entities/paywall_product.dart';
import 'package:critalarm/features/paywall/domain/price_book.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_buy_cubit.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_buy_rules.dart';
import 'package:critalarm/features/pro_pack/domain/pro_pack_access.dart';
import 'package:critalarm/features/pro_pack/domain/pro_pack_shop.dart';
import 'package:critalarm/gen/locale_keys.g.dart';

Future<void> _realWait(Duration d) => Future<void>.delayed(d);

/// Buys the Pro pack, through the shop and the access object every Pro
/// paywall uses.
///
/// Whether the pack is held is always the relay's answer. The store
/// finishing a purchase only starts the asking, and an answer that says
/// nothing is a reason to ask again, never a failed purchase.
class ProPaywallBuyCubit extends PaywallBuyCubit {
  ProPaywallBuyCubit({
    required this._access,
    required this._shop,
    this._priceBook = const EmptyPriceBook(),
    this._hidesWhenStoreHasNone = false,
    List<Duration>? confirmWaits,
    Future<void> Function(Duration)? wait,
  }) : _confirmWaits = confirmWaits ?? defaultConfirmWaits,
       _wait = wait ?? _realWait,
       super(PaywallProduct.pro) {
    _stopListening = _access.stream.listen((isHeld) {
      if (isHeld) show(state.copyWith(status: PaywallBuyStatus.done));
    }).cancel;
  }

  /// The waits before each ask after the store finishes. Five asks, which
  /// stays under the relay's limit for one minute.
  static const defaultConfirmWaits = <Duration>[
    Duration.zero,
    Duration(seconds: 3),
    Duration(seconds: 6),
    Duration(seconds: 12),
    Duration(seconds: 24),
  ];

  final ProPackAccess _access;
  final ProPackShop _shop;

  /// The price drawn while the store sends no offer.
  final PriceBook _priceBook;

  /// Whether a store that answered without Pro means not on sale, whatever the
  /// book says. A store that could not be asked still gets the book's price.
  final bool _hidesWhenStoreHasNone;
  final List<Duration> _confirmWaits;
  final Future<void> Function(Duration) _wait;
  late final Future<void> Function() _stopListening;

  /// The store's offers behind the options, by option id.
  final Map<String, ProPackOffer> _offers = {};
  int _attempt = 0;

  bool get _afterPurchase => lastAction == PaywallBuyAction.purchase;

  static const String _confirmingKey = LocaleKeys.paywall_kit_paused;

  /// The line a paused check shows. After a payment the store is holding
  /// it stays the pending line, because no payment went through.
  String _pausedKey = _confirmingKey;

  bool get _isDone => state.status == PaywallBuyStatus.done;

  @override
  Future<void> load() async {
    if (_access.isHeld) {
      return show(state.copyWith(status: PaywallBuyStatus.done));
    }
    final answer = await _shop.readOffers();
    if (isClosed || state.status != PaywallBuyStatus.loading) return;
    final offers = answer ?? const <ProPackOffer>[];
    final readsBook =
        offers.isEmpty && !(answer != null && _hidesWhenStoreHasNone);
    _offers
      ..clear()
      ..addAll({for (final offer in offers) offer.handle: offer});
    // The store's offers win. With none, the book may draw the price.
    show(
      restingState(
        state,
        options: readsBook
            ? bookPlanOptions(PaywallProduct.pro, _priceBook)
            : proPlanOptions(offers),
      ),
    );
  }

  @override
  Future<void> buy() async {
    if (!state.canBuy) return;
    var offer = _offers[state.selectedId];
    began(PaywallBuyAction.purchase);
    _pausedKey = _confirmingKey;
    show(state.copyWith(status: PaywallBuyStatus.purchasing));
    if (offer == null) {
      // The price on screen is the book's. The store may have an offer by
      // now, and if it still has none, nothing is bought or written down.
      final offers = await _shop.readOffers() ?? const <ProPackOffer>[];
      if (isClosed || _isDone) return;
      if (offers.isEmpty) {
        show(afterStore(state, PaywallStoreResult.notReady));
        return;
      }
      _offers
        ..clear()
        ..addAll({for (final offer in offers) offer.handle: offer});
      offer = offers.first;
    }
    // Written down before the store is asked, so a purchase the app does
    // not live to see confirmed is asked about again on the next launch.
    final attempt = await _access.purchaseStarted();
    _attempt = attempt;
    if (_stopIfSuperseded()) return;
    final result = await _shop.buy(offer);
    // Closing the paywall does not cancel a purchase at the store.
    if (result == ProPackStoreResult.done) {
      await _access.purchaseAccepted(attempt);
    } else if (result == ProPackStoreResult.cancelled) {
      await _access.purchaseAbandoned(attempt);
    }
    await _afterStore(result);
  }

  @override
  Future<void> restore() async {
    if (!state.canRestore) return;
    began(PaywallBuyAction.restore);
    _pausedKey = _confirmingKey;
    show(state.copyWith(status: PaywallBuyStatus.purchasing));
    _attempt = _access.latestPurchase;
    await _afterStore(await _shop.restore());
  }

  @override
  Future<void> checkAgain() async {
    if (state.status != PaywallBuyStatus.checking || !state.isPaused) return;
    await _confirm();
  }

  bool _stopIfSuperseded() {
    final current = _afterPurchase
        ? _access.isCurrentPurchase(_attempt)
        : _access.latestPurchase == _attempt;
    if (current) return false;
    if (!_isDone) show(restingState(state));
    return true;
  }

  Future<void> _afterStore(ProPackStoreResult result) async {
    if (isClosed || _isDone || _stopIfSuperseded()) return;
    if (result == ProPackStoreResult.pending) {
      // The purchase stays written down, so launch and resume keep asking
      // the relay. Check again asks it now, as after any purchase.
      _pausedKey = LocaleKeys.purchase_errors_payment_pending;
    }
    show(afterStore(state, storeResultOfProPack(result)));
    if (result == ProPackStoreResult.done) {
      await _confirm();
    }
  }

  /// Asks the relay until it says the pack is held, or the tries run out.
  Future<void> _confirm() async {
    show(state.copyWith(status: PaywallBuyStatus.checking));
    var step = PaywallConfirmStep.paused;
    for (var i = 0; i < _confirmWaits.length; i++) {
      if (_confirmWaits[i] > Duration.zero) await _wait(_confirmWaits[i]);
      if (isClosed || _isDone || _stopIfSuperseded()) return;
      final answer = _access.isHeld
          ? PaywallConfirmAnswer.held
          : confirmAnswerOfProPack(
              await _access.confirmWithStore(
                attempt: _afterPurchase ? _attempt : null,
              ),
            );
      if (isClosed || _stopIfSuperseded()) return;
      step = afterConfirm(
        answer,
        afterPurchase: _afterPurchase,
        hasTriesLeft: i < _confirmWaits.length - 1,
      );
      if (step != PaywallConfirmStep.askAgain) break;
    }
    // The relay can answer through another door while the last ask is out.
    if (_access.isHeld) step = PaywallConfirmStep.done;
    show(afterConfirmStep(state, step, pausedKey: _pausedKey));
  }

  @override
  Future<void> close() async {
    await _stopListening();
    return super.close();
  }
}
