import 'dart:async';
import 'dart:math' as math;

import 'package:critalarm/design/design.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_facts.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_kit.dart';
import 'package:critalarm/gen/locale_keys.g.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

// Illustration colours from the design: the zip tape when no colour of
// the look stands off the coat, the lining and his yellow, and his yellow
// for the pull tab.
const Color _tapeRed = Color(0xFFF5473A);
const Color _yellow = Color(0xFFFFC93C);

/// Unzip. The screen is a coat and Crit is the slider of its zip: the
/// words stand in the opening above him, a fact sits in each pocket either
/// side of the closed zip, and dragging him down, or tapping him, opens
/// the coat on everything the sender gave.
///
/// He is stuck and he yanks: yank, yank, stuck. Let go of him and he runs
/// the rest of the way.
class ZipLayout extends StatefulWidget {
  const ZipLayout({
    required this.facts,
    required this.box,
    this.isOpen = false,
    super.key,
  });

  final AlarmLayoutFacts facts;
  final AlarmStageBox box;

  /// Starts with the coat open.
  final bool isOpen;

  @override
  State<ZipLayout> createState() => _ZipLayoutState();
}

class _ZipLayoutState extends State<ZipLayout>
    with SingleTickerProviderStateMixin {
  static const _dropOrder = ['right', 'left', 'bad'];

  late final AnimationController _open = AnimationController(
    vsync: this,
    duration: AppDurations.base,
    value: widget.isOpen ? 1 : 0,
  );

  double? _dragFrom;
  bool _isHeld = false;

  @override
  void didUpdateWidget(ZipLayout old) {
    super.didUpdateWidget(old);
    if (old.isOpen != widget.isOpen) _open.value = widget.isOpen ? 1 : 0;
  }

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  void _go(double to) {
    if (context.reduceMotion) {
      _open.value = to;
    } else {
      unawaited(_open.animateTo(to, curve: AppCurves.easeOut));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final type = AlarmLayoutType.of(context);
    final box = widget.box;
    final plan = solveLayout<_ZipPlan>(
      textScale: box.textScale,
      dropOrder: _dropOrder,
      attempt: (dropped, ts, {force = false}) =>
          _plan(colors, type, dropped, ts, force: force),
    );
    final s = plan.scene;
    return AnimatedBuilder(
      animation: _open,
      builder: (context, _) => AlarmLayoutClock(
        builder: (context, t) {
          final e = _open.value;
          final isOpen = e > 0.5;
          final b = t == null ? 0.0 : layoutLoop(t, 0.95);
          final pull = t == null || _isHeld || e > 0 ? 0.0 : _pullAt(b);
          final shake = t != null && !_isHeld && b > 0.12 && b < 0.6 && e == 0
              ? math.sin(t * 60)
              : 0.0;
          final v = s.yc + (s.yo - s.yc) * e;
          final at = v + pull * (box.isShort ? 8 : 12) * (1 - e * 0.6);
          final grab = s.size * 0.88;
          final grabTop = (isOpen ? s.yo : s.yc) - grab / 2;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _CoatPainter(s, at: at, open: e, shake: shake),
                ),
              ),
              Positioned(
                left: s.width / 2 - s.size / 2,
                top: at - s.size / 2,
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.translationValues(shake * 1.8, 0, 0)
                    ..scaleByDouble(1 - pull * 0.05, 1 + pull * 0.08, 1, 1),
                  child: LayoutFace(
                    style: widget.facts.faceStyle,
                    head: s.size,
                    t: t,
                    outline: plan.outline,
                    showsProps: false,
                  ),
                ),
              ),
              if (isOpen) ...plan.inside else ...plan.words,
              Positioned(
                left: s.width / 2 - grab / 2,
                top: grabTop,
                width: grab,
                height: math.min(grab, s.coatBottom - 4 - grabTop),
                child: Semantics(
                  button: true,
                  expanded: isOpen,
                  label: LocaleKeys.critical_alarm_read_message_button.tr(),
                  onTap: () => _go(isOpen ? 0 : 1),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTap: () => _go(_open.value > 0.5 ? 0 : 1),
                    onVerticalDragStart: (_) {
                      _dragFrom = _open.value;
                      setState(() => _isHeld = true);
                    },
                    onVerticalDragUpdate: (d) {
                      _open.value = (_open.value + d.delta.dy / (s.yo - s.yc))
                          .clamp(0.0, 1.0);
                    },
                    onVerticalDragEnd: (_) {
                      final from = _dragFrom ?? 0;
                      setState(() => _isHeld = false);
                      _go(_open.value > (from > 0.5 ? 0.75 : 0.25) ? 1 : 0);
                    },
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// How far he yanks at [b] of his loop, 0 to 1.
  static double _pullAt(double b) => b < 0.12
      ? b / 0.12
      : b < 0.34
      ? 1 - 0.35 * (b - 0.12) / 0.22
      : b < 0.44
      ? 0.65 + 0.35 * (b - 0.34) / 0.1
      : b < 0.8
      ? 1 - (b - 0.44) / 0.36
      : 0;

  _ZipPlan? _plan(
    AppColors c,
    AlarmLayoutType type,
    Set<String> dropped,
    double ts, {
    required bool force,
  }) {
    final facts = widget.facts;
    final box = widget.box;
    final w = box.width;
    final h = box.height - 12;
    final s = box.isShort;
    final tight = s && ts > 1.1;
    final palette = AlarmLayoutPalette.of(c);
    bool far(Color a, Color b) => AlarmLayoutPalette.contrastOf(a, b) >= 1.4;
    final cloth = palette.strong;
    final onCloth = palette.onStrong;
    final (skin, ink) = far(c.surface, cloth)
        ? (c.surface, c.ink)
        : far(c.canvas, cloth)
        ? (c.canvas, c.onCanvas)
        : (c.panel, c.onPanel);
    final tape = [c.canvas, c.faceStroke, _tapeRed, c.canvasAlt].firstWhere(
      (x) => far(x, cloth) && far(x, skin) && far(x, _yellow),
      orElse: () => far(c.canvas, cloth) ? c.canvas : _tapeRed,
    );

    final bounds = FaceBounds.of(facts.faceStyle);
    final size = math
        .max(s ? 122.0 : 0.0, tight ? 160.0 : (s ? 175.0 : 235.0))
        .roundToDouble();
    final up = math.max(
      size * 0.48,
      size / 2 - bounds.topAt(size, withProps: false),
    );
    final down = math.max(
      size * 0.48,
      math.max(
        bounds.bottomAt(size) - size / 2,
        facts.faceStyle == RingingStyle.eyesPop ? size * 0.58 : 0,
      ),
    );

    // Slots, in order, each taking a fact once.
    final pick = AlarmSlotPicker(facts);
    final badKind = dropped.contains('bad')
        ? null
        : pick.take([
            AlarmFactKind.measure,
            if (!facts.noteRepeatsShown) AlarmFactKind.note,
            AlarmFactKind.ringing,
            AlarmFactKind.joined,
          ]);
    final leftKind = dropped.contains('left')
        ? null
        : pick.take(const [
            AlarmFactKind.since,
            AlarmFactKind.ringing,
            AlarmFactKind.lastGood,
            AlarmFactKind.joined,
            AlarmFactKind.lastAlarm,
          ]);
    final rightKind = dropped.contains('right')
        ? null
        : pick.take([
            if (!facts.noteIsMessage && !facts.noteRepeatsShown)
              AlarmFactKind.note,
            AlarmFactKind.lastGood,
            AlarmFactKind.lastAlarm,
            AlarmFactKind.joined,
            AlarmFactKind.ringing,
          ]);

    // The pockets: one fact each side of the closed zip.
    final pocketW = w / 2 - 18 - 33;
    final captionStyle = type.body(15 * ts, onCloth, height: 1.25);
    ({double height, List<Widget> Function(double top) at})? pocket(
      AlarmFactKind kind, {
      required bool right,
      required bool minor,
    }) {
      final f = facts.factOf(kind)!;
      final align = right ? TextAlign.end : TextAlign.start;
      double leftFor(double used) => right ? w - 18 - used : 18;
      if (kind == AlarmFactKind.note) {
        final style = facts.noteIsCode ? type.mono(15 * ts, onCloth) : null;
        LaidText? text;
        if (style != null) {
          text = LaidText(
            f.line,
            style,
            width: pocketW,
            maxLines: 3,
            align: align,
          );
        } else {
          TextStyle sayAt(double px) => type.say(px, onCloth, height: 1.05);
          final px = fitSize(
            f.line,
            sayAt,
            width: pocketW,
            max: s ? 21 : 24,
            min: 17,
            lines: 3,
          );
          if (px == null) return null;
          text = LaidText(
            f.line,
            sayAt(px),
            width: balancedWidth(f.line, sayAt(px), pocketW),
            maxLines: 3,
            align: align,
          );
        }
        if (text.isCut || !wordsFit(f.line, text.style, pocketW)) return null;
        final laid = text;
        return (
          height: laid.height,
          at: (y) => [laid.at(leftFor(laid.width), y)],
        );
      }
      // Never smaller than its own caption.
      final max = math.max(
        minor ? (s ? 18.0 : 21.0) : (s ? 27.0 : 34.0),
        15 * ts * 1.15,
      );
      final min = minor ? 15.0 : 19.0;
      for (var px = max; px >= min; px -= 1) {
        final probe = LaidFact.lay(
          f,
          type
              .display(px, onCloth, height: 0.95)
              .copyWith(
                letterSpacing: -0.04 * px,
                fontWeight: minor ? FontWeight.w700 : null,
              ),
          captionStyle,
          width: pocketW,
          align: align,
          gap: 3,
        );
        if (!probe.fits) continue;
        final laid = probe;
        return (
          height: laid.height,
          at: (y) => laid.at(leftFor(pocketW), y),
        );
      }
      return null;
    }

    final left = leftKind == null
        ? null
        : pocket(leftKind, right: false, minor: false);
    final right = rightKind == null
        ? null
        : pocket(rightKind, right: true, minor: left != null);
    if ((leftKind != null && left == null) ||
        (rightKind != null && right == null)) {
      if (!force) return null;
    }
    final lowH = math.max(left?.height ?? 0.0, right?.height ?? 0.0);
    final floor = h - (tight ? 10 : 16);
    final yc =
        (lowH > 0 ? floor - lowH - (tight ? 4 : (s ? 9 : 16)) : floor - 26) -
        down;
    final headTop = yc - up;

    // Half the width of the opening at height y, with the slider at yc.
    double half(double y) => y >= yc
        ? 0
        : w * 0.62 * math.pow(1 - math.pow(math.max(0, y) / yc, 3), 0.8);

    // The rows in the opening, each as wide as the opening lets it be.
    final whereText = !tight && facts.where.length < 40
        ? facts.where
        : facts.whereShort;
    final whereStyle = type.mono(16 * ts, ink, height: 1.25);
    final badFact = badKind == null ? null : facts.factOf(badKind);
    final isNumber = badKind == AlarmFactKind.measure;
    final badLine = badFact == null || isNumber ? null : badFact.line;
    final badStyle = badKind == AlarmFactKind.note && facts.noteIsCode
        ? type.mono(15 * ts, ink)
        : type.say(21 * math.min(ts, 1.15), ink, height: 1.12);
    final capStyle = type.body(15 * ts, ink, height: 1.25);
    final top = box.safeTop + (s ? 2 : 8);

    List<({String text, TextStyle style, double gap, int lines})> rowsAt(
      double px,
      List<double> extra,
    ) => [
      (
        text: facts.what,
        style: type.display(px, ink, height: 0.9),
        gap: 0 + extra[0],
        lines: 4,
      ),
      (
        text: whereText,
        style: whereStyle,
        gap: (tight ? 4 : 7).toDouble(),
        lines: 3,
      ),
      if (isNumber) ...[
        (
          text: badFact!.figure,
          style: type
              .display(
                math.max(26, math.min(px * 0.84, s ? 44 : 62)).toDouble(),
                ink,
                height: 0.9,
              )
              .copyWith(letterSpacing: -0.05 * px),
          gap: (tight ? 8 : 16) + extra[1],
          lines: 1,
        ),
        (text: badFact.caption, style: capStyle, gap: 4.0, lines: 2),
      ] else if (badLine != null)
        (
          text: badLine,
          style: badStyle,
          gap: (tight ? 8 : 16) + extra[1],
          lines: 4,
        ),
    ];

    ({List<Widget> words, double end})? place(double px, List<double> extra) {
      var y = top;
      final out = <Widget>[];
      for (final r in rowsAt(px, extra)) {
        y += r.gap;
        var rw = w - 36;
        LaidText laid() => LaidText(
          r.text,
          r.style,
          width: rw,
          maxLines: r.lines,
          align: TextAlign.center,
        );
        var text = laid();
        for (var i = 0; i < 5; i++) {
          final need = 2 * half(y + text.height - 3) - 52;
          if (need >= rw - 0.5) break;
          rw = math.min(rw, math.max(60, need));
          text = laid();
        }
        if (rw < 80 || text.isCut || !wordsFit(r.text, r.style, rw)) {
          return null;
        }
        if (r.lines > 1) {
          rw = balancedWidth(r.text, r.style, rw);
          text = laid();
        }
        out.add(text.at((w - rw) / 2, y));
        y += text.height;
      }
      if (y > headTop - (tight ? 2 : (s ? 7 : 12))) return null;
      return (words: out, end: y);
    }

    double? px;
    List<Widget>? rows;
    var extra = [0.0, 0.0];
    final lowest = 24.0 * math.min(1.1, ts);
    for (
      var q = s ? 62.0 : (type.isMonoDisplay ? 70.0 : 92.0);
      q >= lowest;
      q -= 1
    ) {
      rows = place(q, extra)?.words;
      if (rows != null) {
        px = q;
        break;
      }
    }
    if (px == null || rows == null) {
      if (!force) return null;
      px = lowest;
      rows = place(px, extra)?.words ?? const [];
    } else {
      // Spare room goes over the headline and under the place.
      final end = place(px, extra)!.end;
      final slack = math.min(26, (headTop - 10 - end) / 3).toDouble();
      if (slack > 3) {
        extra = [slack * 0.5, if (isNumber || badLine != null) slack else 0];
        rows = place(px, extra)?.words ?? rows;
      }
    }

    final words = <Widget>[
      ...rows,
      if (left != null) ...left.at(floor - left.height),
      if (right != null) ...right.at(floor - right.height),
    ];

    final yo = h - math.max(size * 0.5, down) - 2;
    final inside = _inside(
      type,
      ink,
      ts,
      top: box.safeTop + (s ? 4 : 14),
      bottom: yo - up - 8,
    );

    return _ZipPlan(
      words: words,
      inside: inside,
      outline: AlarmLayoutPalette.contrastOf(skin, _yellow) < 1.3
          ? c.faceStroke
          : _yellow,
      scene: _Coat(
        width: w,
        coatBottom: h,
        cloth: cloth,
        onCloth: onCloth,
        skin: skin,
        tape: tape,
        size: size,
        yc: yc,
        yo: yo,
        isShort: s,
      ),
    );
  }

  /// Everything the sender gave, for the open coat: the headline, then
  /// each fact as one line, then the readings that led here when there is
  /// room.
  List<Widget> _inside(
    AlarmLayoutType type,
    Color ink,
    double ts, {
    required double top,
    required double bottom,
  }) {
    final facts = widget.facts;
    final box = widget.box;
    const x = 24.0;
    final tw = box.width - 2 * x;
    final room = bottom - top;
    TextStyle headAt(double px) => type.display(px, ink, height: 0.95);
    final headPx =
        fitSize(
          facts.what,
          headAt,
          width: tw,
          max: box.isShort ? 28 : 36,
          min: 22,
          lines: 3,
        ) ??
        22;
    final lines = <(String, bool)>[
      (facts.where, true),
      if (facts.note case final String n when !facts.noteRepeatsShown)
        (n, facts.noteIsCode),
      if (facts.measure case final AlarmFact f) (f.line, false),
      if (facts.since case final AlarmFact f) (f.line, false),
      if (facts.lastGood case final AlarmFact f) (f.line, false),
      if (facts.joined case final AlarmFact f) (f.line, false),
      (facts.ringing.line, false),
      if (facts.lastAlarm case final AlarmFact f) (f.line, false),
    ];
    // A short report is set larger, and a series is drawn in what is left.
    final gauge = facts.gauge;
    final wantsSeries = gauge != null && gauge.series.length > 3;
    for (var k = 1.5; k > 0.98; k -= 0.06) {
      final kk = math.max(1, k).toDouble();
      final gap = 11 * ts * kk * kk;
      final head = LaidText(
        facts.what,
        headAt(headPx),
        width: tw,
        maxLines: 3,
      );
      final out = <Widget>[head.at(x, top)];
      var y = top + head.height;
      var fits = true;
      for (final (text, code) in lines) {
        final laid = LaidText(
          text,
          code
              ? type.mono(13 * ts * kk, ink, height: 1.35)
              : type.body(16 * ts * kk, ink),
          width: tw,
          maxLines: 8,
        );
        // A line is never cut. One that does not fit is left out, and a
        // shorter one after it still gets its turn.
        if (laid.isCut || y + gap + laid.height > bottom) {
          fits = false;
          continue;
        }
        y += gap;
        out.add(laid.at(x, y));
        y += laid.height;
      }
      final limit = wantsSeries ? 0.66 : 0.84;
      if (k > 1.02 && (!fits || y - top > room * limit)) continue;
      final left = bottom - y - 24;
      if (fits && wantsSeries && left > 56) {
        out.add(
          Positioned(
            left: x,
            top: y + 16,
            width: tw,
            height: math.min(140, left),
            child: CustomPaint(painter: _SeriesPainter(gauge, ink)),
          ),
        );
      }
      return out;
    }
    return const [];
  }
}

class _ZipPlan {
  const _ZipPlan({
    required this.words,
    required this.inside,
    required this.outline,
    required this.scene,
  });

  /// The words with the coat closed, and the list with it open.
  final List<Widget> words;
  final List<Widget> inside;
  final Color outline;
  final _Coat scene;
}

@immutable
class _Coat {
  const _Coat({
    required this.width,
    required this.coatBottom,
    required this.cloth,
    required this.onCloth,
    required this.skin,
    required this.tape,
    required this.size,
    required this.yc,
    required this.yo,
    required this.isShort,
  });

  final double width;
  final double coatBottom;
  final Color cloth;
  final Color onCloth;
  final Color skin;
  final Color tape;

  /// His size, and where his middle sits closed and open.
  final double size;
  final double yc;
  final double yo;
  final bool isShort;

  /// Half the opening's width at [y] with the slider at [at], opening
  /// wider at the foot by [p].
  double half(double y, double at, double p) => y >= at
      ? 0
      : width * 0.62 * math.pow(1 - math.pow(math.max(0, y) / at, p), 0.8);
}

/// The coat, the opening with its tape and teeth down to him, the
/// stitching, the closed zip under him and the pull tab off his chin.
class _CoatPainter extends CustomPainter {
  const _CoatPainter(
    this.s, {
    required this.at,
    required this.open,
    required this.shake,
  });

  final _Coat s;
  final double at;
  final double open;
  final double shake;

  @override
  void paint(Canvas canvas, Size size) {
    final w = s.width;
    final h = s.coatBottom;
    final cx = w / 2;
    final p = 3 + 5 * open;
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(0, 0, w, h),
        bottomLeft: const Radius.circular(26),
        bottomRight: const Radius.circular(26),
      ),
      Paint()..color = s.cloth,
    );

    const n = 46;
    final edge = <Offset>[];
    for (var i = 0; i <= n; i++) {
      final y = at * (1 - math.pow(1 - i / n, 2.2));
      edge.add(Offset(s.half(y, at, p), y));
    }
    List<Offset> side(double d, [double o = 0]) => [
      for (final q in edge) Offset(cx + d * (q.dx + o), q.dy),
    ];
    final opening = Path()
      ..addPolygon([...side(-1), ...side(1).reversed], true);

    // Stitching a hand's width outside the tape, then straight down both
    // sides of the closed zip.
    final stitch = Paint()
      ..color = s.onCloth.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (final d in const [-1.0, 1.0]) {
      final pts = side(d, 22);
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (final q in pts.sublist(1, pts.length - 5)) {
        path.lineTo(q.dx, q.dy);
      }
      path
        ..quadraticBezierTo(
          cx + d * 22,
          at,
          cx + d * 22,
          math.min(h - 10, at + 40),
        )
        ..lineTo(cx + d * 22, h - 8);
      for (final m in path.computeMetrics()) {
        for (var k = 0.0; k < m.length; k += 16) {
          canvas.drawPath(m.extractPath(k, k + 9), stitch);
        }
      }
    }

    canvas
      ..drawPath(
        opening,
        Paint()
          ..color = s.tape
          ..style = PaintingStyle.stroke
          ..strokeWidth = 16,
      )
      ..drawPath(opening, Paint()..color = s.skin)
      ..drawRect(
        Rect.fromLTRB(cx - 8, at, cx + 8, h),
        Paint()..color = s.tape,
      );

    // Teeth: along both edges of the opening, and locked together below
    // him.
    final teeth = Path();
    for (final q in const [-1.0, 1.0]) {
      var run = q > 0 ? 6.0 : 13.0;
      for (var i = 1; i <= n; i++) {
        final a = edge[i - 1];
        final b = edge[i];
        final len = (b - a).distance;
        if (len == 0) continue;
        while (run < len) {
          final m = run / len;
          final x = a.dx + (b.dx - a.dx) * m;
          final y = a.dy + (b.dy - a.dy) * m;
          final tx = (b.dx - a.dx) / len;
          final ty = (b.dy - a.dy) / len;
          final nx = -ty;
          final ny = tx;
          final sg = nx > 0 ? -1 : 1;
          final ax = nx * sg;
          final ay = ny * sg;
          Offset pt(double u, double v) =>
              Offset(cx + q * (x + ax * u + tx * v), y + ay * u + ty * v);
          teeth.addPolygon([
            pt(-3, -3.5),
            pt(9, -3.5),
            pt(9, 3.5),
            pt(-3, 3.5),
          ], true);
          run += 14;
        }
        run -= len;
      }
    }
    var i = 0;
    for (var y = at + s.size * 0.3; y < h - 8; y += 8, i++) {
      teeth.addRect(Rect.fromLTWH(cx - (i.isOdd ? 4 : 6), y, 10, 6));
    }
    canvas.drawPath(teeth, Paint()..color = s.cloth);

    // The pull tab hangs from his chin and swings.
    final ty = at + s.size * 0.43;
    final sw = shake * 3;
    final th = math.max(0, math.min(s.size * 0.27, h - 12 - ty)).toDouble();
    if (th > 16) {
      final tab = Path()
        ..moveTo(cx - 9, ty)
        ..lineTo(cx - 9 + sw, ty + th - 9)
        ..arcToPoint(
          Offset(cx + 9 + sw, ty + th - 9),
          radius: const Radius.circular(9),
          clockwise: false,
        )
        ..lineTo(cx + 9, ty)
        ..close();
      canvas.drawPath(
        tab,
        Paint()
          ..color = _yellow
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8,
      );
    }
  }

  @override
  bool shouldRepaint(_CoatPainter old) =>
      old.at != at || old.open != open || old.shake != shake || old.s != s;
}

/// The readings that led here, with the limit as a dashed line and the
/// last reading as a dot.
class _SeriesPainter extends CustomPainter {
  const _SeriesPainter(this.g, this.ink);

  final AlarmGauge g;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 9.0;
    final values = [...g.series, ?g.limit];
    final lo = values.reduce(math.min);
    final hi = values.reduce(math.max);
    final span = hi - lo == 0 ? 1 : hi - lo;
    Offset at(int i, double v) => Offset(
      pad + (size.width - 2 * pad) * i / (g.series.length - 1),
      pad + (size.height - 2 * pad) * (1 - (v - lo) / span),
    );
    final line = Path();
    for (var i = 0; i < g.series.length; i++) {
      final p = at(i, g.series[i]);
      if (i == 0) {
        line.moveTo(p.dx, p.dy);
      } else {
        line.lineTo(p.dx, p.dy);
      }
    }
    final pen = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    if (g.limit case final double l) {
      final y = at(0, l).dy;
      final dash = Paint()
        ..color = ink.withValues(alpha: 0.6)
        ..strokeWidth = 2;
      for (var x = pad; x < size.width - pad; x += 12) {
        canvas.drawLine(
          Offset(x, y),
          Offset(math.min(x + 6, size.width - pad), y),
          dash,
        );
      }
    }
    canvas
      ..drawPath(line, pen)
      ..drawCircle(
        at(g.series.length - 1, g.series.last),
        7,
        Paint()..color = ink,
      );
  }

  @override
  bool shouldRepaint(_SeriesPainter old) => old.g != g || old.ink != ink;
}
