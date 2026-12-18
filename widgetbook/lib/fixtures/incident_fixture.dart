import 'package:critalarm/core/models/incident.dart';
import 'package:critalarm/design/design.dart';
import 'package:critalarm/features/history/presentation/history_formatting.dart';
import 'package:critalarm/features/incidents/presentation/cubits/critical_alarm_state.dart';
import 'package:critalarm/gen/locale_keys.g.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/widgets.dart';
import 'package:widgetbook/widgetbook.dart';

/// Which acknowledged screen to draw.
enum AckKind {
  /// An alarm from one of the user's own topics.
  incident,

  /// The first alarm the user's own tool set off during setup.
  firstToolAlarm,
}

/// One made-up incident, shared by every alarm use case so the ringing
/// screen, the acknowledged screen and the message views show the same
/// alarm. Every field is a knob.
///
/// The clock is fixed, so a screenshot taken today matches one taken next
/// month.
@immutable
class IncidentFixture {
  const IncidentFixture({
    required this.topic,
    required this.title,
    required this.body,
    required this.tags,
    required this.isHigh,
    required this.rangFor,
    required this.otherOpen,
    this.isSetupTest = false,
  });

  /// Reads the fixture from the knobs panel. Each use case that calls this
  /// gets the same knobs, with the same defaults.
  factory IncidentFixture.fromKnobs(BuildContext context) {
    final knobs = context.knobs;
    return IncidentFixture(
      topic: knobs.string(label: 'Topic', initialValue: 'prod-db'),
      title: knobs.string(
        label: 'Title',
        initialValue: 'Primary database is not answering',
      ),
      body: knobs.string(
        label: 'Body',
        initialValue:
            'Health check failed 3 times in a row on db-1. Replication lag '
            'is 94 s and climbing. Writes are queued on the API.',
        maxLines: 6,
      ),
      tags: knobs.string(label: 'Tags', initialValue: 'critical, db-1'),
      isHigh: knobs.boolean(label: 'High priority'),
      rangFor: Duration(
        seconds: knobs.int.slider(
          label: 'Rang for (seconds)',
          initialValue: 42,
          max: 900,
        ),
      ),
      otherOpen: knobs.int.slider(
        label: 'Other open alarms',
        max: 4,
      ),
      isSetupTest: knobs.boolean(label: 'Setup test'),
    );
  }

  final String topic;
  final String title;
  final String body;
  final String tags;
  final bool isHigh;
  final Duration rangFor;

  /// How many other incidents are ringing at the same time.
  final int otherOpen;

  /// Whether the alarm is one of setup's own tests, which ring without the
  /// Read message button.
  final bool isSetupTest;

  /// The fixed moment the fixture is seen at.
  static final DateTime now = DateTime(2026, 10, 13, 9, 41, 7);

  DateTime get openedAt => now.subtract(rangFor);

  /// The `<time> / <tags>` line under the message.
  String get meta {
    final time =
        '${openedAt.hour.toString().padLeft(2, '0')}:'
        '${openedAt.minute.toString().padLeft(2, '0')}';
    return tags.isEmpty ? time : '$time / $tags';
  }

  Incident get incident =>
      Incident(id: 'inc_widgetbook', topic: topic, openedAt: openedAt);

  List<Incident> get _others => [
    for (var i = 0; i < otherOpen; i++)
      Incident(
        id: 'inc_widgetbook_other_$i',
        topic: 'other-topic-${i + 1}',
        openedAt: openedAt.subtract(Duration(minutes: i + 1)),
      ),
  ];

  /// The ringing state the cubit would hand the screen.
  CriticalAlarmState ringing({required bool isLive}) => CriticalAlarmState(
    status: CriticalAlarmStatus.ringing,
    incident: incident,
    openIncidents: otherOpen == 0 ? const [] : [incident, ..._others],
    topic: topic,
    word: LocaleKeys.critical_alarm_stage_word_critical.tr(),
    subtext: LocaleKeys.critical_alarm_stage_sub_ringing.tr(
      namedArgs: {'duration': formatRingDuration(rangFor)},
    ),
    title: title,
    body: body,
    meta: meta,
    severityMode: isHigh ? SeverityMode.high : SeverityMode.crit,
    faceState: FaceState.alarmed,
    isLive: isLive,
    setupTestIncidentIds: isSetupTest ? {incident.id} : const {},
  );

  /// The acknowledged state, after "I'm up". [isClosed] is the state after
  /// "At my desk".
  CriticalAlarmState acknowledged({
    required AckKind kind,
    required bool isClosed,
  }) => CriticalAlarmState(
    status: isClosed
        ? CriticalAlarmStatus.closed
        : CriticalAlarmStatus.acknowledged,
    incident: incident.copyWith(ackedAt: now),
    topic: topic,
    title: title,
    body: body,
    meta: meta,
    severityMode: SeverityMode.ack,
    faceState: FaceState.acked,
    isAcknowledged: true,
    isOnboardingDone: true,
    hasOwnedTopic: true,
    setupFlowHasRealRing: true,
    firstToolIncidentId: kind == AckKind.firstToolAlarm ? incident.id : null,
  );
}
