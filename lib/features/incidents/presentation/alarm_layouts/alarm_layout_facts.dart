import 'package:critalarm/design/design.dart';
import 'package:flutter/foundation.dart';

/// One fact as a layout can say it: the [figure] set large, the [caption]
/// under it, and the same fact as one [line] of text.
///
/// The caller words all three, so a layout draws no words of its own.
@immutable
class AlarmFact {
  const AlarmFact({
    required this.figure,
    required this.caption,
    required this.line,
  });

  /// "97.6%", "22 min", "14 s".
  final String figure;

  /// "Disk used, limit 95%", "Since 02:52", "Ringing".
  final String caption;

  /// "Since 02:52, 22 min", "Last alarm 14 days ago".
  final String line;
}

/// A reading against its limit, for a layout that draws a scale or a line.
@immutable
class AlarmGauge {
  const AlarmGauge({
    required this.now,
    required this.series,
    this.limit,
    this.unit = '',
    this.label = '',
    this.limitLabel,
  });

  /// The reading now.
  final double now;

  /// The limit it broke, or null.
  final double? limit;

  /// The readings that led here, oldest first, the last one [now].
  final List<double> series;

  /// Written after a number on a scale: "%" or nothing.
  final String unit;

  /// What is measured, on its own: "Disk used".
  final String label;

  /// The limit as words for its rule: "Limit 95%".
  final String? limitLabel;

  /// The low end of a scale that runs up to [now]: the least of the series
  /// and the limit, or 0 when that is [now] itself.
  double get floor {
    var low = now;
    for (final v in series) {
      if (v < low) low = v;
    }
    final l = limit;
    if (l != null && l < low) low = l;
    return low == now ? 0 : low;
  }

  /// How far the reading is from where it started, against how far the
  /// limit is. 2 is twice as far out as the limit allows.
  double get pressure {
    final l = limit;
    if (l == null || series.isEmpty) return 0;
    final start = series.first;
    final allowed = l - start;
    if (allowed == 0) return 0;
    return (now - start) / allowed;
  }
}

/// How many of a counted group are hit, for a layout that draws dots.
@immutable
class AlarmShare {
  const AlarmShare({required this.count, required this.total});

  final int count;
  final int total;
}

/// Everything the new alarm layouts can show about one alarm.
///
/// [what], [where], [note] and [ringing] come from what the contract
/// carries today: the title, the topic, the message and the time it has
/// rung. Every other field is a proposed sender report and is null when the
/// sender gave none. A layout closes up around a null field and never shows
/// a hole for it.
@immutable
class AlarmLayoutFacts {
  const AlarmLayoutFacts({
    required this.what,
    required this.where,
    required this.ringing,
    required this.faceStyle,
    String? whereShort,
    this.measure,
    this.gauge,
    this.share,
    this.since,
    this.lastGood,
    this.lastAlarm,
    this.joined,
    this.note,
    this.noteIsCode = false,
    this.noteIsMessage = false,
  }) : whereShort = whereShort ?? where;

  /// What broke, the headline.
  final String what;

  /// Where it broke: the place, or the topic when the sender named none.
  final String where;

  /// The same place in fewer words, for a narrow spot: "db-1" for "db-1,
  /// production, fra1".
  final String whereShort;

  /// The reading or the count that rang ("97.6%" over "Disk used, limit
  /// 95%"), or null.
  final AlarmFact? measure;

  /// The same reading as numbers, when it has a limit or a series.
  final AlarmGauge? gauge;

  /// The same count as part of a whole, when the sender gave the whole.
  final AlarmShare? share;

  /// How long it has rung. Always known.
  final AlarmFact ringing;

  /// When it broke.
  final AlarmFact? since;

  /// The last moment it was fine.
  final AlarmFact? lastGood;

  /// The last alarm on this topic, from the phone's own history.
  final AlarmFact? lastAlarm;

  /// How many messages this alarm holds, when more than one.
  final AlarmFact? joined;

  /// One line to read: the first thing to do, the question asked, or the
  /// message as sent.
  final String? note;

  /// True when [note] is a machine string, set in mono.
  final bool noteIsCode;

  /// True when [note] is the message as sent, not a step or a question. A
  /// layout that already shows the reading or the count leaves the message
  /// for Read message, by which facts are present and never by what the
  /// message says.
  final bool noteIsMessage;

  /// The fact of [kind], or null when the sender gave none.
  AlarmFact? factOf(AlarmFactKind kind) => switch (kind) {
    AlarmFactKind.measure => measure,
    AlarmFactKind.since => since,
    AlarmFactKind.lastGood => lastGood,
    AlarmFactKind.lastAlarm => lastAlarm,
    AlarmFactKind.joined => joined,
    AlarmFactKind.ringing => ringing,
    AlarmFactKind.note => switch (note) {
      final String n => AlarmFact(figure: n, caption: '', line: n),
      null => null,
    },
  };

  /// True when [note] only repeats what the screen already shows: the
  /// message while the reading or the count is on screen, or a code the
  /// headline already holds. Decided by which fields are present, never by
  /// reading the message.
  bool get noteRepeatsShown => switch (note) {
    null => false,
    final String n =>
      (noteIsMessage && measure != null) || (noteIsCode && what.contains(n)),
  };

  /// The face that says how bad it is. See [alarmLayoutFaceStyle].
  final RingingStyle faceStyle;
}

/// The facts a layout slot can hold.
enum AlarmFactKind {
  measure,
  since,
  lastGood,
  lastAlarm,
  joined,
  ringing,
  note,
}

/// Fills a layout's slots in order. Each slot takes the first fact on its
/// list that is present and not used by an earlier slot, so a fact is shown
/// once.
class AlarmSlotPicker {
  AlarmSlotPicker(this.facts);

  final AlarmLayoutFacts facts;
  final Set<AlarmFactKind> _used = {};

  /// The first of [kinds] still free, marked used, or null.
  AlarmFactKind? take(List<AlarmFactKind> kinds) {
    for (final kind in kinds) {
      if (_used.contains(kind) || facts.factOf(kind) == null) continue;
      _used.add(kind);
      return kind;
    }
    return null;
  }
}

/// The face every new layout draws, from the facts, never at random.
///
/// He always looks panicked: [RingingStyle.scream], one step up to
/// [RingingStyle.eyesPop] when the reading is twice as far out as its limit
/// allows ([isBad]) or once the alarm has rung for 45 seconds.
RingingStyle alarmLayoutFaceStyle({
  required bool isBad,
  required Duration rang,
}) =>
    isBad || rang.inSeconds >= 45 ? RingingStyle.eyesPop : RingingStyle.scream;
