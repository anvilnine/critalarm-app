import 'package:critalarm/core/format/date_label.dart';
import 'package:critalarm/core/format/number_format.dart';
import 'package:critalarm/core/time/calendar_days.dart';
import 'package:intl/intl.dart';

/// When something happened, in the one style the app uses for a place that
/// is short on room (a list row, a summary line, a "Made" line).
///
/// - Today: the time alone, 24-hour ("02:41").
/// - The day before: [yesterday], the words the caller got from its strings.
/// - Any earlier day: the day and the month ("8 Oct"), with the year added
///   only when it is not the year of [now] ("8 Oct 2025").
///
/// Both moments are read in the phone's own time. A moment after [now] counts
/// as today, so a clock that runs a little ahead never prints a date.
///
/// A list section header keeps its own long form ("Thursday 8 October").
String formatWhen({
  required DateTime at,
  required DateTime now,
  required String yesterday,
}) {
  final local = at.toLocal();
  final today = now.toLocal();
  final days = calendarDaysBetween(local, today);
  if (days <= 0) return DateFormat.Hm(currentFormatLocale()).format(local);
  if (days == 1) return yesterday;
  return local.year == today.year
      ? DateLabel.dayMonth(local)
      : DateLabel.dayMonthYear(local);
}

/// When a message was sent, for a row that must always show the time so two
/// messages from the same day stay in order.
///
/// - Today: the time alone, 24-hour ("06:25").
/// - The day before: [yesterday] and the time ("Yesterday 00:45").
/// - Any earlier day: the day, the month and the time ("8 Oct 00:45"), with
///   the year added only when it is not the year of [now]
///   ("8 Oct 2025 00:45").
///
/// Both moments are read in the phone's own time, and a moment after [now]
/// counts as today, as in [formatWhen].
String formatWhenWithTime({
  required DateTime at,
  required DateTime now,
  required String yesterday,
  String? locale,
}) => formatCalendarTime(
  local: at.toLocal(),
  today: now.toLocal(),
  yesterday: yesterday,
  locale: locale,
);

/// Both dates already carry the local calendar fields to display. A saved
/// row can use fields from a different time zone than the phone has now.
String formatCalendarTime({
  required DateTime local,
  required DateTime today,
  required String yesterday,
  String? locale,
}) {
  final days = calendarDaysBetween(local, today);
  if (days <= 1) {
    final time = DateFormat.Hm(currentFormatLocale(locale)).format(local);
    return days == 1 ? '$yesterday $time' : time;
  }
  return local.year == today.year
      ? DateLabel.dayMonth(local, withTime: true, locale: locale)
      : DateLabel.dayMonthYear(local, withTime: true, locale: locale);
}
