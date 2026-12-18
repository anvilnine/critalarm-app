import 'dart:math' as math;

import 'package:critalarm/design/design.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_facts.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_kit.dart';
import 'package:flutter/material.dart';

/// High water. The page has flooded up to Crit's chin: the headline is
/// still dry above him, and the number and the facts have already gone
/// under. The water stands at the same height whatever the reading, so it
/// is never read as a gauge.
///
/// He treads water. His whole open mouth stays out of it.
class FloodLayout extends StatelessWidget {
  const FloodLayout({required this.facts, required this.box, super.key});

  final AlarmLayoutFacts facts;
  final AlarmStageBox box;

  static const _dropOrder = ['time', 'note'];

  /// The height of a wave crest, and the length of one wave.
  static const double _crest = 8;
  static const double _waveLength = 130;

  @override
  Widget build(BuildContext context) {
    final palette = AlarmLayoutPalette.of(context.appColors);
    final type = AlarmLayoutType.of(context);
    final plan = solveLayout<_FloodPlan>(
      textScale: box.textScale,
      dropOrder: _dropOrder,
      attempt: (dropped, ts, {force = false}) =>
          _plan(palette, type, dropped, ts, force: force),
    );
    return AlarmLayoutClock(
      builder: (context, t) {
        final swing = t == null ? 0.0 : math.sin(t * 2 * math.pi / 1.5);
        final bob = t == null ? 0.0 : swing * 5 - 2;
        final breath = t == null
            ? 0.0
            : math.max(0, math.cos(t * 2 * math.pi / 1.5)).toDouble();
        final drift = t == null ? 0.0 : (t * 80) % _waveLength;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            ...plan.sky,
            Positioned(
              left: plan.faceLeft,
              top: plan.faceTop + bob,
              child: Transform(
                alignment: const Alignment(0, 0.88),
                transform: Matrix4.diagonal3Values(
                  1 + breath * 0.02,
                  1 - breath * 0.03,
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
            Positioned(
              left: 0,
              right: 0,
              top: plan.line - _crest,
              bottom: 12,
              child: CustomPaint(
                painter: _SeaPainter(
                  color: palette.strong,
                  crest: _crest,
                  length: _waveLength,
                  drift: drift,
                ),
              ),
            ),
            ...plan.deep,
          ],
        );
      },
    );
  }

  _FloodPlan? _plan(
    AlarmLayoutPalette palette,
    AlarmLayoutType type,
    Set<String> dropped,
    double ts, {
    required bool force,
  }) {
    final w = box.width;
    final h = box.height;
    final short = box.isShort;
    final safe = box.safeTop;
    final floor = h - 12;
    final top = safe + (short ? 4 : 12);
    final textW = w - 40;

    // Slots, in order, each taking a fact once.
    final pick = AlarmSlotPicker(facts);
    final raftKind = pick.take(const [
      AlarmFactKind.measure,
      AlarmFactKind.since,
      AlarmFactKind.ringing,
    ]);
    final hasMeasure = facts.measure != null;
    final noteKind = dropped.contains('note')
        ? null
        : pick.take([
            if (!(facts.noteIsMessage && hasMeasure)) AlarmFactKind.note,
            AlarmFactKind.lastGood,
            AlarmFactKind.lastAlarm,
          ]);
    final timeKind = dropped.contains('time')
        ? null
        : pick.take(const [
            AlarmFactKind.since,
            AlarmFactKind.lastGood,
            AlarmFactKind.lastAlarm,
            AlarmFactKind.ringing,
          ]);

    // The headline and the place, dry.
    final whereText = facts.where;
    final where = LaidText(
      whereText,
      type.mono(17 * ts, palette.onCanvas),
      width: textW,
    );

    final bounds = FaceBounds.of(facts.faceStyle);
    // The water stops this far under the lowest his mouth goes: the gap,
    // a crest and his bob.
    const dry = 6 + _crest + 4;
    final least = (short ? (ts > 1.1 ? 124.0 : 140.0) : 180.0);
    double wetAt(double size) => bounds.mouth.bottom + dry * 200 / size;
    final crown = math.min(bounds.head.top, bounds.browTop) - 4;
    final tall = (wetAt(least) - crown) / 200;

    var line = (safe + (floor - safe) * (short ? 0.6 : 0.645)).roundToDouble();
    double? whatSize;
    double room = 0;
    for (var k = 0; ; k++) {
      final roomForTitle = math
          .max(
            22,
            line - 8 - least * tall - top - where.height - 8,
          )
          .toDouble();
      whatSize = fitSize(
        facts.what,
        (s) => type.display(s, palette.onCanvas),
        width: textW,
        max: short ? 52 : 84,
        min: 24 * math.min(ts, 1.3),
        height: roomForTitle,
      );
      if (whatSize != null) {
        final what = LaidText(
          facts.what,
          type.display(whatSize, palette.onCanvas),
          width: textW,
          maxLines: 4,
        );
        room = line - (short ? 2 : 8) - top - (what.height + 8 + where.height);
        if (room >= least * tall - 8) break;
      }
      if (k >= 10) {
        if (!force) return null;
        whatSize ??= 24;
        break;
      }
      line += 6;
    }
    final whatStyle = type.display(whatSize, palette.onCanvas);
    final what = LaidText(
      facts.what,
      whatStyle,
      width: balancedWidth(facts.what, whatStyle, textW),
      maxLines: 4,
    );

    final size = math
        .max(least, math.min(w * 0.64, room / tall))
        .roundToDouble();
    final faceX = w - math.max(size * 0.56, w * 0.42);
    final faceTop = line - wetAt(size) * size / 200;

    // Under the water.
    final deepTop = line + _crest + (short ? 14 : 24);
    final deepBottom = h - 28;
    final onStrong = palette.onStrong;
    final deep = <Widget>[];
    var y = deepTop;
    final raft = raftKind == null ? null : facts.factOf(raftKind);
    final note = noteKind == null ? null : facts.factOf(noteKind);
    final isData = raftKind == AlarmFactKind.measure;
    // A sentence under the water is the message: it goes first and
    // biggest, and the phone's own number sinks under it.
    final leads =
        note != null &&
        noteKind == AlarmFactKind.note &&
        !facts.noteIsCode &&
        raft != null &&
        !isData;
    final sayPx = ((short ? 23 : 27) * math.min(ts, 1.15)).roundToDouble();
    if (leads) {
      final sayStyle = type.say(sayPx, onStrong);
      final said = LaidText(
        note.line,
        sayStyle,
        width: balancedWidth(note.line, sayStyle, textW),
        maxLines: 3,
      );
      deep.add(said.at(20, y));
      y += said.height;
    }
    if (raft != null) {
      final whatPx = whatSize;
      final numMax = leads
          ? (sayPx * 0.8).roundToDouble()
          : isData
          ? math
                .min(short ? 64.0 : 92.0, math.max(46, whatPx * 1.06))
                .toDouble()
          : math.max(26, whatPx * 0.55).toDouble();
      final numMin = leads ? 19.0 : 24.0;
      TextStyle numStyle(double s) => type
          .display(s, onStrong, height: 0.84)
          .copyWith(
            letterSpacing: -0.055 * s,
          );
      if (leads) {
        y += 10;
        final unitProbe = LaidText(
          raft.caption,
          type.body(17 * ts, onStrong, height: 1.25),
          width: textW,
        );
        final numSize =
            fitSize(
              raft.figure,
              numStyle,
              width: textW - 8 - math.min(unitProbe.usedWidth, textW * 0.5),
              max: numMax,
              min: numMin,
              lines: 1,
            ) ??
            (force ? numMin : null);
        if (numSize == null) return null;
        final num = LaidText(
          raft.figure,
          numStyle(numSize),
          width: textW,
        ).tight();
        final unit = LaidText(
          raft.caption,
          type.body(17 * ts, onStrong, height: 1.25),
          width: textW - num.usedWidth - 8,
        );
        // Side by side on one baseline.
        final base = math.max(num.firstBaseline, unit.firstBaseline);
        deep
          ..add(num.at(20, y + base - num.firstBaseline))
          ..add(unit.at(20 + num.usedWidth + 8, y + base - unit.firstBaseline));
        y += math.max(
          base - num.firstBaseline + num.height,
          base - unit.firstBaseline + unit.height,
        );
      } else {
        final numSize =
            fitSize(
              raft.figure,
              numStyle,
              width: textW,
              max: numMax,
              min: numMin,
              lines: 1,
            ) ??
            (force ? numMin : null);
        if (numSize == null) return null;
        final num = LaidText(raft.figure, numStyle(numSize), width: textW);
        deep.add(num.at(20, y));
        y += num.height + 8;
        final unit = LaidText(
          raft.caption,
          type.body(17 * ts, onStrong, height: 1.25),
          width: textW,
          maxLines: 2,
        );
        if (unit.isCut && !force) return null;
        deep.add(unit.at(20, y));
        y += unit.height;
      }
    }
    // The rest sit on the bottom.
    final bottomLines = <LaidText>[];
    if (note != null && !leads) {
      final isCode = noteKind == AlarmFactKind.note && facts.noteIsCode;
      bottomLines.add(
        LaidText(
          note.line,
          isCode
              ? type.mono(15 * ts, onStrong, height: 1.4)
              : type.say(22 * math.min(ts, 1.2), onStrong),
          width: textW,
          maxLines: 2,
        ),
      );
    }
    if (timeKind != null) {
      bottomLines.add(
        LaidText(
          facts.factOf(timeKind)!.line,
          type.body(17 * ts, onStrong),
          width: textW,
          maxLines: 2,
        ),
      );
    }
    // A line that needs more than its two lines costs a fact instead.
    if (bottomLines.any((l) => l.isCut) && !force) return null;
    var bottomH = 0.0;
    for (var i = 0; i < bottomLines.length; i++) {
      bottomH += bottomLines[i].height + (i > 0 ? 8 : 0);
    }
    if (bottomLines.isNotEmpty && y + 10 + bottomH > deepBottom + 0.5) {
      if (!force) return null;
    }
    var by = deepBottom - bottomH;
    for (var i = 0; i < bottomLines.length; i++) {
      if (i > 0) by += 8;
      deep.add(bottomLines[i].at(20, by));
      by += bottomLines[i].height;
    }
    if (y > deepBottom + 0.5 && !force) return null;

    return _FloodPlan(
      sky: [what.at(20, top), where.at(20, top + what.height + 8)],
      deep: deep,
      line: line,
      faceSize: size,
      faceLeft: faceX - size / 2,
      faceTop: faceTop,
    );
  }
}

class _FloodPlan {
  const _FloodPlan({
    required this.sky,
    required this.deep,
    required this.line,
    required this.faceSize,
    required this.faceLeft,
    required this.faceTop,
  });

  final List<Widget> sky;
  final List<Widget> deep;
  final double line;
  final double faceSize;
  final double faceLeft;
  final double faceTop;
}

/// The water: a row of waves on top, flat below, the bottom corners
/// rounded like the screen's.
class _SeaPainter extends CustomPainter {
  const _SeaPainter({
    required this.color,
    required this.crest,
    required this.length,
    required this.drift,
  });

  final Color color;
  final double crest;
  final double length;
  final double drift;

  @override
  void paint(Canvas canvas, Size size) {
    final a = crest;
    final l = length;
    final path = Path()..moveTo(-drift - l, a);
    for (var x = -drift - l; x < size.width + l; x += l) {
      path
        ..cubicTo(x + l * 0.18, -a * 0.3, x + l * 0.32, -a * 0.3, x + l / 2, a)
        ..cubicTo(
          x + l * 0.68,
          a * 2.3,
          x + l * 0.82,
          a * 2.3,
          x + l,
          a,
        );
    }
    path
      ..lineTo(size.width + l, size.height)
      ..lineTo(-drift - l, size.height)
      ..close();
    canvas
      ..save()
      ..clipRRect(
        RRect.fromRectAndCorners(
          Offset.zero & size,
          bottomLeft: const Radius.circular(26),
          bottomRight: const Radius.circular(26),
        ),
      )
      ..drawPath(path, Paint()..color = color)
      ..restore();
  }

  @override
  bool shouldRepaint(_SeaPainter old) =>
      old.drift != drift || old.color != color;
}
