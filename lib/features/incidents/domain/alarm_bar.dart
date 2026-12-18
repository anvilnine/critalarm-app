/// The two bottom bars the ringing screen can show. Each user sees one.
///
/// Both keep the same order of weight: "I'm up", then Silence, then Read
/// message. Only the arrangement differs.
enum AlarmBar {
  /// "I'm up" across the bar, with Silence and Read message side by side
  /// under it.
  a,

  /// One row: a round Silence icon, "I'm up" in the middle, a round Read
  /// message icon.
  b;

  /// The value Remote Config and analytics use for it.
  String get key => name;

  /// The bar for [key], or [AlarmBar.a] for anything else, an empty value
  /// included.
  static AlarmBar fromKey(String? key) => switch (key?.trim().toLowerCase()) {
    'b' => AlarmBar.b,
    _ => AlarmBar.a,
  };
}
