import 'dart:math' as math;

import 'package:critalarm/design/design.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_facts.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_kit.dart';
import 'package:flutter/material.dart';

/// Big mouth. His head comes apart at the mouth: the crown holds the top of
/// the screen, the chin sits on the buttons, and what is wrong is in the
/// dark between them. The facts that measure it are his bottom teeth.
///
/// The dark panel is his open mouth, screaming, drawn over the face's own.
/// He bawls: the crown kicks up and the chin drops, twice, then a breath.
class JawLayout extends StatelessWidget {
  const JawLayout({required this.facts, required this.box, super.key});

  final AlarmLayoutFacts facts;
  final AlarmStageBox box;

  static const _dropOrder = ['third', 'note', 'small'];

  @override
  Widget build(BuildContext context) {
    final palette = AlarmLayoutPalette.of(context.appColors);
    final type = AlarmLayoutType.of(context);
    final plan = solveLayout<_JawPlan>(
      textScale: box.textScale,
      dropOrder: _dropOrder,
      attempt: (dropped, ts, {force = false}) =>
          _plan(palette, type, dropped, ts, force: force),
    );
    return AlarmLayoutClock(
      builder: (context, t) {
        // Two sobs and a breath, every 1.5 s.
        final b = layoutLoop(t, 1.5);
        double hit(double a, double w) =>
            b < a || b > a + w ? 0 : math.sin((b - a) / w * math.pi);
        final k = t == null ? 0.0 : hit(0, 0.3) + hit(0.32, 0.26) * 0.7;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 4,
              right: 4,
              top: plan.skinTop - k * 6,
              height: plan.skinHeight + k * 11,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: palette.faceFill,
                  borderRadius: plan.skinRadius,
                  border: palette.isYellowCanvas
                      ? Border.all(color: palette.faceInk, width: 4)
                      : null,
                ),
                child: ClipRRect(
                  borderRadius: plan.skinRadius,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        height: plan.lidHeight + 2,
                        child: ClipRect(
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned(
                                left: plan.faceLeft,
                                top: plan.faceTop,
                                child: Transform.scale(
                                  scaleX: plan.stretch,
                                  child: LayoutFace(
                                    style: facts.faceStyle,
                                    head: plan.faceSize,
                                    t: t,
                                    outline: palette.faceFill,
                                    showsProps: false,
                                    showsFx: (fx) =>
                                        fx.kind == RingFxKind.angerVein ||
                                        fx.kind == RingFxKind.blush,
                                  ),
                                ),
                              ),
                              if (plan.patch case final Rect patch)
                                Positioned.fromRect(
                                  rect: patch,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: palette.faceFill,
                                      borderRadius: BorderRadius.all(
                                        Radius.elliptical(
                                          patch.width / 2,
                                          patch.height / 2,
                                        ),
                                      ),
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
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              top: plan.holeTop - k * 6,
              height: plan.holeHeight + k * 11,
              child: ClipRRect(
                borderRadius: plan.holeRadius,
                child: ColoredBox(
                  color: palette.faceInk,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      ...plan.words,
                      Positioned(
                        left: 20,
                        right: 20,
                        bottom: 0,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (var i = 0; i < plan.teeth.length; i++) ...[
                              if (i > 0) const SizedBox(width: 6),
                              plan.teeth[i],
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  _JawPlan? _plan(
    AlarmLayoutPalette palette,
    AlarmLayoutType type,
    Set<String> dropped,
    double ts, {
    required bool force,
  }) {
    final w = box.width;
    final h = box.height;
    final short = box.isShort;
    final floor = h - 8;
    final top = box.safeTop + (short ? 2 : 4);
    final run = floor - top;

    // His eyes show in the top of the skin at their own shape. Brow to the
    // top of his mouth is what shows, and his drawn mouth ends at the
    // hole's edge or is skinned over.
    final bounds = FaceBounds.of(facts.faceStyle);
    final brow = bounds.browTop;
    final mouthTop = bounds.mouth.top;
    final eyeBottom = bounds.eyeBottom;
    final cut = mouthTop < eyeBottom - 3
        ? eyeBottom + 5
        : math.min(mouthTop - 1, eyeBottom + 6);
    final stretch =
        facts.faceStyle == RingingStyle.scream ||
            facts.faceStyle == RingingStyle.eyesPop
        ? 1.2
        : 1.0;
    final band = (run * (short ? 0.29 : 0.31)).roundToDouble();
    final size = math
        .max(140, math.min(w * 1.06, band * 200 / (cut - brow)))
        .roundToDouble();
    final u = size / 200;
    final over = short ? 18.0 : 26.0;
    final lidHeight = over + (cut - brow) * u;
    final holeTop = top + lidHeight;
    final holeBottom = floor - 14;
    final holeHeight = holeBottom - holeTop;
    final skinW = w - 8;
    final faceLeft = (skinW - size) / 2;
    final faceTop = over - brow * u;
    Rect? patch;
    if (mouthTop < cut + 4) {
      final pw = 23 * u * stretch;
      final ph = (bounds.mouth.bottom - mouthTop) * u / 2 + 2 * u;
      patch = Rect.fromLTWH(
        faceLeft + size / 2 - pw,
        faceTop + mouthTop * u - 2 * u,
        2 * pw,
        2 * ph,
      );
    }
    final corner = short ? 96.0 : 130.0;
    final cornerY = short ? 78.0 : 104.0;
    final skinRadius = BorderRadius.only(
      topLeft: Radius.elliptical(corner, cornerY),
      topRight: Radius.elliptical(corner, cornerY),
      bottomLeft: const Radius.circular(70),
      bottomRight: const Radius.circular(70),
    );
    // The top of the panel is an arch, the upper lip of a scream.
    final arch = math
        .min(short ? (ts > 1.1 ? 50.0 : 64.0) : 92.0, holeHeight * 0.22)
        .roundToDouble();
    final holeW = w - 32;
    final rx = holeW / 2;
    final holeRadius = BorderRadius.only(
      topLeft: Radius.elliptical(rx, arch),
      topRight: Radius.elliptical(rx, arch),
      bottomLeft: const Radius.circular(56),
      bottomRight: const Radius.circular(56),
    );

    // Slots.
    final pick = AlarmSlotPicker(facts);
    final bigKind = pick.take(const [
      AlarmFactKind.measure,
      AlarmFactKind.since,
      AlarmFactKind.ringing,
    ]);
    final noteKind = dropped.contains('note')
        ? null
        : pick.take([
            if (!(facts.noteIsMessage && facts.measure != null))
              AlarmFactKind.note,
          ]);
    final smallKind = dropped.contains('small')
        ? null
        : pick.take(const [
            AlarmFactKind.since,
            AlarmFactKind.lastAlarm,
            AlarmFactKind.ringing,
            AlarmFactKind.lastGood,
            AlarmFactKind.joined,
          ]);
    final thirdKind = dropped.contains('third')
        ? null
        : pick.take(const [AlarmFactKind.joined, AlarmFactKind.lastGood]);

    // Teeth share the jaw by what they carry. Too many for it and the
    // smallest goes.
    final toothInk = palette.faceInk;
    final toothFill = AppColors.light.surface;
    final teethFacts = [
      for (final k in [bigKind, smallKind, thirdKind])
        if (k != null) facts.factOf(k)!,
    ];
    final teethW = holeW - 40;
    _Teeth? teeth;
    for (var kk = 1.0; teethFacts.isNotEmpty; kk -= 0.1) {
      teeth = _layTeeth(
        teethFacts,
        type,
        ts,
        kk,
        short,
        teethW,
        toothInk,
      );
      if (teeth != null) break;
      if (kk < 0.45) {
        if (!force) return null;
        break;
      }
    }
    final toothH = teeth?.height ?? 0;

    // The words start where the arch has opened to 8 inside their edge.
    final lip = arch * (1 - math.sqrt(1 - math.pow(1 - 8 / rx, 2)));
    final innTop = math.max(16, lip.ceil() + 2).toDouble();
    final innBottom = holeHeight - toothH - 14;
    final innW = holeW - 36;
    final light = AppColors.light.onPanel;
    final where = LaidText(
      facts.whereShort,
      type.mono(17 * ts, light),
      width: innW,
    );
    LaidText? note;
    if (noteKind != null) {
      final text = facts.factOf(noteKind)!.line;
      note = LaidText(
        text,
        facts.noteIsCode
            ? type.mono(15 * ts, light, height: 1.35)
            : type.body(17 * ts, light, height: 1.35),
        width: innW,
        maxLines: 2,
      );
      if (note.isCut && !force) return null;
    }
    final rest = 10 + where.height + (note == null ? 0 : 12 + note.height);
    final whatSize = fitSize(
      facts.what,
      (s) => type.display(s, light, height: 0.94),
      width: innW,
      max: short ? 54 : 76,
      min: 24 * math.min(ts, 1.3),
      height: innBottom - innTop - rest,
    );
    if (whatSize == null && !force) return null;
    final whatStyle = type.display(whatSize ?? 24, light, height: 0.94);
    final what = LaidText(
      facts.what,
      whatStyle,
      width: balancedWidth(facts.what, whatStyle, innW),
      maxLines: 4,
    );
    final total = what.height + rest;
    if (total > innBottom - innTop + 0.5 && !force) return null;
    var y = innTop + math.max(0, (innBottom - innTop - total) / 2);
    final words = <Widget>[what.at(18, y)];
    y += what.height + 10;
    words.add(where.at(18, y));
    y += where.height;
    if (note != null) words.add(note.at(18, y + 12));

    return _JawPlan(
      skinTop: top,
      skinHeight: run,
      skinRadius: skinRadius,
      lidHeight: lidHeight,
      faceSize: size,
      faceLeft: faceLeft,
      faceTop: faceTop,
      stretch: stretch,
      patch: patch,
      holeTop: holeTop,
      holeHeight: holeHeight,
      holeRadius: holeRadius,
      words: words,
      teeth: [
        for (var i = 0; i < (teeth?.widgets.length ?? 0); i++)
          teeth!.widgets[i](toothFill),
      ],
    );
  }

  /// The teeth at [kk] of their full figure size, or null when they do not
  /// share [width].
  _Teeth? _layTeeth(
    List<AlarmFact> list,
    AlarmLayoutType type,
    double ts,
    double kk,
    bool short,
    double width,
    Color ink,
  ) {
    final n = list.length;
    final pads = [
      for (var i = 0; i < n; i++)
        EdgeInsets.fromLTRB(i == 0 ? 16 : 13, i == 0 ? 18 : 12, 13, 10),
    ];
    TextStyle figureStyle(double size) => type
        .display(size, ink, height: 0.95)
        .copyWith(letterSpacing: -0.045 * size);
    final figures = [
      for (var i = 0; i < n; i++)
        LaidText(
          list[i].figure,
          figureStyle(
            math.max(19, (i == 0 ? (short ? 40 : 50) : 26) * kk),
          ),
          width: 1000,
          maxLines: 1,
        ),
    ];
    final captionStyle = type.body(14 * ts, ink, height: 1.2);
    double longestWord(String s) {
      var m = 0.0;
      for (final word in s.split(' ')) {
        if (word.isEmpty) continue;
        m = math.max(m, LaidText(word, captionStyle, width: 1000).usedWidth);
      }
      return m;
    }

    final mins = <double>[];
    final bases = <double>[];
    for (var i = 0; i < n; i++) {
      final cap = list[i].caption;
      final capFull = cap.isEmpty
          ? 0.0
          : LaidText(cap, captionStyle, width: 1000).usedWidth;
      final inner = figures[i].usedWidth.ceilToDouble() + 1;
      mins.add(math.max(inner, longestWord(cap)) + pads[i].horizontal);
      bases.add(math.max(inner, capFull) + pads[i].horizontal);
    }
    final gaps = 6.0 * (n - 1);
    final minSum = mins.fold<double>(0, (a, b) => a + b);
    if (minSum + gaps > width + 0.5) return null;
    final widths = [...bases];
    var sum = widths.fold<double>(0, (a, b) => a + b) + gaps;
    if (sum > width) {
      // Shrink each in step with its size, never under its longest word.
      for (var pass = 0; pass < 6 && sum > width + 0.1; pass++) {
        final over = sum - width;
        final room = [for (var i = 0; i < n; i++) widths[i] - mins[i]];
        final roomSum = room.fold<double>(0, (a, b) => a + b);
        if (roomSum <= 0) break;
        for (var i = 0; i < n; i++) {
          widths[i] -= over * room[i] / roomSum;
        }
        sum = widths.fold<double>(0, (a, b) => a + b) + gaps;
      }
    } else {
      final grow = [for (var i = 0; i < n; i++) n == 1 || i > 0 ? 1.0 : 1.5];
      final growSum = grow.fold<double>(0, (a, b) => a + b);
      for (var i = 0; i < n; i++) {
        widths[i] += (width - sum) * grow[i] / growSum;
      }
    }
    var tallest = 0.0;
    final builders = <Widget Function(Color)>[];
    for (var i = 0; i < n; i++) {
      final innerW = widths[i] - pads[i].horizontal;
      final cap = list[i].caption;
      final caption = cap.isEmpty
          ? null
          : LaidText(
              cap,
              captionStyle,
              width: balancedWidth(cap, captionStyle, innerW),
            );
      final height =
          pads[i].vertical +
          figures[i].height +
          (caption == null ? 0 : 5 + caption.height);
      tallest = math.max(tallest, height);
      final pad = pads[i];
      final figure = LaidText(
        list[i].figure,
        figures[i].style,
        width: innerW,
        maxLines: 1,
      );
      final first = i == 0;
      final last = i == n - 1;
      builders.add(
        (fill) => Container(
          width: widths[i],
          padding: pad,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(20),
              topRight: const Radius.circular(20),
              bottomLeft: Radius.circular(first ? 26 : 0),
              bottomRight: Radius.circular(last ? 26 : 0),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              figure.widget(),
              if (caption != null) ...[
                const SizedBox(height: 5),
                caption.widget(),
              ],
            ],
          ),
        ),
      );
    }
    return _Teeth(builders, tallest);
  }
}

class _Teeth {
  const _Teeth(this.widgets, this.height);
  final List<Widget Function(Color fill)> widgets;
  final double height;
}

class _JawPlan {
  const _JawPlan({
    required this.skinTop,
    required this.skinHeight,
    required this.skinRadius,
    required this.lidHeight,
    required this.faceSize,
    required this.faceLeft,
    required this.faceTop,
    required this.stretch,
    required this.patch,
    required this.holeTop,
    required this.holeHeight,
    required this.holeRadius,
    required this.words,
    required this.teeth,
  });

  final double skinTop;
  final double skinHeight;
  final BorderRadius skinRadius;
  final double lidHeight;
  final double faceSize;
  final double faceLeft;
  final double faceTop;
  final double stretch;
  final Rect? patch;
  final double holeTop;
  final double holeHeight;
  final BorderRadius holeRadius;
  final List<Widget> words;
  final List<Widget> teeth;
}
