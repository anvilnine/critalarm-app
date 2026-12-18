import 'dart:math' as math;

import 'package:critalarm/design/design.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_facts.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_kit.dart';
import 'package:flutter/material.dart';

/// Comic page. The alarm is one page of a comic cut on the slant: the
/// headline is the title panel, each fact has its own small panel down the
/// left, two at most, and Crit breaks out of the tall one. The second small
/// panel also holds the last good moment when the sender gives one.
///
/// He comes at you and the focus lines close in on him.
class PanelsLayout extends StatelessWidget {
  const PanelsLayout({required this.facts, required this.box, super.key});

  final AlarmLayoutFacts facts;
  final AlarmStageBox box;

  static const _dropOrder = ['before', 'note', 'since', 'value'];

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final type = AlarmLayoutType.of(context);
    final plan = solveLayout<_PanelsPlan>(
      textScale: box.textScale,
      dropOrder: _dropOrder,
      attempt: (dropped, ts, {force = false}) =>
          _plan(colors, type, dropped, ts, force: force),
    );
    return AlarmLayoutClock(
      builder: (context, t) {
        final b = layoutLoop(t, 1.15);
        final k = t == null
            ? 0.0
            : b < 0.1
            ? b / 0.1
            : b < 0.6
            ? math.pow(1 - (b - 0.1) / 0.5, 2).toDouble()
            : 0.0;
        final turn = t == null ? 0.0 : math.sin(t * 19) * 2 * k * math.pi / 180;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: CustomPaint(painter: plan.page.withZoom(1 - k * 0.07)),
            ),
            Positioned(
              left: plan.faceLeft,
              top: plan.faceTop - k * 4,
              child: Transform(
                alignment: const Alignment(0, 0.4),
                transform: Matrix4.identity()
                  ..rotateZ(turn)
                  ..scaleByDouble(1 + k * 0.045, 1 + k * 0.045, 1, 1),
                child: LayoutFace(
                  style: facts.faceStyle,
                  head: plan.faceSize,
                  t: t,
                  outline: colors.faceInk,
                ),
              ),
            ),
            ...plan.words,
          ],
        );
      },
    );
  }

  _PanelsPlan? _plan(
    AppColors c,
    AlarmLayoutType type,
    Set<String> dropped,
    double ts, {
    required bool force,
  }) {
    final w = box.width;
    final short = box.isShort;
    final bot = box.height - 12 - 8;
    final tight = short && ts > 1.1;
    final g = short ? 7.0 : 8.0;
    const x0 = 8.0;
    final x1 = w - 8;
    final sl = tight ? 12.0 : (short ? 17.0 : 26.0);
    double contrast(Color a, Color b) => AlarmLayoutPalette.contrastOf(a, b);
    final heavy = contrast(c.surface, c.canvas) < 1.6;
    final gutter = heavy ? c.onCanvas : c.surface;
    final gInk = heavy ? c.canvas : c.ink;
    final strong = AlarmLayoutPalette.of(c);
    final darkPair =
        [
          (strong.strong, strong.onStrong),
          (c.panel, c.onPanel),
          (c.ink, c.surface),
        ].firstWhere(
          (p) => contrast(p.$1, gutter) > 1.4 && contrast(p.$1, c.canvas) > 1.4,
          orElse: () => (c.canvasAlt, c.onCanvas),
        );
    final alt = contrast(c.canvasAlt, gutter) > 1.15 ? c.canvasAlt : c.canvas;

    final y0 = box.safeTop + (short ? 2 : 6);
    final pad = short ? 10.0 : 16.0;
    final textW = w - 2 * x0 - 30;
    final whereText = !short && facts.where.length < 33
        ? facts.where
        : facts.whereShort;
    final where = LaidText(
      whereText,
      type.mono(16 * ts, c.onCanvas, height: 1.25),
      width: textW,
    );

    final pick = AlarmSlotPicker(facts);
    final valueKind = dropped.contains('value')
        ? null
        : pick.take(const [AlarmFactKind.measure, AlarmFactKind.joined]);
    final sinceKind = dropped.contains('since')
        ? null
        : pick.take(const [
            AlarmFactKind.since,
            AlarmFactKind.ringing,
            AlarmFactKind.lastAlarm,
            AlarmFactKind.joined,
            AlarmFactKind.lastGood,
          ]);
    final beforeKind = dropped.contains('before') || sinceKind == null
        ? null
        : pick.take(const [AlarmFactKind.lastGood]);
    final noteKind = dropped.contains('note')
        ? null
        : pick.take([
            if (!(facts.noteIsMessage && facts.measure != null))
              AlarmFactKind.note,
          ]);

    final words = <Widget>[];

    // The last panel, along the bottom.
    var noteTop = bot;
    LaidText? note;
    if (noteKind != null) {
      final isCode = facts.noteIsCode;
      note = LaidText(
        facts.factOf(noteKind)!.line,
        isCode
            ? type.mono(16 * ts, c.onCanvas, height: 1.25)
            : type.say(20 * math.min(ts, 1.2), c.onCanvas, height: 1.15),
        width: textW,
        maxLines: 2,
      );
      if (note.isCut && !force) return null;
      noteTop = bot - note.height - (short ? 18 : 28) - sl * 0.3;
      words.add(
        note.at(
          x0 + 15,
          noteTop + sl * 0.3 + (bot - noteTop - sl * 0.3 - note.height) / 2,
        ),
      );
    }
    final colBot = noteTop - (note != null ? g : 0);

    // Two small panels at most, so the page stays one glance at 3am.
    final cellKinds = [?valueKind, ?sinceKind];
    final cw = cellKinds.isEmpty
        ? 0.0
        : (short ? 128.0 : 144.0) * (tight ? 1.12 : 1);
    final cells = <_Cell>[];
    for (var i = 0; i < cellKinds.length; i++) {
      final kind = cellKinds[i];
      final f = facts.factOf(kind)!;
      final innerW = cw - 22;
      final max = kind == AlarmFactKind.ringing
          ? (short ? 22.0 : 26.0)
          : i == 0 && kind == AlarmFactKind.measure
          ? (short ? 38.0 : 48.0)
          : (short ? 30.0 : 36.0);
      TextStyle figureAt(double s, Color color) => type
          .display(s, color, height: 0.95)
          .copyWith(letterSpacing: -0.045 * s);
      final size = fitSize(
        f.figure,
        (s) => figureAt(s, c.onCanvas),
        width: innerW,
        max: max,
        min: 17,
        lines: 1,
      );
      if (size == null) {
        if (!force) return null;
      }
      final before = i == 1 && beforeKind != null
          ? facts.factOf(beforeKind)!.line
          : null;
      cells.add(
        _Cell(
          kind: kind,
          figure: f.figure,
          caption: f.caption,
          before: before,
          size: size ?? 17,
          figureAt: figureAt,
          captionAt: (color) => type.body(15 * ts, color, height: 1.18),
        ),
      );
    }
    double cellHeight(_Cell cell, double width, Color color) {
      var hh = LaidText(
        cell.figure,
        cell.figureAt(cell.size, color),
        width: width,
      ).height;
      if (cell.caption.isNotEmpty) {
        hh +=
            4 +
            LaidText(cell.caption, cell.captionAt(color), width: width).height;
      }
      if (cell.before != null) {
        hh +=
            6 +
            LaidText(cell.before!, cell.captionAt(color), width: width).height;
      }
      return hh;
    }

    final needs = [
      for (final cell in cells)
        cellHeight(cell, cw - 22, c.onCanvas) + (short ? 12 : 22),
    ];
    final needSum = needs.fold<double>(0, (a, b) => a + b);
    final colNeed = needSum + math.max(0, cells.length - 1) * (g + sl * 0.6);
    final minFace = (tight ? 130.0 : (short ? 150.0 : 206.0)) * 1.18;
    final titleMax =
        colBot -
        math.max(colNeed, minFace) -
        g -
        sl * 1.5 -
        y0 -
        pad * 2 -
        where.height -
        8;
    TextStyle whatAt(double s) => type.display(s, c.onCanvas);
    final whatSize =
        fitSize(
          facts.what,
          whatAt,
          width: textW,
          max: short ? 54 : 72,
          min: 22 * math.min(ts, 1.3),
          height: math.max(20, titleMax),
        ) ??
        (force ? 22 : null);
    if (whatSize == null) return null;
    final what = LaidText(
      facts.what,
      whatAt(whatSize),
      width: balancedWidth(facts.what, whatAt(whatSize), textW),
      maxLines: 4,
    );
    final titleTop = y0 + pad;
    words
      ..add(what.at(x0 + 15, titleTop))
      ..add(where.at(x0 + 15, titleTop + what.height + 7));
    final tBot = y0 + pad * 2 + what.height + 7 + where.height + sl / 2;

    double slope(double y, double x) =>
        y + sl * 0.3 - sl * 0.6 * (x - x0) / (x1 - x0);
    double fall(double y, double x) => y - sl * 0.5 + sl * (x - x0) / (x1 - x0);
    double cutT(double x) => fall(tBot, x);
    double cutN(double x) => note != null ? slope(colBot, x) : bot;
    final mid = cw > 0 ? x0 + cw : x0 - g;
    double cut(double y) => cw > 0
        ? mid + sl * 0.6 - sl * 1.2 * (y - tBot) / math.max(1, colBot - tBot)
        : mid;

    final shapes = <(List<Offset>, Color)>[
      (
        [
          const Offset(x0, 0) + Offset(0, y0),
          Offset(x1, y0),
          Offset(x1, cutT(x1)),
          Offset(x0, cutT(x0)),
        ],
        c.canvas,
      ),
    ];
    final room = colBot - tBot - g - math.max(0, cells.length - 1) * g;
    if (cells.isNotEmpty && room < needSum + sl && !force) return null;
    final spare = cells.isEmpty ? 0.0 : (room - needSum) / cells.length;
    var y = tBot + g;
    var upper = (double x) => cutT(x) + g;
    for (var i = 0; i < cells.length; i++) {
      final cell = cells[i];
      final last = i == cells.length - 1;
      final yb = last ? colBot : y + needs[i] + spare;
      final double Function(double) wave;
      if (last) {
        wave = cutN;
      } else if (i.isOdd) {
        wave = (x) => yb - sl * 0.35 + sl * 0.7 * (x - x0) / cw;
      } else {
        wave = (x) => yb + sl * 0.35 - sl * 0.7 * (x - x0) / cw;
      }
      final rt = cut(y);
      final rb = cut(yb);
      final isDark = i == 0 && cell.kind != AlarmFactKind.ringing;
      final fill = isDark ? darkPair.$1 : alt;
      final on = isDark ? darkPair.$2 : c.onCanvas;
      shapes.add((
        [
          Offset(x0, upper(x0)),
          Offset(rt, upper(rt)),
          Offset(rb, wave(rb)),
          Offset(x0, wave(x0)),
        ],
        fill,
      ));
      final top = math.max(upper(x0), upper(rt));
      final bottomY = math.min(wave(x0), wave(rb));
      final boxW = math.min(rt, rb) - x0 - 13 - 7;
      // The figure gives a little when the slant narrows its panel.
      var size = cell.size;
      while (size > 16 &&
          LaidText(
                cell.figure,
                cell.figureAt(size, on),
                width: 2000,
              ).usedWidth >
              boxW + 0.5) {
        size -= 1;
      }
      final sized = cell.withSize(size);
      final hh = cellHeight(sized, boxW, on);
      if ((hh > bottomY - top + 1 ||
              LaidText(
                    cell.figure,
                    cell.figureAt(size, on),
                    width: 2000,
                  ).usedWidth >
                  boxW + 0.5) &&
          !force) {
        return null;
      }
      var ty = top + math.max(0, (bottomY - top - hh) / 2);
      final fig = LaidText(cell.figure, cell.figureAt(size, on), width: boxW);
      words.add(fig.at(x0 + 13, ty));
      ty += fig.height;
      if (cell.caption.isNotEmpty) {
        final cap = LaidText(cell.caption, cell.captionAt(on), width: boxW);
        words.add(cap.at(x0 + 13, ty + 4));
        ty += 4 + cap.height;
      }
      if (cell.before != null) {
        final bef = LaidText(cell.before!, cell.captionAt(on), width: boxW);
        words.add(bef.at(x0 + 13, ty + 6));
      }
      final prev = wave;
      upper = (x) => prev(x) + g;
      y = yb + g;
    }
    final bt = tBot + g;
    final tall = [
      Offset(cut(bt) + g, cutT(cut(bt) + g) + g),
      Offset(x1, cutT(x1) + g),
      Offset(x1, cutN(x1)),
      Offset(cut(colBot) + g, cutN(cut(colBot) + g)),
    ];
    if (note != null) {
      shapes.add((
        [
          Offset(x0, cutN(x0) + g),
          Offset(x1, cutN(x1) + g),
          Offset(x1, bot),
          Offset(x0, bot),
        ],
        alt,
      ));
    }

    // Crit: whole, off the edge and off the buttons, and wider than his own
    // panel towards the small ones.
    final ph = cutN(x1) - cutT(x1) - g;
    final left = cut((bt + colBot) / 2) + g;
    final pw = x1 - left;
    final crest = switch (facts.faceStyle) {
      RingingStyle.bellHead => 0.24,
      RingingStyle.siren => 0.26,
      RingingStyle.spinOut => 0.12,
      RingingStyle.scream || RingingStyle.eyesPop => 0.1,
      RingingStyle.startled => 0.1,
      RingingStyle.bouncing => 0.14,
      _ => 0.04,
    };
    final bounds = FaceBounds.of(facts.faceStyle);
    double hiOf(double s) =>
        math.min(bounds.top * s / 200, -s * crest + s * 0.01);
    double loOf(double s) => math.max(
      math.max(bounds.head.bottom, bounds.mouth.bottom) * s / 200 +
          FaceBounds.mouthGap,
      s * 0.99,
    );
    var size =
        (math.min(
                  math.min(
                    (pw + (cw > 0 ? 12 : 0)) / 0.98,
                    (ph - 12) / (1 + crest),
                  ),
                  300,
                ) *
                0.94)
            .roundToDouble();
    if (size < 121 && !force) return null;
    if (loOf(size) - hiOf(size) > ph - 12) {
      size = (size * (ph - 12) / (loOf(size) - hiOf(size))).floorToDouble();
      if (size < 121 && !force) return null;
    }
    size = math.max(size, 60);
    final headW = bounds.head.width * size / 200;
    final half = math.max(size * 0.48, math.min(size * 0.56, headW / 2));
    final cx = math.min(x1 - 7 - half, left + pw / 2);
    final fy = cutT(x1) + g + (ph - (loOf(size) - hiOf(size))) / 2 - hiOf(size);
    final cy = fy + size / 2;

    return _PanelsPlan(
      page: _PagePainter(
        gutter: gutter,
        ink: gInk,
        shapes: shapes,
        tall: tall,
        rays: _rays(cx, cy, half, size, w + box.height),
        centre: Offset(cx, cy),
        bottom: box.height - 12,
      ),
      words: words,
      faceSize: size,
      faceLeft: cx - size / 2,
      faceTop: fy,
    );
  }

  /// Focus lines, the way a comic draws a shock: from the frame in towards
  /// him, never out of it. Always the same lines for the same screen.
  static List<List<Offset>> _rays(
    double cx,
    double cy,
    double half,
    double size,
    double far,
  ) {
    double rnd(int i) {
      final v = (math.sin(i * 91.7) * 4371.3) % 1;
      return (v + 1) % 1;
    }

    const n = 46;
    Offset at(double g, double rx, double ry) =>
        Offset(cx + math.cos(g) * rx, cy + math.sin(g) * ry);
    return [
      for (var i = 0; i < n; i++)
        () {
          final a = (i + 0.7 * rnd(i)) / n * math.pi * 2;
          final wd = 0.012 + 0.022 * rnd(i + 60);
          final k = 1.1 + 0.26 * rnd(i + 120);
          return [
            at(a, half * k, size * 0.54 * k),
            at(a - wd, far, far),
            at(a + wd, far, far),
          ];
        }(),
    ];
  }
}

class _Cell {
  const _Cell({
    required this.kind,
    required this.figure,
    required this.caption,
    required this.before,
    required this.size,
    required this.figureAt,
    required this.captionAt,
  });

  final AlarmFactKind kind;
  final String figure;
  final String caption;
  final String? before;
  final double size;
  final TextStyle Function(double size, Color color) figureAt;
  final TextStyle Function(Color color) captionAt;

  _Cell withSize(double s) => _Cell(
    kind: kind,
    figure: figure,
    caption: caption,
    before: before,
    size: s,
    figureAt: figureAt,
    captionAt: captionAt,
  );
}

class _PanelsPlan {
  const _PanelsPlan({
    required this.page,
    required this.words,
    required this.faceSize,
    required this.faceLeft,
    required this.faceTop,
  });

  final _PagePainter page;
  final List<Widget> words;
  final double faceSize;
  final double faceLeft;
  final double faceTop;
}

/// The page: the gutter, every panel with its inked edge, and the focus
/// lines inside the tall panel, drawn [zoom] times their size about Crit.
class _PagePainter extends CustomPainter {
  const _PagePainter({
    required this.gutter,
    required this.ink,
    required this.shapes,
    required this.tall,
    required this.rays,
    required this.centre,
    required this.bottom,
    this.zoom = 1,
  });

  final Color gutter;
  final Color ink;
  final List<(List<Offset>, Color)> shapes;
  final List<Offset> tall;
  final List<List<Offset>> rays;
  final Offset centre;
  final double bottom;
  final double zoom;

  _PagePainter withZoom(double z) => _PagePainter(
    gutter: gutter,
    ink: ink,
    shapes: shapes,
    tall: tall,
    rays: rays,
    centre: centre,
    bottom: bottom,
    zoom: z,
  );

  Path _poly(List<Offset> p) => Path()..addPolygon(p, true);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTRB(0, 0, size.width, bottom),
        bottomLeft: const Radius.circular(20),
        bottomRight: const Radius.circular(20),
      ),
      Paint()..color = gutter,
    );
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeJoin = StrokeJoin.round
      ..color = ink;
    for (final (points, fill) in shapes) {
      final path = _poly(points);
      canvas
        ..drawPath(path, Paint()..color = fill)
        ..drawPath(path, edge);
    }
    final tallPath = _poly(tall);
    canvas
      ..drawPath(tallPath, Paint()..color = gutter)
      ..save()
      ..clipPath(tallPath)
      ..translate(centre.dx, centre.dy)
      ..scale(zoom)
      ..translate(-centre.dx, -centre.dy);
    final rayPaint = Paint()..color = ink;
    for (final r in rays) {
      canvas.drawPath(_poly(r), rayPaint);
    }
    canvas
      ..restore()
      ..drawPath(tallPath, edge);
  }

  @override
  bool shouldRepaint(_PagePainter old) =>
      old.zoom != zoom || old.shapes != shapes || old.gutter != gutter;
}
