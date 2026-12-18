import 'dart:math' as math;

import 'package:critalarm/design/design.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_facts.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_kit.dart';
import 'package:flutter/material.dart';

// Illustration colours from the design: the suckers, and the sign's paper
// when the look has no light card.
const Color _sucker = Color(0xFFD98E12);
const Color _cream = Color(0xFFFFFBF5);

/// All arms. Crit is an octopus at the bottom of the phone, with six arms
/// round the sign that carries the alarm, hauling it down. The sign holds
/// the place, the headline, one line to read and a figure in each bottom
/// corner.
///
/// Every arm pulls at once and the sign drops, then it slips back up.
class OctopusLayout extends StatelessWidget {
  const OctopusLayout({required this.facts, required this.box, super.key});

  final AlarmLayoutFacts facts;
  final AlarmStageBox box;

  static const _dropOrder = ['note', 'time', 'num'];

  @override
  Widget build(BuildContext context) {
    final palette = AlarmLayoutPalette.of(context.appColors);
    final type = AlarmLayoutType.of(context);
    final plan = solveLayout<_OctopusPlan>(
      textScale: box.textScale,
      dropOrder: _dropOrder,
      attempt: (dropped, ts, {force = false}) =>
          _plan(palette, type, dropped, ts, force: force),
    );
    return AlarmLayoutClock(
      builder: (context, t) {
        final b = layoutLoop(t, 1.15);
        final k = t == null
            ? 0.0
            : b < 0.16
            ? math.sin(b / 0.16 * math.pi / 2)
            : math.pow(1 - (b - 0.16) / 0.84, 1.5).toDouble();
        final dy = k * plan.haul;
        final wobble = t == null ? 0.0 : math.sin(t * 16);
        final turn = t == null ? 0.0 : math.sin(t * 16 + 0.5);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _ArmsPainter(plan.arms, t: t, dy: dy, under: true),
              ),
            ),
            Transform.translate(
              offset: Offset(0, dy),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fromRect(
                    rect: plan.board,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: plan.paper,
                        borderRadius: BorderRadius.circular(22),
                      ),
                    ),
                  ),
                  ...plan.words,
                ],
              ),
            ),
            Positioned.fill(
              child: CustomPaint(
                painter: _ArmsPainter(plan.arms, t: t, dy: dy, under: false),
              ),
            ),
            Positioned(
              left: plan.faceLeft,
              top: plan.faceTop,
              child: Transform(
                alignment: Alignment.bottomCenter,
                transform: Matrix4.translationValues(wobble * 2.2, k * 2, 0)
                  ..rotateZ(turn * 1.7 * math.pi / 180)
                  ..scaleByDouble(1 + k * 0.035, 1 - k * 0.035, 1, 1),
                child: LayoutFace(
                  style: facts.faceStyle,
                  head: plan.faceSize,
                  t: t,
                  outline: palette.faceInk,
                  showsProps: false,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  _OctopusPlan? _plan(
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
    final bot = h - 4;
    final ink = palette.faceInk;
    final paper =
        firstStandingOff(
          [palette.surface, _cream, palette.strong, ink],
          [palette.canvas],
          1.5,
        ) ??
        _cream;
    final onPaper = AlarmLayoutPalette.contrastOf(ink, paper) >= 4.6
        ? ink
        : _cream;

    final x0 = s ? 24.0 : 28.0;
    final padX = s ? 24.0 : 28.0;
    final padTop = s ? 14.0 : 22.0;
    final padBottom = s ? 20.0 : 30.0;
    final y0 = box.safeTop + (s ? 4 : 10);
    final innerW = w - 2 * x0 - 2 * padX;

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
      type.mono(16 * ts, onPaper, height: 1.25),
      width: innerW,
    );
    LaidText? note;
    if (noteKind != null) {
      note = LaidText(
        facts.factOf(noteKind)!.line,
        facts.noteIsCode
            ? type.mono(15 * ts, onPaper)
            : type.body(16 * ts, onPaper, height: 1.28),
        width: innerW,
        maxLines: 2,
      );
      if (note.isCut && !force) return null;
    }
    final kinds = [?numKind, ?timeKind];
    FactRow? row;
    if (kinds.isNotEmpty) {
      row = layFactRow(
        [for (final k in kinds) facts.factOf(k)!],
        width: innerW,
        sizes: [
          for (final k in kinds)
            k == AlarmFactKind.measure ? (s ? 38.0 : 48.0) : (s ? 28.0 : 34.0),
        ],
        figureAt: (size) => type
            .display(size, onPaper, height: 0.86)
            .copyWith(letterSpacing: -0.05 * size),
        captionStyle: type.body(15 * ts, onPaper, height: 1.18),
        gap: 12,
        captionGap: 6,
      );
      if (row == null && !force) return null;
    }
    final rowGap = s ? 14.0 : 20.0 * ts;

    // He sits on the floor of the screen. The sign gets what is left over
    // his smallest size, his haul and a gap.
    final bounds = FaceBounds.of(facts.faceStyle);
    final least = (tight ? 134.0 : (s ? 172.0 : 220.0));
    final haul = s ? 6.0 : 9.0;
    final gap = s ? 8.0 : 18.0;
    double faceRoom(double size) =>
        bounds.tallAt(size, withProps: false) + size * 0.03 + 2;
    final others =
        padTop +
        padBottom +
        where.height +
        6 +
        (note == null ? 0 : 10 + note.height) +
        (row == null ? 0 : rowGap + row.height);
    final whatRoom = bot - faceRoom(least) - gap - haul - y0 - others;
    TextStyle whatAt(double size) => type.display(size, onPaper);
    final whatSize =
        fitSize(
          facts.what,
          whatAt,
          width: innerW,
          max: s ? 52 : 66,
          min: 24 * math.min(ts, 1.3),
          height: whatRoom,
        ) ??
        (force ? 24 * math.min(ts, 1.3) : null);
    if (whatSize == null) return null;
    final what = LaidText(
      facts.what,
      whatAt(whatSize),
      width: balancedWidth(facts.what, whatAt(whatSize), innerW),
      maxLines: 4,
    );
    if (what.height > whatRoom + 0.5 && !force) return null;

    final boardH = others + what.height;
    final bb = y0 + boardH;
    final room = bot - bb - gap - haul;
    var size = math
        .max(
          120,
          math.min(
            math.min((s ? 210.0 : 258.0), w * 0.64),
            least + math.max(0, whatRoom - what.height),
          ),
        )
        .roundToDouble();
    while (size > 120 && faceRoom(size) > room) {
      size -= 1;
    }
    if (faceRoom(size) > room + 0.5 && !force) return null;
    final fTop = bot - size * 0.03 - bounds.bottomAt(size);

    final left = x0 + padX;
    var y = y0 + padTop;
    final words = <Widget>[where.at(left, y)];
    y += where.height + 6;
    words.add(what.at(left, y));
    y += what.height;
    if (note != null) {
      words.add(note.at(left, y + 10));
      y += 10 + note.height;
    }
    if (row != null) words.addAll(row.at(left, y + rowGap));

    // Six arms: two round each side of the sign, two hooked under its
    // bottom edge, and two splayed on the floor behind him.
    final hw = bounds.halfWidthAt(size);
    final headTop = fTop + bounds.topAt(size, withProps: false);
    final slack = math.max(0, headTop - bb - haul);
    final e = mx - 4;
    final hang = bb - (bb - y0) * 0.42;
    final arms = <_Arm>[];
    for (final side in const [-1.0, 1.0]) {
      double x(double v) => mx + side * v;
      arms
        ..add(
          _Arm(
            over: true,
            grip: true,
            width: s ? 23 : 28,
            end: 8,
            points: [
              Offset(x(hw * 0.62), fTop + size * 0.84),
              Offset(x(hw + 14), fTop + size * 0.66),
              Offset(x(e - 18), fTop + size * 0.3),
              Offset(x(e - 6), bb - 24),
              Offset(x(e - 8), hang),
              Offset(x(e - 25), hang - 22),
              Offset(x(e - 33), hang + 2),
            ],
          ),
        )
        ..add(
          _Arm(
            over: true,
            grip: true,
            width: s ? 22 : 27,
            end: 9,
            points: [
              Offset(x(hw * 0.7), fTop + size * 0.5),
              Offset(x(hw + 10), fTop + size * 0.26),
              Offset(x(hw + 6), bb + slack * 0.35 + 12),
              Offset(x(hw * 0.74), bb - 6),
              Offset(x(hw * 0.5), bb - 12),
              Offset(x(hw * 0.36), bb - 2),
            ],
          ),
        )
        ..add(
          _Arm(
            over: false,
            grip: false,
            width: s ? 24 : 30,
            end: 9,
            points: [
              Offset(x(hw * 0.5), bot - 20),
              Offset(x(hw + 8), bot - 22),
              Offset(x(e - 34), bot - 16),
              Offset(x(e - 10), bot - size * 0.16),
              Offset(x(e - 22), bot - size * 0.28),
              Offset(x(e - 36), bot - size * 0.22),
            ],
          ),
        );
    }

    return _OctopusPlan(
      board: Rect.fromLTWH(x0, y0, w - 2 * x0, boardH),
      paper: paper,
      words: words,
      faceSize: size,
      faceLeft: mx - size / 2,
      faceTop: fTop,
      haul: haul,
      arms: _Arms(
        arms,
        width: w,
        outline: s ? 8 : 10,
        yellow: palette.faceFill,
        ink: ink,
      ),
    );
  }
}

class _OctopusPlan {
  const _OctopusPlan({
    required this.board,
    required this.paper,
    required this.words,
    required this.faceSize,
    required this.faceLeft,
    required this.faceTop,
    required this.haul,
    required this.arms,
  });

  final Rect board;
  final Color paper;
  final List<Widget> words;
  final double faceSize;
  final double faceLeft;
  final double faceTop;
  final double haul;
  final _Arms arms;
}

@immutable
class _Arm {
  const _Arm({
    required this.over,
    required this.grip,
    required this.width,
    required this.end,
    required this.points,
  });

  /// Drawn over the sign, or behind it.
  final bool over;

  /// Holds the sign, so it moves down with it.
  final bool grip;

  /// How thick it is at his body, and at its tip.
  final double width;
  final double end;

  final List<Offset> points;
}

@immutable
class _Arms {
  const _Arms(
    this.list, {
    required this.width,
    required this.outline,
    required this.yellow,
    required this.ink,
  });

  final List<_Arm> list;
  final double width;
  final double outline;
  final Color yellow;
  final Color ink;
}

/// One layer of his arms: the ones behind the sign or the ones over it.
class _ArmsPainter extends CustomPainter {
  const _ArmsPainter(
    this.arms, {
    required this.t,
    required this.dy,
    required this.under,
  });

  final _Arms arms;
  final double? t;
  final double dy;
  final bool under;

  @override
  void paint(Canvas canvas, Size size) {
    final edge = Paint()
      ..color = arms.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = arms.outline
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = arms.yellow;
    final dots = Paint()..color = _sucker;
    final time = t;
    for (var i = 0; i < arms.list.length; i++) {
      final a = arms.list[i];
      if (a.over == under) continue;
      final n = a.points.length;
      final pts = <Offset>[
        for (var j = 0; j < n; j++)
          () {
            final p = a.points[j];
            final q = j / (n - 1);
            final sway = time == null
                ? 0.0
                : math.sin(time * (a.grip ? 7 : 5) + j * 1.2 + i) *
                      (a.grip ? 2 * math.sin(q * math.pi) : 7 * q);
            final pull = a.grip ? dy * ((j - 1) / 2).clamp(0.0, 1.0) : 0.0;
            return Offset(
              (p.dx + sway).clamp(5.0, arms.width - 5),
              p.dy + (a.grip ? pull : sway * 0.5),
            );
          }(),
      ];
      final (body, suckers) = _tube(pts, a.width, a.end);
      canvas
        ..drawPath(body, edge)
        ..drawPath(body, fill)
        ..drawPath(suckers, dots);
    }
  }

  @override
  bool shouldRepaint(_ArmsPainter old) =>
      old.t != t || old.dy != dy || old.arms != arms;
}

/// A tapered arm through [p], [w0] thick at the start and [w1] at the tip,
/// with suckers along it.
(Path, Path) _tube(List<Offset> p, double w0, double w1) {
  const steps = 9;
  Offset at(int i) => p[i.clamp(0, p.length - 1)];
  final line = <Offset>[];
  for (var i = 0; i < p.length - 1; i++) {
    for (var k = 0; k < steps; k++) {
      final u = k / steps;
      final a = at(i - 1);
      final b = at(i);
      final c = at(i + 1);
      final d = at(i + 2);
      double f(double a, double b, double c, double d) =>
          0.5 *
          (2 * b +
              (c - a) * u +
              (2 * a - 5 * b + 4 * c - d) * u * u +
              (3 * b - a - 3 * c + d) * u * u * u);
      line.add(Offset(f(a.dx, b.dx, c.dx, d.dx), f(a.dy, b.dy, c.dy, d.dy)));
    }
  }
  line.add(p.last);
  final n = line.length;
  final left = <Offset>[];
  final right = <Offset>[];
  final suckers = Path();
  for (var i = 0; i < n; i++) {
    final a = line[math.max(0, i - 1)];
    final b = line[math.min(n - 1, i + 1)];
    final d = b - a;
    final l = d.distance == 0 ? 1.0 : d.distance;
    final normal = Offset(-d.dy / l, d.dx / l);
    final half = (w0 + (w1 - w0) * i / (n - 1)) / 2;
    left.add(line[i] + normal * half);
    right.add(line[i] - normal * half);
    if (i > 8 && i < n - 4 && i % 6 == 2) {
      suckers.addOval(Rect.fromCircle(center: line[i], radius: half * 0.3));
    }
  }
  final body = Path()..moveTo(left.first.dx, left.first.dy);
  for (final q in left.skip(1)) {
    body.lineTo(q.dx, q.dy);
  }
  body.arcToPoint(
    right.last,
    radius: Radius.circular(w1 / 2),
    clockwise: false,
  );
  for (final q in right.reversed.skip(1)) {
    body.lineTo(q.dx, q.dy);
  }
  body.close();
  return (body, suckers);
}
