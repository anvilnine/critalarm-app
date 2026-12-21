import 'package:critalarm/features/reliability/domain/work_profile_reader.dart';
import 'package:flutter/services.dart';

/// Asks the Android settings channel, `checkWorkProfile` (`MainActivity`).
/// Only Android answers, so the source only calls it there.
class PlatformWorkProfileReader implements WorkProfileReader {
  PlatformWorkProfileReader({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('app.critalarm/settings');

  final MethodChannel _channel;

  @override
  Future<bool> isWorkProfile() async {
    try {
      return await _channel.invokeMethod<bool>('checkWorkProfile') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
