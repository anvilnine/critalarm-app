import 'dart:async';

import 'package:critalarm/app/local_reminder_bindings.dart';
import 'package:critalarm/app/push_bindings.dart';
import 'package:critalarm/app/route_top.dart';
import 'package:critalarm/app/state/incidents_cubit.dart';
import 'package:critalarm/app/state/topics_cubit.dart';
import 'package:critalarm/core/alarm/alarm_focus.dart';
import 'package:critalarm/core/links/app_link.dart';
import 'package:critalarm/core/links/connect_link_holder.dart';
import 'package:critalarm/core/models/incident.dart';
import 'package:critalarm/core/models/topic.dart';
import 'package:critalarm/core/push/push_host.dart';
import 'package:critalarm/core/result/result.dart';
import 'package:critalarm/features/incidents/domain/repositories/incident_repository.dart';
import 'package:critalarm/features/incidents/domain/usecases/get_incidents_usecase.dart';
import 'package:critalarm/features/local_reminders/data/noop_local_reminder_scheduler.dart';
import 'package:critalarm/features/local_reminders/domain/local_reminder_kind.dart';
import 'package:critalarm/features/local_reminders/domain/local_reminder_scheduler.dart';
import 'package:critalarm/features/topics/domain/repositories/topic_repository.dart';
import 'package:critalarm/features/topics/domain/usecases/get_topics_usecase.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/fake_in_app_notice_repository.dart';

/// Repositories that answer with nothing and write down that they were asked,
/// in the order everything else happened.
class _CountingIncidents implements IncidentRepository {
  _CountingIncidents(this.log);

  final List<String> log;

  @override
  Future<AppResult<List<Incident>>> getIncidents({
    int? limit,
    String? state,
    String? topic,
    DateTime? since,
    bool fullRefresh = false,
  }) async {
    log.add('incidents');
    return const <Incident>[].toSuccess();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

class _CountingTopics implements TopicRepository {
  _CountingTopics(this.log);

  final List<String> log;

  @override
  Future<AppResult<List<Topic>>> getTopics() async {
    log.add('topics');
    return const <Topic>[].toSuccess();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(PushHost.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late List<String> log;
  late PushHost host;
  late ConnectLinkHolder connectLinks;
  late IncidentsCubit incidents;
  late TopicsCubit topics;
  late AppPushBindings bindings;
  late StreamController<List<Incident>> focusList;
  late AlarmFocus focus;
  late String currentLocation;

  /// Puts one open incident on the shared list, which is what turns alarm
  /// focus on.
  Future<void> ringOne() async {
    focusList.add([
      Incident(id: 'inc_1', topic: 'ops', openedAt: DateTime.now()),
    ]);
    await Future<void>.delayed(Duration.zero);
  }

  void answerWith(Object? Function(MethodCall call) handler) {
    messenger.setMockMethodCallHandler(channel, (call) async => handler(call));
  }

  Future<void> sendFromPlatform(String method, Object? arguments) =>
      messenger.handlePlatformMessage(
        PushHost.channelName,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall(method, arguments),
        ),
        (_) {},
      );

  setUp(() {
    log = [];
    currentLocation = '/';
    answerWith((_) => null);
    connectLinks = ConnectLinkHolder();
    host = PushHost(null, connectLinks);
    incidents = IncidentsCubit(GetIncidentsUsecase(_CountingIncidents(log)));
    topics = TopicsCubit(GetTopicsUsecase(_CountingTopics(log)));
    focusList = StreamController<List<Incident>>.broadcast();
    focus = AlarmFocus(incidents: focusList.stream);
    bindings = AppPushBindings(
      host,
      incidents,
      topics,
      (location) => log.add('go $location'),
      () => currentLocation,
      (incidentId) => log.add('select $incidentId'),
      focus,
    )..start();
  });

  tearDown(() async {
    await bindings.dispose();
    await focus.dispose();
    await focusList.close();
    await host.dispose();
    await connectLinks.dispose();
    await incidents.close();
    await topics.close();
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('a push while the app is open reloads the incidents', () async {
    await sendFromPlatform('onPushReceived', null);
    await Future<void>.delayed(Duration.zero);
    expect(log, ['incidents']);
  });

  test('a push does not send the user anywhere', () async {
    await sendFromPlatform('onPushReceived', null);
    await Future<void>.delayed(Duration.zero);
    expect(log.where((entry) => entry.startsWith('go ')), isEmpty);
  });

  test('a tap that lands while the app is open opens its screen', () async {
    await sendFromPlatform('onNotificationTap', {
      'incident_id': 'inc_9a8b7c',
      'tap_id': '1',
    });
    expect(log, ['go /incidents/inc_9a8b7c']);
  });

  test('a tap while /alarm is up selects, not navigates', () async {
    currentLocation = '/alarm';
    await sendFromPlatform('onNotificationTap', {
      'incident_id': 'inc_9a8b7c',
      'tap_id': '1',
    });
    expect(log, ['select inc_9a8b7c']);
  });

  test('a tap while /alarm is pushed over Home selects, not navigates: '
      'the reader the app wires in names the top page', () async {
    final config = RouteConfiguration(
      ValueNotifier(
        RoutingConfig(
          routes: [
            GoRoute(path: '/', builder: (_, _) => const SizedBox.shrink()),
            GoRoute(
              path: '/alarm',
              builder: (_, _) => const SizedBox.shrink(),
            ),
          ],
        ),
      ),
      navigatorKey: GlobalKey<NavigatorState>(),
    );
    final pushed = config
        .findMatch(Uri.parse('/'))
        .push(
          ImperativeRouteMatch(
            pageKey: const ValueKey('alarm'),
            matches: config.findMatch(Uri.parse('/alarm')),
            completer: Completer<Object?>(),
          ),
        );
    currentLocation = topPathOf(pushed);
    await sendFromPlatform('onNotificationTap', {
      'incident_id': 'inc_9a8b7c',
      'tap_id': '1',
    });
    expect(log, ['select inc_9a8b7c']);
  });

  test('a tap while an incident is up selects, not navigates', () async {
    currentLocation = '/incidents/inc_showing';
    await sendFromPlatform('onNotificationTap', {
      'incident_id': 'inc_9a8b7c',
      'tap_id': '1',
    });
    expect(log, ['select inc_9a8b7c']);
  });

  test('a Done tap while an incident is up opens its own screen, so the '
      'marker it carries reaches the route', () async {
    currentLocation = '/incidents/inc_showing';
    await sendFromPlatform('onNotificationTap', {
      'incident_id': 'inc_9a8b7c',
      'from': 'done',
      'tap_id': '1',
    });
    expect(log, ['go /incidents/inc_9a8b7c?from=done']);
  });

  test('a Done tap while an alarm is ringing on screen does not navigate: '
      'the ringing screen stays, as for any other tap', () async {
    await ringOne();
    currentLocation = '/alarm';
    await sendFromPlatform('onNotificationTap', {
      'incident_id': 'inc_9a8b7c',
      'from': 'done',
      'tap_id': '1',
    });
    expect(log.where((entry) => entry.startsWith('go ')), isEmpty);
    expect(log.where((entry) => entry.startsWith('select ')), [
      'select inc_9a8b7c',
    ]);
  });

  test('a Done tap while an alarm is ringing and another screen is up '
      'opens the incident with no marker', () async {
    await ringOne();
    currentLocation = '/';
    await sendFromPlatform('onNotificationTap', {
      'incident_id': 'inc_9a8b7c',
      'from': 'done',
      'tap_id': '1',
    });
    expect(log.where((entry) => entry.startsWith('go ')), [
      'go /incidents/inc_9a8b7c',
    ]);
  });

  test('a Done tap opens the incident, marked', () async {
    await sendFromPlatform('onNotificationTap', {
      'incident_id': 'inc_9a8b7c',
      'from': 'done',
      'tap_id': '1',
    });
    expect(log, ['go /incidents/inc_9a8b7c?from=done']);
  });

  test('a review reminder cannot pull the user away from an alarm', () async {
    final opened = DateTime(2026, 9, 24, 10, 4);
    var now = opened.add(const Duration(minutes: 1));
    final alarm = AlarmFocus(
      current: () => [Incident(id: 'inc_2', topic: 'ops', openedAt: opened)],
      maxRingSeconds: (_) => 180,
      now: () => now,
    );
    addTearDown(alarm.dispose);
    final reminders = LocalReminderBindings(
      scheduler: const NoopLocalReminderScheduler(),
      notices: FakeInAppNoticeRepository(),
      focus: alarm,
      navigate: log.add,
      openUrl: (_) async => log.add('url'),
      openFeedbackForm: (_) async => log.add('form'),
      openStoreReview: () async => log.add('store'),
    );
    addTearDown(reminders.dispose);
    const tap = LocalReminderTap(
      kind: LocalReminderKind.reviewAsk,
      actionId: LocalReminderActionIds.open,
    );
    await reminders.handle(tap);
    expect(log, isEmpty);

    now = opened.add(const Duration(hours: 1));
    await reminders.handle(tap);
    expect(log, ['store']);
  });

  test('a tap on another topic is dropped while an alarm is up', () async {
    await ringOne();
    await sendFromPlatform('onNotificationTap', {
      'topic': 'ops',
      'tap_id': '1',
    });
    expect(log, isEmpty);
  });

  test('a tap on an incident still opens while an alarm is up', () async {
    await ringOne();
    await sendFromPlatform('onNotificationTap', {
      'incident_id': 'inc_9a8b7c',
      'tap_id': '1',
    });
    expect(log, ['go /incidents/inc_9a8b7c']);
  });

  group('a connect link', () {
    const token = 'tk_s3cretValue';
    const link =
        'https://critalarm.app/connect#url=https%3A%2F%2Falarm.example.com&token=$token';
    final expected = ConnectLink(
      serverUrl: Uri.parse('https://alarm.example.com'),
      token: token,
    );

    test('fills the holder and navigates nowhere', () async {
      currentLocation = '/settings';
      await sendFromPlatform('onNotificationTap', {
        PushHost.linkKey: link,
        'tap_id': '1',
      });
      expect(connectLinks.pending, expected);
      expect(log, isEmpty);
    });

    test('still fills the holder while an alarm has focus, and the alarm '
        'keeps the screen', () async {
      await ringOne();
      currentLocation = '/alarm';
      await sendFromPlatform('onNotificationTap', {
        PushHost.linkKey: link,
        'tap_id': '1',
      });
      expect(connectLinks.pending, expected);
      expect(log.where((e) => e.startsWith('go ')), isEmpty);
      expect(log.where((e) => e.startsWith('select ')), isEmpty);
    });

    test('held by the platform while an alarm has focus, it fills the holder '
        'on resume and navigates nowhere', () async {
      await ringOne();
      answerWith(
        (call) => call.method == 'takePending'
            ? {
                'tap': {PushHost.linkKey: link, 'tap_id': '1'},
              }
            : null,
      );
      await bindings.onResumed();
      expect(connectLinks.pending, expected);
      expect(log.where((e) => e.startsWith('go ')), isEmpty);
    });

    test('a refused one is dropped while an alarm has focus: Home would '
        'leave the alarm', () async {
      await ringOne();
      await sendFromPlatform('onNotificationTap', {
        PushHost.linkKey:
            'https://critalarm.app/connect?url=https%3A%2F%2Fa.example&token=$token',
        'tap_id': '1',
      });
      expect(connectLinks.pending, isNull);
      expect(log, isEmpty);
    });
  });

  test('a topic link is dropped while an alarm has focus, like a topic '
      'tap', () async {
    await ringOne();
    await sendFromPlatform('onNotificationTap', {
      PushHost.linkKey: 'https://critalarm.app/open/topics/ops',
      'tap_id': '1',
    });
    expect(log, isEmpty);
  });

  test('a held tap opens before the lists reload', () async {
    answerWith(
      (call) => call.method == 'takePending'
          ? {
              'tap': {'incident_id': 'inc_9a8b7c', 'tap_id': '1'},
            }
          : null,
    );
    await bindings.onResumed();
    expect(log.first, 'go /incidents/inc_9a8b7c');
    expect(log.skip(1), containsAll(<String>['incidents', 'topics']));
  });

  test('coming back with nothing pending still reloads both lists', () async {
    await bindings.onResumed();
    expect(log, containsAll(<String>['incidents', 'topics']));
    expect(log.where((entry) => entry.startsWith('go ')), isEmpty);
  });
}
