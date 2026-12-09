import 'package:critalarm/features/in_app_messages/domain/in_app_message_display.dart';
import 'package:fiam_custom_display/fiam_custom_display.dart';
import 'package:flutter/widgets.dart';

/// [InAppMessageDisplay] through `fiam_custom_display`, which hands each
/// campaign to [builder] in place of Firebase's own layouts.
class FiamInAppMessageDisplay implements InAppMessageDisplay {
  FiamInAppMessageDisplay({
    required this.navigatorKey,
    required this.builder,
    required this.barrierLabel,
    FiamCustomDisplay? fiam,
  }) : _fiam = fiam ?? FiamCustomDisplay.instance;

  /// The root navigator's key. Card, modal and image-only campaigns open as
  /// dialogs on it, and banners go in its overlay.
  final GlobalKey<NavigatorState> navigatorKey;

  final FiamMessageBuilder builder;

  /// What a screen reader says for the dimmed area behind a dialog, which
  /// closes it.
  final String barrierLabel;

  final FiamCustomDisplay _fiam;

  @override
  Future<void> attach() => _fiam.initialize(
    navigatorKey: navigatorKey,
    builder: builder,
    barrierLabel: barrierLabel,
  );

  @override
  Future<void> setDataCollection({required bool isOn}) =>
      _fiam.setAutomaticDataCollectionEnabled(isOn);

  @override
  Future<void> setSuppressed({required bool isSuppressed}) =>
      _fiam.setMessagesSuppressed(isSuppressed);
}
