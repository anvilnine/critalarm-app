/// The native side of Firebase In-App Messaging: where campaigns come from,
/// and where the app says whether it may fetch them and when to hold them.
abstract interface class InAppMessageDisplay {
  /// Starts drawing the campaigns Firebase sends with the app's own widgets.
  Future<void> attach();

  /// Whether Firebase may fetch campaigns and report on them. Off, nothing
  /// is fetched and nothing shows.
  Future<void> setDataCollection({required bool isOn});

  /// Holds campaigns back while true. A held campaign can show later.
  Future<void> setSuppressed({required bool isSuppressed});
}
