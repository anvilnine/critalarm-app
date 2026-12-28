import 'dart:math' as math;

import 'package:critalarm/design/design.dart';
import 'package:critalarm/design/size_class.dart';
import 'package:critalarm/features/topics/domain/topic_alarm.dart';
import 'package:flutter/material.dart';

const double _kInset = 12;
const double _kPadX = 20;
const double _kPadY = 14;
const double _kGap = 18;
const double _kTimeSize = 34;

/// How wide the card gets: the topic page is one column.
const double _kMaxWidth = AppSize.contentMaxWidth;

TextStyle _timeStyle(AppColors colors) => AppTypography.monoBold(
  colors.ink,
  fontSize: _kTimeSize,
).copyWith(height: 1.1, letterSpacing: -1);

TextStyle _dayStyle(AppColors colors) =>
    AppTypography.small(colors.ink3, fontSize: 12.5).copyWith(height: 1.3);

TextStyle _lineStyle(AppColors colors) => AppTypography.small(
  colors.ink,
  fontSize: 14.5,
).copyWith(height: 1.35, fontWeight: FontWeight.w600);

/// How tall [TopicAlarmCard] is for [alarm] in a page [width] points wide.
///
/// The canvas draws the disc behind the hero under this card, so it has to
/// know the height before the card is laid out.
double topicAlarmCardHeight(
  BuildContext context,
  TopicAlarm alarm, {
  required double width,
}) {
  final colors = context.appColors;
  final base = DefaultTextStyle.of(context).style;
  Size measure(String text, TextStyle style, double maxWidth, int lines) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: base.merge(style)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
      maxLines: lines,
    )..layout(maxWidth: maxWidth);
    final size = painter.size;
    painter.dispose();
    return size;
  }

  final time = measure(alarm.time, _timeStyle(colors), double.infinity, 1);
  final room = math.max<double>(
    0,
    math.min(width, _kMaxWidth) -
        2 * (_kInset + _kPadX) -
        _kGap -
        time.width.ceilToDouble(),
  );
  final words =
      measure(alarm.day, _dayStyle(colors), room, 2).height +
      measure(alarm.line, _lineStyle(colors), room, 3).height;
  return (math.max(time.height, words) + 2 * _kPadY).ceilToDouble();
}

/// The alarm a topic page was opened for: its time in large type, then the
/// day and how it went.
///
/// In a pane the page stays put while the person picks another alarm of the
/// same topic, so the words here change places in one short move. That is
/// what says the pane now shows another alarm.
class TopicAlarmCard extends StatelessWidget {
  const TopicAlarmCard({
    required this.alarm,
    this.isPane = false,
    super.key,
  });

  final TopicAlarm alarm;

  /// True on the white surface of a pane, where the card is cream.
  final bool isPane;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return LayoutBuilder(
      builder: (context, box) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: _kInset),
        child: AnimatedContainer(
          duration: context.motion(AppDurations.base),
          curve: AppCurves.easeOut,
          height: topicAlarmCardHeight(context, alarm, width: box.maxWidth),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: isPane ? colors.cream : colors.surface,
            borderRadius: BorderRadius.circular(AppInboxSheet.radius),
          ),
          child: AnimatedSwitcher(
            duration: context.motion(AppDurations.base),
            switchInCurve: AppCurves.easeOut,
            switchOutCurve: AppCurves.easeOut,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.3),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            ),
            child: _Words(key: ValueKey(alarm.incidentId), alarm: alarm),
          ),
        ),
      ),
    );
  }
}

class _Words extends StatelessWidget {
  const _Words({required this.alarm, super.key});

  final TopicAlarm alarm;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      container: true,
      liveRegion: true,
      label: '${alarm.day}, ${alarm.time}. ${alarm.line}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: _kPadX),
        child: Row(
          children: [
            Text(alarm.time, maxLines: 1, style: _timeStyle(colors)),
            const SizedBox(width: _kGap),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    alarm.day,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: _dayStyle(colors),
                  ),
                  Text(
                    alarm.line,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: _lineStyle(colors),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
