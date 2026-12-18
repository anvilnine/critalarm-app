import 'dart:math' as math;

import 'package:critalarm/design/design.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_facts.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_kit.dart';
import 'package:flutter/material.dart';

// Illustration colours from the design: the spark's red and yellow, its
// pale core where the block behind is close to his yellow, and his dark
// outline there.
const Color _sparkRed = Color(0xFFF5473A);
const Color _sparkYellow = Color(0xFFFFC93C);
const Color _sparkPale = Color(0xFFFFFBF5);
const Color _soot = Color(0xFF1A140F);

/// Fuse. One fuse snakes down the page from a spark at the top to Crit, the
/// bomb at the bottom, with the headline in its first bend and the facts
/// wrapped into the second. The fuse is always the same length, so it
/// counts nothing.
///
/// The spark spits and he jolts each time it does.
class FuseLayout extends StatelessWidget {
  const FuseLayout({required this.facts, required this.box, super.key});

  final AlarmLayoutFacts facts;
  final AlarmStageBox box;

  static const _dropOrder = ['note', 'since', 'value'];

  @override
  Widget build(BuildContext context) {
    final palette = AlarmLayoutPalette.of(context.appColors);
    final type = AlarmLayoutType.of(context);
    final plan = solveLayout<_FusePlan>(
      textScale: box.textScale,
      dropOrder: _dropOrder,
      attempt: (dropped, ts, {force = false}) =>
          _plan(palette, type, dropped, ts, force: force),
    );
    return AlarmLayoutClock(
      builder: (context, t) {
        final spit = t == null
            ? 0.0
            : math.pow(math.sin(t * 5.2).abs(), 3).toDouble();
        final x = t == null ? 0.0 : math.sin(t * 31) * 1.5 + spit * 2;
        final turn = t == null ? 0.0 : math.sin(t * 5.2) * 1.5;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(painter: _FieldPainter(plan.scene)),
              ),
            ),
            Positioned(
              left: plan.faceLeft,
              top: plan.faceTop,
              child: Transform(
                alignment: const Alignment(0, 0.92),
                transform: Matrix4.translationValues(x, spit * 3, 0)
                  ..rotateZ(turn * math.pi / 180)
                  ..scaleByDouble(1 + spit * 0.02, 1 - spit * 0.03, 1, 1),
                child: LayoutFace(
                  style: facts.faceStyle,
                  head: plan.faceSize,
                  t: t,
                  outline: plan.outline,
                  showsProps: false,
                ),
              ),
            ),
            Positioned.fill(
              child: CustomPaint(painter: _SparkPainter(plan.scene, t: t)),
            ),
            ...plan.words,
          ],
        );
      },
    );
  }

  _FusePlan? _plan(
    AlarmLayoutPalette palette,
    AlarmLayoutType type,
    Set<String> dropped,
    double ts, {
    required bool force,
  }) {
    final w = box.width;
    final s = box.isShort;
    final tight = s && ts > 1.1;
    final bot = box.height - 12;
    final safe = box.safeTop;
    final field = palette.strong;
    final ink = palette.onStrong;
    final yellowish =
        AlarmLayoutPalette.contrastOf(field, palette.faceFill) < 1.7;

    // The bomb, bottom right, whole.
    final bounds = FaceBounds.of(facts.faceStyle);
    final scream = facts.faceStyle == RingingStyle.scream;
    final size = tight
        ? 160.0
        : s
        ? (scream ? 204.0 : 194.0)
        : (scream ? 252.0 : 240.0);
    final half = math.max(
      size * 0.48,
      math.min(size * 0.55, bounds.halfWidthAt(size)),
    );
    final cx = w - 14 - half;
    final fTop = bot - 17 - math.max(size * 0.95, bounds.bottomAt(size));
    final faceTopAt = bounds.topAt(size, withProps: false);
    final head = fTop + math.min(size * 0.06, faceTopAt);
    final crown =
        fTop +
        math.max(size * 0.1, math.min(size * 0.16, faceTopAt + size * 0.06));

    // The fuse. Everything in it comes from the phone, nothing from the
    // alarm.
    const sx = 38.0;
    final sy = safe + (s ? 20 : 26);
    const x0 = 23.0;
    final mid = safe + (tight ? 146 : (s ? 142 : 222));
    final r = s ? 46.0 : 70.0;
    final x1 = w - 23;
    final fall = math.min(90, (crown - mid) * 0.45).toDouble();
    final cr = crown - mid - fall;
    final fuse = Path()
      ..moveTo(sx, sy + 8)
      ..cubicTo(sx - 4, sy + 40, x0, sy + 46, x0, sy + 84)
      ..lineTo(x0, mid - r)
      ..cubicTo(x0, mid - r * 0.35, x0 + r * 0.35, mid, x0 + r, mid)
      ..cubicTo(w * 0.42, mid, w * 0.52, mid - 14, w * 0.68, mid - 8)
      ..cubicTo(x1 - 16, mid - 2, x1, mid + fall * 0.4, x1, mid + fall)
      ..cubicTo(
        x1,
        mid + fall + cr * 0.7,
        cx + 8,
        crown - math.min(46, (crown - mid) * 0.4),
        cx,
        crown,
      );
    final pts = <Offset>[];
    for (final m in fuse.computeMetrics()) {
      for (var i = 0; i < 180; i++) {
        final at = m.getTangentForOffset(m.length * i / 179);
        if (at != null) pts.add(at.position);
      }
    }
    double leftOf(double a, double b) {
      var x = 0.0;
      for (final p in pts) {
        if (p.dx < w * 0.45 && p.dy > a - 2 && p.dy < b + 2 && p.dy < mid - 3) {
          x = math.max(x, p.dx);
        }
      }
      return x;
    }

    // First bend: the headline, then the place tucked into the curve.
    const lead = 60.0;
    final top = safe + (s ? 4 : 12);
    final where = LaidText(
      facts.whereShort,
      type.mono(16 * ts, ink, height: 1.25),
      width: w - 24 - lead - 22,
    );
    final bend = mid - 12 - (s ? 8 : 14);
    final whatW = w - 20 - lead;
    TextStyle whatAt(double px) => type.display(px, ink);
    final whatRoom = math.max(20, bend - top - where.height - 6).toDouble();
    var whatSize = fitSize(
      facts.what,
      whatAt,
      width: whatW,
      max: s ? 58 : (type.isMonoDisplay ? 60 : 80),
      min: 21,
      height: whatRoom,
    );
    if (whatSize == null) {
      if (!force) return null;
      whatSize = 21;
    }
    // A short headline keeps to two lines.
    if (facts.what.length < 22 &&
        LaidText(facts.what, whatAt(whatSize), width: whatW).lineCount > 2) {
      whatSize =
          fitSize(
            facts.what,
            whatAt,
            width: whatW,
            max: whatSize,
            min: 21,
            lines: 2,
            height: whatRoom,
          ) ??
          whatSize;
    }
    final what = LaidText(
      facts.what,
      whatAt(whatSize),
      width: balancedWidth(facts.what, whatAt(whatSize), whatW),
      maxLines: 4,
    );
    final used = what.height + 6 + where.height;
    final off = math.max(0, (bend - top - used) * 0.4).toDouble();
    final whatTop = top + off;
    final wt = whatTop + what.height + 6;
    if (wt + where.height > mid - 14 && !force) return null;
    final whereLeft = math.max(lead, leftOf(wt, wt + where.height) + 16);

    // Second bend: each fact is as wide as the curve and his head leave it.
    final pick = AlarmSlotPicker(facts);
    final heroKind = dropped.contains('value')
        ? null
        : pick.take(const [
            AlarmFactKind.measure,
            AlarmFactKind.lastGood,
            AlarmFactKind.lastAlarm,
          ]);
    final runKind = dropped.contains('since')
        ? null
        : pick.take(const [
            AlarmFactKind.since,
            AlarmFactKind.ringing,
            AlarmFactKind.lastGood,
            AlarmFactKind.lastAlarm,
          ]);
    final noteKind = dropped.contains('note')
        ? null
        : pick.take([if (!facts.noteRepeatsShown) AlarmFactKind.note]);
    final hard = heroKind == AlarmFactKind.measure;

    const xs = 22.0;
    final y0 = mid + (s ? 16 : 24);
    final rim = head - 10;
    final wide = w - xs - (s ? 56 : 66);
    final thin = cx - half - 12 - xs;
    final floor = bot - (s ? 12 : 20);
    final captionStyle = type.body(16 * ts, ink, height: 1.2);

    // A row laid out at one width, or null when it does not fit there.
    final rows = <_Row? Function(double width)>[];
    void number(AlarmFactKind kind, {required bool first}) {
      final f = facts.factOf(kind)!;
      final ringing = kind == AlarmFactKind.ringing;
      // Never smaller than its own caption.
      final max = math.max(
        math.min(
          whatSize! * 0.9,
          ringing
              ? 30.0
              : first
              ? (tight ? 42.0 : (s ? 48.0 : 68.0))
              : (tight ? 26.0 : (s ? 28.0 : 38.0)),
        ),
        16 * ts * 1.2,
      );
      final min = first && !ringing ? 26.0 : 19.0;
      rows.add((width) {
        for (var px = max.floorToDouble(); px >= min; px -= 1) {
          final fact = LaidFact.lay(
            f,
            type
                .display(px, ink, height: first ? 0.86 : 0.92)
                .copyWith(letterSpacing: -(first ? 0.055 : 0.045) * px),
            captionStyle,
            width: width,
          );
          if (fact.fits) return _Row(fact: fact);
        }
        // A figure too long for the gap beside his head is said as one
        // wrapped line instead.
        if (first || !wordsFit(f.line, captionStyle, width)) return null;
        final text = LaidText(
          f.line,
          captionStyle,
          width: balancedWidth(f.line, captionStyle, width),
          maxLines: 3,
        );
        return text.isCut ? null : _Row(text: text);
      });
    }

    void note({required bool big}) {
      if (noteKind == null) return;
      final line = facts.factOf(noteKind)!.line;
      final style = facts.noteIsCode
          ? type.mono(15 * ts, ink)
          : big
          ? type.say(26 * math.min(ts, 1.15), ink, height: 1.1)
          : type.body(17 * ts, ink, height: 1.26);
      rows.add((width) {
        if (!wordsFit(line, style, width)) return null;
        final text = LaidText(
          line,
          style,
          width: balancedWidth(line, style, width),
          maxLines: 4,
        );
        return text.isCut ? null : _Row(text: text);
      });
    }

    if (hard) {
      number(heroKind!, first: true);
      if (runKind != null) number(runKind, first: false);
      note(big: false);
    } else {
      note(big: !facts.noteIsCode);
      if (runKind != null) number(runKind, first: false);
      if (heroKind != null) number(heroKind, first: false);
    }

    List<Widget>? place(double gap) {
      var y = y0;
      final out = <Widget>[];
      for (final lay in rows) {
        var row = lay(wide);
        if (row == null || y + row.height > rim) row = lay(thin);
        if (row == null) return null;
        out.addAll(row.at(xs, y));
        y += row.height + gap;
      }
      return y - gap <= floor ? out : null;
    }

    final g0 = tight ? 8.0 : (s ? 11.0 : 16.0);
    var factWords = rows.isEmpty ? <Widget>[] : null;
    for (var g = 44.0; factWords == null && g >= g0; g -= 2) {
      factWords = place(g);
    }
    factWords ??= place(g0);
    if (factWords == null) {
      if (!force) return null;
      factWords = const [];
    }

    final words = <Widget>[
      what.at(lead, whatTop),
      where.at(whereLeft, wt),
      ...factWords,
    ];
    final redOk = AlarmLayoutPalette.contrastOf(field, _sparkRed) >= 1.8;
    return _FusePlan(
      words: words,
      faceSize: size,
      faceLeft: cx - size / 2,
      faceTop: fTop,
      outline: yellowish ? _soot : _sparkYellow,
      scene: _Scene(
        field: Rect.fromLTRB(0, 0, w, bot),
        fill: field,
        ink: ink,
        fuse: fuse,
        spark: Offset(sx, sy),
        outer: redOk ? _sparkRed : ink,
        inner: yellowish ? _sparkPale : _sparkYellow,
        safe: safe,
      ),
    );
  }
}

/// One fact, or one line of text, laid out to a width.
class _Row {
  _Row({this.fact, this.text});

  final LaidFact? fact;
  final LaidText? text;

  double get height => fact?.height ?? text!.height;

  List<Widget> at(double left, double top) =>
      fact?.at(left, top) ?? [text!.at(left, top)];
}

class _FusePlan {
  const _FusePlan({
    required this.words,
    required this.faceSize,
    required this.faceLeft,
    required this.faceTop,
    required this.outline,
    required this.scene,
  });

  final List<Widget> words;
  final double faceSize;
  final double faceLeft;
  final double faceTop;
  final Color outline;
  final _Scene scene;
}

@immutable
class _Scene {
  const _Scene({
    required this.field,
    required this.fill,
    required this.ink,
    required this.fuse,
    required this.spark,
    required this.outer,
    required this.inner,
    required this.safe,
  });

  final Rect field;
  final Color fill;
  final Color ink;
  final Path fuse;
  final Offset spark;
  final Color outer;
  final Color inner;
  final double safe;
}

/// The block and the fuse across it, cut into its twists. Never moves.
class _FieldPainter extends CustomPainter {
  const _FieldPainter(this.s);

  final _Scene s;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawRRect(
        RRect.fromRectAndCorners(
          s.field,
          bottomLeft: const Radius.circular(26),
          bottomRight: const Radius.circular(26),
        ),
        Paint()..color = s.fill,
      )
      ..drawPath(
        s.fuse,
        Paint()
          ..color = s.ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 11,
      );
    final cut = Paint()
      ..color = s.fill
      ..style = PaintingStyle.stroke
      ..strokeWidth = 13;
    for (final m in s.fuse.computeMetrics()) {
      for (var d = 6.0; d < m.length; d += 11) {
        canvas.drawPath(m.extractPath(d, d + 1.6), cut);
      }
    }
  }

  @override
  bool shouldRepaint(_FieldPainter old) => old.s != s;
}

/// The spark at the top of the fuse and the bits it spits.
class _SparkPainter extends CustomPainter {
  const _SparkPainter(this.s, {required this.t});

  final _Scene s;
  final double? t;

  @override
  void paint(Canvas canvas, Size size) {
    final time = t ?? 0;
    final rest = t == null;
    final spit = rest ? 0.3 : math.pow(math.sin(time * 5.2).abs(), 3);
    final r = 13 + spit * 4;
    Path star(int n, double o, double i, double a) {
      final p = Path();
      for (var j = 0; j < n * 2; j++) {
        final g = a + j * math.pi / n;
        final q = j.isOdd
            ? i
            : o * (1 + 0.2 * math.sin(j * 5 + (rest ? 0 : time * 17)));
        final pt = s.spark + Offset(math.cos(g) * q, math.sin(g) * q);
        if (j == 0) {
          p.moveTo(pt.dx, pt.dy);
        } else {
          p.lineTo(pt.dx, pt.dy);
        }
      }
      return p..close();
    }

    canvas
      ..drawPath(star(9, r * 1.2, r * 0.62, 0.2), Paint()..color = s.outer)
      ..drawPath(
        star(7, r * 0.78, r * 0.36, rest ? 0 : time * 2),
        Paint()..color = s.inner,
      );
    final bits = Paint()..color = s.ink;
    for (var i = 0; i < 9; i++) {
      final raw = rest ? 0.25 + (i * 0.09) % 0.5 : time * 1.7 + i * 0.111;
      final age = raw - raw.floorToDouble();
      final g = i * 2.39996 + 1;
      final q = 15 + age * 22;
      final x = s.spark.dx + math.cos(g) * q;
      final y = s.spark.dy + math.sin(g) * q + 16 * age * age;
      final br = 2.4 * (1 - age) + 0.5;
      if (x > 8 && x < 56 && y > s.safe - 4) {
        canvas.drawCircle(Offset(x, y), br, bits);
      }
    }
  }

  @override
  bool shouldRepaint(_SparkPainter old) => old.t != t || old.s != s;
}
