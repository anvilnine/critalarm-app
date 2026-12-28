import 'package:critalarm/core/paywall/checkout_account.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

enum CheckoutStatus { checking, unavailable, ready }

/// Opens one offer after the phone and store agree on the account.
/// Closing the page leaves registration to finish for the next page.
final class CheckoutCubit extends Cubit<CheckoutStatus> {
  CheckoutCubit(this._account, {required this.onReady})
    : super(CheckoutStatus.checking);

  final CheckoutAccount _account;
  final Future<void> Function() onReady;

  bool _active = true;
  bool _checking = false;
  String? _deferredAccount;

  Future<void> open() async {
    if (isClosed || !_active || _checking || state == CheckoutStatus.ready) {
      return;
    }
    _checking = true;
    emit(CheckoutStatus.checking);
    final id = await _account.prepare(resumeAccount: _deferredAccount);
    _deferredAccount = null;
    _checking = false;
    if (isClosed) return;
    if (id == null) {
      emit(CheckoutStatus.unavailable);
      return;
    }
    if (!_active) {
      _deferredAccount = id;
      return;
    }
    emit(CheckoutStatus.ready);
    await onReady();
  }

  Future<void> setActive({required bool active}) async {
    _active = active;
    if (isClosed || !active || state != CheckoutStatus.checking) return;
    await open();
  }
}
