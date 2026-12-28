/// A device account is enough to buy. The user can stay signed out.
///
/// Setup and both paywalls share the work, including a registration that
/// outlives the page waiting for it. A timeout ends the wait, never starts
/// a second registration beside the first.
final class CheckoutAccount {
  CheckoutAccount({
    required this.readAccountId,
    required this.register,
    required this.ensureBilling,
    this.timeout = const Duration(seconds: 8),
  });

  final Future<String?> Function() readAccountId;
  final Future<void> Function() register;
  final Future<void> Function(String) ensureBilling;
  final Duration timeout;

  Future<String?>? _pending;

  Future<bool> ready() async => await prepare() != null;

  /// A page that was covered may show its offer only for the account
  /// already checked. Returning must never start another registration.
  Future<String?> prepare({String? resumeAccount}) {
    final attempt = resumeAccount == null
        ? _pending ??= _check().whenComplete(() => _pending = null)
        : _confirm(resumeAccount);
    return attempt.timeout(timeout, onTimeout: () => null);
  }

  Future<String?> _confirm(String id) async {
    try {
      return await readAccountId() == id ? id : null;
    } on Object {
      return null;
    }
  }

  Future<String?> _check() async {
    try {
      var id = await readAccountId();
      if (id == null || id.trim().isEmpty) {
        await register();
        id = await readAccountId();
      }
      if (id == null || id.trim().isEmpty) return null;
      await ensureBilling(id);
      // A disconnect or a change of server can land during the store login.
      return _confirm(id);
    } on Object {
      return null;
    }
  }
}
