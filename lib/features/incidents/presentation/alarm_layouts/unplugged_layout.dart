import 'dart:math' as math;

import 'package:critalarm/design/design.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_facts.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_kit.dart';
import 'package:flutter/material.dart';

// The plate's paper when the look has no light card or block that stands
// off the canvas.
const Color _cream = Color(0xFFFFFBF5);

/// Unplugged. Crit is the plug that has come out: his cord runs up the
/// side and all the way round the alarm, so the plate hangs on him, and the
/// current jumps the gap to the socket across from him. The plate holds the
/// place, the headline, one line to read and a figure in each bottom
/// corner.
///
/// He throws himself across the gap and falls short. The current reaches
/// for him as he comes.
class UnpluggedLayout extends StatelessWidget {
  const UnpluggedLayout({required this.facts, required this.box, super.key});

  final AlarmLayoutFacts facts;
  final AlarmStageBox box;

  static const _dropOrder = ['right', 'say', 'left'];

  @override
  Widget build(BuildContext context) {
    final palette = AlarmLayoutPalette.of(context.appColors);
    final type = AlarmLayoutType.of(context);
    final plan = solveLayout<_UnpluggedPlan>(
      textScale: box.textScale,
      dropOrder: _dropOrder,
      attempt: (dropped, ts, {force = false}) =>
          _plan(palette, type, dropped, ts, force: force),
    );
    return AlarmLayoutClock(
      builder: (context, t) {
        final b = layoutLoop(t, 1.1);
        final out = t == null
            ? 0.0
            : b < 0.3
            ? math.sin(b / 0.3 * math.pi / 2)
            : b < 0.5
            ? 1 - math.pow((b - 0.3) / 0.2, 2).toDouble()
            : 0.0;
        final land = t != null && b >= 0.5 && b < 0.74
            ? math.sin((b - 0.5) / 0.24 * math.pi)
            : 0.0;
        final x = out * plan.lunge - land * 4;
        final y = t == null ? 0.0 : math.sin(t * 5.7) * 2;
        final spark = t == null ? 0 : (t * 8).floor();
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _BackPainter(plan.scene, x: x, y: y),
              ),
            ),
            Positioned(
              left: plan.faceLeft + x,
              top: plan.faceTop + y,
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.diagonal3Values(
                  1 + out * 0.04 - land * 0.05,
                  1 - out * 0.03 + land * 0.04,
                  1,
                ),
                child: LayoutFace(
                  style: facts.faceStyle,
                  head: plan.faceSize,
                  t: t,
                  outline: palette.headOutline,
                  showsProps: false,
                ),
              ),
            ),
            Positioned.fill(
              child: CustomPaint(
                painter: _BoltsPainter(
                  plan.scene,
                  x: x,
                  y: y,
                  spark: spark,
                  isLive: t != null,
                ),
              ),
            ),
            ...plan.words,
          ],
        );
      },
    );
  }

  _UnpluggedPlan? _plan(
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
    final canvas = palette.canvas;
    final paper =
        firstStandingOff(
          [palette.surface, palette.strong, _cream],
          [canvas],
          1.4,
        ) ??
        _cream;
    final onPaper = AlarmLayoutPalette.contrastOf(ink, paper) >= 4.6
        ? ink
        : _cream;
    final metal = [palette.onCanvas, mixColor(paper, canvas, 0.5), onPaper]
        .firstWhere(
          (c) =>
              AlarmLayoutPalette.contrastOf(c, canvas) > 1.8 &&
              AlarmLayoutPalette.contrastOf(c, paper) > 1.5,
          orElse: () => onPaper,
        );

    final cord = tight ? 8.0 : (s ? 9.0 : 12.0);
    final x0 = 9 + cord / 2;
    final x1 = w - x0;
    final top = box.safeTop + cord / 2 + (s ? 1 : 4);
    final padX = (s ? 12 : 13) + cord / 2;
    final padT = cord / 2 + (tight ? 4 : (s ? 7 : 14));
    final padB = cord / 2 + (tight ? 5 : (s ? 8 : 16));
    final iw = x1 - x0 - 2 * padX;

    // Slots, in order, each taking a fact once.
    final pick = AlarmSlotPicker(facts);
    final sayKind = dropped.contains('say')
        ? null
        : pick.take([if (!facts.noteRepeatsShown) AlarmFactKind.note]);
    final leftKind = dropped.contains('left')
        ? null
        : pick.take(const [
            AlarmFactKind.measure,
            AlarmFactKind.since,
            AlarmFactKind.ringing,
          ]);
    final rightKind = dropped.contains('right')
        ? null
        : pick.take(const [
            AlarmFactKind.since,
            AlarmFactKind.lastGood,
            AlarmFactKind.lastAlarm,
            AlarmFactKind.joined,
          ]);

    final where = LaidText(
      facts.where.length < 26 && !s ? facts.where : facts.whereShort,
      type
          .mono(20 * ts, onPaper, height: 1.15)
          .copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.6 * ts),
      width: iw,
    );
    LaidText? say;
    if (sayKind != null) {
      say = LaidText(
        facts.factOf(sayKind)!.line,
        facts.noteIsCode
            ? type.mono(15 * ts, onPaper)
            : type.body(16 * ts, onPaper),
        width: iw,
        maxLines: 2,
      );
      if (say.isCut && !force) return null;
    }
    final kinds = [?leftKind, ?rightKind];
    TextStyle figureAt(double size) => type
        .display(size, onPaper, height: 0.95)
        .copyWith(letterSpacing: -0.045 * size);
    final captionStyle = type.body(14 * ts, onPaper, height: 1.2);
    final rowGap = tight ? 6.0 : (s ? 9.0 : 18.0);
    FactRow? layRow(double whatPx) => kinds.isEmpty
        ? null
        : layFactRow(
            [for (final k in kinds) facts.factOf(k)!],
            width: iw,
            sizes: [
              for (final k in kinds)
                math.min(
                  k == AlarmFactKind.ringing
                      ? (s ? 22.0 : 26.0)
                      : (s ? 25.0 : 40.0),
                  whatPx * 0.8,
                ),
            ],
            figureAt: figureAt,
            captionStyle: captionStyle,
            gap: 16,
            captionGap: 3,
          );
    var row = layRow(70);
    if (kinds.isNotEmpty && row == null && !force) return null;

    // Under the plate: him on the left, the socket on the right, and
    // nothing between them but the current.
    final bounds = FaceBounds.of(facts.faceStyle);
    const sway = 8.0;
    double tall(double size) => bounds.tallAt(size, withProps: false) + sway;
    final least = tight ? 124.0 : (s ? 144.0 : 196.0);
    final low = h - (s ? 8 : 14);
    final air = cord / 2 + (s ? 8 : 14);
    final most = low - tall(least) - air - padB - padT - top;
    double others(FactRow? r) =>
        where.height +
        6 +
        (say == null ? 0 : 8 + say.height) +
        (r == null ? 0 : rowGap + r.height);
    TextStyle whatAt(double size) => type.display(size, onPaper);
    final whatSize =
        fitSize(
          facts.what,
          whatAt,
          width: iw,
          max: s ? 44 : (type.isMonoDisplay ? 54 : 70),
          min: 24 * math.min(ts, 1.3),
          height: most - others(row),
        ) ??
        (force ? 24 * math.min(ts, 1.3) : null);
    if (whatSize == null) return null;
    final what = LaidText(
      facts.what,
      whatAt(whatSize),
      width: balancedWidth(facts.what, whatAt(whatSize), iw),
      maxLines: 4,
    );
    if (kinds.isNotEmpty) row = layRow(whatSize) ?? row;
    final plateH = what.height + others(row);
    if (plateH > most + 2 && !force) return null;
    final plateBottom = top + padT + plateH + padB;
    final area = low - plateBottom - air;
    final cy = plateBottom + air + area / 2;

    final d = tight ? 72.0 : (s ? 78.0 : 86.0);
    final pw = s ? 13.0 : 16.0;
    final dy = d * 0.17;
    const prong = 22.0;
    final collar = s ? 9.0 : 11.0;
    final gap = s ? 28.0 : 30.0;
    final left = x0 + cord / 2 + (s ? 9 : 12);
    final sx = w - 13 - d / 2;
    final rim = sx - d / 2;
    // His head may cover the start of the collar, which sits behind him.
    final wide = rim - gap - prong - left;
    // A wider column (an iPad) gets a bigger face than a phone's cap.
    var size = (268 * math.max(1, w / 430)).roundToDouble();
    while (size > 120 &&
        (tall(size) > area - 8 || 2 * bounds.halfWidthAt(size) > wide)) {
      size -= 1;
    }
    // Drop a fact before he gets this small.
    if ((tall(size) > area - 8 + 0.5 || size < 150) && !force) return null;
    final hw = bounds.halfWidthAt(size);
    final spare = math.max(0, wide - 2 * hw);
    final hx = left + spare * 0.4 + hw;
    final edge = hx + hw - 3;
    final tip = edge + collar + prong;
    final hop = math.max(14, rim - tip).toDouble();
    final faceTop =
        cy - (bounds.topAt(size, withProps: false) + bounds.bottomAt(size)) / 2;

    final words = <Widget>[];
    final tx = x0 + padX;
    var y = top + padT;
    words.add(where.at(tx, y));
    y += where.height + 6;
    words.add(what.at(tx, y));
    y += what.height;
    if (say != null) {
      words.add(say.at(tx, y + 8));
      y += 8 + say.height;
    }
    if (row != null) words.addAll(row.at(tx, y + rowGap));

    final yellow = palette.faceFill;
    return _UnpluggedPlan(
      words: words,
      faceSize: size,
      faceLeft: hx - size / 2,
      faceTop: faceTop,
      // His cord ends behind him, so he never lunges far enough to show it.
      lunge: math.min(math.max(4, hop - 16), hw * 0.4).toDouble(),
      scene: _Scene(
        plate: Rect.fromLTRB(x0, top, x1, plateBottom),
        paper: paper,
        metal: metal,
        onPaper: onPaper,
        cord: cord,
        socket: Offset(sx, cy),
        socketSize: d,
        well: mixColor(paper, onPaper, 0.13),
        slot: pw,
        slotGap: dy,
        edge: edge,
        prongs: collar + prong,
        collar: collar,
        tip: tip,
        rim: rim,
        cordFrom: Offset(
          hx - hw * 0.5,
          math.min(low - cord, cy + area * 0.25),
        ),
        bolt: AlarmLayoutPalette.contrastOf(yellow, canvas) > 1.6
            ? yellow
            : ink,
        boltWidth: s ? 5 : 7,
        isShort: s,
      ),
    );
  }
}

class _UnpluggedPlan {
  const _UnpluggedPlan({
    required this.words,
    required this.faceSize,
    required this.faceLeft,
    required this.faceTop,
    required this.lunge,
    required this.scene,
  });

  final List<Widget> words;
  final double faceSize;
  final double faceLeft;
  final double faceTop;

  /// How far right he throws himself.
  final double lunge;

  final _Scene scene;
}

@immutable
class _Scene {
  const _Scene({
    required this.plate,
    required this.paper,
    required this.metal,
    required this.onPaper,
    required this.cord,
    required this.socket,
    required this.socketSize,
    required this.well,
    required this.slot,
    required this.slotGap,
    required this.edge,
    required this.prongs,
    required this.collar,
    required this.tip,
    required this.rim,
    required this.cordFrom,
    required this.bolt,
    required this.boltWidth,
    required this.isShort,
  });

  final Rect plate;
  final Color paper;
  final Color metal;
  final Color onPaper;
  final double cord;
  final Offset socket;
  final double socketSize;
  final Color well;

  /// How thick a prong or a socket slot is, and how far each sits from
  /// the middle line.
  final double slot;
  final double slotGap;

  /// Where his prongs start, how long they are, and where they end.
  final double edge;
  final double prongs;
  final double collar;
  final double tip;

  /// The socket's left edge.
  final double rim;

  final Offset cordFrom;
  final Color bolt;
  final double boltWidth;
  final bool isShort;
}

/// The plate with its cord border, the cord down to him, the socket, and
/// his prongs, which move with him.
class _BackPainter extends CustomPainter {
  const _BackPainter(this.s, {required this.x, required this.y});

  final _Scene s;
  final double x;
  final double y;

  @override
  void paint(Canvas canvas, Size size) {
    final metal = Paint()..color = s.metal;
    final cordPaint = Paint()
      ..color = s.metal
      ..style = PaintingStyle.stroke
      ..strokeWidth = s.cord;
    final plate = RRect.fromRectAndRadius(s.plate, const Radius.circular(28));
    canvas
      ..drawRRect(plate, Paint()..color = s.paper)
      ..drawRRect(plate, cordPaint);

    final c = s.socket;
    final r = s.socketSize / 2;
    canvas
      ..drawCircle(c, r, Paint()..color = s.paper)
      ..drawCircle(c, r - (s.isShort ? 8 : 10), Paint()..color = s.well);
    for (final side in const [-1.0, 1.0]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            c.dx - s.socketSize * 0.19,
            c.dy + side * s.slotGap - s.slot / 2 - 2,
            s.socketSize * 0.38,
            s.slot + 4,
          ),
          Radius.circular(s.slot / 2),
        ),
        Paint()..color = s.onPaper,
      );
    }

    // The cord: out of his left side, along the floor, up the edge and
    // into the border of the plate.
    final from = s.cordFrom;
    final left = s.plate.left;
    final cordPath = Path()
      ..moveTo(from.dx, from.dy)
      ..lineTo(left + 22, from.dy)
      ..quadraticBezierTo(left, from.dy, left, from.dy - 22)
      ..lineTo(left, s.plate.bottom - 34);
    canvas
      ..drawPath(cordPath, cordPaint)
      ..save()
      ..translate(x, y);
    final cy = s.socket.dy;
    for (final side in const [-1.0, 1.0]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            s.edge,
            cy + side * s.slotGap - s.slot / 2,
            s.prongs,
            s.slot,
          ),
          Radius.circular(s.slot * 0.3),
        ),
        metal,
      );
    }
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            s.edge - 20,
            cy - s.slotGap - s.slot,
            s.collar + 20,
            2 * (s.slotGap + s.slot),
          ),
          const Radius.circular(6),
        ),
        metal,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_BackPainter old) =>
      old.x != x || old.y != y || old.s != s;
}

/// The current, jumping from his prongs to the socket. Its zigzag changes
/// eight times a second and holds still with him.
class _BoltsPainter extends CustomPainter {
  const _BoltsPainter(
    this.s, {
    required this.x,
    required this.y,
    required this.spark,
    required this.isLive,
  });

  final _Scene s;
  final double x;
  final double y;
  final int spark;
  final bool isLive;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = s.bolt
      ..style = PaintingStyle.stroke
      ..strokeWidth = s.boltWidth
      ..strokeJoin = StrokeJoin.miter;
    final cy = s.socket.dy;
    for (var i = 0; i < 2; i++) {
      final side = i == 1 ? 1.0 : -1.0;
      final xa = s.tip + x + 2;
      final xb = s.rim - 2;
      final ya = cy + side * s.slotGap + y;
      final yb = cy + side * s.slotGap;
      const n = 4;
      final amp = math.min(8, s.slotGap * 0.5);
      double jitter(int q) {
        final v = math.sin((spark + 1) * 78.2 + i * 31.7 + q * 12.9) * 4375.5;
        return (v - v.floorToDouble()) * 4 - 2;
      }

      final path = Path()..moveTo(xa, ya);
      for (var q = 1; q < n; q++) {
        final flip = q % 2 == (spark + i) % 2 ? 1 : -1;
        path.lineTo(
          xa + (xb - xa) * q / n,
          ya + (yb - ya) * q / n + flip * amp + (isLive ? jitter(q) : 0),
        );
      }
      path.lineTo(xb, yb);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_BoltsPainter old) =>
      old.x != x || old.y != y || old.spark != spark || old.s != s;
}
