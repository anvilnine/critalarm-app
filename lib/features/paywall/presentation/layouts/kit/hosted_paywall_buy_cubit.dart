import 'dart:async';

import 'package:critalarm/core/store/services/store_catalog_entry.dart';
import 'package:critalarm/core/store/services/store_customer.dart';
import 'package:critalarm/core/usecase/usecase.dart';
import 'package:critalarm/features/paywall/domain/entities/paywall_product.dart';
import 'package:critalarm/features/paywall/domain/entities/subscription_tier.dart';
import 'package:critalarm/features/paywall/domain/price_book.dart';
import 'package:critalarm/features/paywall/domain/usecases/get_offerings_usecase.dart';
import 'package:critalarm/features/paywall/domain/usecases/purchase_package_usecase.dart';
import 'package:critalarm/features/paywall/domain/usecases/read_hosted_trial_usecase.dart';
import 'package:critalarm/features/paywall/domain/usecases/restore_purchases_usecase.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/held_plan_store.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_buy_cubit.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_buy_rules.dart';
import 'package:critalarm/gen/locale_keys.g.dart';
import 'package:easy_localization/easy_localization.dart';

Future<void> _realWait(Duration d) => Future<void>.delayed(d);

/// Buys Hosted, through the same usecases the shipped paywall uses.
///
/// The store says a purchase went through before the server hears of it,
/// so after the store finishes this reads the plan again a few times.
///
/// On the paywall for a plan that is ending ([keepHeldPlan]) a plan that is
/// still held is never bought again. The button opens the store's own
/// subscription page, and the plan is read again when the person comes back.
/// Only a store answer that says the plan renews ends on done.
class HostedPaywallBuyCubit extends PaywallBuyCubit {
  HostedPaywallBuyCubit({
    required this._getOfferings,
    required this._purchasePackage,
    required this._restorePurchases,
    required this._readIsPaid,
    required this._readIsRegisteredPaid,
    required this._refreshRegistration,
    this._priceBook = const EmptyPriceBook(),
    this._heldPlan,
    this._readTrialDays,
    List<Duration>? confirmWaits,
    Future<void> Function(Duration)? wait,
  }) : _confirmWaits = confirmWaits ?? defaultConfirmWaits,
       _wait = wait ?? _realWait,
       super(PaywallProduct.hosted);

  /// The waits before each read of the plan after the store finishes. Five
  /// reads over about 30 seconds, as the shipped paywall does.
  static const defaultConfirmWaits = <Duration>[
    Duration.zero,
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
    Duration(seconds: 16),
  ];

  final GetOfferingsUsecase _getOfferings;
  final PurchasePackageUsecase _purchasePackage;
  final RestorePurchasesUsecase _restorePurchases;

  /// Whether the app treats this account as paid: the server's tier, or
  /// the store's answer while the server catches up.
  final Future<bool> Function() _readIsPaid;

  /// What the server alone says.
  final Future<bool> Function() _readIsRegisteredPaid;
  final Future<void> Function() _refreshRegistration;

  /// The prices drawn for a plan the store did not send.
  final PriceBook _priceBook;

  /// Null in a cubit that can never keep a held plan.
  final HeldPlanStore? _heldPlan;

  /// The days free this person gets on the store's yearly entry. Null in a
  /// cubit that names no trial.
  final Future<int?> Function(StoreCatalogEntry yearly)? _readTrialDays;
  final List<Duration> _confirmWaits;
  final Future<void> Function(Duration) _wait;

  /// The store entries behind the options, by option id.
  final Map<String, StoreCatalogEntry> _packages = {};
  bool _afterPurchase = false;

  /// The store's page for the held plan, from the last answer that had one.
  String? _manageAddress;

  /// Stops watching for the person coming back. Null while not watching.
  void Function()? _stopWatching;

  /// The button's page or screen is being opened.
  bool _isOpening = false;

  /// Numbers the reads after a return, so a newer one takes over.
  int _heldReads = 0;

  /// Set by the leaving paywall, before [load]: a plan that is still held
  /// is kept at the store and never bought again.
  void keepHeldPlan() {
    if (_heldPlan == null) return;
    // Held until the store says otherwise, so no plan cards show first.
    show(state.copyWith(keepsPlan: true));
  }

  @override
  Future<void> load() async {
    if (state.keepsPlan) return _loadHeld();
    if (await _readIsPaid()) {
      return show(state.copyWith(status: PaywallBuyStatus.done));
    }
    await _loadPlans();
  }

  Future<void> _loadHeld() async {
    final plan = await _readPlan();
    if (isClosed) return;
    if (plan?.willRenew ?? false) return _showRenewed();
    // With no plan in the store's answer, or no answer, the app decides,
    // once the server has had its say.
    if (plan == null) {
      await _refresh();
      if (!await _readIsPaid()) return _sellPlans();
    }
    if (isClosed) return;
    show(state.copyWith(status: PaywallBuyStatus.ready));
    _stopWatching ??= _heldPlan!.watchResume(
      () => unawaited(_readAfterReturn()),
    );
  }

  /// The held plan as the store has it now, past its cache. Null when the
  /// store has none or could not be read.
  Future<StoreEntitlement?> _readPlan() async {
    try {
      await _heldPlan!.forgetCachedCustomer();
    } on Object catch (_) {
      // The cached answer is still worth reading.
    }
    try {
      final customer = (await _heldPlan!.readCustomer()).getOrNull();
      if (customer == null) return null;
      _manageAddress = customer.managementUrl ?? _manageAddress;
      return _planOf(customer);
    } on Object catch (_) {
      return null;
    }
  }

  static StoreEntitlement? _planOf(StoreCustomer customer) =>
      // Not a gate: whether the plan renews picks what the button does.
      customer.entitlements.active[SubscriptionTier // access-ok: see above
          .cloudEntitlement];

  /// The plan ran out, so this is a normal purchase again.
  Future<void> _sellPlans({String? messageKey}) async {
    _endWatching();
    show(
      PaywallBuyState(product: state.product),
    );
    await _loadPlans(messageKey: messageKey);
  }

  Future<void> _showRenewed() async {
    _endWatching();
    show(state.copyWith(status: PaywallBuyStatus.done));
    // So the server and the rest of the app hear of the renewal.
    await _refresh();
  }

  void _endWatching() {
    _heldReads++;
    _stopWatching?.call();
    _stopWatching = null;
  }

  /// The store can take a few seconds to report a renewal, so it is read a
  /// few times. Nothing shows while it does: still cancelled is not an error.
  Future<void> _readAfterReturn() async {
    final read = ++_heldReads;
    bool isStale() =>
        isClosed ||
        read != _heldReads ||
        !state.keepsPlan ||
        state.status != PaywallBuyStatus.ready;
    for (final pause in _confirmWaits) {
      if (pause > Duration.zero) await _wait(pause);
      if (isStale()) return;
      final plan = await _readPlan();
      if (isStale()) return;
      if (plan?.willRenew ?? false) return _showRenewed();
      if (plan != null) continue;
      await _refresh();
      final stillPaid = await _readIsPaid();
      if (isStale()) return;
      if (!stillPaid) return _sellPlans();
    }
  }

  @override
  Future<void> manageHeldPlan() async {
    if (!state.keepsPlan || state.isBusy || _isOpening) return;
    if (state.status != PaywallBuyStatus.ready) return;
    _isOpening = true;
    // Drops the line a failed try left.
    show(state.copyWith());
    try {
      // The page reports nothing back. Coming back to the app reads again.
      if (await _openStorePage()) return;
      await _heldPlan!.openManage();
      unawaited(_readAfterReturn());
    } on Object catch (_) {
      show(
        state.copyWith(
          messageKey: LocaleKeys.purchase_errors_store_problem,
        ),
      );
    } finally {
      _isOpening = false;
    }
  }

  Future<bool> _openStorePage() async {
    final address = Uri.tryParse(_manageAddress ?? '');
    if (address == null || !address.hasScheme) return false;
    try {
      return await _heldPlan!.openPage(address);
    } on Object catch (_) {
      return false;
    }
  }

  /// A restore while keeping a held plan. Holding it is not news: only a
  /// plan the store says renews ends on done.
  Future<void> _restoreHeld() async {
    final result = await _restorePurchases(const NoParams());
    if (isClosed) return;
    await result.fold(
      (info) async {
        final plan = _planOf(info);
        if (plan?.willRenew ?? false) return _showRenewed();
        if (plan == null && !await _readIsPaid()) {
          return _sellPlans(
            messageKey: LocaleKeys.paywall_kit_nothing_to_restore,
          );
        }
        show(state.copyWith(status: PaywallBuyStatus.ready));
      },
      (_) async => show(
        state.copyWith(
          status: PaywallBuyStatus.ready,
          messageKey: LocaleKeys.paywall_kit_failed,
        ),
      ),
    );
  }

  @override
  Future<void> close() {
    _endWatching();
    return super.close();
  }

  Future<void> _loadPlans({String? messageKey}) async {
    final offering = await _readOffering();
    final yearly = hostedEntryIn(offering, SubscriptionTier.yearly);
    final monthly = hostedEntryIn(offering, SubscriptionTier.monthly);
    _packages
      ..clear()
      ..addAll({
        PaywallPlanOption.yearlyId: ?yearly,
        PaywallPlanOption.monthlyId: ?monthly,
      });
    // Asked before the plans show, so no line changes under a finger. Only a
    // plan the store sent is asked about: a price from the book has no trial.
    final trialDays = yearly == null
        ? null
        : await _readTrialDays?.call(yearly);
    if (isClosed) return;
    // The store's price wins for each plan it sent. The book fills the rest.
    final quotes = hostedQuotesWithBook(
      yearly: _quote(yearly),
      monthly: _quote(monthly),
      book: _priceBook,
    );
    show(
      restingState(
        state,
        options: hostedPlanOptions(
          yearly: quotes.yearly,
          monthly: quotes.monthly,
          yearlyTrialDays: trialDays,
        ),
        messageKey: messageKey,
      ),
    );
  }

  Future<StoreOffering?> _readOffering() async {
    try {
      return (await _getOfferings(const NoParams())).fold(
        (offerings) => offerings.current,
        (_) => null,
      );
    } on Object catch (_) {
      return null;
    }
  }

  /// Asks the store once more for the entry behind the plan [id] names.
  Future<StoreCatalogEntry?> _readPackage(String? id) async {
    final tier = switch (id) {
      PaywallPlanOption.yearlyId => SubscriptionTier.yearly,
      PaywallPlanOption.monthlyId => SubscriptionTier.monthly,
      _ => null,
    };
    if (tier == null) return null;
    return hostedEntryIn(await _readOffering(), tier);
  }

  static HostedPlanQuote? _quote(StoreCatalogEntry? package) {
    if (package == null) return null;
    return HostedPlanQuote(
      priceString: package.priceString,
      price: package.price,
      pricePerMonthString: package.pricePerMonthString,
    );
  }

  @override
  Future<void> buy() async {
    if (!state.canBuy) return;
    final id = state.selectedId;
    began(PaywallBuyAction.purchase);
    _pausedKey = _confirmingKey;
    show(state.copyWith(status: PaywallBuyStatus.purchasing));
    var package = _packages[id];
    if (package == null) {
      // A plan the book drew. The store may have it by now, and if it still
      // does not, the buyer is told so and nothing is bought.
      package = await _readPackage(id);
      if (isClosed) return;
      if (package == null) {
        return _afterStore(PaywallStoreResult.notReady, afterPurchase: true);
      }
      _packages[id!] = package;
    }
    final result = await _purchasePackage(package);
    await result.fold(
      (_) => _afterStore(PaywallStoreResult.done, afterPurchase: true),
      (failure) => _afterStore(
        storeResultOfPurchaseFailure(
          failure.message,
          cancelledText: LocaleKeys.purchase_errors_purchase_cancelled.tr(),
          pendingText: LocaleKeys.purchase_errors_payment_pending.tr(),
        ),
        afterPurchase: true,
      ),
    );
  }

  @override
  Future<void> restore() async {
    if (!state.canRestore) return;
    began(PaywallBuyAction.restore);
    _pausedKey = _confirmingKey;
    show(state.copyWith(status: PaywallBuyStatus.purchasing));
    if (state.keepsPlan) return _restoreHeld();
    final result = await _restorePurchases(const NoParams());
    await result.fold(
      (info) async {
        // The store was read. With no Hosted on it there is nothing to
        // wait for.
        final storeHasIt = info.entitlements.active.containsKey(
          SubscriptionTier.cloudEntitlement,
        );
        if (!storeHasIt && !await _readIsPaid()) {
          return show(
            afterConfirmStep(
              state,
              PaywallConfirmStep.nothingToRestore,
              pausedKey: _pausedKey,
            ),
          );
        }
        await _afterStore(PaywallStoreResult.done, afterPurchase: false);
      },
      (_) => _afterStore(PaywallStoreResult.problem, afterPurchase: false),
    );
  }

  @override
  Future<void> checkAgain() async {
    if (state.status != PaywallBuyStatus.checking || !state.isPaused) return;
    await _confirm(afterPurchase: _afterPurchase);
  }

  static const String _confirmingKey =
      LocaleKeys.paywall_feedback_purchase_completed;

  /// The line a paused check shows. After a payment the store is holding
  /// it stays the pending line, because no payment went through.
  String _pausedKey = _confirmingKey;

  Future<void> _afterStore(
    PaywallStoreResult result, {
    required bool afterPurchase,
  }) async {
    if (isClosed) return;
    if (result == PaywallStoreResult.pending) {
      // Check again reads the plan as it does after any purchase.
      _afterPurchase = afterPurchase;
      _pausedKey = LocaleKeys.purchase_errors_payment_pending;
    }
    show(afterStore(state, result));
    if (result == PaywallStoreResult.done) {
      await _confirm(afterPurchase: afterPurchase);
    }
  }

  Future<void> _confirm({required bool afterPurchase}) async {
    _afterPurchase = afterPurchase;
    show(state.copyWith(status: PaywallBuyStatus.checking));
    for (var i = 0; i < _confirmWaits.length; i++) {
      if (_confirmWaits[i] > Duration.zero) await _wait(_confirmWaits[i]);
      if (isClosed) return;
      await _refresh();
      final serverSaysPaid = await _readIsRegisteredPaid();
      final paid = serverSaysPaid || await _readIsPaid();
      final step = afterConfirm(
        paid ? PaywallConfirmAnswer.held : PaywallConfirmAnswer.unknown,
        afterPurchase: afterPurchase,
        hasTriesLeft: i < _confirmWaits.length - 1,
      );
      if (step == PaywallConfirmStep.askAgain) continue;
      // The store's word is enough to say done. The server still has to
      // hear of it, so keep reading in the background.
      if (paid && !serverSaysPaid) unawaited(_refreshUntilRegistered(i + 1));
      return show(afterConfirmStep(state, step, pausedKey: _pausedKey));
    }
  }

  Future<void> _refreshUntilRegistered(int from) async {
    for (var i = from; i < _confirmWaits.length; i++) {
      await _wait(_confirmWaits[i]);
      await _refresh();
      if (await _readIsRegisteredPaid()) return;
    }
  }

  Future<void> _refresh() async {
    try {
      await _refreshRegistration();
    } on Object catch (_) {
      // No network is a reason to read again later, not an error to show.
    }
  }
}
