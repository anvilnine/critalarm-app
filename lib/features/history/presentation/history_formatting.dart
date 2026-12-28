import 'package:critalarm/core/format/date_label.dart';
import 'package:critalarm/core/format/number_format.dart';
import 'package:critalarm/core/models/incident.dart';
import 'package:critalarm/features/history/domain/entities/history_entry.dart';
import 'package:critalarm/features/topics/domain/topic_alarm.dart';
import 'package:critalarm/gen/locale_keys.g.dart';
import 'package:easy_localization/easy_localization.dart';

/// How a past alarm reads in a list. Shared so a search result for an alarm
/// says exactly what the History row for the same alarm says.

/// "6 min 02 s", or just "44 s" under a minute.
String formatRingDuration(Duration duration) {
  final minutes = duration.inMinutes;
  final seconds = duration.inSeconds % 60;

  if (minutes <= 0) {
    return LocaleKeys.dart_format_seconds.tr(
      namedArgs: {'seconds': formatInt(seconds)},
    );
  }
  return LocaleKeys.dart_format_minutes_seconds.tr(
    namedArgs: {
      'minutes': formatInt(minutes),
      'seconds': formatInt(seconds, minimumDigits: 2),
    },
  );
}

/// "6 min 02 s", or "4 min" when the seconds are 0: a past alarm's ring
/// time. Not for a live counter, which keeps its seconds so it does not
/// change width every minute.
String formatPastRingDuration(Duration duration) {
  if (duration.inMinutes > 0 && duration.inSeconds % 60 == 0) {
    return LocaleKeys.dart_format_minutes.tr(
      namedArgs: {'minutes': formatInt(duration.inMinutes)},
    );
  }
  return formatRingDuration(duration);
}

/// "Rang 6 min 02 s. Acknowledged.", or "Rang 4 min." on the minute.
String historyMetaText(HistoryEntry entry) {
  final duration = formatPastRingDuration(entry.ringDuration ?? Duration.zero);
  final key = switch (entry.state) {
    IncidentState.acked => LocaleKeys.history_meta_acknowledged,
    IncidentState.closed => LocaleKeys.history_meta_resolved,
    IncidentState.expired => LocaleKeys.history_meta_expired,
    IncidentState.open => LocaleKeys.history_meta_open,
  };
  return key.tr(namedArgs: {'duration': duration});
}

/// "Tuesday 9 September", or "Today, Tuesday 9 September" when [day] is
/// today.
String historyDayLabel(DateTime day) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  // intl already knows the weekday and month names for the active locale.
  final formatted = DateLabel.weekdayDayMonth(day);

  if (day == today) {
    return LocaleKeys.history_day_today.tr(namedArgs: {'date': formatted});
  }
  return formatted;
}

/// The clock time an alarm started, as its row shows it.
String historyTimeText(HistoryEntry entry) =>
    DateFormat.Hm(currentFormatLocale()).format(entry.startedAt);

/// [entry] as the topic page shows it when it is opened from History.
TopicAlarm topicAlarmFor(HistoryEntry entry) => TopicAlarm(
  incidentId: entry.id,
  time: historyTimeText(entry),
  day: historyDayLabel(entry.day),
  line: historyMetaText(entry),
);

/// A ring time short enough for a big numeral: "11 s", "6 min" or
/// "1 h 5 min". Seconds are dropped from a minute on.
String formatCompactDuration(Duration duration) {
  final totalMinutes = duration.inMinutes;
  if (totalMinutes <= 0) {
    return LocaleKeys.dart_format_seconds.tr(
      namedArgs: {'seconds': formatInt(duration.inSeconds)},
    );
  }
  if (totalMinutes < 60) {
    return LocaleKeys.dart_format_minutes.tr(
      namedArgs: {'minutes': formatInt(totalMinutes)},
    );
  }
  final hours = duration.inHours;
  final minutes = totalMinutes % 60;
  return minutes == 0
      ? LocaleKeys.dart_format_hours.tr(namedArgs: {'hours': formatInt(hours)})
      : LocaleKeys.dart_format_hours_minutes.tr(
          namedArgs: {'hours': formatInt(hours), 'minutes': formatInt(minutes)},
        );
}
