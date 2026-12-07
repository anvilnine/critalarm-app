import 'package:critalarm/features/settings/data/repositories/shared_prefs_ring_settings_repository.dart';
import 'package:critalarm/features/settings/domain/entities/ring_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('SharedPrefsRingSettingsRepository', () {
    test('both switches start on', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      expect(
        SharedPrefsRingSettingsRepository(prefs).read(),
        const RingSettings(),
      );
      expect(const RingSettings().brightScreen, isTrue);
      expect(const RingSettings().vibrate, isTrue);
    });

    test('keeps each switch under the key the alarm code reads', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repository = SharedPrefsRingSettingsRepository(prefs);
      await repository.setBrightScreen(on: false);
      expect(prefs.getBool('ring_bright_screen'), isFalse);
      expect(repository.read().vibrate, isTrue);
      await repository.setVibrate(on: false);
      expect(prefs.getBool('ring_vibrate'), isFalse);
      expect(
        SharedPrefsRingSettingsRepository(prefs).read(),
        const RingSettings(brightScreen: false, vibrate: false),
      );
    });
  });
}
