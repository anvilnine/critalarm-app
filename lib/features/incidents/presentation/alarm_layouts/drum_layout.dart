import 'dart:math' as math;

import 'package:critalarm/design/design.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_facts.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_kit.dart';
import 'package:flutter/material.dart';

// Illustration colours from the design: the machine's dark trim, its pale
// paper where the look has no light card, the display's yellow type, and
// black for darkening the glass.
const Color _soot = Color(0xFF1A140F);
const Color _cream = Color(0xFFFFFBF5);
const Color _lcdYellow = Color(0xFFFFC93C);
const Color _black = Color(0xFF000000);

/// Spin cycle. The place is a washing machine with its name on the panel,
/// and Crit is tumbling round in the drum behind the glass. The suds stand
/// at one height in every state, so nobody reads them as a gauge.
///
/// He is carried up the side of the drum, dropped, and carried up again.
/// One round is 1.7 s.
class DrumLayout extends StatelessWidget {
  const DrumLayout({required this.facts, required this.box, super.key});

  final AlarmLayoutFacts facts;
  final AlarmStageBox box;

  static const _dropOrder = ['note', 'big', 'time'];

  @override
  Widget build(BuildContext context) {
    final palette = AlarmLayoutPalette.of(context.appColors);
    final type = AlarmLayoutType.of(context);
    final plan = solveLayout<_DrumPlan>(
      textScale: box.textScale,
      dropOrder: _dropOrder,
      attempt: (dropped, ts, {force = false}) =>
          _plan(palette, type, dropped, ts, force: force),
    );
    final r = plan.drum.r;
    return AlarmLayoutClock(
      builder: (context, t) {
        final pose = _drumPose(t, reach: plan.reach, r: r);
        final shake = t == null
            ? Offset.zero
            : Offset(math.sin(t * 23) * 1.6, math.sin(t * 31) * 1.2);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Transform.translate(
              offset: shake,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: RepaintBoundary(
                      child: CustomPaint(painter: _BodyPainter(plan.drum)),
                    ),
                  ),
                  Positioned(
                    left: plan.drum.centre.dx - r,
                    top: plan.drum.centre.dy - r,
                    width: 2 * r,
                    height: 2 * r,
                    child: ClipOval(
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _GlassPainter(plan.drum, t: t),
                            ),
                          ),
                          Positioned(
                            left: r - plan.faceSize / 2,
                            top: r - plan.faceSize / 2,
                            child: Transform(
                              alignment: Alignment.center,
                              transform:
                                  Matrix4.translationValues(pose.x, pose.y, 0)
                                    ..rotateZ(pose.turn)
                                    ..scaleByDouble(pose.sx, pose.sy, 1, 1),
                              child: LayoutFace(
                                style: facts.faceStyle,
                                head: plan.faceSize,
                                t: t,
                                outline: plan.outline,
                                showsProps: false,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            ...plan.words,
          ],
        );
      },
    );
  }

  _DrumPlan? _plan(
    AlarmLayoutPalette palette,
    AlarmLayoutType type,
    Set<String> dropped,
    double ts, {
    required bool force,
  }) {
    double contrast(Color a, Color b) => AlarmLayoutPalette.contrastOf(a, b);
    final canvas = palette.canvas;
    final paper =
        firstStandingOff(
          [palette.surface, palette.strong, _cream],
          [canvas],
          1.4,
        ) ??
        _cream;
    final ink = contrast(_soot, paper) >= 4.6 ? _soot : _cream;
    final deep = firstStandingOff([_soot, canvas, _cream], [paper], 3) ?? _soot;

    final w = box.width;
    final s = box.isShort;
    final tight = s && ts > 1.1;
    const x0 = 12.0;
    final x1 = w - 12;
    final top = box.safeTop + (s ? -2 : 0);
    final bot = box.height - 14;
    const pad = 18.0;
    final innerW = x1 - x0 - 2 * pad;

    // Slots, in order, each taking a fact once.
    final pick = AlarmSlotPicker(facts);
    final bigKind = dropped.contains('big')
        ? null
        : pick.take(const [
            AlarmFactKind.measure,
            AlarmFactKind.lastGood,
            AlarmFactKind.lastAlarm,
          ]);
    final timeKind = dropped.contains('time')
        ? null
        : pick.take(const [
            AlarmFactKind.since,
            AlarmFactKind.ringing,
            AlarmFactKind.lastGood,
            AlarmFactKind.lastAlarm,
          ]);
    final noteKind = dropped.contains('note')
        ? null
        : pick.take([
            if (!facts.noteRepeatsShown) AlarmFactKind.note,
            AlarmFactKind.lastAlarm,
          ]);

    // The panel: the name plate on the left, the display on the right.
    final py = top + (tight ? 8 : 12);
    final lcdInk = contrast(deep, _lcdYellow) > 4.5
        ? _lcdYellow
        : (ink == _soot ? _cream : _soot);
    LaidText lcdText(String text, double spacing) => LaidText(
      text,
      type
          .mono(15 * ts, lcdInk, height: 1.2)
          .copyWith(fontWeight: FontWeight.w700, letterSpacing: spacing * ts),
      width: 10000,
      maxLines: 1,
    );
    final timeFact = timeKind == null ? null : facts.factOf(timeKind);
    var lcd = timeFact == null ? null : lcdText(timeFact.line, -0.6);
    var lcdPadX = 12.0;
    double lcdW() => lcd == null ? 0 : lcd.usedWidth + 2 * lcdPadX + 1;
    TextStyle whereAt(double px) =>
        type.mono(px, ink, height: 1.2).copyWith(fontWeight: FontWeight.w700);
    LaidText layWhere(double px) => LaidText(
      facts.whereShort,
      whereAt(px),
      width: innerW + 4 - (lcd == null ? 0 : lcdW() + 12),
    );
    var where = layWhere(17 * ts);
    // A long name keeps its line: the display says less.
    if (lcd != null && where.lineCount > 1) {
      lcdPadX = 9;
      lcd = lcdText(timeFact!.line, -0.85);
      where = layWhere(15 * ts);
    }
    if (lcd != null && where.lineCount > 1) {
      lcdPadX = 12;
      lcd = lcdText(timeFact!.figure, -0.6);
      where = layWhere(17 * ts);
    }
    // A name that still does not fit beside the display keeps the row to
    // itself, and only the display goes.
    if (lcd != null && !wordsFit(facts.whereShort, where.style, where.width)) {
      lcd = null;
      where = layWhere(17 * ts);
    }
    if (!wordsFit(facts.whereShort, where.style, where.width) && !force) {
      return null;
    }
    final lcdH = lcd == null ? 0.0 : lcd.height + 18;
    final ph = math.max(where.height, lcdH);
    final line = py + ph + (tight ? 8 : 12);
    final y0 = line + (tight ? 8 : 16);

    // The foot: a figure and a line to read, side by side.
    final hard = bigKind == AlarmFactKind.measure;
    final lead =
        noteKind != null && !hard && noteKind != AlarmFactKind.lastAlarm;
    final footW = innerW;
    final footBottom = bot - (tight ? 10 : 16);
    final bigFact = bigKind == null ? null : facts.factOf(bigKind);
    final mono = type.isMonoDisplay;
    double figureCap(double whatPx) {
      if (bigFact == null) return 0;
      final base = lead && bigKind == AlarmFactKind.lastAlarm
          ? 16 * math.min(ts, 1.2)
          : lead
          ? 20 * math.min(ts, 1.15)
          : !hard
          ? (s ? 24.0 : 28.0)
          : (s ? 30.0 : 40.0);
      final cap = math.max(
        math.min(base.toDouble(), whatPx * 0.8),
        14 * ts * 1.2,
      );
      return math.min(
        cap,
        (noteKind != null ? 150 : 250) /
            (bigFact.figure.length * (mono ? 0.56 : 0.48)),
      );
    }

    final captionStyle = type.body(14 * ts, ink, height: 1.2);
    TextStyle figureAt(double px) =>
        type.display(px, ink, height: 0.9).copyWith(letterSpacing: -0.045 * px);
    ({List<Widget> Function(double top) at, double height})? layFoot(
      double whatPx,
    ) {
      LaidFact? big;
      var bigW = 0.0;
      if (bigFact != null) {
        final most = noteKind != null ? footW * 0.56 : footW;
        final align = lead ? TextAlign.end : TextAlign.start;
        for (var px = figureCap(whatPx); px >= 13; px -= 1) {
          final probe = LaidFact.lay(
            bigFact,
            figureAt(px),
            captionStyle,
            width: most,
            align: align,
          );
          final used = math.max(
            probe.figure.usedWidth,
            probe.caption?.usedWidth ?? 0,
          );
          final f = LaidFact.lay(
            bigFact,
            figureAt(px),
            captionStyle,
            width: used.ceilToDouble() + 1,
            align: align,
          );
          if (f.fits) {
            big = f;
            bigW = f.figure.width;
            break;
          }
        }
        if (big == null) return null;
      }
      LaidText? note;
      if (noteKind != null) {
        final style = noteKind == AlarmFactKind.note && facts.noteIsCode
            ? type.mono(15 * ts, ink, height: 1.35)
            : lead
            ? type.say(20 * math.min(ts, 1.2), ink, height: 1.12)
            : type.body(16 * ts, ink, height: 1.28);
        final nw = footW - (big == null ? 0 : bigW + 16);
        final text = facts.factOf(noteKind)!.line;
        if (nw < 60 || !wordsFit(text, style, nw)) return null;
        note = LaidText(text, style, width: nw, maxLines: s ? 2 : 3);
        if (note.isCut) return null;
      }
      final h = math.max(big?.height ?? 0.0, note?.height ?? 0.0);
      const left = x0 + pad;
      return (
        height: h,
        at: (double y) {
          final out = <Widget>[];
          if (lead) {
            if (note != null) {
              out.add(note.at(left, y + (h - note.height) / 2));
            }
            if (big != null) {
              out.addAll(
                big.at(left + footW - bigW, y + (h - big.height) / 2),
              );
            }
          } else {
            if (big != null) {
              out.addAll(big.at(left, y + (h - big.height) / 2));
            }
            if (note != null) {
              out.add(
                note.at(
                  left + (big == null ? 0 : bigW + 16),
                  y + (h - note.height) / 2,
                ),
              );
            }
          }
          return out;
        },
      );
    }

    var foot = layFoot(1000);
    if (foot == null && (bigFact != null || noteKind != null) && !force) {
      return null;
    }
    double footTop() => foot == null ? bot - 6 : footBottom - foot.height;

    // The headline, then the biggest drum that fits under it.
    final minD = tight ? 172.0 : (s ? 200.0 : 276.0);
    final gap = tight ? 8.0 : 14.0;
    TextStyle whatAt(double px) => type.display(px, ink);
    final whatRoom = footTop() - y0 - minD - 2 * gap;
    var whatSize = fitSize(
      facts.what,
      whatAt,
      width: innerW,
      max: s ? 42 : (mono ? 52 : 64),
      min: 24,
      height: whatRoom,
    );
    if (whatSize == null) {
      if (!force) return null;
      whatSize = 24;
    }
    // A short headline keeps to two lines.
    if (facts.what.length < 22 &&
        LaidText(facts.what, whatAt(whatSize), width: innerW).lineCount > 2) {
      whatSize =
          fitSize(
            facts.what,
            whatAt,
            width: innerW,
            max: whatSize,
            min: 24,
            lines: 2,
            height: whatRoom,
          ) ??
          whatSize;
    }
    final what = LaidText(
      facts.what,
      whatAt(whatSize),
      width: balancedWidth(facts.what, whatAt(whatSize), innerW),
      maxLines: 4,
    );
    foot = layFoot(whatSize) ?? foot;
    final y1 = y0 + what.height + gap;
    final ft = footTop();
    final d = math.min(x1 - x0 - 34, ft - gap - y1).floorToDouble();
    if (d < minD - 2 && !force) return null;
    final cx = w / 2;
    final cy = (y1 + ft - gap + (tight ? 0 : 4)) / 2;
    final rOuter = math.max(40, d / 2).toDouble();
    final rim = math.max(9, d * 0.045).toDouble();
    final r = rOuter - rim;

    // He tumbles all the way round, so his open mouth stays inside the
    // glass at every turn, landing squash included: the far corner of its
    // box, with the room it keeps, never passes the rim. A mouth that
    // drops low makes a smaller head.
    const glassGap = 4.0;
    final bounds = FaceBounds.of(facts.faceStyle);
    final m = bounds.mouth.inflate(6);
    final far200 = [
      m.topLeft,
      m.topRight,
      m.bottomLeft,
      m.bottomRight,
    ].map((p) => (p - const Offset(100, 100)).distance).reduce(math.max);
    final scream = facts.faceStyle == RingingStyle.scream;
    final size = math
        .max(
          120,
          math.min(
            r * (scream ? 1.56 : 1.5),
            (r - glassGap) / (far200 * _landWide / 200),
          ),
        )
        .roundToDouble();
    final far = far200 * size / 200 * _landWide;
    final reach = math
        .max(
          0,
          math.min(
            r - size * 0.5 - 2,
            r - far - glassGap - r * _landDrop,
          ),
        )
        .toDouble();

    final own = contrast(deep, palette.faceFill) < 1.2;
    final glass = own ? mixColor(paper, _black, 0.4) : deep;
    final foam = own ? mixColor(paper, palette.faceFill, 0.3) : paper;

    final words = <Widget>[where.at(x0 + pad, py + (ph - where.height) / 2)];
    if (lcd != null) {
      final lw = lcdW();
      words.add(
        Positioned(
          left: w - (w - x1 + pad - 4) - lw,
          top: py + (ph - lcdH) / 2,
          child: Container(
            width: lw,
            height: lcdH,
            padding: EdgeInsets.symmetric(horizontal: lcdPadX, vertical: 9),
            decoration: BoxDecoration(
              color: deep,
              borderRadius: BorderRadius.circular(9),
            ),
            child: lcd.widget(),
          ),
        ),
      );
    }
    words.add(what.at(x0 + pad, y0));
    if (foot != null) words.addAll(foot.at(footTop()));

    return _DrumPlan(
      words: words,
      faceSize: size,
      reach: reach,
      outline: contrast(deep, palette.faceFill) < 1.7 ? _soot : deep,
      drum: _Drum(
        body: Rect.fromLTRB(x0, top, x1, bot),
        line: line,
        centre: Offset(cx, cy),
        outer: rOuter,
        rim: rim,
        r: r,
        paper: paper,
        deep: deep,
        glass: glass,
        foam: foam,
      ),
    );
  }
}

// How much wider he lands, and how far further down, as parts of the
// drum's radius.
const double _landWide = 1.12;
const double _landDrop = 0.05;

/// Where Crit is in the drum at [t] seconds, or his still pose at null:
/// carried up the side, then dropped to land squashed at the bottom.
/// [reach] is how far from the middle he may go, [r] the glass's radius.
({double x, double y, double turn, double sx, double sy}) _drumPose(
  double? t, {
  required double reach,
  required double r,
}) {
  if (t == null) return (x: 0, y: reach * 0.62, turn: 0, sx: 1, sy: 1);
  const tau = 2 * math.pi;
  // How far round he is carried, from the bottom.
  const a0 = 2.25;
  final raw = (t + 1.45) / 1.7;
  final u = raw - raw.floorToDouble();
  if (u < 0.56) {
    final a = a0 * math.pow(u / 0.56, 1.25);
    return (
      x: -math.sin(a) * reach,
      y: math.cos(a) * reach,
      turn: a,
      sx: 1,
      sy: 1,
    );
  }
  final q = (u - 0.56) / 0.44;
  final k = math.min(1, q / 0.8).toDouble();
  final xa = -math.sin(a0) * reach;
  final ya = math.cos(a0) * reach;
  final land = q > 0.8 ? math.sin((q - 0.8) / 0.2 * math.pi) : 0.0;
  return (
    x: xa * (1 - k),
    y: ya + (reach - ya) * k * k + land * r * _landDrop,
    turn: a0 + (tau - a0) * k,
    sx: 1 + land * (_landWide - 1),
    sy: 1 - land * 0.14,
  );
}

class _DrumPlan {
  const _DrumPlan({
    required this.words,
    required this.faceSize,
    required this.reach,
    required this.outline,
    required this.drum,
  });

  final List<Widget> words;
  final double faceSize;

  /// How far from the middle of the glass he may tumble.
  final double reach;
  final Color outline;
  final _Drum drum;
}

@immutable
class _Drum {
  const _Drum({
    required this.body,
    required this.line,
    required this.centre,
    required this.outer,
    required this.rim,
    required this.r,
    required this.paper,
    required this.deep,
    required this.glass,
    required this.foam,
  });

  /// The machine's front, and the rule under its panel.
  final Rect body;
  final double line;

  /// The door: its middle, its outer radius, its rim and the glass inside.
  final Offset centre;
  final double outer;
  final double rim;
  final double r;

  final Color paper;
  final Color deep;
  final Color glass;
  final Color foam;
}

/// The machine: feet, front, the rule under the panel, the hinge, the
/// handle and the door ring. Never moves on its own.
class _BodyPainter extends CustomPainter {
  const _BodyPainter(this.d);

  final _Drum d;

  @override
  void paint(Canvas canvas, Size size) {
    final deep = Paint()..color = d.deep;
    final b = d.body;
    final c = d.centre;
    final big = d.outer;
    RRect round(double l, double t, double w, double h, double r) =>
        RRect.fromRectAndRadius(Rect.fromLTWH(l, t, w, h), Radius.circular(r));
    canvas
      ..drawRRect(round(b.left + 22, b.bottom - 10, 44, 18, 6), deep)
      ..drawRRect(round(b.right - 66, b.bottom - 10, 44, 18, 6), deep)
      ..drawRRect(
        RRect.fromRectAndRadius(b, const Radius.circular(26)),
        Paint()..color = d.paper,
      )
      ..drawRect(Rect.fromLTWH(b.left, d.line, b.width, 4), deep)
      ..drawRRect(round(c.dx + big - 8, c.dy - 24, 24, 48, 10), deep)
      ..drawRRect(
        round(c.dx - big - 10, c.dy - big * 0.42, 18, big * 0.24, 6),
        deep,
      )
      ..drawRRect(
        round(c.dx - big - 10, c.dy + big * 0.2, 18, big * 0.24, 6),
        deep,
      )
      ..drawCircle(c, big, deep)
      ..drawCircle(
        c,
        big - d.rim * 0.62,
        Paint()
          ..color = d.paper
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
  }

  @override
  bool shouldRepaint(_BodyPainter old) => old.d != d;
}

/// Behind the glass: the dark, the ring of holes in the drum turning, and
/// the suds sloshing at one height.
class _GlassPainter extends CustomPainter {
  const _GlassPainter(this.d, {required this.t});

  final _Drum d;
  final double? t;

  static double _seed(int i) {
    final v = math.sin(i * 91.7) * 4375.5;
    return v - v.floorToDouble();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final r = d.r;
    final on = t != null;
    final time = t ?? 0;
    final foam = Paint()..color = d.foam;
    canvas.drawColor(d.glass, BlendMode.src);
    final turn = on ? (time / 1.7 * 2 * math.pi) % (2 * math.pi) : 0.0;
    for (var k = 0; k < 2; k++) {
      for (var i = 0; i < 16; i++) {
        final a = (i + k / 2) / 16 * 2 * math.pi + turn;
        final q = r * (0.9 - k * 0.16);
        canvas.drawCircle(
          Offset(r + math.cos(a) * q, r + math.sin(a) * q),
          r * (0.03 - k * 0.006),
          foam,
        );
      }
    }
    final level = 2 * r * 0.66;
    double at(double v) =>
        level +
        (on
            ? math.sin(v / r * 2.4 + time * 5.2) * r * 0.06 +
                  (v - r) / r * math.sin(time * 3.7) * r * 0.1
            : 0);
    final body = Path()..moveTo(0, 2 * r);
    for (var i = 0; i <= 10; i++) {
      final v = i / 10 * 2 * r;
      body.lineTo(v, at(v));
    }
    body
      ..lineTo(2 * r, 2 * r)
      ..close();
    canvas.drawPath(body, foam);
    for (var i = 0; i < 15; i++) {
      final x = i / 14 * 2 * r;
      final k = _seed(i + 40);
      final y =
          at(x) +
          r * 0.03 -
          (on ? math.sin(time * 2.6 + k * 9).abs() * r * 0.05 : 0);
      canvas.drawCircle(Offset(x, y), r * (0.07 + 0.09 * _seed(i)), foam);
    }
  }

  @override
  bool shouldRepaint(_GlassPainter old) => old.t != t || old.d != d;
}
