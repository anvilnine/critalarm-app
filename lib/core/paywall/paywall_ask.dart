/// A paywall the app opened by itself, as an ask. It travels in the paywall's
/// location as `?ask=`.
enum PaywallAsk {
  /// Asked from Home or the alarm screen. A purchase starts the app over at
  /// home, as every Cloud purchase does.
  home('home'),

  /// Asked over a screen with something half done on it. A purchase closes the
  /// paywall and leaves that screen as it was.
  stay('stay');

  const PaywallAsk(this.key);

  final String key;

  static PaywallAsk? parse(String? value) {
    for (final ask in PaywallAsk.values) {
      if (ask.key == value) return ask;
    }
    return null;
  }
}

/// What an ask's paywall pops with. A paywall that goes with no answer (the
/// system back, a tap outside a sheet, a purchase or a restore) pops null.
enum PaywallAskAnswer {
  /// The close cross: it counts as a dismissal.
  notNow,

  /// "Remind me later" under the buy button. It never counts.
  remindLater,
}
