import 'package:critalarm/design/design.dart';
import 'package:critalarm/features/incidents/domain/alarm_bar.dart';
import 'package:critalarm/features/incidents/presentation/alarm_style/alarm_style.dart';
import 'package:critalarm/features/incidents/presentation/critical_alarm_screen.dart';
import 'package:critalarm/features/incidents/presentation/widgets/ringing_screen.dart';
import 'package:critalarm_widgetbook/fixtures/incident_fixture.dart';
import 'package:critalarm_widgetbook/frame/alarm_frame.dart';
import 'package:flutter/material.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

// The alarm screens as they ship today. The buttons call nothing: a use
// case has no cubit and no incident behind it.

final GlobalKey _ackButtonKey = GlobalKey();

void _nothing() {}

/// The name the design uses for each bottom bar.
String alarmBarLabel(AlarmBar bar) => switch (bar) {
  AlarmBar.a => 'A: Split row, soft edge',
  AlarmBar.b => "B: Icon, I'm up, icon",
};

@widgetbook.UseCase(name: 'Ringing', type: RingingScreen, path: '[Alarm]/today')
Widget ringingUseCase(BuildContext context) {
  final fixture = IncidentFixture.fromKnobs(context);
  final isLive = context.knobs.boolean(
    label: 'Live (ringing, not a still)',
    initialValue: true,
  );
  final bar = context.knobs.object.dropdown<AlarmBar>(
    label: 'Bottom bar',
    options: AlarmBar.values,
    labelBuilder: alarmBarLabel,
  );
  final state = fixture.ringing(isLive: isLive);
  return AlarmFrame(
    stage: AlarmStage.ringing,
    severity: state.severityMode,
    builder: (context, colors) => RingingScreen(
      state: state,
      colors: colors,
      bar: bar,
      ackButtonKey: _ackButtonKey,
      onAcknowledge: _nothing,
      onSilence: _nothing,
      onReadMessage: _nothing,
      onSelectAlarm: (_) {},
    ),
  );
}

@widgetbook.UseCase(
  name: 'Acknowledged',
  type: AcknowledgedScreen,
  path: '[Alarm]/today',
)
Widget acknowledgedUseCase(BuildContext context) {
  final fixture = IncidentFixture.fromKnobs(context);
  final kind = context.knobs.object.dropdown<AckKind>(
    label: 'Alarm kind',
    options: AckKind.values,
    labelBuilder: (kind) => kind.name,
  );
  final isClosed = context.knobs.boolean(label: 'At my desk tapped');
  final state = fixture.acknowledged(kind: kind, isClosed: isClosed);
  return AlarmFrame(
    stage: AlarmStage.acknowledged,
    severity: SeverityMode.ack,
    builder: (context, colors) => AcknowledgedScreen(
      state: state,
      colors: colors,
      onAtMyDesk: _nothing,
    ),
  );
}
