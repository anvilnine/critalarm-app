// How the ringing alarm screen gives room to the message.
//
// The screen is a face, the word, the topic and the ring time, then the card
// with the message, over the pinned bottom bar. Someone woken by it needs the
// message, so the message wins: the face shrinks first and can go away, and
// when the title still does not fit, the lines above the card drop to a
// smaller text size. A message longer than all of that scrolls, inside the
// room above the buttons, so the card never ends under them.
//
// The numbers are the screen's own: its spacing and the line heights of its
// text styles at the default text size.

import 'dart:math' as math;

import 'package:critalarm/features/incidents/domain/alarm_bar.dart';

/// The face at its full size, on a phone with room for it.
const double ringingFaceMax = 264;

/// The smallest face that still reads as the face. With less room than this
/// it is not drawn.
const double ringingFaceFloor = 64;

/// The most the system text size grows the word, the topic and the ring time
/// once the header is compact. See [ringingHeaderIsCompact].
const double ringingCompactTextScale = 1.3;

/// The room above the face, or above the word once the face is gone.
const double ringingTopGap = 32;

/// The same room once the header is compact.
const double ringingCompactTopGap = 16;

/// The room between the face and the word.
const double ringingFaceGap = 16;

/// The room the page keeps between the card and the pinned buttons, the
/// same the list leaves at the end of its scroll.
const double ringingBarClearance = 16;

/// The least height the message card gets once it has to scroll. On a screen
/// too small to give it that, the whole page scrolls instead.
const double ringingCardMinRoom = 120;

const double _wordLine = 53;
const double _topicLine = 27;
const double _ringTimeLine = 24;
const double _pillLine = 19;

/// The word is one line that shrinks to the width of the screen, so past
/// this text size it gets no taller.
const double _wordMaxTextScale = 1.5;

/// The ring time runs to a second line once the text is larger than this.
const double _ringTimeWrapsAbove = 2.2;

/// How tall the lines above the card are, from under the status bar to the
/// top of the card, with no face.
///
/// [textScale] is how much the system has grown the text (1 is the default).
/// [openAlarms] above 1 adds the pill that counts them. [isCompact] is the
/// smaller header of [ringingHeaderIsCompact].
double ringingHeaderHeightFor({
  required double textScale,
  required int openAlarms,
  bool isCompact = false,
}) {
  final scale = isCompact
      ? math.min(textScale, ringingCompactTextScale)
      : textScale;
  final word = _wordLine * math.min(scale, _wordMaxTextScale);
  final topic = _topicLine * scale;
  final pill = openAlarms > 1 ? 8 + 12 + _pillLine * scale : 0.0;
  final ringTime =
      _ringTimeLine * scale * (scale > _ringTimeWrapsAbove ? 2 : 1);
  return (isCompact ? ringingCompactTopGap : ringingTopGap) +
      word +
      8 +
      topic +
      pill +
      8 +
      ringTime +
      16;
}

/// How tall a column of [pinnedButtons] stacked buttons is, with the room
/// under them. The acknowledged screen pins its buttons this way.
///
/// A button is 48 high and grows with its label, which is set at 16. Eight
/// between two buttons and twelve under the last.
double ringingBarHeightFor({
  required double textScale,
  int pinnedButtons = 3,
}) {
  final button = math.max(48, 16 * textScale + 16);
  return pinnedButtons * button + 8 * (pinnedButtons - 1) + 12;
}

/// Above "I'm up" in the alarm's bottom bar, inside the bar, so the canvas
/// band behind it reaches past the button.
const double alarmBarTopRoom = 12;

/// How tall "I'm up" is in the alarm's bottom bar: 56, or more once its
/// label, set at 18, needs it.
double alarmBarAcknowledgeHeightFor(double textScale) =>
    math.max(56, 18 * textScale + 16).toDouble();

/// How tall Silence and Read message are under "I'm up" in [AlarmBar.a]: 48,
/// or more once their labels, set at 15, need it.
double alarmBarQuietHeightFor(double textScale) =>
    math.max(48, 15 * textScale + 16).toDouble();

/// How tall the alarm's pinned bottom [bar] is, with the room above "I'm
/// up" and the twelve under the bar.
///
/// [AlarmBar.a] is "I'm up" over a row of two, eight apart. [AlarmBar.b] is
/// one row as tall as "I'm up". Neither changes height for a setup test,
/// which only drops Read message from the row.
double ringingAlarmBarHeightFor({
  required double textScale,
  AlarmBar bar = AlarmBar.a,
}) {
  final row = switch (bar) {
    AlarmBar.a =>
      alarmBarAcknowledgeHeightFor(textScale) +
          8 +
          alarmBarQuietHeightFor(textScale),
    AlarmBar.b => alarmBarAcknowledgeHeightFor(textScale),
  };
  return alarmBarTopRoom + row + 12;
}

/// The height the word gets on a phone on its side, whatever the text size.
/// It scales down into it, so the lines above the card stay short enough
/// for the card and the bar to share the end column.
const double ringingSidewaysWordHeight = _wordLine;

/// The least width the end column keeps on a phone on its side once the
/// bottom bar sits in it, about the bar's width on an upright phone. The
/// face gives way to it.
const double ringingSidewaysColumnMinWidth = 320;

/// The least the message card keeps on a phone on its side once the bottom
/// bar sits under it: room for the first line of the title.
const double ringingSidewaysCardMinRoom = 40;

/// Whether a phone on its side puts the bottom [bar] in the end column,
/// under the card, in place of pinning it across the foot of the screen.
///
/// A pinned bar on a window this short covers the foot of the face and all
/// but the top of the card. In the end column nothing runs under it: the
/// face stands beside the whole column, and the card shrinks and scrolls
/// inside itself. That needs the lines above the card, the card's least
/// room and the bar to fit in [columnHeight], the height inside the safe
/// areas less the room the scaffold keeps under the page. At large text
/// sizes they do not, and the bar stays pinned.
bool ringingSidewaysBarInColumn({
  required double columnHeight,
  required double textScale,
  required int openAlarms,
  AlarmBar bar = AlarmBar.a,
}) {
  // The header without the room above the word, with the word held at
  // its default height. It ends with the gap above the card.
  final lines =
      ringingHeaderHeightFor(textScale: textScale, openAlarms: openAlarms) -
      ringingTopGap -
      _wordLine * math.min(textScale, _wordMaxTextScale) +
      ringingSidewaysWordHeight;
  final card =
      columnHeight -
      lines -
      ringingBarClearance -
      ringingAlarmBarHeightFor(textScale: textScale, bar: bar);
  return card >= ringingSidewaysCardMinRoom;
}

/// The size of the ringing face, or 0 when it is not drawn.
///
/// The face takes the room that is left once the whole message card sits
/// clear of the pinned bar. [viewportHeight] is the height of the screen
/// inside its safe areas and [cardHeight] is how tall the card comes out
/// with this message at this text size. With less than
/// [ringingFaceFloor] left the face goes, and its room goes to the message.
double ringingFaceSizeFor({
  required double viewportHeight,
  required double textScale,
  required int openAlarms,
  required double cardHeight,
  AlarmBar bar = AlarmBar.a,
}) {
  final room =
      viewportHeight -
      ringingAlarmBarHeightFor(textScale: textScale, bar: bar) -
      ringingBarClearance -
      ringingHeaderHeightFor(textScale: textScale, openAlarms: openAlarms) -
      ringingFaceGap -
      cardHeight;
  if (room < ringingFaceFloor) return 0;
  return math.min(room, ringingFaceMax);
}

/// Whether the word, the topic and the ring time drop to the compact text
/// size.
///
/// True when the title of the message would end under the pinned buttons
/// even with the face gone. [titleBottom] is how far below the top of the
/// card the title ends. At the default text size the header is already
/// that small, so this only ever changes a screen with large text.
bool ringingHeaderIsCompact({
  required double viewportHeight,
  required double textScale,
  required int openAlarms,
  required double titleBottom,
  AlarmBar bar = AlarmBar.a,
}) {
  if (textScale <= ringingCompactTextScale) return false;
  final room =
      viewportHeight -
      ringingAlarmBarHeightFor(textScale: textScale, bar: bar) -
      ringingHeaderHeightFor(textScale: textScale, openAlarms: openAlarms) -
      titleBottom;
  return room < 0;
}

/// How tall the message card may be when it has to scroll, or null when the
/// whole card fits above the pinned buttons.
///
/// The face is already gone by then, so the card has what is left under the
/// header. [isCompact] is the answer of [ringingHeaderIsCompact]. Short of
/// [ringingCardMinRoom] the card still gets that much, and the page scrolls
/// for the rest.
double? ringingCardScrollRoomFor({
  required double viewportHeight,
  required double textScale,
  required int openAlarms,
  required double cardHeight,
  bool isCompact = false,
  AlarmBar bar = AlarmBar.a,
}) {
  final room =
      viewportHeight -
      ringingAlarmBarHeightFor(textScale: textScale, bar: bar) -
      ringingBarClearance -
      ringingHeaderHeightFor(
        textScale: textScale,
        openAlarms: openAlarms,
        isCompact: isCompact,
      );
  if (cardHeight <= room) return null;
  return math.max(room, ringingCardMinRoom);
}
