import 'dart:async';

import 'package:critalarm/features/in_app_messages/domain/in_app_message_display.dart';

/// Decides when Firebase In-App Messaging may fetch campaigns and when they
/// are held back.
///
/// Campaigns follow the analytics switch: Firebase fetches them and reports
/// on them only while the user has analytics on, and only in a build that
/// may send analytics at all ([collectionAllowed], false for debug, profile
/// and desk builds). Both platforms start every launch with fetching off
/// (`AndroidManifest.xml` and `Info.plist`), and the SDK keeps the last
/// answer across launches, so [start] always sends one.
///
/// Campaigns are held while an alarm is under way, so a campaign never opens
/// over the ringing alarm, and while the screen on top is one a campaign
/// must not cover, such as onboarding or the paywall ([screenChanged]).
class InAppMessages {
  InAppMessages({
    required this.collectionAllowed,
    bool isAlarmOn = false,
    Stream<bool>? alarmChanges,
  }) : // The field is private and the parameter is public, so it cannot be
       // an initializing formal.
       // ignore: prefer_initializing_formals
       _isAlarmOn = isAlarmOn {
    _alarmSub = alarmChanges?.listen(_alarmChanged);
  }

  /// Whether this build may send analytics at all.
  final bool collectionAllowed;

  InAppMessageDisplay? _display;
  bool _isAnalyticsOn = false;
  bool _isAlarmOn;
  bool _isScreenHeld = false;
  StreamSubscription<bool>? _alarmSub;

  /// Whether Firebase may fetch campaigns for this build and this answer.
  static bool collects({
    required bool collectionAllowed,
    required bool isAnalyticsOn,
  }) => collectionAllowed && isAnalyticsOn;

  bool get _collects => collects(
    collectionAllowed: collectionAllowed,
    isAnalyticsOn: _isAnalyticsOn,
  );

  /// Hands campaigns to [display]. Later calls do nothing.
  ///
  /// The answer on fetching and the hold go first, so nothing is fetched or
  /// shown before they are in place.
  Future<void> start(
    InAppMessageDisplay display, {
    required bool isAnalyticsOn,
  }) async {
    if (_display != null) return;
    _display = display;
    _isAnalyticsOn = isAnalyticsOn;
    await display.setDataCollection(isOn: _collects);
    await display.setSuppressed(isSuppressed: _isHeld);
    await display.attach();
  }

  /// The user's analytics answer changed.
  Future<void> analyticsChoice({required bool isOn}) async {
    _isAnalyticsOn = isOn;
    await _display?.setDataCollection(isOn: _collects);
  }

  /// The screen on top changed. [holdsCampaigns] is true for a screen a
  /// campaign must not cover.
  Future<void> screenChanged({required bool holdsCampaigns}) async {
    if (holdsCampaigns == _isScreenHeld) return;
    final wasHeld = _isHeld;
    _isScreenHeld = holdsCampaigns;
    if (_isHeld != wasHeld) {
      await _display?.setSuppressed(isSuppressed: _isHeld);
    }
  }

  bool get _isHeld => _isAlarmOn || _isScreenHeld;

  void _alarmChanged(bool isOn) {
    final wasHeld = _isHeld;
    _isAlarmOn = isOn;
    if (_isHeld != wasHeld) {
      unawaited(_display?.setSuppressed(isSuppressed: _isHeld));
    }
  }

  Future<void> dispose() async {
    await _alarmSub?.cancel();
  }
}
