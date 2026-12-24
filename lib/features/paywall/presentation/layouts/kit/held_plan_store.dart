import 'package:critalarm/core/result/result.dart';
import 'package:critalarm/core/store/services/store_customer.dart';

/// What the buy model needs from the store and the phone to keep a plan
/// that is already held and will not renew.
class HeldPlanStore {
  const HeldPlanStore({
    required this.readCustomer,
    required this.forgetCachedCustomer,
    required this.openPage,
    required this.openManage,
    required this.watchResume,
  });

  /// The store's answer about this account, which may come from its cache.
  final Future<AppResult<StoreCustomer>> Function() readCustomer;

  /// Makes the next [readCustomer] ask the store.
  final Future<void> Function() forgetCachedCustomer;

  /// Opens an address outside the app. False when nothing opened it.
  final Future<bool> Function(Uri address) openPage;

  /// The app's own manage subscription screen, for when the store gave no
  /// address or it did not open. Returns once it closes.
  final Future<void> Function() openManage;

  /// Calls `onResume` each time the person comes back to the app, until the
  /// function it returns is called.
  final void Function() Function(void Function() onResume) watchResume;
}
