import 'dart:async';

import 'package:critalarm/core/api/packs_api.dart';
import 'package:critalarm/core/failures/failure.dart';
import 'package:critalarm/core/models/account_pack.dart';
import 'package:critalarm/core/result/result.dart';
import 'package:critalarm/core/store/play_apple/revenuecat_billing.dart';
import 'package:critalarm/core/store/services/store_billing.dart';
import 'package:critalarm/core/store/services/store_catalog_entry.dart';
import 'package:critalarm/core/store/services/store_customer.dart';
import 'package:critalarm/features/paywall/data/asset_price_book.dart';
import 'package:critalarm/features/paywall/data/repositories/in_memory_subscription_repository.dart';
import 'package:critalarm/features/paywall/domain/entities/paywall_product.dart';
import 'package:critalarm/features/paywall/domain/entities/subscription_tier.dart';
import 'package:critalarm/features/paywall/domain/price_book.dart';
import 'package:critalarm/features/paywall/domain/usecases/get_offerings_usecase.dart';
import 'package:critalarm/features/paywall/domain/usecases/purchase_package_usecase.dart';
import 'package:critalarm/features/paywall/domain/usecases/read_hosted_trial_usecase.dart';
import 'package:critalarm/features/paywall/domain/usecases/restore_purchases_usecase.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/demo_paywall_buy_cubit.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/held_plan_store.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/hosted_paywall_buy_cubit.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_buy_cubit.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_buy_rules.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_thanks_rules.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/pro_paywall_buy_cubit.dart';
import 'package:critalarm/features/pro_pack/domain/pro_pack_access.dart';
import 'package:critalarm/features/pro_pack/domain/pro_pack_override.dart';
import 'package:critalarm/features/pro_pack/domain/pro_pack_shop.dart';
import 'package:critalarm/gen/locale_keys.g.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../../pro_pack/pro_pack_fakes.dart';

// Made-up store products. No plan costs these.
const _yearlyPackage = Package(
  r'$rc_annual',
  PackageType.annual,
  StoreProduct(
    'yearly',
    'Yearly',
    'Yearly',
    80, // l10n-ok: demo data
    'Y-PRICE',
    'XXX',
  ),
  PresentedOfferingContext('default', null, null),
);
const _monthlyPackage = Package(
  r'$rc_monthly',
  PackageType.monthly,
  StoreProduct(
    'monthly',
    'Monthly',
    'Monthly',
    10, // l10n-ok: demo data
    'M-PRICE',
    'XXX',
  ),
  PresentedOfferingContext('default', null, null),
);
const _offering = Offering(
  'default',
  'Default',
  <String, Object>{},
  <Package>[_yearlyPackage, _monthlyPackage],
  annual: _yearlyPackage,
  monthly: _monthlyPackage,
);
const _offerings = Offerings(
  <String, Offering>{'default': _offering},
  current: _offering,
);

/// A store whose purchase and restore answer what the test scripted.
class _Store extends InMemorySubscriptionRepository {
  _Store() : super(offerings: storeOfferingsOf(_offerings));

  Failure? purchaseFailure;
  Failure? restoreFailure;

  /// Whether a restore finds Hosted on the store account.
  bool restoreFindsHosted = true;
  final List<String> purchased = [];
  int restores = 0;

  @override
  Future<AppResult<StoreOfferings>> getOfferings() async {
    if (yearlyTrial case final trial?) {
      return Success(
        storeOfferingsOf(
          Offerings({'default': trial}, current: trial),
        ),
      );
    }
    return super.getOfferings();
  }

  /// An offering to hand out in place of the usual one.
  Offering? yearlyTrial;

  /// What a restore that works hands back, when set.
  StoreCustomer Function()? restored;

  @override
  Future<AppResult<StoreCustomer>> purchasePackage(
    StoreCatalogEntry package,
  ) async {
    purchased.add(package.id);
    final failure = purchaseFailure;
    if (failure != null) return failure.toFailure();
    return super.purchasePackage(package);
  }

  @override
  Future<AppResult<StoreCustomer>> restorePurchases() async {
    restores++;
    final failure = restoreFailure;
    if (failure != null) return failure.toFailure();
    if (restored case final read?) return Success(read());
    return restoreFindsHosted ? super.restorePurchases() : getCustomerInfo();
  }
}

const _address = 'https://example.com/subscriptions';

StoreCustomer _customer({
  required bool willRenew,
  String? address = _address,
}) {
  final hosted = StoreEntitlement(
    id: SubscriptionTier.cloudEntitlement,
    isActive: true,
    willRenew: willRenew,
    productId: 'yearly',
  );
  return StoreCustomer(
    entitlements: StoreEntitlements(
      all: {hosted.id: hosted},
      active: {hosted.id: hosted},
    ),
    managementUrl: address,
  );
}

/// The store and the phone behind a held plan.
class _Plan {
  StoreCustomer customer = const StoreCustomer();

  /// Answers handed out first, one per read.
  List<StoreCustomer> next = [];
  Failure? failure;
  bool pageOpens = true;
  bool manageFails = false;
  void Function()? onManage;
  final List<String> calls = [];
  final List<Uri> opened = [];
  int managed = 0;
  final List<void Function()> _resumes = [];

  int get watching => _resumes.length;

  void resume() {
    for (final onResume in [..._resumes]) {
      onResume();
    }
  }

  HeldPlanStore asStore() => HeldPlanStore(
    readCustomer: () async {
      calls.add('read');
      final failure = this.failure;
      if (failure != null) return failure.toFailure();
      return Success(next.isEmpty ? customer : customer = next.removeAt(0));
    },
    forgetCachedCustomer: () async => calls.add('forget'),
    openPage: (address) async {
      opened.add(address);
      return pageOpens;
    },
    openManage: () async {
      managed++;
      if (manageFails) throw StateError('no screen');
      onManage?.call();
    },
    watchResume: (onResume) {
      _resumes.add(onResume);
      return () => _resumes.remove(onResume);
    },
  );
}

class _Reporter implements PaywallBuyReporter {
  final List<PaywallBuyAction> starts = [];

  @override
  void started(PaywallBuyAction action, PaywallBuyState state) =>
      starts.add(action);

  @override
  void finished(PaywallBuyAction action, PaywallBuyState state) {}

  @override
  void closed() {}
}

const _offer = ProPackOffer(handle: 'a', title: 'Store title A', price: 'P1');
const _unknown = PacksRefreshAnswer(confirmed: false, packs: []);
const _readEmpty = PacksRefreshAnswer(confirmed: true, packs: []);
const _held = PacksRefreshAnswer(confirmed: true, packs: [proPack]);

class _SlowProShop extends FakeProPackShop {
  _SlowProShop() : super(offers: const [_offer]);

  final first = Completer<ProPackStoreResult>();
  final restoring = Completer<ProPackStoreResult>();

  @override
  Future<ProPackStoreResult> restore() => restoring.future;

  @override
  Future<ProPackStoreResult> buy(ProPackOffer offer) {
    if (bought.isNotEmpty) return super.buy(offer);
    bought.add(offer.handle);
    return first.future;
  }
}

/// A store with a two week trial on its yearly plan.
class _TrialBilling implements StoreBilling {
  _TrialBilling({this.eligible = true});

  bool eligible;
  Exception? eligibilityError;
  Future<void>? hang;
  StoreCustomer customer = const StoreCustomer();

  @override
  bool get isConfigured => true;

  @override
  Future<bool> isTrialEligible(StoreCatalogEntry entry) async {
    await hang;
    final error = eligibilityError;
    if (error != null) throw error;
    return eligible;
  }

  @override
  Future<StoreCustomer> readCustomer() async => customer;

  @override
  Future<StoreOfferings> readOfferings() async => StoreOfferings(
    current: StoreOffering(
      id: 'default',
      entries: const [],
      annual: _yearlyWith(_trialOf('P2W')),
    ),
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

StoreIntroOffer _trialOf(String period, {int cycles = 1, double price = 0}) =>
    StoreIntroOffer(
      priceString: 'T-PRICE',
      price: price,
      period: period,
      cycles: cycles,
    );

StoreCatalogEntry _yearlyWith(StoreIntroOffer? trial) => StoreCatalogEntry(
  offeringId: 'default',
  id: r'$rc_annual',
  productId: 'yearly',
  priceString: 'Y-PRICE',
  price: 80,
  currency: 'XXX',
  period: StorePeriod.yearly,
  trial: trial,
);

void main() {
  group('the trial the store offers', () {
    test('is counted in days only from whole days or weeks', () {
      expect(freeTrialDays(_trialOf('P14D')), 14);
      expect(freeTrialDays(_trialOf('P2W')), 14);
      expect(freeTrialDays(_trialOf('P1W', cycles: 2)), 14);
      expect(freeTrialDays(_trialOf('P1M')), isNull);
      expect(freeTrialDays(_trialOf('P1Y')), isNull);
      expect(freeTrialDays(_trialOf('P1W', price: 1)), isNull);
      expect(freeTrialDays(null), isNull);
    });

    test('is offered to an eligible person with the store price', () async {
      final read = ReadHostedTrialUsecase(_TrialBilling());
      expect(await read.yearlyOffer(), (days: 14, price: 'Y-PRICE'));
    });

    test('is not offered when the store says no, or fails', () async {
      final billing = _TrialBilling(eligible: false);
      final read = ReadHostedTrialUsecase(billing);
      expect(await read.yearlyOffer(), isNull);
      billing
        ..eligible = true
        ..eligibilityError = const StoreBillingException(
          StoreBillingError.network,
        );
      expect(await read.yearlyOffer(), isNull);
    });

    test('is not offered while the store has not answered', () async {
      final billing = _TrialBilling()..hang = Completer<void>().future;
      final read = ReadHostedTrialUsecase(
        billing,
        timeout: const Duration(milliseconds: 1),
      );
      expect(await read.yearlyOffer(), isNull);
    });

    test('is not offered to someone who had Cloud before', () async {
      const lapsed = StoreEntitlement(
        id: SubscriptionTier.cloudEntitlement,
        isActive: false,
        willRenew: false,
        productId: 'monthly',
      );
      final billing = _TrialBilling()
        ..customer = StoreCustomer(
          entitlements: StoreEntitlements(all: {lapsed.id: lapsed}),
        );
      expect(await ReadHostedTrialUsecase(billing).yearlyOffer(), isNull);
    });
  });

  group('Hosted', () {
    late _Store store;
    late bool storeSaysPaid;
    late List<bool> serverSaysPaid;
    late int refreshes;
    late List<Duration> waits;

    HostedPaywallBuyCubit build() => HostedPaywallBuyCubit(
      getOfferings: GetOfferingsUsecase(store),
      purchasePackage: PurchasePackageUsecase(store),
      restorePurchases: RestorePurchasesUsecase(store),
      readIsPaid: () async => storeSaysPaid,
      // One answer per read of the plan. The last one repeats.
      readIsRegisteredPaid: () async => serverSaysPaid.length > 1
          ? serverSaysPaid.removeAt(0)
          : serverSaysPaid.first,
      refreshRegistration: () async => refreshes++,
      wait: (d) async => waits.add(d),
    );

    Future<List<PaywallBuyStatus>> seen(
      HostedPaywallBuyCubit cubit,
      Future<void> Function() act,
    ) async {
      final statuses = <PaywallBuyStatus>[];
      final sub = cubit.stream.listen((s) => statuses.add(s.status));
      await act();
      await settle();
      await sub.cancel();
      return statuses;
    }

    setUp(() {
      store = _Store();
      storeSaysPaid = false;
      serverSaysPaid = [false];
      refreshes = 0;
      waits = [];
    });

    tearDown(() => store.dispose());

    test('opens with two options, yearly first and picked', () async {
      final cubit = build();
      expect(cubit.state.status, PaywallBuyStatus.loading);
      await cubit.load();
      expect(cubit.state.product, PaywallProduct.hosted);
      expect(cubit.state.status, PaywallBuyStatus.ready);
      expect(cubit.state.options.map((o) => o.id), [
        PaywallPlanOption.yearlyId,
        PaywallPlanOption.monthlyId,
      ]);
      expect(cubit.state.selectedId, PaywallPlanOption.yearlyId);
      expect(cubit.state.selected!.price, 'Y-PRICE');
      expect(cubit.state.selected!.savingLabel, 'Save 33%');
    });

    test('an account that is already paid opens on done', () async {
      storeSaysPaid = true;
      final cubit = build();
      await cubit.load();
      expect(cubit.state.status, PaywallBuyStatus.done);
    });

    test('a store with no offering is not on sale', () async {
      final empty = InMemorySubscriptionRepository();
      final cubit = HostedPaywallBuyCubit(
        getOfferings: GetOfferingsUsecase(empty),
        purchasePackage: PurchasePackageUsecase(empty),
        restorePurchases: RestorePurchasesUsecase(empty),
        readIsPaid: () async => false,
        readIsRegisteredPaid: () async => false,
        refreshRegistration: () async {},
      );
      await cubit.load();
      expect(cubit.state.status, PaywallBuyStatus.notOnSale);
      expect(cubit.state.canRestore, isTrue);
      await empty.dispose();
    });

    group('the free trial', () {
      HostedPaywallBuyCubit withTrial(
        Future<int?> Function(StoreCatalogEntry) read, {
        PriceBook book = const EmptyPriceBook(),
      }) => HostedPaywallBuyCubit(
        getOfferings: GetOfferingsUsecase(store),
        purchasePackage: PurchasePackageUsecase(store),
        restorePurchases: RestorePurchasesUsecase(store),
        readIsPaid: () async => storeSaysPaid,
        readIsRegisteredPaid: () async => true,
        refreshRegistration: () async {},
        readTrialDays: read,
        priceBook: book,
        wait: (d) async {},
      );

      test('words the yearly plan only, and only while it is picked', () async {
        final asked = <String>[];
        final cubit = withTrial((entry) async {
          asked.add(entry.productId);
          return 14;
        });
        await cubit.load();
        expect(asked, ['yearly']);
        final yearly = cubit.state.selected!;
        expect(yearly.trialDays, 14);
        expect(yearly.price, 'Y-PRICE');
        expect(
          buyButtonLabel(cubit.state, name: 'Cloud'),
          LocaleKeys.paywall_kit_trial_button.tr(),
        );
        expect(
          legalLine(cubit.state, store: 'store'),
          LocaleKeys.paywall_kit_legal_trial.tr(
            namedArgs: {'days': '14', 'price': 'Y-PRICE', 'store': 'store'},
          ),
        );
        expect(
          planCardBadge(yearly, selectedId: cubit.state.selectedId),
          LocaleKeys.paywall_kit_trial_badge.tr(namedArgs: {'days': '14'}),
        );

        cubit.select(PaywallPlanOption.monthlyId);
        expect(cubit.state.selected!.trialDays, isNull);
        expect(
          buyButtonLabel(cubit.state, name: 'Cloud'),
          LocaleKeys.paywall_kit_button_get.tr(namedArgs: {'name': 'Cloud'}),
        );
        expect(
          legalLine(cubit.state, store: 'store'),
          LocaleKeys.paywall_kit_legal_hosted_monthly.tr(
            namedArgs: {'price': 'M-PRICE', 'store': 'store'},
          ),
        );
        expect(
          planCardBadge(yearly, selectedId: cubit.state.selectedId),
          yearly.savingLabel,
        );
      });

      test('no answer of days leaves the yearly plan as it was', () async {
        final cubit = withTrial((_) async => null);
        await cubit.load();
        expect(cubit.state.selected!.trialDays, isNull);
        expect(
          legalLine(cubit.state, store: 'store'),
          LocaleKeys.paywall_kit_legal_hosted_yearly.tr(
            namedArgs: {'price': 'Y-PRICE', 'store': 'store'},
          ),
        );
      });

      test('a price from the book is never asked about', () async {
        store.yearlyTrial = const Offering(
          'default',
          'Default',
          <String, Object>{},
          <Package>[_monthlyPackage],
          monthly: _monthlyPackage,
        );
        final cubit = withTrial(
          (_) async => fail('asked about a plan the store did not send'),
          book: AssetPriceBook.parse(
            '{"hosted":{"plans":{"yearly":'
            '{"amount":80,"currency":"USD"}}}}',
            locale: 'en_US',
          ),
        );
        await cubit.load();
        expect(cubit.state.selected!.id, PaywallPlanOption.yearlyId);
        expect(cubit.state.selected!.trialDays, isNull);
      });
    });

    test('select moves the pick and ignores an unknown id', () async {
      final cubit = build();
      await cubit.load();
      cubit.select(PaywallPlanOption.monthlyId);
      expect(cubit.state.selectedId, PaywallPlanOption.monthlyId);
      cubit.select('weekly');
      expect(cubit.state.selectedId, PaywallPlanOption.monthlyId);
      expect(cubit.state.status, PaywallBuyStatus.ready);
    });

    test('buy purchases the picked plan and ends on done once the server '
        'says paid', () async {
      serverSaysPaid = [false, true];
      final cubit = build();
      await cubit.load();
      cubit.select(PaywallPlanOption.monthlyId);
      final statuses = await seen(cubit, cubit.buy);
      expect(store.purchased, [r'$rc_monthly']);
      expect(statuses, [
        PaywallBuyStatus.purchasing,
        PaywallBuyStatus.checking,
        PaywallBuyStatus.done,
      ]);
      expect(refreshes, 2);
      expect(waits, [const Duration(seconds: 2)]);
    });

    test('the store saying paid is enough to say done at once', () async {
      final cubit = build();
      await cubit.load();
      storeSaysPaid = true;
      await cubit.buy();
      expect(cubit.state.status, PaywallBuyStatus.done);
      expect(store.purchased, [r'$rc_annual']);
    });

    test('a purchase nobody confirms pauses, and is never a failure', () async {
      final cubit = build();
      await cubit.load();
      final statuses = await seen(cubit, cubit.buy);
      expect(statuses, isNot(contains(PaywallBuyStatus.failed)));
      expect(cubit.state.status, PaywallBuyStatus.checking);
      expect(cubit.state.isPaused, isTrue);
      expect(
        cubit.state.messageKey,
        LocaleKeys.paywall_feedback_purchase_completed,
      );
      expect(refreshes, HostedPaywallBuyCubit.defaultConfirmWaits.length);

      serverSaysPaid = [true];
      await cubit.checkAgain();
      expect(cubit.state.status, PaywallBuyStatus.done);
    });

    test('backing out of the store rests on the options, silently', () async {
      store.purchaseFailure = Failure.unexpected(
        message: LocaleKeys.purchase_errors_purchase_cancelled.tr(),
      );
      final cubit = build();
      await cubit.load();
      await cubit.buy();
      expect(cubit.state.status, PaywallBuyStatus.ready);
      expect(cubit.state.messageKey, isNull);
      expect(refreshes, 0);
    });

    test('a payment the store is holding shows the pending line with Check '
        'again, and is never a failure', () async {
      store.purchaseFailure = Failure.unexpected(
        message: LocaleKeys.purchase_errors_payment_pending.tr(),
      );
      final cubit = build();
      await cubit.load();
      final statuses = await seen(cubit, cubit.buy);
      expect(statuses, [
        PaywallBuyStatus.purchasing,
        PaywallBuyStatus.checking,
      ]);
      expect(cubit.state.isPaused, isTrue);
      expect(
        cubit.state.messageKey,
        LocaleKeys.purchase_errors_payment_pending,
      );
      expect(cubit.state.canBuy, isFalse);
      expect(cubit.state.canRestore, isTrue);
      // Nothing was read: the store has not taken the money yet.
      expect(refreshes, 0);

      // The button does not go back to the store.
      await cubit.buy();
      expect(store.purchased, [r'$rc_annual']);
    });

    test('check again on a held payment reads the plan, and still says '
        'pending while nobody confirms it', () async {
      store.purchaseFailure = Failure.unexpected(
        message: LocaleKeys.purchase_errors_payment_pending.tr(),
      );
      final cubit = build();
      await cubit.load();
      await cubit.buy();

      final statuses = await seen(cubit, cubit.checkAgain);
      expect(statuses, isNot(contains(PaywallBuyStatus.failed)));
      expect(refreshes, HostedPaywallBuyCubit.defaultConfirmWaits.length);
      expect(cubit.state.status, PaywallBuyStatus.checking);
      expect(cubit.state.isPaused, isTrue);
      // Never the line that says the payment went through.
      expect(
        cubit.state.messageKey,
        LocaleKeys.purchase_errors_payment_pending,
      );
      expect(store.purchased, hasLength(1));

      serverSaysPaid = [true];
      await cubit.checkAgain();
      expect(cubit.state.status, PaywallBuyStatus.done);
    });

    test('a purchase after a held one pauses on its own line again', () async {
      store.purchaseFailure = Failure.unexpected(
        message: LocaleKeys.purchase_errors_payment_pending.tr(),
      );
      final cubit = build();
      await cubit.load();
      await cubit.buy();
      store.restoreFindsHosted = false;
      await cubit.restore();
      expect(cubit.state.status, PaywallBuyStatus.ready);
      expect(
        cubit.state.messageKey,
        LocaleKeys.paywall_kit_nothing_to_restore,
      );

      store.purchaseFailure = null;
      await cubit.buy();
      expect(cubit.state.isPaused, isTrue);
      expect(
        cubit.state.messageKey,
        LocaleKeys.paywall_feedback_purchase_completed,
      );
    });

    test(
      'a store problem is failed with a line, and buy works again',
      () async {
        store.purchaseFailure = const Failure.unexpected(message: 'boom');
        final cubit = build();
        await cubit.load();
        await cubit.buy();
        expect(cubit.state.status, PaywallBuyStatus.failed);
        expect(cubit.state.messageKey, LocaleKeys.paywall_kit_failed);

        store.purchaseFailure = null;
        storeSaysPaid = true;
        await cubit.buy();
        expect(cubit.state.status, PaywallBuyStatus.done);
      },
    );

    test('a restore that finds nothing says so and asks nobody else', () async {
      store.restoreFindsHosted = false;
      final cubit = build();
      await cubit.load();
      await cubit.restore();
      expect(store.restores, 1);
      expect(cubit.state.status, PaywallBuyStatus.ready);
      expect(
        cubit.state.messageKey,
        LocaleKeys.paywall_kit_nothing_to_restore,
      );
      expect(refreshes, 0);
    });

    test('a restore that finds Hosted ends on done', () async {
      serverSaysPaid = [true];
      final cubit = build();
      await cubit.load();
      await cubit.restore();
      expect(cubit.state.status, PaywallBuyStatus.done);
    });

    test('nothing can be bought twice at once or after done', () async {
      storeSaysPaid = true;
      final cubit = build();
      await cubit.load();
      await cubit.buy();
      await cubit.restore();
      cubit.select(PaywallPlanOption.monthlyId);
      expect(store.purchased, isEmpty);
      expect(store.restores, 0);
      expect(cubit.state.status, PaywallBuyStatus.done);
    });
  });

  group('Hosted, on the paywall for a plan that is ending', () {
    late _Store store;
    late bool appHolds;
    late _Plan plan;
    late List<Duration> waits;

    HostedPaywallBuyCubit build() => HostedPaywallBuyCubit(
      getOfferings: GetOfferingsUsecase(store),
      purchasePackage: PurchasePackageUsecase(store),
      restorePurchases: RestorePurchasesUsecase(store),
      readIsPaid: () async => appHolds,
      readIsRegisteredPaid: () async => appHolds,
      refreshRegistration: () async {},
      wait: (d) async => waits.add(d),
      heldPlan: plan.asStore(),
    )..keepHeldPlan();

    Future<HostedPaywallBuyCubit> opened() async {
      final cubit = build();
      await cubit.load();
      await settle();
      return cubit;
    }

    setUp(() {
      store = _Store()..restored = () => plan.customer;
      appHolds = true;
      plan = _Plan()..customer = _customer(willRenew: false);
      waits = [];
    });

    tearDown(() => store.dispose());

    test('a plan that will not renew keeps a button and no plans', () async {
      final cubit = await opened();
      expect(cubit.state.status, PaywallBuyStatus.ready);
      expect(cubit.state.keepsPlan, isTrue);
      expect(cubit.state.options, isEmpty);
      expect(cubit.state.canRestore, isTrue);
      expect(planCardCount(cubit.state), 0);
      expect(planPickerKeepsBadgeRoom(cubit.state), isFalse);
      // The read went past the store's cache.
      expect(plan.calls.take(2), ['forget', 'read']);
    });

    test('the button opens the store page and buys nothing', () async {
      final cubit = await opened();
      final reporter = _Reporter();
      cubit.reporter = reporter;
      await cubit.buy();
      await cubit.manageHeldPlan();
      expect(plan.opened, [Uri.parse(_address)]);
      expect(plan.managed, 0);
      expect(store.purchased, isEmpty);
      expect(reporter.starts, isEmpty);
      expect(cubit.lastAction, isNull);
      expect(cubit.state.status, PaywallBuyStatus.ready);
    });

    test('a plan already switched back on ends on done', () async {
      plan.customer = _customer(willRenew: true);
      final cubit = await opened();
      expect(cubit.state.status, PaywallBuyStatus.done);
      expect(plan.watching, 0);
    });

    test('a plan that ended sells the plans, and buys', () async {
      appHolds = false;
      plan.customer = const StoreCustomer();
      final cubit = await opened();
      expect(cubit.state.status, PaywallBuyStatus.ready);
      expect(cubit.state.keepsPlan, isFalse);
      expect(cubit.state.options, hasLength(2));
      expect(plan.watching, 0);
      await cubit.manageHeldPlan();
      expect(plan.opened, isEmpty);
      appHolds = true;
      await cubit.buy();
      expect(store.purchased, [r'$rc_annual']);
    });

    test('a store that cannot be read keeps the held plan', () async {
      plan.failure = const Failure.unexpected(message: 'offline');
      final cubit = await opened();
      expect(cubit.state.keepsPlan, isTrue);
      expect(cubit.state.options, isEmpty);
      await cubit.buy();
      await cubit.manageHeldPlan();
      expect(plan.managed, 1);
      expect(store.purchased, isEmpty);
    });

    test(
      'no address, or one that does not open, opens the app screen',
      () async {
        plan.customer = _customer(willRenew: false, address: null);
        var cubit = await opened();
        await cubit.manageHeldPlan();
        expect(plan.opened, isEmpty);
        expect(plan.managed, 1);
        await cubit.close();

        plan
          ..customer = _customer(willRenew: false)
          ..pageOpens = false;
        cubit = await opened();
        await cubit.manageHeldPlan();
        expect(plan.opened, hasLength(1));
        expect(plan.managed, 2);
        expect(cubit.state.messageKey, isNull);
      },
    );

    test('when nothing opens it says so, and the button still works', () async {
      plan
        ..pageOpens = false
        ..manageFails = true;
      final cubit = await opened();
      await cubit.manageHeldPlan();
      expect(cubit.state.status, PaywallBuyStatus.ready);
      expect(cubit.state.messageKey, LocaleKeys.purchase_errors_store_problem);
      plan.manageFails = false;
      await cubit.manageHeldPlan();
      expect(plan.managed, 2);
      expect(cubit.state.messageKey, isNull);
    });

    test('back from the store still cancelled: nothing changes', () async {
      final cubit = await opened();
      await cubit.manageHeldPlan();
      final states = <PaywallBuyState>[];
      final sub = cubit.stream.listen(states.add);
      plan.calls.clear();
      plan.resume();
      await settle();
      await sub.cancel();
      expect(states, isEmpty);
      final reads = HostedPaywallBuyCubit.defaultConfirmWaits.length;
      expect(plan.calls, [
        for (var i = 0; i < reads; i++) ...['forget', 'read'],
      ]);
    });

    test('back from the store renewed: done, on a later read', () async {
      final cubit = await opened();
      await cubit.manageHeldPlan();
      plan
        ..calls.clear()
        ..next = [_customer(willRenew: false), _customer(willRenew: true)];
      final statuses = <PaywallBuyStatus>[];
      final sub = cubit.stream.listen((s) => statuses.add(s.status));
      plan.resume();
      await settle();
      await sub.cancel();
      expect(statuses, [PaywallBuyStatus.done]);
      expect(waits, [const Duration(seconds: 2)]);
      expect(
        paywallThanksKindFor(
          const PaywallBuyState(
            product: PaywallProduct.hosted,
            status: PaywallBuyStatus.ready,
          ),
          cubit.state,
          action: cubit.lastAction,
        ),
        PaywallThanksKind.owned,
      );
      // Nothing is left to watch for.
      expect(plan.watching, 0);
    });

    test('renewed inside the app screen: done with no resume', () async {
      plan.customer = _customer(willRenew: false, address: null);
      final cubit = await opened();
      plan.onManage = () => plan.customer = _customer(willRenew: true);
      await cubit.manageHeldPlan();
      await settle();
      expect(cubit.state.status, PaywallBuyStatus.done);
    });

    test('the plan ending while away brings the plans back', () async {
      final cubit = await opened();
      appHolds = false;
      plan
        ..customer = const StoreCustomer()
        ..resume();
      await settle();
      expect(cubit.state.keepsPlan, isFalse);
      expect(cubit.state.options, hasLength(2));
      expect(plan.watching, 0);
    });

    test('a restore on a plan that is still cancelled is not "on"', () async {
      final cubit = await opened();
      final statuses = <PaywallBuyStatus>[];
      final sub = cubit.stream.listen((s) => statuses.add(s.status));
      await cubit.restore();
      await settle();
      await sub.cancel();
      expect(store.restores, 1);
      expect(statuses, isNot(contains(PaywallBuyStatus.done)));
      expect(cubit.state.status, PaywallBuyStatus.ready);
      expect(cubit.state.keepsPlan, isTrue);
    });

    test('a restore that finds the plan renewing ends on done', () async {
      final cubit = await opened();
      plan.customer = _customer(willRenew: true);
      await cubit.restore();
      expect(cubit.state.status, PaywallBuyStatus.done);
    });

    test('a restore the store fails says so', () async {
      store.restoreFailure = const Failure.unexpected(message: 'boom');
      final cubit = await opened();
      await cubit.restore();
      expect(cubit.state.status, PaywallBuyStatus.ready);
      expect(cubit.state.keepsPlan, isTrue);
      expect(cubit.state.messageKey, LocaleKeys.paywall_kit_failed);
    });

    test('closing stops watching for the return', () async {
      final cubit = await opened();
      expect(plan.watching, 1);
      await cubit.close();
      expect(plan.watching, 0);
    });
  });

  group('Pro', () {
    late FakePacksApi api;
    late MemoryProPackStore packs;
    late FakeProPackShop shop;
    late String accountId;
    late List<Duration> waits;
    late DateTime now;

    ProPackAccess access([PacksApi? relay]) => ProPackAccess(
      api: relay ?? api,
      store: packs,
      readAccountId: () async => accountId,
      override: const NoProPackOverride(),
      now: () => now,
    );

    ProPaywallBuyCubit build([ProPackAccess? a]) => ProPaywallBuyCubit(
      access: a ?? access(),
      shop: shop,
      wait: (d) async {
        waits.add(d);
        now = now.add(d);
      },
    );

    setUp(() {
      api = FakePacksApi();
      packs = MemoryProPackStore();
      shop = FakeProPackShop(offers: const [_offer]);
      accountId = 'acc_1';
      waits = [];
      now = DateTime.utc(2026, 10, 7, 9);
    });

    test('opens with the store title and price, as they come', () async {
      final cubit = build();
      await cubit.load();
      expect(cubit.state.product, PaywallProduct.pro);
      expect(cubit.state.status, PaywallBuyStatus.ready);
      expect(cubit.state.options.single.title, 'Store title A');
      expect(cubit.state.options.single.price, 'P1');
      expect(cubit.state.selectedId, 'a');
    });

    test('nothing on sale: not on sale, with Restore', () async {
      shop.offers = const [];
      final cubit = build();
      await cubit.load();
      expect(cubit.state.status, PaywallBuyStatus.notOnSale);
      expect(cubit.state.canRestore, isTrue);
      expect(cubit.state.canBuy, isFalse);
    });

    test('a pack already held opens on done', () async {
      final a = access();
      await a.relayAnswered(accountId: 'acc_1', packs: const [proPack]);
      final cubit = build(a);
      await cubit.load();
      expect(cubit.state.status, PaywallBuyStatus.done);
    });

    test('bought and confirmed by the relay: done', () async {
      api.refreshes = [_held];
      final cubit = build();
      await cubit.load();
      await cubit.buy();
      expect(shop.bought, ['a']);
      expect(cubit.state.status, PaywallBuyStatus.done);
      expect(packs.pending, isNull);
    });

    test('one purchase stays pending until the relay confirms it', () async {
      final relay = GatedPacksApi();
      final a = access(relay);
      addTearDown(a.dispose);
      final cubit = build(a);
      addTearDown(cubit.close);
      await cubit.load();

      final purchase = cubit.buy();
      await cubit.buy();
      await settle();
      expect(relay.refreshes, hasLength(1));
      expect(cubit.state.status, PaywallBuyStatus.checking);
      expect(a.isStoreAcceptedAwaitingRelay, isTrue);
      expect(a.isHeld, isFalse);
      await cubit.buy();
      expect(shop.bought, ['a']);

      relay.refreshes.single.complete(_held);
      await purchase;
      expect(cubit.state.status, PaywallBuyStatus.done);
      expect(a.isStoreAcceptedAwaitingRelay, isFalse);
      expect(packs.pending, isNull);
      expect(a.isHeld, isTrue);
    });

    test('closing the current paywall still saves acceptance', () async {
      final slow = _SlowProShop();
      shop = slow;
      final a = access();
      addTearDown(a.dispose);
      final first = build(a);
      await first.load();
      final buying = first.buy();
      await settle();
      expect(slow.bought, ['a']);
      await first.close();

      slow.first.complete(ProPackStoreResult.done);
      await buying;
      expect(a.isStoreAcceptedAwaitingRelay, isTrue);
      expect(a.isHeld, isFalse);
      expect(api.refreshCalls, 0);
    });

    for (final nextAccount in ['acc_1', 'acc_2']) {
      for (final (old, retry) in [
        (ProPackStoreResult.done, ProPackStoreResult.problem),
        (ProPackStoreResult.cancelled, ProPackStoreResult.done),
      ]) {
        test('late ${old.name} after a retry on $nextAccount', () async {
          final slow = _SlowProShop();
          shop = slow;
          final a = access();
          addTearDown(a.dispose);
          final first = build(a);
          await first.load();
          final buying = first.buy();
          await settle();
          expect(slow.bought, ['a']);
          await first.close();

          accountId = nextAccount;
          api.refreshes = [_unknown];
          slow.buyResult = retry;
          final accepted = retry == ProPackStoreResult.done;
          final second = build(a);
          addTearDown(second.close);
          await second.load();
          await second.buy();
          expect(slow.bought, ['a', 'a']);
          expect(packs.pending?.scope.accountId, nextAccount);
          expect(packs.pending?.storeAccepted, accepted);
          final pending = packs.pending;

          slow.first.complete(old);
          await buying;
          expect(packs.pending, same(pending));
          expect(a.isStoreAcceptedAwaitingRelay, accepted);
          expect(a.isHeld, isFalse);
        });
      }
    }

    test('a late restore cannot check a newer purchase', () async {
      final slow = _SlowProShop();
      shop = slow;
      final a = access();
      addTearDown(a.dispose);
      final first = build(a);
      addTearDown(first.close);
      await first.load();
      final restoring = first.restore();
      final attempt = await a.purchaseStarted();
      await a.purchaseAccepted(attempt);
      api.refreshes = [_readEmpty];
      slow.restoring.complete(ProPackStoreResult.done);
      await restoring;
      expect(api.refreshCalls, 0);
      expect(a.isStoreAcceptedAwaitingRelay, isTrue);
    });

    test('a superseded paywall cannot start a relay check', () async {
      final slow = _SlowProShop();
      shop = slow;
      final a = access();
      addTearDown(a.dispose);
      final first = build(a);
      addTearDown(first.close);
      await first.load();
      final buying = first.buy();
      await settle();
      slow.buyResult = ProPackStoreResult.problem;
      final second = build(a);
      addTearDown(second.close);
      await second.load();
      await second.buy();

      api.refreshes = [_held];
      slow.first.complete(ProPackStoreResult.done);
      await buying;
      expect(api.refreshCalls, 0);
      expect(a.isHeld, isFalse);
      expect(packs.pending?.storeAccepted, isFalse);
    });

    test('the purchase is written down before the store is asked', () async {
      api.refreshes = [_held];
      final cubit = build();
      await cubit.load();
      bool? wasPending;
      shop.onBuy = () => wasPending = packs.pending?.storeAccepted == false;
      await cubit.buy();
      expect(wasPending, isTrue);
    });

    test('bought, and the relay says nothing: checking, then paused, never '
        'failed and never "no pack"', () async {
      api.refreshes = [_unknown];
      final cubit = build();
      await cubit.load();
      final statuses = <PaywallBuyState>[];
      final sub = cubit.stream.listen(statuses.add);
      await cubit.buy();
      await settle();
      await sub.cancel();
      for (final state in statuses) {
        expect(
          state.status,
          isIn([PaywallBuyStatus.purchasing, PaywallBuyStatus.checking]),
          reason: '$state',
        );
      }
      expect(cubit.state.status, PaywallBuyStatus.checking);
      expect(cubit.state.isPaused, isTrue);
      expect(cubit.state.messageKey, LocaleKeys.paywall_kit_paused);
      expect(waits, ProPaywallBuyCubit.defaultConfirmWaits.skip(1));
      expect(packs.pending?.storeAccepted, isTrue);
    });

    test(
      'bought, and the relay read an empty store: still asks again',
      () async {
        api.refreshes = [_readEmpty, _readEmpty, _held];
        final cubit = build();
        await cubit.load();
        await cubit.buy();
        expect(cubit.state.status, PaywallBuyStatus.done);
        expect(api.refreshCalls, 3);
      },
    );

    test('check again asks once more and can end on done', () async {
      api.refreshes = [_unknown];
      final cubit = build();
      await cubit.load();
      await cubit.buy();
      expect(cubit.state.isPaused, isTrue);
      now = now.add(const Duration(minutes: 2));
      api
        ..refreshes = [_held]
        ..refreshCalls = 0;
      await cubit.checkAgain();
      expect(cubit.state.status, PaywallBuyStatus.done);
    });

    test('backing out forgets the pending purchase and says nothing', () async {
      shop.buyResult = ProPackStoreResult.cancelled;
      final cubit = build();
      await cubit.load();
      await cubit.buy();
      expect(cubit.state.status, PaywallBuyStatus.ready);
      expect(cubit.state.messageKey, isNull);
      expect(packs.pending, isNull);
      expect(api.refreshCalls, 0);
    });

    test('a store problem is failed with a line', () async {
      shop.buyResult = ProPackStoreResult.problem;
      final cubit = build();
      await cubit.load();
      await cubit.buy();
      expect(cubit.state.status, PaywallBuyStatus.failed);
      expect(cubit.state.messageKey, LocaleKeys.paywall_kit_failed);
      expect(api.refreshCalls, 0);
    });

    test('a store problem keeps the purchase written down, so a purchase '
        'the store did take is asked about on a later launch', () async {
      shop.buyResult = ProPackStoreResult.problem;
      final cubit = build();
      await cubit.load();
      await cubit.buy();
      expect(cubit.state.status, PaywallBuyStatus.failed);
      expect(cubit.state.isPaused, isFalse);
      expect(packs.pending?.storeAccepted, isFalse);
    });

    test('a payment the store is holding: the pending line with Check '
        'again, never failed, and the purchase stays written down', () async {
      shop.buyResult = ProPackStoreResult.pending;
      final cubit = build();
      await cubit.load();
      await cubit.buy();
      expect(cubit.state.status, PaywallBuyStatus.checking);
      expect(cubit.state.isPaused, isTrue);
      expect(
        cubit.state.messageKey,
        LocaleKeys.purchase_errors_payment_pending,
      );
      expect(cubit.state.canBuy, isFalse);
      expect(packs.pending?.storeAccepted, isFalse);
      expect(api.refreshCalls, 0);
    });

    test('check again on a held payment asks the relay, keeps the pending '
        'line while nothing is known, and ends on done once held', () async {
      shop.buyResult = ProPackStoreResult.pending;
      api.refreshes = [_unknown];
      final cubit = build();
      await cubit.load();
      await cubit.buy();
      await cubit.checkAgain();
      expect(api.refreshCalls, ProPaywallBuyCubit.defaultConfirmWaits.length);
      expect(cubit.state.isPaused, isTrue);
      expect(
        cubit.state.messageKey,
        LocaleKeys.purchase_errors_payment_pending,
      );
      now = now.add(const Duration(minutes: 2));
      api
        ..refreshes = [_held]
        ..refreshCalls = 0;
      await cubit.checkAgain();
      expect(cubit.state.status, PaywallBuyStatus.done);
    });

    test('a restore cannot mark an earlier attempt as accepted', () async {
      api.refreshes = [_unknown];
      final a = access();
      addTearDown(a.dispose);
      await a.purchaseStarted();
      final cubit = build(a);
      addTearDown(cubit.close);
      await cubit.load();
      await cubit.restore();
      expect(shop.restores, 1);
      expect(packs.pending?.storeAccepted, isFalse);
      expect(a.isHeld, isFalse);
    });

    test('a restore the relay reads as empty: nothing to restore', () async {
      api.refreshes = [_readEmpty];
      final cubit = build();
      await cubit.load();
      await cubit.restore();
      expect(shop.restores, 1);
      expect(cubit.state.status, PaywallBuyStatus.ready);
      expect(
        cubit.state.messageKey,
        LocaleKeys.paywall_kit_nothing_to_restore,
      );
      expect(api.refreshCalls, 1);
    });

    test('a restore that finds the pack: done', () async {
      api.refreshes = [_held];
      final cubit = build();
      await cubit.load();
      await cubit.restore();
      expect(cubit.state.status, PaywallBuyStatus.done);
    });

    test('restore works with nothing on sale', () async {
      shop.offers = const [];
      api.refreshes = [_held];
      final cubit = build();
      await cubit.load();
      await cubit.restore();
      expect(cubit.state.status, PaywallBuyStatus.done);
    });

    test('the relay saying held through another door ends on done', () async {
      final a = access();
      final cubit = build(a);
      await cubit.load();
      await a.relayAnswered(accountId: 'acc_1', packs: const [proPack]);
      await settle();
      expect(cubit.state.status, PaywallBuyStatus.done);
    });
  });

  group('a build that skips the store', () {
    DemoPaywallBuyCubit build(
      PaywallProduct product, {
      PaywallBuyStatus? startAs,
    }) => DemoPaywallBuyCubit(
      product,
      startAs: startAs,
      stepTime: Duration.zero,
    );

    test('draws two Hosted options and one Pro option', () async {
      final hosted = build(PaywallProduct.hosted);
      await hosted.load();
      expect(hosted.state.status, PaywallBuyStatus.ready);
      expect(hosted.state.options, hasLength(2));
      expect(hosted.state.selectedId, PaywallPlanOption.yearlyId);

      final pro = build(PaywallProduct.pro);
      await pro.load();
      expect(pro.state.status, PaywallBuyStatus.ready);
      expect(pro.state.options, hasLength(1));
    });

    test('buy walks the states of a real purchase', () async {
      final cubit = build(PaywallProduct.pro);
      await cubit.load();
      final statuses = <PaywallBuyStatus>[];
      final sub = cubit.stream.listen((s) => statuses.add(s.status));
      await cubit.buy();
      await settle();
      await sub.cancel();
      expect(statuses, [
        PaywallBuyStatus.purchasing,
        PaywallBuyStatus.checking,
        PaywallBuyStatus.done,
      ]);
    });

    test('restore finds nothing', () async {
      final cubit = build(PaywallProduct.hosted);
      await cubit.load();
      await cubit.restore();
      expect(cubit.state.status, PaywallBuyStatus.ready);
      expect(
        cubit.state.messageKey,
        LocaleKeys.paywall_kit_nothing_to_restore,
      );
    });

    test('opens in the state it is asked for', () async {
      for (final status in PaywallBuyStatus.values) {
        if (status == PaywallBuyStatus.loading) continue;
        final cubit = build(PaywallProduct.hosted, startAs: status);
        await cubit.load();
        expect(cubit.state.status, status, reason: status.name);
      }
      final paused = build(
        PaywallProduct.pro,
        startAs: PaywallBuyStatus.checking,
      );
      await paused.load();
      expect(paused.state.isPaused, isTrue);
      final notOnSale = build(
        PaywallProduct.pro,
        startAs: PaywallBuyStatus.notOnSale,
      );
      await notOnSale.load();
      expect(notOnSale.state.options, isEmpty);
    });
  });
}
