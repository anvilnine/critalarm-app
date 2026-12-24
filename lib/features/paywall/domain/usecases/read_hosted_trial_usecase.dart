import 'package:critalarm/core/store/services/store_billing.dart';
import 'package:critalarm/core/store/services/store_catalog_entry.dart';
import 'package:critalarm/features/paywall/domain/entities/subscription_tier.dart';

/// The free trial on the yearly plan that this person can take, read from
/// the store. Anything unsure is no trial: a screen that promises one the
/// store will not give takes money the person did not expect to pay.
class ReadHostedTrialUsecase {
  ReadHostedTrialUsecase(this._billing, {this.timeout = defaultTimeout});

  /// How long a paywall waits for the store before it shows no trial.
  static const defaultTimeout = Duration(seconds: 3);

  final StoreBilling _billing;
  final Duration timeout;

  /// The days free on [yearly], or null for none.
  Future<int?> daysFor(StoreCatalogEntry yearly) async {
    final days = freeTrialDays(yearly.trial);
    if (days == null) return null;
    try {
      return await _canTake(yearly).timeout(timeout) ? days : null;
    } on Object catch (_) {
      return null;
    }
  }

  /// The trial and the yearly price that follows it, for a surface that has
  /// no plans of its own. Null for none.
  Future<({int days, String price})?> yearlyOffer() async {
    if (!_billing.isConfigured) return null;
    try {
      final offering = (await _billing.readOfferings().timeout(
        timeout,
      )).current;
      final yearly = hostedEntryIn(offering, SubscriptionTier.yearly);
      if (yearly == null) return null;
      final days = await daysFor(yearly);
      return days == null ? null : (days: days, price: yearly.priceString);
    } on Object catch (_) {
      return null;
    }
  }

  Future<bool> _canTake(StoreCatalogEntry yearly) async {
    if (!await _billing.isTrialEligible(yearly)) return false;
    // Somebody who had Cloud before is told of no trial, whatever the
    // store's offer says.
    final customer = await _billing.readCustomer();
    // Not a gate: it only decides whether a trial is mentioned.
    return !customer.entitlements.all.containsKey(
      SubscriptionTier.cloudEntitlement, // access-ok: see above
    );
  }
}

/// The store's entry for [tier] in [offering], or null when it has none.
StoreCatalogEntry? hostedEntryIn(
  StoreOffering? offering,
  SubscriptionTier tier,
) {
  if (offering == null) return null;
  final named = tier == SubscriptionTier.yearly
      ? offering.annual
      : offering.monthly;
  if (named != null) return named;
  for (final entry in offering.entries) {
    if (SubscriptionTier.fromPackage(entry) == tier) return entry;
  }
  return null;
}

final _daysOrWeeks = RegExp(r'^P(\d+)([DW])$');

/// How many days [trial] lasts, or null when the store does not give its
/// length in whole days or weeks. A month is not a number of days.
int? freeTrialDays(StoreIntroOffer? trial) {
  if (trial == null || trial.price != 0 || trial.cycles < 1) return null;
  final match = _daysOrWeeks.firstMatch(trial.period);
  if (match == null) return null;
  final length = int.parse(match[1]!) * (match[2] == 'W' ? 7 : 1);
  final days = length * trial.cycles;
  return days > 0 ? days : null;
}
