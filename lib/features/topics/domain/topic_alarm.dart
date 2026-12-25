import 'package:flutter/foundation.dart';

/// One past alarm a topic page is opened for, from History: when it rang and
/// how it went, in words. The page shows it above the topic's own state and
/// marks the message that raised it.
@immutable
class TopicAlarm {
  const TopicAlarm({
    required this.incidentId,
    required this.time,
    required this.day,
    required this.line,
  });

  final String incidentId;

  /// The clock time it started, "09:33".
  final String time;

  /// The day it started, "Today, Friday 25 December".
  final String day;

  /// How long it rang and how it ended.
  final String line;

  @override
  bool operator ==(Object other) =>
      other is TopicAlarm &&
      other.incidentId == incidentId &&
      other.time == time &&
      other.day == day &&
      other.line == line;

  @override
  int get hashCode => Object.hash(incidentId, time, day, line);
}
