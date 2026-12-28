// How a setup screen gives room when the system text size grows.
//
// The order is always the same: the face shrinks first and can go away
// entirely, then the spacing, and a screen that still does not fit scrolls.
// At the default text size nothing here changes a thing.

/// A window shorter than this is too short for a form under a big face and
/// title: the short, wide cover screens of a foldable, and its open screen.
const double setupShortViewportHeight = 700;

/// Whether a screen with a form or a switch under its face drops the big face
/// (and the title under it) at [viewportHeight], so the switch is in view at
/// rest. Large text still scrolls as before.
bool setupStageGivesWay(double viewportHeight) =>
    viewportHeight < setupShortViewportHeight;

/// The size of the face on a task step, in logical pixels, or 0 when the face
/// should not be drawn at all.
///
/// [base] is the size at the default text size. [textScale] is how much the
/// system has grown the text (1 is the default) and [viewportHeight] is the
/// height of the screen. The room the text needs grows with [textScale], so
/// the room that is left is judged against the screen height as it would be
/// at the default size.
double setupFaceSizeFor({
  required double textScale,
  required double viewportHeight,
  double base = 80,
}) {
  if (textScale <= 1) return base;
  if (viewportHeight / textScale < _faceHiddenBelow) return 0;
  final shrunk = base / textScale;
  return shrunk < _faceFloor ? _faceFloor : shrunk;
}

/// The screen height, at the default text size, below which the face of a
/// task step is dropped once the text is larger than the default.
const double _faceHiddenBelow = 340;

/// The smallest a face gets before it is dropped.
const double _faceFloor = 32;

/// The least room the animation of an intro step keeps, in logical pixels.
///
/// At the default text size the animation keeps 380 and the page scrolls
/// when the words do not fit beside it. Once the text is larger the words
/// come first, so the animation keeps no room of its own and takes what is
/// left.
///
/// [roomAbove] is extra room the page keeps clear above the animation, for
/// the setup tracker. It comes out of the animation's own room, so the page
/// is no taller with the tracker than without it.
double introHeroMinHeightFor(double textScale, {double roomAbove = 0}) =>
    textScale <= 1 ? introHeroDefaultMinHeight - roomAbove : 0;

/// The room an intro animation keeps at the default text size.
const double introHeroDefaultMinHeight = 380;

/// Whether an intro animation is drawn when [height] is all the room it has.
/// Below this it is a stamp, so it goes away and the words keep the page.
bool introHeroFits(double height) => height >= _introHeroHiddenBelow;

const double _introHeroHiddenBelow = 120;

/// How tall a pinned button comes out at [textScale].
///
/// [minHeight] is the button's own height (36, 48 or 60), [fontSize] the size
/// of its label, and the label gets [verticalPadding] above and below. The
/// label grows with the text size, so a button only gets taller than its
/// minimum once the text is large enough to need it.
double setupButtonHeightFor({
  required double minHeight,
  required double fontSize,
  required double textScale,
  double verticalPadding = 8,
}) {
  final needed = fontSize * textScale + 2 * verticalPadding;
  return needed > minHeight ? needed : minHeight;
}

/// Whether the hook-up step pins the first-message row above its button.
///
/// The row is pinned so it is in view when the message lands. Once the text
/// is large it would take a third of the screen, so it moves into the page
/// under the command, where it scrolls with the rest.
bool setupPinsFirstMessageRow(double textScale) => textScale <= 1.5;

/// Whether the hook-up step pins the analytics switch above its button, so it
/// is in view at rest under any command or list of steps. In a window too
/// short for the pinned block, or with large text, it goes at the end of the
/// page and scrolls.
bool setupPinsAnalyticsRow({
  required double textScale,
  required double viewportHeight,
}) => textScale <= 1.3 && viewportHeight >= 600;

/// Whether the hook-up step puts its words and its command side by side.
///
/// An unfolded foldable or a tablet on its side is wide and short: in one
/// column the face, the command and the pinned block do not fit over each
/// other there, and both sides stay empty. Large text needs the full width.
bool hookUpIsSideBySide({
  required double textScale,
  required double width,
  required double height,
}) => textScale <= 1.3 && width >= 720 && height >= 600 && width > height;

/// How wide the hook-up step gets with its two columns.
const double hookUpSideBySideMaxWidth = 920;

/// Whether the hook-up steps layout stacks its three chips, one under the
/// other. At the default size and a little above they share one row; from
/// 1.3 up each gets the full width, so a label never wraps inside a pill.
bool hookUpStacksChips(double textScale) => textScale > 1.25;

/// The most the system text size may grow the app name in a setup step's
/// top bar. The bar is 56 high and the name is set at 18, so past this it
/// is cut by the bar.
const double setupTopBarMaxTextScale = 1.3;

/// The least height a control can be tapped on.
const double setupMinTapHeight = 48;

/// The room a control [height] tall is short of a full tap area, or 0 once
/// it is tall enough on its own.
///
/// A small button is 36 high at the default text size and grows with its
/// label, so the room it needs shrinks as the text grows.
double setupTapRoomFor(double height) =>
    height >= setupMinTapHeight ? 0 : setupMinTapHeight - height;
