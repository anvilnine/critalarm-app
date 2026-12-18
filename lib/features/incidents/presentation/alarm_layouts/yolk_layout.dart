import 'dart:math' as math;

import 'package:critalarm/design/design.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_facts.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_kit.dart';
import 'package:flutter/material.dart';

// Illustration colours from the design: the egg white, its browned edge,
// the soft yellow round the yolk and the fat it spits, and the pan when
// the look has no dark block that stands off both.
const Color _white = Color(0xFFFFFBF5);
const Color _browned = Color(0xFFE3A94A);
const Color _halo = Color(0xFFFFE9AE);
const Color _iron = Color(0xFF5A5049);

/// Sunny side up. The phone is a hot frying pan with one egg in it: the
/// words are on the white and Crit is the yolk. A reading has a line of its
/// own under the headline; the times stand beside the yolk.
///
/// The pan spits, the white ripples and the yolk jumps off it.
class YolkLayout extends StatelessWidget {
  const YolkLayout({required this.facts, required this.box, super.key});

  final AlarmLayoutFacts facts;
  final AlarmStageBox box;

  static const _dropOrder = ['note', 'time', 'num'];

  @override
  Widget build(BuildContext context) {
    final palette = AlarmLayoutPalette.of(context.appColors);
    final type = AlarmLayoutType.of(context);
    final plan = solveLayout<_YolkPlan>(
      textScale: box.textScale,
      dropOrder: _dropOrder,
      attempt: (dropped, ts, {force = false}) =>
          _plan(palette, type, dropped, ts, force: force),
    );
    return AlarmLayoutClock(
      builder: (context, t) {
        final b = layoutLoop(t, 0.92);
        final up = t == null
            ? 0.0
            : math.max(0, math.sin(math.min(1, b / 0.55) * math.pi)).toDouble();
        final land = t == null || b <= 0.55
            ? 0.0
            : math.sin((b - 0.55) / 0.45 * math.pi) * (1 - (b - 0.55) / 0.45);
        final size = plan.faceSize;
        final x = t == null ? 0.0 : math.sin(t * 17) * 2.6;
        final turn = t == null ? 0.0 : math.sin(t * 17 + 0.7) * 1.6;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _PanPainter(plan.pan, t: t, up: up, land: land),
              ),
            ),
            Positioned(
              left: plan.faceLeft,
              top: plan.faceTop,
              child: Transform(
                alignment: const Alignment(0, 0.8),
                transform:
                    Matrix4.translationValues(
                        x,
                        -up * size * 0.05 + land * size * 0.012,
                        0,
                      )
                      ..rotateZ(turn * math.pi / 180)
                      ..scaleByDouble(
                        1 + land * 0.05 - up * 0.02,
                        1 - land * 0.06 + up * 0.03,
                        1,
                        1,
                      ),
                child: LayoutFace(
                  style: facts.faceStyle,
                  head: size,
                  t: t,
                  outline: palette.faceInk,
                  showsProps: false,
                ),
              ),
            ),
            ...plan.words,
          ],
        );
      },
    );
  }

  _YolkPlan? _plan(
    AlarmLayoutPalette palette,
    AlarmLayoutType type,
    Set<String> dropped,
    double ts, {
    required bool force,
  }) {
    final w = box.width;
    final h = box.height;
    final s = box.isShort;
    final tight = s && ts > 1.1;
    final ink = palette.faceInk;
    final pan = [palette.strong, ink, _iron].firstWhere(
      (c) =>
          AlarmLayoutPalette.contrastOf(c, palette.canvas) >= 1.6 &&
          AlarmLayoutPalette.contrastOf(c, _white) >= 2.2,
      orElse: () => _iron,
    );
    final panTop = box.safeTop + (s ? 2 : 6);
    final panBottom = h - 8;
    final eggTop = panTop + (s ? 9 : 14);
    final eggBottom = panBottom - (s ? 10 : 16);
    final x0 = s ? 40.0 : 44.0;
    final iw = w - x0 - (s ? 38 : 46);
    final top = eggTop + (tight ? 24 : (s ? 32 : 52));
    final floor = eggBottom - (s ? 8 : 14);
    final sideTs = math.min(1.14, ts);

    // Slots, in order, each taking a fact once.
    final pick = AlarmSlotPicker(facts);
    final numKind = dropped.contains('num')
        ? null
        : pick.take(const [AlarmFactKind.measure, AlarmFactKind.ringing]);
    final timeKind = dropped.contains('time')
        ? null
        : pick.take(const [
            AlarmFactKind.since,
            AlarmFactKind.lastGood,
            AlarmFactKind.lastAlarm,
          ]);
    final noteKind = dropped.contains('note')
        ? null
        : pick.take([if (!facts.noteRepeatsShown) AlarmFactKind.note]);

    final where = LaidText(
      facts.where.length < 28 ? facts.where : facts.whereShort,
      type.mono(17 * ts, ink, height: 1.25),
      width: iw,
    );
    LaidText? note;
    if (noteKind != null) {
      note = LaidText(
        facts.factOf(noteKind)!.line,
        facts.noteIsCode
            ? type.mono(15 * ts, ink)
            : type.body(16 * ts, ink, height: 1.28),
        width: iw,
        maxLines: 2,
      );
      if (note.isCut && !force) return null;
    }

    // A reading is big enough for a line of its own. A time stands beside
    // the yolk.
    final side = [
      for (final k in [numKind, timeKind])
        if (k != null) facts.factOf(k)!,
    ];
    AlarmFact? own;
    if (!s && numKind == AlarmFactKind.measure) own = side.removeAt(0);
    final captionStyle = type.body(15 * ts, ink, height: 1.15);
    TextStyle figureAt(double size) => type
        .display(size, ink, height: 0.86)
        .copyWith(letterSpacing: -0.05 * size);

    // The reading's line: the figure, its caption beside it, or under it
    // when no word of the caption fits beside.
    double ownHeight(double size) {
      if (own == null) return 0;
      return 14 + _ownLine(own, figureAt(size), captionStyle, iw).height;
    }

    final bounds = FaceBounds.of(facts.faceStyle);
    final least = tight ? 150.0 : (s ? 186.0 : 236.0);
    final others =
        where.height +
        6 +
        (note == null ? 0 : 10 + note.height) +
        ownHeight(50);
    TextStyle whatAt(double size) => type.display(size, ink);
    final whatSize =
        fitSize(
          facts.what,
          whatAt,
          width: iw,
          max: s ? 60 : 66,
          min: 24,
          height: floor - least * 0.92 - top - others - 2,
        ) ??
        (force ? 24.0 : null);
    if (whatSize == null) return null;
    final what = LaidText(
      facts.what,
      whatAt(whatSize),
      width: balancedWidth(facts.what, whatAt(whatSize), iw),
      maxLines: 4,
    );
    final ownSize = math.min(54, whatSize * 0.9).toDouble();
    final innH =
        where.height +
        6 +
        what.height +
        (note == null ? 0 : 10 + note.height) +
        ownHeight(ownSize);
    final room = floor - top - innH - 2;
    if (room < least * 0.88 && !force) return null;

    // The yolk: as big as the room under the words allows, leaving the
    // times their column, with room for his jump.
    double jump(double size) => size * 0.07;
    double tall(double size) => bounds.tallAt(size, withProps: false);
    double wide(double size) => 2 * bounds.halfWidthAt(size);
    final inset = s ? 26.0 : 30.0;
    final gutter = s ? 14.0 : 18.0;
    var size = math.min(
      math.min((s ? 200.0 : 282.0), room * 1.04),
      w * 0.74,
    );
    if (side.isNotEmpty) {
      size = math.min(size, (w - x0 - 14 - (s ? 118 : 120) * sideTs) / 0.9);
    }
    size = math.max(120, size).floorToDouble();
    final broad = w - inset - gutter - x0 - 102 * sideTs;
    while (size > 120 &&
        ((side.isNotEmpty && wide(size) > broad) ||
            tall(size) + jump(size) > room - 12)) {
      size -= 1;
    }
    if (tall(size) + jump(size) > room - 12 + 0.5 && !force) return null;
    final half = wide(size) / 2;
    final cx = w - inset - half;
    final raise = math.max(
      0,
      math.min(26, (room - 12 - jump(size) - tall(size)) * 0.5),
    );
    final cy = floor - (bounds.bottomAt(size) - size / 2) - raise;

    final words = <Widget>[];
    var y = top;
    words.add(where.at(x0, y));
    y += where.height + 6;
    words.add(what.at(x0, y));
    y += what.height;
    if (note != null) {
      words.add(note.at(x0, y + 10));
      y += 10 + note.height;
    }
    if (own != null) {
      words.addAll(
        _ownLine(own, figureAt(ownSize), captionStyle, iw).at(x0, y + 14),
      );
      y += ownHeight(ownSize);
    }

    // The times beside him, one over the other, in the middle of their
    // column.
    if (side.isNotEmpty) {
      final sw = (cx - half - gutter - x0).floorToDouble();
      final colTop = math.max(y + 8, cy - size * 0.46);
      final colBottom = floor - (s ? 34 : 44);
      final gap = 14 * ts;
      final laid = <LaidFact>[];
      for (final f in side) {
        final isValue = identical(f, facts.measure);
        final figSize = fitSize(
          f.figure,
          figureAt,
          width: sw - 8,
          max: math.min(whatSize * 0.8, isValue ? 44 : 34),
          min: 20,
          lines: 1,
        );
        if (figSize == null && !force) return null;
        final fact = LaidFact.lay(
          f,
          figureAt(figSize ?? 20),
          captionStyle,
          width: sw,
          gap: 4,
        );
        if (!fact.fits && !force) return null;
        laid.add(fact);
      }
      final total =
          laid.fold<double>(0, (a, f) => a + f.height) +
          gap * (laid.length - 1);
      if (total > colBottom - colTop + 0.5 && !force) return null;
      var fy = colTop + math.max(0, (colBottom - colTop - total) / 2);
      for (final f in laid) {
        words.addAll(f.at(x0, fy));
        fy += f.height + gap;
      }
    }

    return _YolkPlan(
      words: words,
      faceSize: size,
      faceLeft: cx - size / 2,
      faceTop: cy - size / 2,
      pan: _Pan(
        width: w,
        height: h,
        pan: pan,
        canvas: palette.canvas,
        panTop: panTop,
        panBottom: panBottom,
        eggTop: eggTop,
        eggBottom: eggBottom,
        yolk: Offset(cx, cy + size * 0.01),
        yolkHalf: half,
        size: size,
        isShort: s,
      ),
    );
  }

  /// The reading's own line under the headline.
  static _OwnLine _ownLine(
    AlarmFact f,
    TextStyle figure,
    TextStyle caption,
    double width,
  ) {
    final fig = LaidText(f.figure, figure, width: width, maxLines: 1).tight();
    final beside = width - fig.width - 10;
    final cap = f.caption;
    if (cap.isEmpty) return _OwnLine(fig, null, beside: true);
    final fitsBeside = beside > 40 && wordsFit(cap, caption, beside);
    final capText = LaidText(
      cap,
      caption,
      width: fitsBeside ? balancedWidth(cap, caption, beside) : width,
    );
    return _OwnLine(fig, capText, beside: fitsBeside);
  }
}

class _OwnLine {
  _OwnLine(this.figure, this.caption, {required this.beside});

  final LaidText figure;
  final LaidText? caption;
  final bool beside;

  double get height {
    final c = caption;
    if (c == null) return figure.height;
    return beside
        ? math.max(figure.height, c.height)
        : figure.height + 4 + c.height;
  }

  List<Widget> at(double left, double top) {
    final c = caption;
    return [
      figure.at(left, top + (beside ? height - figure.height : 0)),
      if (c != null)
        beside
            ? c.at(left + figure.width + 10, top + height - c.height)
            : c.at(left, top + figure.height + 4),
    ];
  }
}

class _YolkPlan {
  const _YolkPlan({
    required this.words,
    required this.faceSize,
    required this.faceLeft,
    required this.faceTop,
    required this.pan,
  });

  final List<Widget> words;
  final double faceSize;
  final double faceLeft;
  final double faceTop;
  final _Pan pan;
}

@immutable
class _Pan {
  const _Pan({
    required this.width,
    required this.height,
    required this.pan,
    required this.canvas,
    required this.panTop,
    required this.panBottom,
    required this.eggTop,
    required this.eggBottom,
    required this.yolk,
    required this.yolkHalf,
    required this.size,
    required this.isShort,
  });

  final double width;
  final double height;
  final Color pan;
  final Color canvas;
  final double panTop;
  final double panBottom;
  final double eggTop;
  final double eggBottom;
  final Offset yolk;
  final double yolkHalf;
  final double size;
  final bool isShort;
}

/// A rounded blob of power [n] about [x], [y], with a slow wobble of [amp]
/// points that turns with [w].
Path _blob(
  double x,
  double y,
  double rx,
  double ry,
  double n,
  double amp,
  double w,
) {
  const count = 96;
  final e = 2 / n;
  final path = Path();
  for (var i = 0; i < count; i++) {
    final a = i / count * math.pi * 2;
    final co = math.cos(a);
    final si = math.sin(a);
    final k = amp == 0
        ? 0.0
        : amp *
              (0.55 +
                  0.6 * math.sin(a * 9 + math.sin(w * 0.3) * 0.25 + 2.6) +
                  0.32 * math.sin(a * 5 - math.sin(w * 0.23) * 0.4 + 1));
    final px = x + co.sign * math.pow(co.abs(), e) * rx + co * k;
    final py = y + si.sign * math.pow(si.abs(), e) * ry + si * k;
    if (i == 0) {
      path.moveTo(px, py);
    } else {
      path.lineTo(px, py);
    }
  }
  return path..close();
}

/// The pan, its handle, the egg, the yellow round the yolk and the fat it
/// spits. Nothing goes below the stage, onto the bar.
class _PanPainter extends CustomPainter {
  const _PanPainter(
    this.p, {
    required this.t,
    required this.up,
    required this.land,
  });

  final _Pan p;
  final double? t;
  final double up;
  final double land;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(-10000, -10000, 10000, p.height));
    final mx = p.width / 2;
    final panPaint = Paint()..color = p.pan;
    final handle = Path()
      ..moveTo(mx - 40, -10)
      ..lineTo(mx + 40, -10)
      ..lineTo(mx + 27, p.panTop + 4)
      ..lineTo(mx + 46, p.panTop + 40)
      ..lineTo(mx - 46, p.panTop + 40)
      ..lineTo(mx - 27, p.panTop + 4)
      ..close();
    canvas.drawPath(handle, panPaint);
    if (!p.isShort && p.panTop > 40) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(mx - 9, 8, 18, p.panTop - 26),
          const Radius.circular(9),
        ),
        Paint()..color = p.canvas,
      );
    }
    final my = (p.panTop + p.panBottom) / 2;
    final ry = (p.panBottom - p.panTop) / 2;
    final rx = p.width * 0.6;
    canvas
      ..drawPath(_blob(mx, my, rx, ry, 2.9, 0, 0), panPaint)
      ..drawPath(
        _blob(mx, my, rx - 8, ry - 8, 2.9, 0, 0),
        Paint()
          ..color = _white.withValues(alpha: 0.28)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );

    final time = t;
    final wob = time == null ? 0.8 : time * 5;
    const amp = 11.0;
    final mid = (p.eggTop + p.eggBottom) / 2;
    final erx = p.width / 2 - 22;
    final ery = (p.eggBottom - p.eggTop) / 2;

    // The fat it spits, round the edge of the white.
    final drop = Paint()..color = _halo;
    for (var i = 0; i < 18; i++) {
      final a = (i + 0.35 * (i % 3)) / 18 * math.pi * 2;
      final o = (i * 0.381) % 1;
      final r0 = 2.4 + (i * 7) % 4;
      final q = time == null ? o : (time * 1.25 + o) % 1;
      final c1 = math.cos(a);
      final s1 = math.sin(a);
      final out = 5 + q * 22;
      final x = mx + c1.sign * math.sqrt(c1.abs()) * (erx - 4) + c1 * out;
      final y =
          mid +
          s1.sign * math.sqrt(s1.abs()) * (ery - 2) +
          s1 * out -
          math.sin(q * math.pi) * 5;
      final r = r0 * math.sin(math.min(1, 0.15 + q) * math.pi);
      if (r > 0) canvas.drawCircle(Offset(x, y), r, drop);
    }

    canvas
      ..drawPath(
        _blob(mx, mid, erx + 5, ery - 1, 4, amp + 1.5, wob + 0.5),
        Paint()..color = _browned,
      )
      ..drawPath(
        _blob(mx, mid, erx, ery - 6, 4, amp, wob),
        Paint()..color = _white,
      );
    final k = p.yolkHalf + 10 + land * 7 - up * 3;
    canvas
      ..drawPath(
        _blob(
          p.yolk.dx,
          p.yolk.dy,
          k,
          math.max(p.size * 0.47, p.yolkHalf * 0.98) + 8 + land * 5 - up * 3,
          3,
          1.6,
          wob,
        ),
        Paint()..color = _halo,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_PanPainter old) =>
      old.t != t || old.up != up || old.land != land || old.p != p;
}
