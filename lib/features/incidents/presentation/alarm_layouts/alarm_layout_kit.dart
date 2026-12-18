// What the new alarm layouts share: the stage over the bottom bar, the
// colours a layout picks from, the type, fitting text to a box, the face
// and where his features fall over his loop.

import 'dart:math' as math;

import 'package:critalarm/design/design.dart';
import 'package:critalarm/design/screen_clock.dart';
import 'package:critalarm/features/incidents/domain/alarm_bar.dart';
import 'package:critalarm/features/incidents/domain/ringing_layout_rules.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_facts.dart';
import 'package:critalarm/features/incidents/presentation/alarm_style/alarm_style_scope.dart';
import 'package:critalarm/features/incidents/presentation/widgets/alarm_bottom_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// The room a layout draws in: everything above the bottom bar.
@immutable
class AlarmStageBox {
  const AlarmStageBox({
    required this.width,
    required this.height,
    required this.safeTop,
    required this.textScale,
  });

  /// The stage's width and height. The top [safeTop] of it sits under the
  /// status bar.
  final double width;
  final double height;
  final double safeTop;

  /// The system text size, 1 being the default.
  final double textScale;

  /// A short phone, such as an iPhone SE.
  bool get isShort => height + safeTop < 560;

  /// [n] grown with the text size.
  double px(double n) => n * textScale;
}

/// The widest a layout column gets. A tablet keeps the phone's proportions
/// in a column in the middle, and the canvas runs to the edges.
const double alarmLayoutMaxWidth = 500;

/// A new alarm layout over the pinned bottom bar.
///
/// The bar is the real one, in either arm, 12 from the sides and the
/// bottom. The layout draws in the stage above it and never under it. A
/// screen reader reads "I'm up", then the stage, then Silence and Read
/// message.
class AlarmLayoutScaffold extends StatelessWidget {
  const AlarmLayoutScaffold({
    required this.bar,
    required this.canvas,
    required this.ackButtonKey,
    required this.onAcknowledge,
    required this.onSilence,
    required this.onReadMessage,
    required this.stage,
    this.quietEdge,
    super.key,
  });

  final AlarmBar bar;

  /// The flat colour behind the whole screen.
  final Color canvas;

  final GlobalKey ackButtonKey;
  final VoidCallback onAcknowledge;
  final VoidCallback onSilence;
  final VoidCallback? onReadMessage;

  /// The thin edge around the quiet buttons, when the look asks for one.
  final Color? quietEdge;

  /// Builds the layout into a stage of the given size.
  final Widget Function(BuildContext context, AlarmStageBox box) stage;

  static const _orderAcknowledge = OrdinalSortKey(0);
  static const _orderStage = OrdinalSortKey(1);
  static const _orderSilence = OrdinalSortKey(2);
  static const _orderReadMessage = OrdinalSortKey(3);

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final textScale = media.textScaler.scale(16) / 16;
    final look = AlarmStyleScope.of(context).ringing;
    final barHeight = ringingAlarmBarHeightFor(textScale: textScale, bar: bar);
    final width = math.min(media.size.width, alarmLayoutMaxWidth);
    final left = (media.size.width - width) / 2;
    final stageHeight = media.size.height - media.padding.bottom - barHeight;
    final box = AlarmStageBox(
      width: width,
      height: stageHeight,
      safeTop: media.padding.top,
      textScale: textScale,
    );
    return ColoredBox(
      color: canvas,
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        child: Stack(
          children: [
            Positioned(
              left: left,
              top: 0,
              width: width,
              height: stageHeight,
              child: Semantics(
                sortKey: _orderStage,
                // The layout measures its own text at the system size, so
                // nothing scales it a second time.
                child: MediaQuery(
                  data: media.copyWith(textScaler: TextScaler.noScaling),
                  child: stage(context, box),
                ),
              ),
            ),
            Positioned(
              left: left + 12,
              width: width - 24,
              bottom: media.padding.bottom + 12,
              child: AlarmBottomBar(
                bar: bar,
                look: look,
                quietEdge: quietEdge,
                ackButtonKey: ackButtonKey,
                onAcknowledge: onAcknowledge,
                onSilence: onSilence,
                onReadMessage: onReadMessage,
                showsReadMessage: true,
                acknowledgeOrder: _orderAcknowledge,
                silenceOrder: _orderSilence,
                readMessageOrder: _orderReadMessage,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One clock for a layout: seconds since it appeared, or null while it
/// holds still (reduce motion, or a still above it). The face and anything
/// that moves with him read the same clock.
class AlarmLayoutClock extends StatefulWidget {
  const AlarmLayoutClock({required this.builder, super.key});

  final Widget Function(BuildContext context, double? t) builder;

  @override
  State<AlarmLayoutClock> createState() => _AlarmLayoutClockState();
}

class _AlarmLayoutClockState extends PaywallClockState<AlarmLayoutClock> {
  @override
  double get restAt => 0;

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, isStill ? null : t);
}

/// The colours a layout picks from, read off the look's own.
@immutable
class AlarmLayoutPalette {
  const AlarmLayoutPalette._({
    required this.canvas,
    required this.onCanvas,
    required this.strong,
    required this.onStrong,
    required this.surface,
    required this.ink,
    required this.isYellowCanvas,
    required this.faceInk,
    required this.faceFill,
    required this.panel,
    required this.onPanel,
  });

  factory AlarmLayoutPalette.of(AppColors c) {
    final yellow = c.faceFill;
    // The heaviest flat block that reads on the canvas: the dark panel.
    // Where that melts into a dark red canvas, the alarm red itself, and on
    // any other dark canvas, the canvas's own ink.
    final usePanel = contrastOf(c.panel, c.canvas) >= 1.4;
    final canvasIsRed =
        c.canvas.r > c.canvas.g * 1.6 && c.canvas.r > c.canvas.b * 1.6;
    final useRed =
        !usePanel && canvasIsRed && contrastOf(c.crit, c.canvas) >= 1.4;
    return AlarmLayoutPalette._(
      canvas: c.canvas,
      onCanvas: c.onCanvas,
      strong: usePanel
          ? c.panel
          : useRed
          ? c.crit
          : c.onCanvas,
      onStrong: usePanel
          ? c.onPanel
          : useRed
          ? c.inkFixed
          : c.canvas,
      surface: c.surface,
      ink: c.ink,
      isYellowCanvas: contrastOf(c.canvas, yellow) < 1.4,
      faceInk: c.faceInk,
      faceFill: yellow,
      panel: c.panel,
      onPanel: c.onPanel,
    );
  }

  final Color canvas;
  final Color onCanvas;

  /// A block that stands out from the canvas, and the text on it.
  final Color strong;
  final Color onStrong;

  /// The look's own dark panel and the text on it.
  final Color panel;
  final Color onPanel;

  /// The light card colour and its text.
  final Color surface;
  final Color ink;

  /// The canvas is Crit's own yellow, so his head needs a dark outline.
  final bool isYellowCanvas;

  /// His features and his yellow.
  final Color faceInk;
  final Color faceFill;

  /// The outline of a head set straight on the canvas: dark on the yellow
  /// canvas, his own yellow everywhere else.
  Color get headOutline => isYellowCanvas ? faceInk : faceFill;

  /// The contrast ratio of two colours, 1 to 21.
  static double contrastOf(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    final hi = math.max(la, lb);
    final lo = math.min(la, lb);
    return (hi + 0.05) / (lo + 0.05);
  }
}

/// The layouts' type, in the look's own families: display for headlines
/// and figures, body for lines, mono for machine strings.
@immutable
class AlarmLayoutType {
  const AlarmLayoutType._(this._display, this._body, this._isMonoDisplay);

  factory AlarmLayoutType.of(BuildContext context) {
    final type = AlarmStyleScope.of(context).ringing.type;
    final display = type.word.fontFamily ?? AppTypography.fontDisplay;
    return AlarmLayoutType._(
      display,
      type.messageBody.fontFamily ?? AppTypography.fontBody,
      display == AppTypography.fontMono,
    );
  }

  final String _display;
  final String _body;
  final bool _isMonoDisplay;

  /// True when the look sets headlines in mono, about 0.6 em a letter.
  bool get isMonoDisplay => _isMonoDisplay;

  /// A headline or a figure at [size].
  TextStyle display(double size, Color color, {double height = 0.92}) =>
      TextStyle(
        fontFamily: _display,
        fontFamilyFallback: AppTypography.fontDisplayFallbacks,
        fontWeight: _isMonoDisplay ? FontWeight.w700 : FontWeight.w800,
        fontSize: size,
        height: height,
        letterSpacing: size * (_isMonoDisplay ? -0.05 : -0.035),
        wordSpacing: 0,
        color: color,
      );

  /// A sentence set in the display face at [size], lighter than a
  /// headline: a note, a step, a question.
  TextStyle say(double size, Color color, {double height = 1.16}) => TextStyle(
    fontFamily: _display,
    fontFamilyFallback: AppTypography.fontDisplayFallbacks,
    fontWeight: FontWeight.w700,
    fontSize: size,
    height: height,
    letterSpacing: size * (_isMonoDisplay ? -0.03 : -0.02),
    wordSpacing: 0,
    color: color,
  );

  /// A line of text at [size].
  TextStyle body(
    double size,
    Color color, {
    double height = 1.3,
    FontWeight weight = FontWeight.w600,
  }) => TextStyle(
    fontFamily: _body,
    fontFamilyFallback: AppTypography.fontBodyFallbacks,
    fontWeight: weight,
    fontSize: size,
    height: height,
    letterSpacing: 0,
    wordSpacing: 0,
    color: color,
  );

  /// A machine string at [size].
  TextStyle mono(double size, Color color, {double height = 1.3}) => TextStyle(
    fontFamily: AppTypography.fontMono,
    fontFamilyFallback: AppTypography.fontMonoFallbacks,
    fontWeight: FontWeight.w600,
    fontSize: size,
    height: height,
    letterSpacing: 0,
    wordSpacing: 0,
    color: color,
  );
}

/// A run of text laid out at one width, so it can be measured, placed and
/// drawn as measured.
class LaidText {
  LaidText(
    this.text,
    this.style, {
    required double width,
    this.maxLines,
    this.align = TextAlign.start,
  }) : _painter = TextPainter(
         text: TextSpan(text: text, style: style),
         textDirection: TextDirection.ltr,
         maxLines: maxLines,
         textAlign: align,
         ellipsis: maxLines == null ? null : '\u2026',
       )..layout(maxWidth: math.max(1, width)),
       width = math.max(1, width);

  final String text;
  final TextStyle style;
  final int? maxLines;
  final TextAlign align;
  final double width;
  final TextPainter _painter;

  double get height => _painter.height;

  /// The width the widest line takes.
  double get usedWidth => _painter.width;

  /// True when it needed more lines than it was allowed.
  bool get isCut => _painter.didExceedMaxLines;

  int get lineCount => _painter.computeLineMetrics().length;

  /// How far down the first line's baseline sits.
  double get firstBaseline =>
      _painter.computeDistanceToActualBaseline(TextBaseline.alphabetic);

  /// The box of each line, with the text's top left corner at [left], [top].
  List<Rect> lineRects(double left, double top) => [
    for (final m in _painter.computeLineMetrics())
      Rect.fromLTWH(
        left + m.left,
        top + m.baseline - m.ascent,
        m.width,
        m.ascent + m.descent,
      ),
  ];

  /// The same text in a box only as wide as its widest line, for a piece
  /// that sits beside another on one line.
  LaidText tight() => LaidText(
    text,
    style,
    width: usedWidth.ceilToDouble() + 1,
    maxLines: maxLines,
    align: align,
  );

  /// The text, drawn exactly as measured, at [left], [top].
  Widget at(double left, double top) => Positioned(
    left: left,
    top: top,
    width: width,
    child: widget(),
  );

  /// The text as a widget [width] wide.
  Widget widget() => SizedBox(
    width: width,
    child: Text(
      text,
      style: style,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      textAlign: align,
      textScaler: TextScaler.noScaling,
    ),
  );
}

/// True when every word of [text] in [style] fits [width] on its own, so no
/// line has to break inside a word.
bool wordsFit(String text, TextStyle style, double width) {
  for (final word in text.split(RegExp(r'\s+'))) {
    if (word.isEmpty) continue;
    final p = TextPainter(
      text: TextSpan(text: word, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    if (p.width > width + 0.5) return false;
  }
  return true;
}

/// The biggest size from [max] down to [min] at which [text] fits [width]
/// in at most [lines] lines and at most [height] tall, with no word broken.
/// Null when even [min] does not fit.
double? fitSize(
  String text,
  TextStyle Function(double size) styleAt, {
  required double width,
  required double max,
  required double min,
  int lines = 4,
  double height = double.infinity,
}) {
  for (var size = max.floorToDouble(); size >= min; size -= size > 40 ? 2 : 1) {
    final style = styleAt(size);
    if (!wordsFit(text, style, width)) continue;
    final laid = LaidText(text, style, width: width, maxLines: lines);
    if (laid.isCut || laid.height > height + 0.5) continue;
    return size;
  }
  return null;
}

/// The narrowest width at which [text] still takes the lines it takes at
/// [width], so a headline's lines come out about even.
double balancedWidth(String text, TextStyle style, double width) {
  final lines = LaidText(text, style, width: width).lineCount;
  if (lines < 2) return width;
  var lo = width * 0.5;
  var hi = width;
  for (var i = 0; i < 10; i++) {
    final mid = (lo + hi) / 2;
    final ok =
        wordsFit(text, style, mid) &&
        LaidText(text, style, width: mid).lineCount <= lines;
    if (ok) {
      hi = mid;
    } else {
      lo = mid;
    }
  }
  return math.min(width, hi + 1);
}

/// Where Crit's head and features fall in his 200 unit box, over a whole
/// loop of one [RingingStyle] and on its still frame, with his squash,
/// nudge, tilt and scale applied. A layout places things from these, so
/// nothing ever touches his open mouth while he moves.
@immutable
class FaceBounds {
  const FaceBounds._({
    required this.head,
    required this.browTop,
    required this.eyeBottom,
    required this.mouth,
    required this.top,
  });

  /// The bounds for [style], worked out once.
  factory FaceBounds.of(RingingStyle style) =>
      _cache[style] ??= _measure(style);

  static final Map<RingingStyle, FaceBounds> _cache = {};

  /// The head alone.
  final Rect head;

  /// The highest a brow goes, or the top of the head with none.
  final double browTop;

  /// The lowest an eye goes.
  final double eyeBottom;

  /// Every place the mouth reaches, its pen included.
  final Rect mouth;

  /// The highest anything of his goes: head, brows and the marks drawn
  /// with his features, such as pop lines.
  final double top;

  /// The room a layout keeps clear around his open mouth, in points.
  static const double mouthGap = 8;

  /// How far above his box the highest of him goes, for a head [size]
  /// points across. Negative is above the box. With [withProps] false it
  /// leaves out the marks drawn with his features, for a face drawn with
  /// `showsProps: false`.
  double topAt(double size, {bool withProps = true}) =>
      math.min(withProps ? top : browTop, head.top) * size / 200;

  /// The lowest of him for a head [size] points across: his head, or his
  /// open mouth with [mouthGap] under it, whichever is lower.
  double bottomAt(double size) => math.max(
    head.bottom * size / 200,
    mouth.bottom * size / 200 + mouthGap,
  );

  /// Half the widest his head gets, from the middle of his box.
  double halfWidthAt(double size) =>
      math.max(100 - head.left, head.right - 100) * size / 200;

  /// Everything of him from [topAt] to [bottomAt].
  double tallAt(double size, {bool withProps = true}) =>
      bottomAt(size) - topAt(size, withProps: withProps);

  // A cached measurement, so a factory constructor would hide the cost.
  // ignore: prefer_constructors_over_static_methods
  static FaceBounds _measure(RingingStyle style) {
    Rect? head;
    Rect? mouth;
    var browTop = double.infinity;
    var eyeBottom = -double.infinity;
    var top = double.infinity;
    const samples = 48;
    for (var i = 0; i <= samples; i++) {
      final t = i == samples ? style.stillT : i / samples;
      final f = ringingFrameFor(style, t);
      final face = f.face;
      const mid = Offset(100, 100);
      final squash = Offset(face.head.squashX, face.head.squashY);
      final turn = f.tilt + face.tilt;
      final scale = f.scale;
      final nudge = f.nudge + face.nudge;
      final cos = math.cos(turn);
      final sin = math.sin(turn);
      Offset place(Offset p) {
        final q = Offset(
          (p.dx - mid.dx) * squash.dx,
          (p.dy - mid.dy) * squash.dy,
        );
        final s = q * scale;
        return mid +
            Offset(s.dx * cos - s.dy * sin, s.dx * sin + s.dy * cos) +
            nudge;
      }

      Rect around(Iterable<Offset> points, double pad) {
        final placed = points.map(place).toList();
        var r = Rect.fromPoints(placed.first, placed.first);
        for (final p in placed) {
          r = r.expandToInclude(Rect.fromPoints(p, p));
        }
        return r.inflate(pad);
      }

      final h = around(const [
        Offset(12, 12),
        Offset(188, 12),
        Offset(188, 188),
        Offset(12, 188),
      ], face.head.strokeWidth / 2);
      head = head == null ? h : head.expandToInclude(h);
      final m = around(face.mouth.points, face.mouth.width / 2);
      mouth = mouth == null ? m : mouth.expandToInclude(m);
      top = math.min(top, h.top);
      for (final prop in face.props) {
        if (prop.alpha <= 0.05) continue;
        top = math.min(top, around([prop.at], 18 * prop.scale).top);
      }
      for (final brow in [face.leftBrow, face.rightBrow]) {
        if (brow.alpha <= 0.05) continue;
        browTop = math.min(browTop, around(brow.points, brow.width / 2).top);
      }
      for (final eye in [face.leftEye, face.rightEye]) {
        final r = math.max(eye.ball, eye.pupilRadius);
        final e = around([
          eye.centre + Offset(0, r * eye.ballSquash),
          eye.centre - Offset(0, r * eye.ballSquash),
        ], eye.ballWidth / 2);
        eyeBottom = math.max(eyeBottom, e.bottom);
        if (browTop == double.infinity) browTop = math.min(browTop, e.top);
      }
    }
    return FaceBounds._(
      head: head!,
      browTop: browTop.isFinite ? browTop : head.top,
      eyeBottom: eyeBottom,
      mouth: mouth!,
      top: math.min(top, browTop),
    );
  }
}

/// The ringing face drawn into a layout: [head] is the 200 unit box he
/// lives in, and his extras spill past it on every side.
///
/// It reads the layout's clock: [t] in seconds, or null for his still
/// frame. [showsFx] picks which extras are drawn, so sweat and sound waves
/// never print over type.
class LayoutFace extends StatelessWidget {
  const LayoutFace({
    required this.style,
    required this.head,
    required this.t,
    required this.outline,
    this.showsFx = _onHeadOnly,
    this.showsProps = true,
    super.key,
  });

  final RingingStyle style;
  final double head;
  final double? t;
  final Color outline;
  final bool Function(RingFx fx) showsFx;

  /// False leaves out the marks drawn with his features, such as pop
  /// lines, for a layout that clips him close above the brows.
  final bool showsProps;

  static bool _onHeadOnly(RingFx fx) => fx.onHead;

  /// Every extra he has.
  static bool all(RingFx fx) => true;

  /// None of them.
  static bool none(RingFx fx) => false;

  static const double _stageScale = RingingFacePainter.stageUnits / 200;

  @override
  Widget build(BuildContext context) {
    final time = t;
    final at = time == null
        ? style.stillT
        : (time * 1000 / style.period.inMilliseconds) % 1;
    final frame = ringingFrameFor(style, at);
    final f = frame.face;
    final shown = RingingFrame(
      face: showsProps
          ? f
          : FaceShape(
              leftEye: f.leftEye,
              rightEye: f.rightEye,
              mouth: f.mouth,
              leftBrow: f.leftBrow,
              rightBrow: f.rightBrow,
              head: f.head,
              tilt: f.tilt,
              nudge: f.nudge,
            ),
      tilt: frame.tilt,
      nudge: frame.nudge,
      scale: frame.scale,
      spin: frame.spin,
      fx: [
        for (final fx in frame.fx)
          if (showsFx(fx)) fx,
      ],
    );
    final stage = head * _stageScale;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: head,
        child: OverflowBox(
          maxWidth: stage,
          maxHeight: stage,
          child: RepaintBoundary(
            child: CustomPaint(
              size: Size.square(stage),
              painter: RingingFacePainter(
                frame: shown,
                fillColor: AppColors.light.faceFill,
                strokeColor: outline,
                inkColor: AppColors.light.faceInk,
                accentColor: AppColors.light.crit,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A loop of [period] seconds at [t], 0 to 1, or 0 when still.
double layoutLoop(double? t, double period) => t == null ? 0 : loopT(t, period);

/// Finds the first plan that fits.
///
/// It tries the system text size with nothing dropped, then with each slot
/// in [dropOrder] gone in turn. Only when every one has gone does it try a
/// smaller text size, down to the default, so bigger text costs facts
/// before it costs size. [attempt] answers null when its plan does not fit.
/// With force set it must answer a plan whatever fits, for the last try.
T solveLayout<T extends Object>({
  required double textScale,
  required List<String> dropOrder,
  required T? Function(Set<String> dropped, double textScale, {bool force})
  attempt,
}) {
  final scales = <double>[
    textScale,
    for (final s in const [1.6, 1.3, 1.15, 1.0])
      if (s < textScale - 0.01) s,
  ];
  for (final ts in scales) {
    final dropped = <String>{};
    for (var k = 0; k <= dropOrder.length; k++) {
      if (k > 0) dropped.add(dropOrder[k - 1]);
      final plan = attempt(dropped, ts);
      if (plan != null) return plan;
    }
  }
  return attempt(dropOrder.toSet(), 1, force: true)!;
}

/// One fact laid out as its figure over its caption, at one width.
class LaidFact {
  LaidFact._(this.figure, this.caption, this.gap);

  /// [fact] with its figure in [figureStyle] on one line and its caption
  /// in [captionStyle] under it, wrapped to even lines. [align] lines both
  /// up on the left or the right of [width].
  factory LaidFact.lay(
    AlarmFact fact,
    TextStyle figureStyle,
    TextStyle captionStyle, {
    required double width,
    TextAlign align = TextAlign.start,
    double gap = 5,
  }) {
    final figure = LaidText(
      fact.figure,
      figureStyle,
      width: width,
      maxLines: 1,
      align: align,
    );
    final cap = fact.caption;
    final caption = cap.isEmpty
        ? null
        : LaidText(
            cap,
            captionStyle,
            width: width,
            align: align,
          );
    return LaidFact._(figure, caption, gap);
  }

  final LaidText figure;
  final LaidText? caption;
  final double gap;

  double get height =>
      figure.height + (caption == null ? 0 : gap + caption!.height);

  /// True when the figure fits its width on one line and no word of the
  /// caption has to break.
  bool get fits =>
      !figure.isCut &&
      _oneLineWidth(figure.text, figure.style) <= figure.width + 0.5 &&
      (caption == null ||
          wordsFit(caption!.text, caption!.style, caption!.width));

  /// The pieces with the fact's top left corner at [left], [top].
  List<Widget> at(double left, double top) => [
    figure.at(left, top),
    if (caption case final LaidText c) c.at(left, top + figure.height + gap),
  ];
}

double _oneLineWidth(String text, TextStyle style) =>
    LaidText(text, style, width: 100000, maxLines: 1).usedWidth;

double _longestWord(String text, TextStyle style) {
  var m = 0.0;
  for (final word in text.split(RegExp(r'\s+'))) {
    if (word.isEmpty) continue;
    m = math.max(m, _oneLineWidth(word, style));
  }
  return m;
}

/// One or two facts side by side on one line, the first against the left
/// and the second against the right, both resting on the same baseline of
/// their captions.
class FactRow {
  FactRow._(this.facts, this.lefts, this.height);

  final List<LaidFact> facts;

  /// Where each fact starts, from the row's left.
  final List<double> lefts;

  final double height;

  /// The figure sizes the row settled on, in order.
  List<double> get sizes => [
    for (final f in facts) f.figure.style.fontSize ?? 0,
  ];

  /// The row with its top left corner at [left], [top]. Each fact sits on
  /// the row's bottom.
  List<Widget> at(double left, double top) => [
    for (var i = 0; i < facts.length; i++)
      ...facts[i].at(left + lefts[i], top + height - facts[i].height),
  ];
}

/// Lays [list] (one or two facts) in a row [width] wide. Each figure starts
/// at its size in [sizes] and the row shrinks them all together, a step at
/// a time, until they share the width. Null when even the last step does
/// not fit, or a figure would go under [minSize].
FactRow? layFactRow(
  List<AlarmFact> list, {
  required double width,
  required List<double> sizes,
  required TextStyle Function(double size) figureAt,
  required TextStyle captionStyle,
  double gap = 14,
  double captionGap = 5,
  double minSize = 16,
}) {
  if (list.isEmpty) return null;
  final n = list.length;
  var scale = 1.0;
  for (var step = 0; step < 12; step++, scale *= 0.93) {
    final ss = [for (final s in sizes) s * scale];
    if (ss.any((s) => s < minSize)) return null;
    final figW = [
      for (var i = 0; i < n; i++)
        _oneLineWidth(list[i].figure, figureAt(ss[i])).ceilToDouble() + 1,
    ];
    final mins = [
      for (var i = 0; i < n; i++)
        math.max(figW[i], _longestWord(list[i].caption, captionStyle) + 1),
    ];
    final fulls = [
      for (var i = 0; i < n; i++)
        math.max(
          figW[i],
          list[i].caption.isEmpty
              ? 0.0
              : _oneLineWidth(list[i].caption, captionStyle) + 1,
        ),
    ];
    final room = width - gap * (n - 1);
    final minSum = mins.fold<double>(0, (a, b) => a + b);
    if (minSum > room + 0.5) continue;
    final widths = [...fulls];
    var sum = widths.fold<double>(0, (a, b) => a + b);
    for (var pass = 0; pass < 6 && sum > room + 0.1; pass++) {
      final over = sum - room;
      final give = [for (var i = 0; i < n; i++) widths[i] - mins[i]];
      final giveSum = give.fold<double>(0, (a, b) => a + b);
      if (giveSum <= 0) break;
      for (var i = 0; i < n; i++) {
        widths[i] -= over * give[i] / giveSum;
      }
      sum = widths.fold<double>(0, (a, b) => a + b);
    }
    final facts = <LaidFact>[];
    for (var i = 0; i < n; i++) {
      final align = i == n - 1 && n > 1 ? TextAlign.end : TextAlign.start;
      final cap = list[i].caption;
      final capW = cap.isEmpty
          ? widths[i]
          : balancedWidth(cap, captionStyle, widths[i]);
      final f = LaidFact.lay(
        AlarmFact(figure: list[i].figure, caption: cap, line: list[i].line),
        figureAt(ss[i]),
        captionStyle,
        width: math.max(widths[i], capW),
        align: align,
        gap: captionGap,
      );
      facts.add(f);
    }
    final lefts = [
      for (var i = 0; i < n; i++)
        i == n - 1 && n > 1 ? width - facts[i].figure.width : 0.0,
    ];
    final height = facts.fold<double>(0, (a, f) => math.max(a, f.height));
    return FactRow._(facts, lefts, height);
  }
  return null;
}

/// The first of [list] whose contrast against every colour in [from] is at
/// least [min], or null.
Color? firstStandingOff(
  List<Color> list,
  List<Color> from,
  double min,
) {
  for (final c in list) {
    if (from.every((q) => AlarmLayoutPalette.contrastOf(c, q) >= min)) {
      return c;
    }
  }
  return null;
}

/// The colour [k] of the way from [a] to [b].
Color mixColor(Color a, Color b, double k) => Color.lerp(a, b, k)!;
