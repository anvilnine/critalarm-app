import 'package:critalarm/design/design.dart';
import 'package:critalarm/design/screen_clock.dart';
import 'package:critalarm/features/incidents/domain/alarm_bar.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_facts.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_kit.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/blocks_layout.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/comet_layout.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/drum_layout.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/flood_layout.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/fuse_layout.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/jaw_layout.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/lineup_layout.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/octopus_layout.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/panels_layout.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/sandwich_layout.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/unplugged_layout.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/yolk_layout.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/zip_layout.dart';
import 'package:critalarm/features/incidents/presentation/alarm_style/alarm_style.dart';
import 'package:critalarm/features/incidents/presentation/alarm_style/alarm_style_scope.dart';
import 'package:critalarm/features/incidents/presentation/widgets/ringing_screen.dart';
import 'package:critalarm_widgetbook/fixtures/alarm_report_fixture.dart';
import 'package:critalarm_widgetbook/fixtures/incident_fixture.dart';
import 'package:critalarm_widgetbook/frame/alarm_frame.dart';
import 'package:critalarm_widgetbook/use_cases/alarm_screens.dart';
import 'package:flutter/material.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

// The buttons call nothing: a use case has no cubit and no incident behind
// it.
final GlobalKey _ackButtonKey = GlobalKey();

void _nothing() {}

// The place for the new alarm layouts and the two bottom bars that go on
// every one of them. Each bar is one arm of an A/B test: a user sees one.
// Both bars are ported and draw on today's ringing screen.
//
// To port a layout:
// 1. Build the widget under lib/features/incidents/presentation/.
// 2. Replace the PendingPort below with it. Keep the use case name, so the
//    Widgetbook URL people share stays the same.
// 3. Keep the AlarmFrame and the IncidentFixture, so the new screen is seen
//    on the same canvas and with the same alarm as today's screen.
// 4. Run `make widgetbook-gen` to pick up a new use case.

/// Stands in for a widget that is not ported yet. It shows the alarm's
/// topic and title, so the fixture knobs already move something.
class PendingPort extends StatelessWidget {
  const PendingPort({
    required this.name,
    required this.fixture,
    required this.colors,
    super.key,
  });

  final String name;
  final IncidentFixture fixture;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              fixture.topic,
              style: type.labelLarge?.copyWith(color: colors.onCanvas),
            ),
            const SizedBox(height: 8),
            Text(
              fixture.title,
              style: type.headlineSmall?.copyWith(color: colors.onCanvas),
            ),
            const Spacer(),
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: colors.onCanvas, width: 2),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Not ported yet: $name',
                  style: type.titleMedium?.copyWith(color: colors.onCanvas),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One bottom bar on today's ringing screen. A and B each get a use case,
/// so a link to either always opens on that bar. The Ringing use case has
/// the same two behind a knob.
class AlarmBottomBarSlot extends StatelessWidget {
  const AlarmBottomBarSlot({required this.bar, super.key});

  final AlarmBar bar;

  @override
  Widget build(BuildContext context) {
    final fixture = IncidentFixture.fromKnobs(context);
    final isLive = context.knobs.boolean(
      label: 'Live (ringing, not a still)',
      initialValue: true,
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
}

/// Builds one ported layout from the facts, into the stage it is given.
typedef AlarmLayoutBuilder =
    Widget Function(AlarmLayoutFacts facts, AlarmStageBox box);

/// One ported layout on the alarm canvas, over the bottom bar the knob
/// picks, drawing the made-up report the knob picks.
class AlarmLayoutUseCase extends StatelessWidget {
  const AlarmLayoutUseCase({required this.layout, super.key});

  final AlarmLayoutBuilder layout;

  @override
  Widget build(BuildContext context) {
    final fixture = IncidentFixture.fromKnobs(context);
    final preset = AlarmReportPreset.fromKnobs(context);
    final bar = context.knobs.object.dropdown<AlarmBar>(
      label: 'Bottom bar',
      options: AlarmBar.values,
      labelBuilder: alarmBarLabel,
    );
    final isLive = context.knobs.boolean(
      label: 'Live (ringing, not a still)',
      initialValue: true,
    );
    final facts = alarmLayoutFactsFor(preset, fixture);
    final severity = fixture.isHigh ? SeverityMode.high : SeverityMode.crit;
    return AlarmFrame(
      stage: AlarmStage.ringing,
      severity: severity,
      builder: (context, colors) => PaywallStill(
        isStill: !isLive,
        child: alarmLayoutScreen(
          context,
          colors,
          layout: layout,
          facts: facts,
          bar: bar,
        ),
      ),
    );
  }
}

/// [layout] drawing [facts] over [bar], inside an [AlarmFrame]. The buttons
/// call nothing.
Widget alarmLayoutScreen(
  BuildContext context,
  AppColors colors, {
  required AlarmLayoutBuilder layout,
  required AlarmLayoutFacts facts,
  required AlarmBar bar,
  GlobalKey? ackButtonKey,
}) => AlarmLayoutScaffold(
  bar: bar,
  canvas: colors.canvas,
  quietEdge: AlarmStyleScope.of(
    context,
  ).ringing.quietButtonEdge?.call(colors, Theme.of(context).brightness),
  ackButtonKey: ackButtonKey ?? _ackButtonKey,
  onAcknowledge: _nothing,
  onSilence: _nothing,
  onReadMessage: _nothing,
  stage: (context, box) => layout(facts, box),
);

/// Every ported layout by its use case name, for the capture tool.
final Map<String, AlarmLayoutBuilder> portedAlarmLayouts = {
  'jaw': (facts, box) => JawLayout(facts: facts, box: box),
  'lineup': (facts, box) => LineupLayout(facts: facts, box: box),
  'panels': (facts, box) => PanelsLayout(facts: facts, box: box),
  'blocks': (facts, box) => BlocksLayout(facts: facts, box: box),
  'flood': (facts, box) => FloodLayout(facts: facts, box: box),
  'sandwich': (facts, box) => SandwichLayout(facts: facts, box: box),
  'octopus': (facts, box) => OctopusLayout(facts: facts, box: box),
  'yolk': (facts, box) => YolkLayout(facts: facts, box: box),
  'unplugged': (facts, box) => UnpluggedLayout(facts: facts, box: box),
  'fuse': (facts, box) => FuseLayout(facts: facts, box: box),
  'zip': (facts, box) => ZipLayout(facts: facts, box: box),
  'comet': (facts, box) => CometLayout(facts: facts, box: box),
  'drum': (facts, box) => DrumLayout(facts: facts, box: box),
};

/// The slot for one new alarm layout. Copy this use case once per layout.
class AlarmLayoutSlot extends StatelessWidget {
  const AlarmLayoutSlot({super.key});

  @override
  Widget build(BuildContext context) {
    final fixture = IncidentFixture.fromKnobs(context);
    final state = fixture.ringing(isLive: true);
    return AlarmFrame(
      stage: AlarmStage.ringing,
      severity: state.severityMode,
      builder: (context, colors) => PendingPort(
        name: 'new alarm layout',
        fixture: fixture,
        colors: colors,
      ),
    );
  }
}

@widgetbook.UseCase(
  name: 'A: Split row, soft edge',
  type: AlarmBottomBarSlot,
  path: '[Alarm]/next',
)
Widget bottomBarAUseCase(BuildContext context) =>
    const AlarmBottomBarSlot(bar: AlarmBar.a);

@widgetbook.UseCase(
  name: "B: Icon, I'm up, icon",
  type: AlarmBottomBarSlot,
  path: '[Alarm]/next',
)
Widget bottomBarBUseCase(BuildContext context) =>
    const AlarmBottomBarSlot(bar: AlarmBar.b);

@widgetbook.UseCase(
  name: 'Big mouth',
  type: AlarmLayoutUseCase,
  path: '[Alarm]/next',
)
Widget jawUseCase(BuildContext context) =>
    AlarmLayoutUseCase(layout: portedAlarmLayouts['jaw']!);

@widgetbook.UseCase(
  name: 'Height chart',
  type: AlarmLayoutUseCase,
  path: '[Alarm]/next',
)
Widget lineupUseCase(BuildContext context) =>
    AlarmLayoutUseCase(layout: portedAlarmLayouts['lineup']!);

@widgetbook.UseCase(
  name: 'Comic page',
  type: AlarmLayoutUseCase,
  path: '[Alarm]/next',
)
Widget panelsUseCase(BuildContext context) =>
    AlarmLayoutUseCase(layout: portedAlarmLayouts['panels']!);

@widgetbook.UseCase(
  name: 'Build your own',
  type: AlarmLayoutUseCase,
  path: '[Alarm]/next',
)
Widget blocksUseCase(BuildContext context) =>
    AlarmLayoutUseCase(layout: portedAlarmLayouts['blocks']!);

@widgetbook.UseCase(
  name: 'High water',
  type: AlarmLayoutUseCase,
  path: '[Alarm]/next',
)
Widget floodUseCase(BuildContext context) =>
    AlarmLayoutUseCase(layout: portedAlarmLayouts['flood']!);

@widgetbook.UseCase(
  name: 'Sandwich board',
  type: AlarmLayoutUseCase,
  path: '[Alarm]/next',
)
Widget sandwichUseCase(BuildContext context) =>
    AlarmLayoutUseCase(layout: portedAlarmLayouts['sandwich']!);

@widgetbook.UseCase(
  name: 'All arms',
  type: AlarmLayoutUseCase,
  path: '[Alarm]/next',
)
Widget octopusUseCase(BuildContext context) =>
    AlarmLayoutUseCase(layout: portedAlarmLayouts['octopus']!);

@widgetbook.UseCase(
  name: 'Sunny side up',
  type: AlarmLayoutUseCase,
  path: '[Alarm]/next',
)
Widget yolkUseCase(BuildContext context) =>
    AlarmLayoutUseCase(layout: portedAlarmLayouts['yolk']!);

@widgetbook.UseCase(
  name: 'Unplugged',
  type: AlarmLayoutUseCase,
  path: '[Alarm]/next',
)
Widget unpluggedUseCase(BuildContext context) =>
    AlarmLayoutUseCase(layout: portedAlarmLayouts['unplugged']!);

@widgetbook.UseCase(
  name: 'Fuse',
  type: AlarmLayoutUseCase,
  path: '[Alarm]/next',
)
Widget fuseUseCase(BuildContext context) =>
    AlarmLayoutUseCase(layout: portedAlarmLayouts['fuse']!);

@widgetbook.UseCase(
  name: 'Unzip',
  type: AlarmLayoutUseCase,
  path: '[Alarm]/next',
)
Widget zipUseCase(BuildContext context) {
  // The coat opens by dragging him down or tapping him. The knob opens it
  // too, so a still or a contact sheet can show it open.
  final isOpen = context.knobs.boolean(label: 'Coat open');
  return AlarmLayoutUseCase(
    layout: (facts, box) => ZipLayout(facts: facts, box: box, isOpen: isOpen),
  );
}

@widgetbook.UseCase(
  name: 'Comet',
  type: AlarmLayoutUseCase,
  path: '[Alarm]/next',
)
Widget cometUseCase(BuildContext context) =>
    AlarmLayoutUseCase(layout: portedAlarmLayouts['comet']!);

@widgetbook.UseCase(
  name: 'Spin cycle',
  type: AlarmLayoutUseCase,
  path: '[Alarm]/next',
)
Widget drumUseCase(BuildContext context) =>
    AlarmLayoutUseCase(layout: portedAlarmLayouts['drum']!);

@widgetbook.UseCase(
  name: 'Layout slot',
  type: AlarmLayoutSlot,
  path: '[Alarm]/next',
)
Widget layoutSlotUseCase(BuildContext context) => const AlarmLayoutSlot();
