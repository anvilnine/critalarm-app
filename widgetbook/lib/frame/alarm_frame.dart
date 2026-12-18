import 'package:critalarm/design/design.dart';
import 'package:critalarm/features/incidents/presentation/alarm_style/alarm_style.dart';
import 'package:critalarm/features/incidents/presentation/alarm_style/alarm_style_scope.dart';
import 'package:critalarm/features/incidents/presentation/alarm_style/alarm_styles.dart';
import 'package:flutter/material.dart';
import 'package:widgetbook/widgetbook.dart';

/// Draws [builder] the way the alarm route does: the ambient canvas tinted
/// for the stage, then the look's own colours through `AlarmStyleStage`.
///
/// It copies the composition in `CriticalAlarmScreen` and `RingingPreview`,
/// not the widgets, so it takes touch and sizes to the device the device
/// addon picks.
class AlarmFrame extends StatelessWidget {
  const AlarmFrame({
    required this.stage,
    required this.severity,
    required this.builder,
    this.style,
    super.key,
  });

  final AlarmStage stage;
  final SeverityMode severity;

  /// The look to draw, or null to read it from the knobs panel. A capture
  /// tool has no knobs panel, so it hands the look in.
  final AlarmStyle? style;

  /// Builds the screen with the colours the look hands over.
  final Widget Function(BuildContext context, AppColors colors) builder;

  @override
  Widget build(BuildContext context) {
    final picked =
        this.style ??
        context.knobs.object.dropdown<AlarmStyle>(
          label: 'Alarm look',
          options: alarmStyles,
          labelBuilder: (style) => style.id.name,
        );
    final base = context.appColors;
    final brightness = Theme.of(context).brightness;
    final style = drawableAlarmStyle(
      picked,
      base: base,
      severity: severity,
      brightness: brightness,
    );
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        AmbientCanvas(
          profile: style.lookOf(stage).ambient(base, brightness),
          variant: AmbientMotionVariant.drift,
          direction: AmbientDirection.push,
          reduceMotion: reduce,
        ),
        AmbientScope(
          child: AlarmStyleStage(
            style: style,
            stage: stage,
            severity: severity,
            isStill: reduce,
            child: Builder(
              builder: (context) => builder(context, context.appColors),
            ),
          ),
        ),
      ],
    );
  }
}
