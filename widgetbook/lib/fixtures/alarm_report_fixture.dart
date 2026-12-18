// Made-up sender reports for the new alarm layouts. Nothing here ships.
//
// The contract carries a title, a message, the topic and the ring time.
// Everything else a layout can show (the place, the reading and its limit,
// a count, when it broke, the last good moment, the first thing to do, how
// many messages joined) is a proposed report field, so it lives here as
// fixture data and nowhere in the app.

import 'package:critalarm/design/design.dart';
import 'package:critalarm/features/history/presentation/history_formatting.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_facts.dart';
import 'package:critalarm_widgetbook/fixtures/incident_fixture.dart';
import 'package:flutter/widgets.dart';
import 'package:widgetbook/widgetbook.dart';

/// Which made-up report the layouts draw.
enum AlarmReportPreset {
  /// Only what the contract carries, from the incident knobs.
  knobs('From the knobs (contract only)'), // l10n-ok: fixture
  plain('plain: a title and one line'), // l10n-ok: fixture
  disk('disk: a reading over its limit'), // l10n-ok: fixture
  checkout('checkout: reading, first step, last good'), // l10n-ok: fixture
  group('group: 14 of 22 services'), // l10n-ok: fixture
  agent('agent: a question'), // l10n-ok: fixture
  long('long: a long headline and a code'); // l10n-ok: fixture

  const AlarmReportPreset(this.label);

  final String label;

  /// Reads the preset from the knobs panel.
  static AlarmReportPreset fromKnobs(BuildContext context) =>
      context.knobs.object.dropdown<AlarmReportPreset>(
        label: 'Report (proposed field)', // l10n-ok: fixture
        options: AlarmReportPreset.values,
        initialOption: AlarmReportPreset.knobs,
        labelBuilder: (p) => p.label,
      );
}

AlarmFact _fact(String figure, String caption, String line) =>
    AlarmFact(figure: figure, caption: caption, line: line);

/// The layouts' facts for [preset], with the ring time from [fixture].
AlarmLayoutFacts alarmLayoutFactsFor(
  AlarmReportPreset preset,
  IncidentFixture fixture,
) {
  final rang = fixture.rangFor;
  final ringFigure = formatCompactDuration(rang);
  final ringing = _fact(
    ringFigure,
    'Ringing', // l10n-ok: fixture
    '$ringFigure Ringing', // l10n-ok: fixture
  );
  RingingStyle face({bool isBad = false}) =>
      alarmLayoutFaceStyle(isBad: isBad, rang: rang);

  switch (preset) {
    case AlarmReportPreset.knobs:
      return AlarmLayoutFacts(
        what: fixture.title,
        where: fixture.topic,
        ringing: ringing,
        note: fixture.body.isEmpty ? null : fixture.body,
        noteIsMessage: true,
        faceStyle: face(),
      );
    case AlarmReportPreset.plain:
      return AlarmLayoutFacts(
        what: 'db01 is down', // l10n-ok: fixture
        where: 'prod-db', // l10n-ok: fixture
        ringing: ringing,
        note: 'No answer on port 5432 for 3 checks.', // l10n-ok: fixture
        noteIsMessage: true,
        lastAlarm: _fact(
          '5 days ago', // l10n-ok: fixture
          'Last alarm', // l10n-ok: fixture
          'Last alarm 5 days ago', // l10n-ok: fixture
        ),
        faceStyle: face(),
      );
    case AlarmReportPreset.disk:
      const gauge = AlarmGauge(
        now: 97.6,
        limit: 95,
        unit: '%',
        label: 'Disk used', // l10n-ok: fixture
        limitLabel: 'Limit 95%', // l10n-ok: fixture
        series: [
          71,
          72,
          72,
          74,
          75,
          77,
          78,
          80,
          82,
          83,
          86,
          88,
          90,
          92,
          94,
          95,
          96,
          97.6,
        ],
      );
      return AlarmLayoutFacts(
        what: 'Disk almost full', // l10n-ok: fixture
        where: 'db-1, production, fra1', // l10n-ok: fixture
        whereShort: 'db-1', // l10n-ok: fixture
        ringing: ringing,
        measure: _fact(
          '97.6%',
          'Disk used, limit 95%', // l10n-ok: fixture
          'Disk used 97.6%, limit 95%', // l10n-ok: fixture
        ),
        gauge: gauge,
        since: _fact(
          '22 min', // l10n-ok: fixture
          'Since 02:52', // l10n-ok: fixture
          'Since 02:52, 22 min', // l10n-ok: fixture
        ),
        joined: _fact(
          '2',
          'messages', // l10n-ok: fixture
          '2 messages', // l10n-ok: fixture
        ),
        lastAlarm: _fact(
          '14 days ago', // l10n-ok: fixture
          'Last alarm', // l10n-ok: fixture
          'Last alarm 14 days ago', // l10n-ok: fixture
        ),
        note:
            '/var/lib/postgresql is 97.6% full. 2.1 GB left.', // l10n-ok: fixture
        noteIsMessage: true,
        faceStyle: face(isBad: gauge.pressure >= 2),
      );
    case AlarmReportPreset.checkout:
      const gauge = AlarmGauge(
        now: 18.4,
        limit: 2,
        unit: '%',
        label: 'Error rate', // l10n-ok: fixture
        limitLabel: 'Limit 2%', // l10n-ok: fixture
        series: [
          .3,
          .4,
          .3,
          .5,
          .4,
          .3,
          .4,
          .6,
          .5,
          .4,
          1.1,
          3.8,
          7.2,
          11.6,
          14.9,
          16.2,
          17.8,
          18.4,
        ],
      );
      return AlarmLayoutFacts(
        what: 'Checkout is failing', // l10n-ok: fixture
        where: 'checkout-api, web-3, production, eu-west', // l10n-ok: fixture
        whereShort: 'checkout-api', // l10n-ok: fixture
        ringing: ringing,
        measure: _fact(
          '18.4%',
          'Error rate, limit 2%', // l10n-ok: fixture
          'Error rate 18.4%, limit 2%', // l10n-ok: fixture
        ),
        gauge: gauge,
        since: _fact(
          '9 min', // l10n-ok: fixture
          'Since 03:05', // l10n-ok: fixture
          'Since 03:05, 9 min', // l10n-ok: fixture
        ),
        lastGood: _fact(
          '03:04',
          'Last good', // l10n-ok: fixture
          'Last good 03:04', // l10n-ok: fixture
        ),
        joined: _fact(
          '3',
          'messages', // l10n-ok: fixture
          '3 messages', // l10n-ok: fixture
        ),
        lastAlarm: _fact(
          '11 days ago', // l10n-ok: fixture
          'Last alarm', // l10n-ok: fixture
          'Last alarm 11 days ago', // l10n-ok: fixture
        ),
        note: 'Roll back release 2291', // l10n-ok: fixture
        faceStyle: face(isBad: gauge.pressure >= 2),
      );
    case AlarmReportPreset.group:
      const share = AlarmShare(count: 14, total: 22);
      return AlarmLayoutFacts(
        what: '14 services unreachable', // l10n-ok: fixture
        where: 'eu-west cluster, production', // l10n-ok: fixture
        whereShort: 'eu-west cluster', // l10n-ok: fixture
        ringing: ringing,
        measure: _fact(
          '14 of 22', // l10n-ok: fixture
          'services', // l10n-ok: fixture
          '14 of 22 services', // l10n-ok: fixture
        ),
        share: share,
        since: _fact(
          '3 min', // l10n-ok: fixture
          'Since 03:11', // l10n-ok: fixture
          'Since 03:11, 3 min', // l10n-ok: fixture
        ),
        joined: _fact(
          '14',
          'messages', // l10n-ok: fixture
          '14 messages', // l10n-ok: fixture
        ),
        lastAlarm: _fact(
          '53 days ago', // l10n-ok: fixture
          'Last alarm', // l10n-ok: fixture
          'Last alarm 53 days ago', // l10n-ok: fixture
        ),
        note: '14 targets in eu-west are down.', // l10n-ok: fixture
        noteIsMessage: true,
        faceStyle: face(isBad: share.count / share.total >= 0.9),
      );
    case AlarmReportPreset.agent:
      return AlarmLayoutFacts(
        what: 'Agent is waiting for you', // l10n-ok: fixture
        where: 'mobrev-app, mac-studio', // l10n-ok: fixture
        whereShort: 'mobrev-app', // l10n-ok: fixture
        ringing: ringing,
        since: _fact(
          '6 min', // l10n-ok: fixture
          'Since 03:08', // l10n-ok: fixture
          'Since 03:08, 6 min', // l10n-ok: fixture
        ),
        lastAlarm: _fact(
          '8 h 30 min ago', // l10n-ok: fixture
          'Last alarm', // l10n-ok: fixture
          'Last alarm 8 h 30 min ago', // l10n-ok: fixture
        ),
        note: 'Run the migration on production?', // l10n-ok: fixture
        faceStyle: face(),
      );
    case AlarmReportPreset.long:
      return AlarmLayoutFacts(
        what:
            'SettlementError: batch 88214 has 1 order ' // l10n-ok: fixture
            'with no currency', // l10n-ok: fixture
        where: 'orders', // l10n-ok: fixture
        ringing: ringing,
        joined: _fact(
          '5',
          'messages', // l10n-ok: fixture
          '5 messages', // l10n-ok: fixture
        ),
        lastAlarm: _fact(
          '1 day ago', // l10n-ok: fixture
          'Last alarm', // l10n-ok: fixture
          'Last alarm 1 day ago', // l10n-ok: fixture
        ),
        note: 'SettlementError', // l10n-ok: fixture
        noteIsCode: true,
        faceStyle: face(),
      );
  }
}
