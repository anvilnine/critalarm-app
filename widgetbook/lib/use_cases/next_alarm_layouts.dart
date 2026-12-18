import 'package:critalarm/design/design.dart';
import 'package:critalarm/features/incidents/domain/alarm_bar.dart';
import 'package:critalarm/features/incidents/presentation/alarm_style/alarm_style.dart';
import 'package:critalarm/features/incidents/presentation/widgets/ringing_screen.dart';
import 'package:critalarm_widgetbook/fixtures/incident_fixture.dart';
import 'package:critalarm_widgetbook/frame/alarm_frame.dart';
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
  name: 'Layout slot',
  type: AlarmLayoutSlot,
  path: '[Alarm]/next',
)
Widget layoutSlotUseCase(BuildContext context) => const AlarmLayoutSlot();
