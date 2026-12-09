import 'package:critalarm/design/design.dart';
import 'package:critalarm/features/topics/presentation/widgets/topic_message_row.dart';
import 'package:critalarm_widgetbook/fixtures/incident_fixture.dart';
import 'package:flutter/material.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

// What "Read the full message" leads to: the incident's message as the
// topic screen lists it. Fed by the same fixture as the alarm screens.

String _time(IncidentFixture fixture) =>
    '${fixture.openedAt.hour.toString().padLeft(2, '0')}:'
    '${fixture.openedAt.minute.toString().padLeft(2, '0')}';

@widgetbook.UseCase(
  name: 'Topic screen row',
  type: TopicMessageRow,
  path: '[Alarm]/messages',
)
Widget topicMessageRowUseCase(BuildContext context) {
  final fixture = IncidentFixture.fromKnobs(context);
  final colors = context.appColors;
  return ColoredBox(
    color: colors.surface,
    child: ListView(
      children: [
        TopicMessageRow(
          title: fixture.title,
          timestamp: _time(fixture),
          body: fixture.body,
          source: fixture.tags,
          isHigh: fixture.isHigh,
          shareLabel: 'Share', // l10n-ok: widgetbook only
          onShare: (_) {},
        ),
      ],
    ),
  );
}

@widgetbook.UseCase(
  name: 'Message card',
  type: AppMessageCard,
  path: '[Alarm]/messages',
)
Widget messageCardUseCase(BuildContext context) {
  final fixture = IncidentFixture.fromKnobs(context);
  return ColoredBox(
    color: context.appColors.surface,
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AppMessageCard(
          title: fixture.title,
          timestamp: _time(fixture),
          body: fixture.body,
          source: fixture.tags,
          isHigh: fixture.isHigh,
          shareLabel: 'Share', // l10n-ok: widgetbook only
          onShare: (_) {},
        ),
      ],
    ),
  );
}
