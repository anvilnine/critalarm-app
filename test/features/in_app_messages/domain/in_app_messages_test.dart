import 'dart:async';

import 'package:critalarm/app/di/register_in_app_messages.dart';
import 'package:critalarm/features/in_app_messages/domain/in_app_message_display.dart';
import 'package:critalarm/features/in_app_messages/domain/in_app_messages.dart';
import 'package:flutter_test/flutter_test.dart';

/// Records every call, in order.
class _FakeDisplay implements InAppMessageDisplay {
  _FakeDisplay({this.attachFails = false});

  /// Attach throws, as the plugin does when Firebase is not set up.
  final bool attachFails;
  final calls = <String>[];

  @override
  Future<void> attach() async {
    calls.add('attach');
    if (attachFails) throw StateError('no Firebase app');
  }

  @override
  Future<void> setDataCollection({required bool isOn}) async =>
      calls.add('collect:$isOn');

  @override
  Future<void> setSuppressed({required bool isSuppressed}) async =>
      calls.add('suppress:$isSuppressed');
}

void main() {
  group('InAppMessages.start', () {
    test('sends the fetch answer and the hold before attaching', () async {
      final display = _FakeDisplay();
      await InAppMessages(
        collectionAllowed: true,
      ).start(display, isAnalyticsOn: true);

      expect(display.calls, ['collect:true', 'suppress:false', 'attach']);
    });

    test('a desk or debug build sends off, whatever the user said', () async {
      final display = _FakeDisplay();
      await InAppMessages(
        collectionAllowed: false,
      ).start(display, isAnalyticsOn: true);

      expect(display.calls.first, 'collect:false');
    });

    test('an alarm under way at launch holds campaigns', () async {
      final display = _FakeDisplay();
      await InAppMessages(
        collectionAllowed: true,
        isAlarmOn: true,
      ).start(display, isAnalyticsOn: false);

      expect(display.calls, ['collect:false', 'suppress:true', 'attach']);
    });

    test('a plugin that fails to start leaves later calls harmless', () async {
      final display = _FakeDisplay(attachFails: true);
      final messages = InAppMessages(collectionAllowed: true);
      await expectLater(
        messages.start(display, isAnalyticsOn: true),
        throwsStateError,
      );
      display.calls.clear();

      await messages.analyticsChoice(isOn: false);
      await messages.screenChanged(holdsCampaigns: true);

      expect(display.calls, isEmpty);
    });

    test(
      'an answer given before start beats the stale one start gets',
      () async {
        // The caller reads the saved answer, then awaits, then starts. The
        // user can switch analytics off in between.
        final display = _FakeDisplay();
        final messages = InAppMessages(collectionAllowed: true);
        await messages.analyticsChoice(isOn: false);
        await messages.start(display, isAnalyticsOn: true);

        expect(display.calls.first, 'collect:false');
      },
    );

    test('a second start does nothing', () async {
      final display = _FakeDisplay();
      final messages = InAppMessages(collectionAllowed: true);
      await messages.start(display, isAnalyticsOn: true);
      await messages.start(_FakeDisplay(), isAnalyticsOn: false);

      expect(display.calls, hasLength(3));
    });
  });

  group('InAppMessages after start', () {
    test('follows the analytics answer', () async {
      final display = _FakeDisplay();
      final messages = InAppMessages(collectionAllowed: true);
      await messages.start(display, isAnalyticsOn: false);
      display.calls.clear();

      await messages.analyticsChoice(isOn: true);
      await messages.analyticsChoice(isOn: false);

      expect(display.calls, ['collect:true', 'collect:false']);
    });

    test(
      'a build that may not send stays off when analytics goes on',
      () async {
        final display = _FakeDisplay();
        final messages = InAppMessages(collectionAllowed: false);
        await messages.start(display, isAnalyticsOn: false);
        display.calls.clear();

        await messages.analyticsChoice(isOn: true);

        expect(display.calls, ['collect:false']);
      },
    );

    test('an answer before start reaches no display', () async {
      final display = _FakeDisplay();
      final messages = InAppMessages(collectionAllowed: true);
      await messages.analyticsChoice(isOn: true);

      expect(display.calls, isEmpty);
    });

    test('holds campaigns while an alarm is under way', () async {
      final alarms = StreamController<bool>();
      final display = _FakeDisplay();
      final messages = InAppMessages(
        collectionAllowed: true,
        alarmChanges: alarms.stream,
      );
      await messages.start(display, isAnalyticsOn: true);
      display.calls.clear();

      alarms
        ..add(true)
        ..add(false);
      await Future<void>.delayed(Duration.zero);

      expect(display.calls, ['suppress:true', 'suppress:false']);
      await messages.dispose();
      await alarms.close();
    });

    test(
      'an alarm that starts before start is held from the first call',
      () async {
        final alarms = StreamController<bool>();
        final display = _FakeDisplay();
        final messages = InAppMessages(
          collectionAllowed: true,
          alarmChanges: alarms.stream,
        );
        alarms.add(true);
        await Future<void>.delayed(Duration.zero);
        await messages.start(display, isAnalyticsOn: true);

        expect(display.calls, ['collect:true', 'suppress:true', 'attach']);
        await messages.dispose();
        await alarms.close();
      },
    );
    test('holds campaigns while a screen holds them', () async {
      final display = _FakeDisplay();
      final messages = InAppMessages(collectionAllowed: true);
      await messages.start(display, isAnalyticsOn: true);
      display.calls.clear();

      await messages.screenChanged(holdsCampaigns: true);
      await messages.screenChanged(holdsCampaigns: true);
      await messages.screenChanged(holdsCampaigns: false);

      expect(display.calls, ['suppress:true', 'suppress:false']);
    });

    test('a screen that lets go keeps the hold while an alarm rings', () async {
      final alarms = StreamController<bool>();
      final display = _FakeDisplay();
      final messages = InAppMessages(
        collectionAllowed: true,
        alarmChanges: alarms.stream,
      );
      await messages.start(display, isAnalyticsOn: true);
      await messages.screenChanged(holdsCampaigns: true);
      alarms.add(true);
      await Future<void>.delayed(Duration.zero);
      display.calls.clear();

      await messages.screenChanged(holdsCampaigns: false);
      alarms.add(false);
      await Future<void>.delayed(Duration.zero);

      expect(display.calls, ['suppress:false']);
      await messages.dispose();
      await alarms.close();
    });

    test('a screen held before start is held from the first call', () async {
      final display = _FakeDisplay();
      final messages = InAppMessages(collectionAllowed: true);
      await messages.screenChanged(holdsCampaigns: true);
      await messages.start(display, isAnalyticsOn: true);

      expect(display.calls, ['collect:true', 'suppress:true', 'attach']);
    });
  });

  group('screenHoldsCampaigns', () {
    test('onboarding, the paywall and the alarm screens hold campaigns', () {
      for (final path in [
        '/onboarding/welcome',
        '/plans/compare',
        '/paywall',
        '/alarm',
        '/incidents/42',
        '/lockscreen',
        '/ring',
        '/alarm-loudness',
      ]) {
        expect(screenHoldsCampaigns(path), isTrue, reason: path);
      }
    });

    test('everyday screens let campaigns show', () {
      for (final path in ['/', '/settings', '/history', '/topics/prod']) {
        expect(screenHoldsCampaigns(path), isFalse, reason: path);
      }
    });
  });
}
