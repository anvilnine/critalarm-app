import 'dart:math' as math;

import 'package:critalarm/design/design.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_facts.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_kit.dart';
import 'package:flutter/material.dart';

// Illustration colours from the design: the board's wooden frame and
// straps, and the brass handbell.
const Color _wood = Color(0xFFB5652A);
const Color _strap = Color(0xFFC77B3B);
const Color _brass = Color(0xFFF0A63A);
const Color _cream = Color(0xFFFFFBF5);

/// Sandwich board. Crit runs down the street in a sandwich board with the
/// alarm on it, his feet going under it and a handbell swinging beside his
/// head. The board carries the headline, the place, one line to read and a
/// figure in each bottom corner.
///
/// He runs on the spot: his head bobs, his feet take turns and the bell
/// swings.
class SandwichLayout extends StatelessWidget {
  const SandwichLayout({required this.facts, required this.box, super.key});

  final AlarmLayoutFacts facts;
  final AlarmStageBox box;

  static const _dropOrder = ['note', 'time', 'num'];

  @override
  Widget build(BuildContext context) {
    final palette = AlarmLayoutPalette.of(context.appColors);
    final type = AlarmLayoutType.of(context);
    final plan = solveLayout<_SandwichPlan>(
      textScale: box.textScale,
      dropOrder: _dropOrder,
      attempt: (dropped, ts, {force = false}) =>
          _plan(palette, type, dropped, ts, force: force),
    );
    return AlarmLayoutClock(
      builder: (context, t) {
        final run = t == null ? 0.0 : math.sin(t * 11);
        final swing = t == null ? 0.0 : math.sin(t * 15);
        final g = plan.geometry;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _LimbsPainter(
                  g,
                  run: run,
                  swing: swing,
                  isLive: t != null,
                ),
              ),
            ),
            Positioned.fromRect(
              rect: plan.board,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: plan.boardFill,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: plan.frame, width: plan.frameWidth),
                ),
              ),
            ),
            ...plan.words,
            Positioned(
              left: plan.faceLeft,
              top: plan.faceTop,
              child: Transform(
                alignment: Alignment.bottomCenter,
                transform: Matrix4.translationValues(run * 3, -run.abs() * 4, 0)
                  ..rotateZ(run * 2.2 * math.pi / 180),
                child: LayoutFace(
                  style: facts.faceStyle,
                  head: plan.faceSize,
                  t: t,
                  outline: palette.faceInk,
                  showsProps: false,
                ),
              ),
            ),
            Positioned.fill(
              child: CustomPaint(
                painter: _FrontPainter(g, swing: swing),
              ),
            ),
          ],
        );
      },
    );
  }

  _SandwichPlan? _plan(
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
    final mx = w / 2;
    final bot = h - 5;
    final y0 = box.safeTop + (s ? 0 : 4);
    final sx = s ? 18.0 : 22.0;
    final bd = s ? 6.0 : 8.0;
    final pad = s ? 10.0 : 14.0;
    const padX = 18.0;
    final legs = tight ? 22.0 : (s ? 32.0 : 56.0);
    final neck = s ? 2.0 : 8.0;
    final innerW = w - 2 * sx - 2 * bd - 2 * padX;

    // The board stands off the canvas, the frame off both.
    final ink = palette.faceInk;
    final boardFill =
        firstStandingOff(
          [palette.surface, _cream, ink],
          [palette.canvas],
          1.5,
        ) ??
        _cream;
    final onBoard = AlarmLayoutPalette.contrastOf(ink, boardFill) >= 4.6
        ? ink
        : _cream;
    final frame = [_wood, ink, _cream].firstWhere(
      (c) =>
          AlarmLayoutPalette.contrastOf(c, palette.canvas) >= 1.15 &&
          AlarmLayoutPalette.contrastOf(c, boardFill) >= 1.5,
      orElse: () => ink,
    );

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
        : pick.take([
            if (!facts.noteRepeatsShown) AlarmFactKind.note,
          ]);

    final whereText = facts.where.length < 30 ? facts.where : facts.whereShort;
    final where = LaidText(
      whereText,
      type.mono(16 * ts, onBoard, height: 1.25),
      width: innerW,
    );
    LaidText? note;
    if (noteKind != null) {
      note = LaidText(
        facts.factOf(noteKind)!.line,
        facts.noteIsCode
            ? type.mono(15 * ts, onBoard)
            : type.body(16 * ts, onBoard, height: 1.28),
        width: innerW,
        maxLines: 2,
      );
      if (note.isCut && !force) return null;
    }

    // The figures in the board's bottom corners. A reading is bigger than
    // a time, and both stay under the headline.
    final rowFacts = [
      for (final k in [numKind, timeKind])
        if (k != null) facts.factOf(k)!,
    ];
    final hot = [
      for (final k in [numKind, timeKind])
        if (k != null) k == AlarmFactKind.measure,
    ];
    double base({required bool isHot}) =>
        (isHot ? 46.0 : 32.0) * (s ? 0.82 : 1);
    TextStyle figureAt(double size) => type
        .display(size, onBoard, height: 0.9)
        .copyWith(letterSpacing: -0.05 * size);
    final captionStyle = type.body(15 * ts, onBoard, height: 1.16);
    FactRow? layRow(double whatPx) => layFactRow(
      rowFacts,
      width: innerW,
      sizes: [
        for (final isHot in hot)
          math.min(base(isHot: isHot), whatPx * (isHot ? 0.84 : 0.66)),
      ],
      figureAt: figureAt,
      captionStyle: captionStyle,
    );
    final rowGap = s ? 8.0 : 14.0;
    var row = rowFacts.isEmpty ? null : layRow(62);
    if (rowFacts.isNotEmpty && row == null && !force) return null;

    // His head stands on the board, the board on his legs.
    final bounds = FaceBounds.of(facts.faceStyle);
    final floor = (s ? (ts > 1.1 ? 150.0 : 178.0) : (ts > 1.1 ? 196.0 : 218.0))
        .roundToDouble();
    const bob = 4.0;
    double others(FactRow? r) =>
        7 +
        where.height +
        (note == null ? 0 : 5 + note.height) +
        (r == null ? 0 : rowGap + r.height);
    final chrome = 2 * bd + 2 * pad;
    final budget =
        bot -
        legs -
        y0 -
        bounds.tallAt(floor, withProps: false) -
        bob -
        neck -
        chrome;
    TextStyle whatAt(double size) => type.display(size, onBoard);
    final whatSize =
        fitSize(
          facts.what,
          whatAt,
          width: innerW,
          max: s ? 50 : 62,
          min: 24 * math.min(ts, 1.3),
          height: budget - others(row),
        ) ??
        (force ? 24 * math.min(ts, 1.3) : null);
    if (whatSize == null) return null;
    final what = LaidText(
      facts.what,
      whatAt(whatSize),
      width: balancedWidth(facts.what, whatAt(whatSize), innerW),
      maxLines: 4,
    );
    if (rowFacts.isNotEmpty) {
      row = layRow(whatSize) ?? row;
    }
    final content = what.height + others(row);
    if (content > budget + 0.5 && !force) return null;

    final boardH = content + chrome;
    final by = bot - legs - boardH;
    final room = by - neck - y0;
    final wide = w - 130;
    var size = ((s ? 205.0 : 258.0) * 0.97).roundToDouble();
    while (size > 120 &&
        (bounds.tallAt(size, withProps: false) + bob > room ||
            2 * bounds.halfWidthAt(size) > wide)) {
      size -= 1;
    }
    if (bounds.tallAt(size, withProps: false) + bob > room + 0.5 && !force) {
      return null;
    }
    final spare = room - bounds.tallAt(size, withProps: false) - bob;
    final faceTop =
        by -
        neck -
        math.min(6, math.max(0, spare) * 0.2) -
        bounds.bottomAt(size);
    final headBottom = faceTop + bounds.head.bottom * size / 200;
    final edge = bounds.halfWidthAt(size);

    final left = sx + bd + padX;
    var y = by + bd + pad;
    final words = <Widget>[what.at(left, y)];
    y += what.height + 7;
    words.add(where.at(left, y));
    y += where.height;
    if (note != null) {
      words.add(note.at(left, y + 5));
      y += 5 + note.height;
    }
    if (row != null) words.addAll(row.at(left, y + rowGap));

    final boardBottom = by + boardH;
    final hx = mx + edge + (mx - edge) / 2 - 2;
    return _SandwichPlan(
      board: Rect.fromLTWH(sx, by, w - 2 * sx, boardH),
      boardFill: boardFill,
      frame: frame,
      frameWidth: bd,
      words: words,
      faceSize: size,
      faceLeft: mx - size / 2,
      faceTop: faceTop,
      geometry: _Geometry(
        width: w,
        mx: mx,
        boardTop: by,
        boardBottom: boardBottom,
        frameWidth: bd,
        bottom: bot,
        legs: legs,
        isShort: s,
        handX: hx,
        handY: by - (s ? 92 : 124),
        bellWidth: math.min(s ? 25.0 : 31.0, (mx - edge - 14) / 2 - 3),
        strap: math.min(edge * 0.62, 92),
        headBottom: headBottom,
        yellow: palette.faceFill,
        ink: ink,
        shoe: palette.onCanvas,
      ),
    );
  }
}

class _SandwichPlan {
  const _SandwichPlan({
    required this.board,
    required this.boardFill,
    required this.frame,
    required this.frameWidth,
    required this.words,
    required this.faceSize,
    required this.faceLeft,
    required this.faceTop,
    required this.geometry,
  });

  final Rect board;
  final Color boardFill;
  final Color frame;
  final double frameWidth;
  final List<Widget> words;
  final double faceSize;
  final double faceLeft;
  final double faceTop;
  final _Geometry geometry;
}

/// Where his arms, legs, straps and bell go.
@immutable
class _Geometry {
  const _Geometry({
    required this.width,
    required this.mx,
    required this.boardTop,
    required this.boardBottom,
    required this.frameWidth,
    required this.bottom,
    required this.legs,
    required this.isShort,
    required this.handX,
    required this.handY,
    required this.bellWidth,
    required this.strap,
    required this.headBottom,
    required this.yellow,
    required this.ink,
    required this.shoe,
  });

  final double width;
  final double mx;
  final double boardTop;
  final double boardBottom;
  final double frameWidth;
  final double bottom;
  final double legs;
  final bool isShort;
  final double handX;
  final double handY;
  final double bellWidth;
  final double strap;
  final double headBottom;
  final Color yellow;
  final Color ink;
  final Color shoe;

  /// The hand without the bell, on the other side.
  double get otherHandX => width - handX;
  double otherHandY(double swing) => boardTop - (isShort ? 44 : 70) - swing * 4;
}

Paint _stroke(Color c, double width) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

/// His legs and arms, behind the board and his head.
class _LimbsPainter extends CustomPainter {
  const _LimbsPainter(
    this.g, {
    required this.run,
    required this.swing,
    required this.isLive,
  });

  final _Geometry g;
  final double run;
  final double swing;
  final bool isLive;

  @override
  void paint(Canvas canvas, Size size) {
    final s = g.isShort;
    final outer = s ? 26.0 : 32.0;
    final inner = s ? 15.0 : 19.0;
    final up = g.legs * 0.34;
    void foot(double k, double lift) {
      final x = g.mx + k * 52;
      final y = g.bottom - (s ? 8 : 11) - lift;
      final leg = Path()
        ..moveTo(g.mx + k * 46, g.boardBottom - 20)
        ..lineTo(x, y - (s ? 10 : 12));
      canvas
        ..drawPath(leg, _stroke(g.ink, outer))
        ..drawPath(leg, _stroke(g.yellow, inner));
      final a = s ? 26.0 : 34.0;
      final hh = s ? 15.0 : 20.0;
      final shoe = Path()
        ..moveTo(x - k * 14, y - hh + 8)
        ..lineTo(x + k * 6, y - hh + 8)
        ..quadraticBezierTo(x + k * a, y - hh + 9, x + k * (a + 2), y + 8)
        ..lineTo(x - k * 16, y + 8)
        ..close();
      canvas.drawPath(shoe, Paint()..color = g.shoe);
    }

    foot(-1, isLive ? math.max(0, run) * up : 0);
    foot(1, isLive ? math.max(0, -run) * up : up * 0.7);

    final w = g.width;
    final startY = math.min(g.boardTop + 60, g.boardBottom - 12);
    final arms = Path()
      ..moveTo(w - 40, startY)
      ..quadraticBezierTo(w - 12, g.boardTop - 30, g.handX, g.handY)
      ..moveTo(40, startY)
      ..quadraticBezierTo(
        12,
        g.boardTop - 10,
        g.otherHandX,
        g.otherHandY(swing),
      );
    canvas
      ..drawPath(arms, _stroke(g.ink, 26))
      ..drawPath(arms, _stroke(g.yellow, 15));
  }

  @override
  bool shouldRepaint(_LimbsPainter old) =>
      old.run != run || old.swing != swing || old.g != g;
}

/// The straps from his head to the board, the bell and his hands, in front.
class _FrontPainter extends CustomPainter {
  const _FrontPainter(this.g, {required this.swing});

  final _Geometry g;
  final double swing;

  @override
  void paint(Canvas canvas, Size size) {
    final s = g.isShort;
    final st = g.strap;
    final straps = Path()
      ..moveTo(g.mx - st, g.headBottom - 14)
      ..lineTo(g.mx - st - 12, g.boardTop + g.frameWidth + 2)
      ..moveTo(g.mx + st, g.headBottom - 14)
      ..lineTo(g.mx + st + 12, g.boardTop + g.frameWidth + 2);
    canvas
      ..drawPath(straps, _stroke(g.ink, 17))
      ..drawPath(straps, _stroke(_strap, 9));

    final hx = g.handX;
    final hy = g.handY;
    final bw = g.bellWidth;
    final r = swing;
    final bx = hx + r * 3;
    final bh = bw * 1.75;
    final y = hy + (s ? 15 : 20);
    final bell = Path()
      ..moveTo(bx - 5, hy)
      ..lineTo(bx - 5, y)
      ..quadraticBezierTo(bx - bw * 0.6, y + 3, bx - bw * 0.64, y + bh * 0.45)
      ..quadraticBezierTo(bx - bw * 0.68, y + bh * 0.86, bx - bw, y + bh)
      ..lineTo(bx + bw, y + bh)
      ..quadraticBezierTo(
        bx + bw * 0.68,
        y + bh * 0.86,
        bx + bw * 0.64,
        y + bh * 0.45,
      )
      ..quadraticBezierTo(bx + bw * 0.6, y + 3, bx + 5, y)
      ..lineTo(bx + 5, hy)
      ..close();
    canvas
      ..drawCircle(
        Offset(bx - r * bw * 0.9, y + bh + 3),
        s ? 6 : 8,
        Paint()..color = g.shoe,
      )
      ..save()
      ..translate(hx, hy)
      ..rotate(r * 14 * math.pi / 180)
      ..translate(-hx, -hy)
      ..drawPath(bell, Paint()..color = _brass)
      ..drawPath(bell, _stroke(g.ink, 5))
      ..restore();

    final hand = s ? 13.0 : 16.0;
    for (final c in [
      Offset(hx, hy),
      Offset(g.otherHandX, g.otherHandY(swing)),
    ]) {
      canvas
        ..drawCircle(c, hand, Paint()..color = g.yellow)
        ..drawCircle(c, hand, _stroke(g.ink, 6));
    }
  }

  @override
  bool shouldRepaint(_FrontPainter old) => old.swing != swing || old.g != g;
}
