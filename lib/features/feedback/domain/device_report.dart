import 'package:flutter/foundation.dart';

/// What a bug report or feedback form carries about the phone, so a report
/// can be matched to a build without asking the user.
@immutable
class DeviceReport {
  const DeviceReport({
    required this.appVersion,
    required this.buildNumber,
    required this.device,
    required this.os,
    required this.server,
    required this.plan,
    required this.pro,
    required this.locale,
  });

  /// `0.1.0`
  final String appVersion;

  /// `5`
  final String buildNumber;

  /// The model id, `iPhone15,2` or `Google Pixel 8`.
  final String device;

  /// `iOS 26.0` or `Android 15`.
  final String os;

  /// `hosted`, `selfhosted` or `none`.
  final String server;

  /// The subscription: `cloud` or `free`.
  final String plan;

  /// The Pro pack, separate from the subscription: `yes`, `no`, or `unknown`
  /// when the phone could not read it.
  final String pro;

  /// `en-PH`
  final String locale;

  /// The only details a store problem needs.
  String get appAndPhone =>
      '--\n'
      'App: ' // l10n-ok: support report read by the team in English
      '$appVersion ($buildNumber)\n'
      'Phone: ' // l10n-ok: support report read by the team in English
      '$device · $os';

  /// The lines added to the bottom of a problem report from Settings.
  String get mailFooter =>
      '$appAndPhone\n'
      'Server: ' // l10n-ok: support report read by the team in English
      '$server · '
      'Plan: ' // l10n-ok: support report read by the team in English
      '$plan · '
      'Pro: ' // l10n-ok: support report read by the team in English
      '$pro\n'
      'Language: ' // l10n-ok: support report read by the team in English
      '$locale';
}
