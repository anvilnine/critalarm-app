import 'dart:math' as math;

import 'package:critalarm/design/design.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_facts.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_kit.dart';
import 'package:flutter/material.dart';

/// Height chart. The rules across the wall are the scale, the thick one is
/// the limit, and the top of Crit's head is the reading. He holds the name
/// board, which always reaches his chin and never his mouth.
///
/// He shakes so hard the board rattles.
class LineupLayout extends StatelessWidget {
  const LineupLayout({required this.facts, required this.box, super.key});

  final AlarmLayoutFacts facts;
  final AlarmStageBox box;

  static const _dropOrder = ['note', 'time'];

  @override
  Widget build(BuildContext context) {
    final palette = AlarmLayoutPalette.of(context.appColors);
    final type = AlarmLayoutType.of(context);
    final plan = solveLayout<_LineupPlan>(
      textScale: box.textScale,
      dropOrder: _dropOrder,
      attempt: (dropped, ts, {force = false}) =>
          _plan(palette, type, dropped, ts, force: force),
    );
    return AlarmLayoutClock(
      builder: (context, t) {
        final b = layoutLoop(t, 1.3);
        final k = t == null || b >= 0.5 ? 0.0 : math.sin(b / 0.5 * math.pi);
        final j = t == null ? 0.0 : math.sin(t * 34) * k;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            ...plan.wall,
            Positioned(
              left: plan.faceLeft + j * 4,
              top: plan.faceTop + k * 5,
              child: Transform(
                alignment: Alignment.bottomCenter,
                transform: Matrix4.diagonal3Values(
                  1 + k * 0.02,
                  1 - k * 0.03,
                  1,
                ),
                child: LayoutFace(
                  style: facts.faceStyle,
                  head: plan.faceSize,
                  t: t,
                  outline: palette.headOutline,
                  showsProps: false,
                  showsFx: (fx) => const {
                    RingFxKind.teeth,
                    RingFxKind.blush,
                    RingFxKind.angerVein,
                    RingFxKind.drip,
                  }.contains(fx.kind),
                ),
              ),
            ),
            Positioned(
              left: 14 - j * 2,
              right: 14 + j * 2,
              top: plan.boardTop + j.abs() * 2,
              height: plan.boardHeight,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: palette.strong,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Stack(children: plan.board),
              ),
            ),
          ],
        );
      },
    );
  }

  _LineupPlan? _plan(
    AlarmLayoutPalette palette,
    AlarmLayoutType type,
    Set<String> dropped,
    double ts, {
    required bool force,
  }) {
    final w = box.width;
    final h = box.height;
    final short = box.isShort;
    final y0 = box.safeTop + 14;
    final ink = palette.onCanvas;
    final onBoard = palette.onStrong;

    final pick = AlarmSlotPicker(facts);
    final tallKind = pick.take(const [
      AlarmFactKind.measure,
      AlarmFactKind.ringing,
      AlarmFactKind.joined,
    ]);
    final noteKind = dropped.contains('note')
        ? null
        : pick.take([
            if (!(facts.noteIsMessage && facts.measure != null))
              AlarmFactKind.note,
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

    // The board: the name, the place, then a line or two.
    final innerW = w - 28 - 40;
    final where = LaidText(
      facts.where,
      type.mono(17 * ts, onBoard),
      width: innerW,
    );
    final lines = <LaidText>[
      for (final k in [noteKind, timeKind])
        if (k != null)
          LaidText(
            facts.factOf(k)!.line,
            k == AlarmFactKind.note && facts.noteIsCode
                ? type.mono(15 * ts, onBoard, height: 1.4)
                : type.body(16 * ts, onBoard, height: 1.35),
            width: innerW,
            maxLines: 2,
          ),
    ];
    // A line that needs more than its two lines costs a fact instead.
    if (lines.any((l) => l.isCut) && !force) return null;
    final linesH = lines.isEmpty
        ? 0.0
        : lines.fold<double>(0, (a, l) => a + l.height) +
              12 +
              3 * (lines.length - 1);
    final restH = 8 + where.height + linesH + 40;

    // The reading stands on the rule at his crown.
    final tall = tallKind == null ? null : facts.factOf(tallKind);
    final gauge = tallKind == AlarmFactKind.measure ? facts.gauge : null;
    final counted =
        tallKind == AlarmFactKind.measure &&
        (facts.gauge != null || facts.share != null);
    final unitText = tall == null
        ? ''
        : gauge != null && gauge.label.isNotEmpty
        ? gauge.label
        : tall.caption;
    var unit = LaidText(unitText, type.body(16 * ts, ink, height: 1), width: w);
    double numSize = 0;
    LaidText? num;
    if (tall != null) {
      final big = tallKind == AlarmFactKind.measure;
      TextStyle numStyle(double s) =>
          type.display(s, ink, height: 0.8).copyWith(letterSpacing: -0.05 * s);
      numSize =
          fitSize(
            tall.figure,
            numStyle,
            width: w - 40 - unit.usedWidth - 14,
            max: big ? (short ? 58 : 84) : (short ? 26 : 34),
            min: 24,
            lines: 1,
          ) ??
          (force ? 24 : -1);
      if (numSize < 0) return null;
      num = LaidText(tall.figure, numStyle(numSize), width: w).tight();
    }
    final crown = (y0 + numSize * 0.8 + (tall != null ? 12 : 10))
        .roundToDouble();

    final bounds = FaceBounds.of(facts.faceStyle);
    final headTop = math.min(bounds.head.top, bounds.browTop);
    final lo = short ? 132.0 : 170.0;
    var size = (short ? (ts > 1.1 ? 180.0 : 236.0) : w * 0.78).roundToDouble();
    final whatMax = short ? 52.0 : 80.0;
    TextStyle whatAt(double s) => type.display(s, onBoard);
    final best =
        fitSize(facts.what, whatAt, width: innerW, max: whatMax, min: 24) ?? 24;
    double? whatSize;
    double mouthClear(double s) =>
        bounds.mouth.bottom * s / 200 + math.max(s * 0.03, 8) + 5;
    for (; ; size -= 8) {
      final pTop = headTop * size / 200;
      // The board may cover his chin, never his mouth. He drops 5 when he
      // shakes.
      final room = h - 14 - (crown - pTop + mouthClear(size)) - restH;
      whatSize = fitSize(
        facts.what,
        whatAt,
        width: innerW,
        max: whatMax,
        min: 24 * math.min(ts, 1.3),
        height: math.max(20, room),
      );
      if (whatSize != null &&
          (whatSize >= math.min(best, short ? 36 : 46) || size <= lo)) {
        break;
      }
      if (size <= lo) {
        if (!force) return null;
        whatSize ??= 24;
        break;
      }
    }
    final whatStyle = whatAt(whatSize);
    final what = LaidText(
      facts.what,
      whatStyle,
      width: balancedWidth(facts.what, whatStyle, innerW),
      maxLines: 4,
    );
    final pTop = headTop * size / 200;
    final faceTop = crown - pTop;
    var boardH = what.height + restH;
    var boardTop = h - 14 - boardH;
    final chinUnits = math.max(
      bounds.head.bottom,
      bounds.mouth.bottom + FaceBounds.mouthGap * 200 / size,
    );
    final chin = faceTop + chinUnits * size / 200;
    // It always reaches his chin, so he is holding it.
    final grip = math.max(chin - size * 0.06, faceTop + mouthClear(size));
    var padTop = 20.0;
    final spare = boardTop - grip;
    if (spare > 0) {
      padTop += spare / 2;
      boardH += spare;
      boardTop = h - 14 - boardH;
    }
    if (boardTop < faceTop + mouthClear(size) - 0.5 && !force) return null;
    final cx = math.min(w - size * 0.47, w * 0.6).roundToDouble();

    final board = <Widget>[];
    var y = padTop;
    board.add(what.at(20, y));
    y += what.height + 8;
    board.add(where.at(20, y));
    y += where.height;
    for (var i = 0; i < lines.length; i++) {
      y += i == 0 ? 12 : 3;
      board.add(lines[i].at(20, y));
      y += lines[i].height;
    }

    // The scale: his crown is the reading, the board is the bottom.
    final wall = <Widget>[];
    void rule(double y, double thick) => wall.add(
      Positioned(
        left: 0,
        right: 0,
        top: y - thick / 2,
        height: thick,
        child: ColoredBox(color: ink),
      ),
    );
    final bottom = boardTop - 14;
    var now = 1.0;
    var low = 0.0;
    double? limit;
    var suffix = '';
    if (gauge != null) {
      now = gauge.now;
      limit = gauge.limit;
      low = gauge.floor;
      suffix = gauge.unit;
    } else if (facts.share != null && tallKind == AlarmFactKind.measure) {
      now = facts.share!.count.toDouble();
    }
    double yOf(double v) =>
        crown +
        (v - now) / (low - now == 0 ? -1 : low - now) * (bottom - crown);
    rule(crown, 8);
    final taken = <(double, double)>[];
    final th = 15 * ts;
    final edge = cx - size * 0.44;
    final tickStyle = type.body(15 * ts, ink, height: 1);
    bool label(double y, String text) {
      final a = y - th - 5;
      final b = y - 3;
      if (a < crown + 6 || taken.any((r) => a < r.$2 && b > r.$1)) {
        return false;
      }
      final t = LaidText(text, tickStyle, width: w).tight();
      if (20 + t.usedWidth > edge - 4) return false;
      wall.add(t.at(20, a));
      taken.add((a, b));
      return true;
    }

    var tellLimit = false;
    if (limit != null && gauge?.limitLabel != null) {
      final y = yOf(limit);
      if (y > crown + 8 && y < bottom + 1) {
        rule(y, 5);
        if (!label(y, gauge!.limitLabel!)) {
          final t = LaidText(gauge.limitLabel!, tickStyle, width: w).tight();
          if (20 + t.usedWidth > edge - 4 || y + 8 + th > bottom) {
            tellLimit = true;
          } else {
            wall.add(t.at(20, y + 8));
            taken.add((y + 8, y + 8 + th));
          }
        }
      } else {
        tellLimit = true;
      }
    }
    if (!counted) {
      // A bare wall, always the same.
      for (final q in const [0.28, 0.62, 0.95]) {
        rule(crown + (bottom - crown) * q, 2);
      }
    } else {
      final span = now - low;
      final raw = span.abs() / 5;
      final mag = math
          .pow(10, (math.log(raw == 0 ? 1 : raw) / math.ln10).floor())
          .toDouble();
      final step = [1, 2, 5, 10]
          .map((k) => k * mag)
          .firstWhere(
            (s) => s >= raw,
            orElse: () => 1,
          );
      final from = (math.min(low, now) / step - 1e-9).ceil() * step;
      for (var v = from; v <= math.max(low, now) + 1e-9; v += step) {
        final y = yOf(v);
        if (y - crown < 18 ||
            (limit != null && (y - yOf(limit)).abs() < th * 3.2) ||
            y > bottom + 2 ||
            taken.any((r) => y > r.$1 - 3 && y < r.$2 + 3)) {
          continue;
        }
        rule(y, 2);
        label(y, '${_number(v)}$suffix');
      }
    }

    // The reading and what it measures, on the top rule.
    if (num != null) {
      wall.add(num.at(20, y0));
      final unitLeft = 20 + num.usedWidth + 12;
      if (tellLimit) {
        // What it measures and its limit, in two lines beside the
        // reading, a little smaller where a wide face needs it.
        for (var s = 16 * ts; ; s -= 1) {
          unit = LaidText(
            tall!.caption,
            type.body(s, ink, height: 1.15),
            width: w - 14 - unitLeft,
            maxLines: 2,
          );
          if (!unit.isCut || s <= 11) break;
        }
        wall.add(unit.at(unitLeft, y0 + numSize * 0.755 - unit.height));
      } else {
        unit = unit.tight();
        wall.add(unit.at(unitLeft, y0 + numSize * 0.755 - 16 * ts * 0.86));
      }
    }

    return _LineupPlan(
      wall: wall,
      board: board,
      boardTop: boardTop,
      boardHeight: boardH,
      faceSize: size,
      faceLeft: cx - size / 2,
      faceTop: faceTop,
    );
  }

  static String _number(double v) {
    final r = (v * 1000).round() / 1000;
    if (r == r.roundToDouble()) return r.round().toString();
    return r.toString();
  }
}

class _LineupPlan {
  const _LineupPlan({
    required this.wall,
    required this.board,
    required this.boardTop,
    required this.boardHeight,
    required this.faceSize,
    required this.faceLeft,
    required this.faceTop,
  });

  final List<Widget> wall;
  final List<Widget> board;
  final double boardTop;
  final double boardHeight;
  final double faceSize;
  final double faceLeft;
  final double faceTop;
}
