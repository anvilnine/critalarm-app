import 'dart:math' as math;

import 'package:critalarm/design/design.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_facts.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_kit.dart';
import 'package:flutter/material.dart';

// Illustration colours from the design: the fire's red edge and its yellow
// core, the dark type in the fire, and the light type when the look's
// panel ink is too soft on the night.
const Color _fireRed = Color(0xFFF5473A);
const Color _fireYellow = Color(0xFFFFC93C);
const Color _soot = Color(0xFF1A140F);
const Color _starlight = Color(0xFFF7F1EA);

/// Comet. Crit streaks across the middle of a night sky as a comet with
/// the time printed in his tail, between the headline over him and the
/// reading, as wide as the phone, under him. The tail is the same size
/// whatever the alarm says.
///
/// He shakes as he flies and the fire licks back along his tail.
class CometLayout extends StatelessWidget {
  const CometLayout({required this.facts, required this.box, super.key});

  final AlarmLayoutFacts facts;
  final AlarmStageBox box;

  static const _dropOrder = ['note', 'tail', 'value'];

  @override
  Widget build(BuildContext context) {
    final palette = AlarmLayoutPalette.of(context.appColors);
    final type = AlarmLayoutType.of(context);
    final plan = solveLayout<_CometPlan>(
      textScale: box.textScale,
      dropOrder: _dropOrder,
      attempt: (dropped, ts, {force = false}) =>
          _plan(palette, type, dropped, ts, force: force),
    );
    return AlarmLayoutClock(
      builder: (context, t) {
        final gust = t == null ? 0.0 : math.sin(t * 3.1);
        final shake = t == null ? 0.0 : math.sin(t * 31);
        final y = t == null ? 0.0 : math.sin(t * 5.3) * 3;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: CustomPaint(painter: _SkyPainter(plan.sky, t: t)),
            ),
            ...plan.tail,
            Positioned(
              left: plan.faceLeft,
              top: plan.faceTop,
              child: Transform(
                alignment: Alignment.center,
                transform:
                    Matrix4.translationValues(gust * 3 + shake * 1.2, y, 0)
                      ..rotateZ(shake * 1.1 * math.pi / 180)
                      ..scaleByDouble(
                        1 + gust * 0.015,
                        1 - gust * 0.015,
                        1,
                        1,
                      ),
                child: LayoutFace(
                  style: facts.faceStyle,
                  head: plan.faceSize,
                  t: t,
                  outline: _fireRed,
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

  _CometPlan? _plan(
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
    final night = palette.panel;
    final ink = AlarmLayoutPalette.contrastOf(palette.onPanel, night) > 7
        ? palette.onPanel
        : _starlight;
    const x0 = 20.0;
    final tw = w - 2 * x0;

    // Slots, in order, each taking a fact once.
    final pick = AlarmSlotPicker(facts);
    final valueKind = dropped.contains('value')
        ? null
        : pick.take([
            AlarmFactKind.measure,
            if (!facts.noteRepeatsShown) AlarmFactKind.note,
            AlarmFactKind.joined,
            AlarmFactKind.lastAlarm,
          ]);
    final tailKind = dropped.contains('tail')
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
            if (!facts.noteIsMessage && !facts.noteRepeatsShown)
              AlarmFactKind.note,
            AlarmFactKind.lastGood,
            AlarmFactKind.lastAlarm,
          ]);

    final where = LaidText(
      !s && facts.where.length < 33 ? facts.where : facts.whereShort,
      type.mono(16 * ts, ink, height: 1.25),
      width: tw,
    );

    // Under the streak: the reading as wide as it goes, or the line that
    // matters most in its place.
    final low = <({LaidText text, double gap})>[];
    TextStyle numAt(double size) => type
        .display(size, ink, height: 0.84)
        .copyWith(letterSpacing: -0.055 * size);
    final isCode = facts.noteIsCode;
    TextStyle sayAt(double size) => type.say(size, ink, height: 1.08);
    var numMax = 0.0;
    if (valueKind == AlarmFactKind.measure) {
      final f = facts.measure!;
      final size = fitSize(
        f.figure,
        numAt,
        width: tw,
        max: tight ? 44 : (s ? 48 : 72),
        min: 34,
        lines: 1,
      );
      if (size == null && !force) return null;
      numMax = size ?? 34;
      low
        ..add((text: LaidText(f.figure, numAt(numMax), width: tw), gap: 0))
        ..add((
          text: LaidText(
            f.caption,
            type.say(20 * math.min(ts, 1.2), ink, height: 1.15),
            width: tw,
          ),
          gap: 8,
        ));
    } else if (valueKind != null) {
      final line = facts.factOf(valueKind)!.line;
      final code = valueKind == AlarmFactKind.note && isCode;
      LaidText said;
      if (code) {
        said = LaidText(line, type.mono(17 * ts, ink), width: tw, maxLines: 4);
      } else {
        final size = fitSize(
          line,
          sayAt,
          width: tw,
          max: tight ? 24 : (s ? 25 : 34),
          min: 20,
          lines: 3,
        );
        said = size == null
            ? LaidText(line, sayAt(20), width: tw, maxLines: 4)
            : LaidText(
                line,
                sayAt(size),
                width: balancedWidth(line, sayAt(size), tw),
                maxLines: 3,
              );
        if (size != null) numMax = size;
      }
      if (said.isCut && !force) return null;
      low.add((text: said, gap: 0));
    }
    if (noteKind != null) {
      final line = facts.factOf(noteKind)!.line;
      final code = noteKind == AlarmFactKind.note && isCode;
      final note = LaidText(
        line,
        code ? type.mono(16 * ts, ink) : type.body(17 * ts, ink, height: 1.28),
        width: tw,
        maxLines: 2,
      );
      if (note.isCut && !force) return null;
      low.add((text: note, gap: low.isEmpty ? 0 : 10 * ts));
    }
    double lowHeight() =>
        low.fold<double>(0, (a, r) => a + r.gap + r.text.height);
    double footOf() => low.isEmpty ? 6 : lowHeight() + (s ? 10 : 16);

    // His size, from the room between the headline and the reading.
    final bounds = FaceBounds.of(facts.faceStyle);
    double faceTall(double size) => bounds.tallAt(size, withProps: false) + 4;
    final want = tight ? 176.0 : (s ? 206.0 : 262.0);
    final least = tight ? 148.0 : (s ? 176.0 : 226.0);
    final y0 = box.safeTop + (s ? 4 : 12);
    final gap = s ? 8.0 : 14.0;
    var lowTop = bot - footOf();
    double spaceFor(double size) => lowTop - gap - faceTall(size) - gap - y0;

    TextStyle whatAt(double size) => type.display(size, ink);
    final whatRoom = spaceFor(least) - where.height - 8;
    var whatSize = fitSize(
      facts.what,
      whatAt,
      width: tw,
      max: s ? 54 : (type.isMonoDisplay ? 56 : 74),
      min: 22,
      height: whatRoom,
    );
    if (whatSize == null) {
      if (!force) return null;
      whatSize = 22;
    }
    // A short headline keeps to two lines.
    if (facts.what.length < 22 &&
        LaidText(facts.what, whatAt(whatSize), width: tw).lineCount > 2) {
      whatSize =
          fitSize(
            facts.what,
            whatAt,
            width: tw,
            max: whatSize,
            min: 22,
            lines: 2,
            height: whatRoom,
          ) ??
          whatSize;
    }
    final what = LaidText(
      facts.what,
      whatAt(whatSize),
      width: balancedWidth(facts.what, whatAt(whatSize), tw),
      maxLines: 4,
    );
    final topH = where.height + 8 + what.height;
    if (topH > spaceFor(least) + 3 && !force) return null;

    // The reading is never bigger than the headline.
    // ...and never smaller than its own caption.
    final numCap = math.max(whatSize * 0.88, 20 * math.min(ts, 1.2) * 1.3);
    if (valueKind == AlarmFactKind.measure && numMax > numCap) {
      final f = facts.measure!;
      low[0] = (
        text: LaidText(f.figure, numAt(numCap), width: tw),
        gap: 0,
      );
    }
    lowTop = bot - footOf();

    // The time in the fire: one line of caption, and he leaves it that
    // much.
    final tailFact = tailKind == null ? null : facts.factOf(tailKind);
    final caption = tailFact == null
        ? null
        : LaidText(
            tailFact.caption,
            type.body(16 * ts, _soot, height: 1.15, weight: FontWeight.w700),
            width: 10000,
            maxLines: 1,
          );
    final label = caption == null ? 0.0 : caption.usedWidth + 4;
    final band = lowTop - gap - (y0 + topH + gap);
    var size = math.min(want, (w - 44 - label) / 0.99);
    while (size > least && faceTall(size) > band) {
      size -= 1;
    }
    size = math.max(least, size).roundToDouble();
    if (faceTall(size) > band + 0.5 && !force) return null;
    if (size < 120 && !force) return null;
    final half = math.max(size * 0.48, bounds.halfWidthAt(size));
    final slack = math.max(0, band - faceTall(size)).toDouble();
    final shift = math.min(slack * 0.5, 26).toDouble();
    final boxTop =
        y0 +
        topH +
        gap +
        shift +
        (slack - shift) * 0.3 -
        bounds.topAt(size, withProps: false) +
        2;
    final cy = boxTop + size / 2;
    final cx0 = w - 12 - half;
    final lowY = lowTop - math.max(0, (slack - shift) * 0.3);

    final room = cx0 - half - 12 - x0;
    var cx = cx0;
    final tail = <Widget>[];
    var h2 = size * 0.2;
    if (tailFact != null && caption != null) {
      // Never smaller than its own caption.
      final maxFig = math.max(
        math.min(
          whatSize * 0.8,
          tailKind == AlarmFactKind.ringing
              ? (s ? 24.0 : 30.0)
              : (tight ? 30.0 : (s ? 34.0 : 46.0)),
        ),
        16 * ts * 1.2,
      );
      TextStyle figAt(double px) => type
          .display(px, _soot, height: 0.9)
          .copyWith(letterSpacing: -0.05 * px);
      final figSize =
          fitSize(
            tailFact.figure,
            figAt,
            width: room,
            max: maxFig,
            min: 18,
            lines: 1,
          ) ??
          (force ? 18.0 : null);
      if (figSize == null) return null;
      final fig = LaidText(
        tailFact.figure,
        figAt(figSize),
        width: room,
        maxLines: 1,
      );
      if (caption.usedWidth > room + 1 && !force) return null;
      final cap = LaidText(
        tailFact.caption,
        caption.style,
        width: math.max(room, caption.usedWidth.ceilToDouble() + 1),
        maxLines: 1,
      );
      final used = math.max(fig.usedWidth, cap.usedWidth);
      // No more tail than the time in it needs, with a flame to spare.
      cx = cx0 - math.min(w * 0.13, math.max(0, room - used - 8)) * 0.6;
      final th = fig.height + 4 + cap.height;
      final ty = cy + size * 0.02 - th / 2;
      tail
        ..add(fig.at(x0, ty))
        ..add(cap.at(x0, ty + fig.height + 4));
      h2 = math.max(size * 0.2, th / 2 + (s ? 8 : 12));
      if (h2 > size * 0.4 && !force) return null;
    }

    final words = <Widget>[
      where.at(x0, y0),
      what.at(x0, y0 + where.height + 8),
    ];
    var y = lowY;
    for (final r in low) {
      y += r.gap;
      words.add(r.text.at(x0, y));
      y += r.text.height;
    }

    return _CometPlan(
      words: words,
      tail: tail,
      faceSize: size,
      faceLeft: cx - size / 2,
      faceTop: boxTop,
      sky: _Sky(
        rect: Rect.fromLTRB(0, 0, w, bot),
        night: night,
        head: Offset(cx, cy),
        size: size,
        h2: h2,
      ),
    );
  }
}

class _CometPlan {
  const _CometPlan({
    required this.words,
    required this.tail,
    required this.faceSize,
    required this.faceLeft,
    required this.faceTop,
    required this.sky,
  });

  final List<Widget> words;
  final List<Widget> tail;
  final double faceSize;
  final double faceLeft;
  final double faceTop;
  final _Sky sky;
}

@immutable
class _Sky {
  const _Sky({
    required this.rect,
    required this.night,
    required this.head,
    required this.size,
    required this.h2,
  });

  final Rect rect;
  final Color night;

  /// The middle of his head, and how big it is.
  final Offset head;
  final double size;

  /// Half the height of the fire's core where it leaves the phone.
  final double h2;
}

/// The night, and the fire from his head to the left edge, its tongues
/// running back along it.
class _SkyPainter extends CustomPainter {
  const _SkyPainter(this.s, {required this.t});

  final _Sky s;
  final double? t;

  @override
  void paint(Canvas canvas, Size size) {
    final sky = RRect.fromRectAndCorners(
      s.rect,
      bottomLeft: const Radius.circular(26),
      bottomRight: const Radius.circular(26),
    );
    canvas
      ..drawRRect(sky, Paint()..color = s.night)
      ..save()
      ..clipRRect(sky)
      ..drawPath(
        _fire(s.size * 0.45, s.h2 + s.size * 0.17, s.size * 0.14, 2.2),
        Paint()..color = _fireRed,
      )
      ..drawPath(
        _fire(s.size * 0.36, s.h2 + 5, 6, 1.6),
        Paint()..color = _fireYellow,
      )
      ..restore();
  }

  Path _fire(double from, double to, double amp, double speed) {
    final time = t ?? 0;
    final cx = s.head.dx;
    final cy = s.head.dy;
    List<Offset> edge(double n, double phase, double side) {
      final out = <Offset>[];
      for (var k = 0; k <= 26; k++) {
        final q = k / 26;
        final x = cx - q * (cx + 14);
        final raw = q * n - time * speed + phase;
        final saw = raw - raw.floorToDouble();
        final tongue = saw < 0.8 ? saw / 0.8 : (1 - saw) / 0.2;
        final y =
            from + (to - from) * math.pow(q, 0.8) - amp * (0.25 + q) * tongue;
        out.add(Offset(x, cy + side * y));
      }
      return out;
    }

    final up = edge(2.4, 0, -1);
    final down = edge(2.1, 0.4, 1).reversed;
    return Path()..addPolygon([...up, ...down], true);
  }

  @override
  bool shouldRepaint(_SkyPainter old) => old.t != t || old.s != s;
}
