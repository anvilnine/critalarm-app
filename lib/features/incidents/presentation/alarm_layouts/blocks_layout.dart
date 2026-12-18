import 'dart:math' as math;

import 'package:critalarm/design/design.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_facts.dart';
import 'package:critalarm/features/incidents/presentation/alarm_layouts/alarm_layout_kit.dart';
import 'package:flutter/material.dart';

/// Build your own. A map of letters says which block covers which cells.
/// Crit stands on the bare canvas where the map leaves him room, bigger than
/// his room, and every block that meets him is cut to the line of his head.
///
/// He throws himself at one wall after another and the blocks on that side
/// give.
class BlocksLayout extends StatelessWidget {
  const BlocksLayout({required this.facts, required this.box, super.key});

  final AlarmLayoutFacts facts;
  final AlarmStageBox box;

  static const _dropOrder = ['extra', 'since', 'next', 'bad'];

  /// The poster map, 12 cells across. C is Crit. W is the headline and
  /// place, B the big block, D the second block, S and N the small ones.
  static const _poster = [
    ('WWWWWWWWWWWW', 8),
    ('SSSSSCCCCCCC', 4),
    ('NNNNNCCCCCCC', 4),
    ('BBBBBBBBBBBB', 5),
    ('DDDDDDDDDDDD', 2),
  ];

  @override
  Widget build(BuildContext context) {
    final palette = AlarmLayoutPalette.of(context.appColors);
    final type = AlarmLayoutType.of(context);
    final plan = solveLayout<_BlocksPlan>(
      textScale: box.textScale,
      dropOrder: _dropOrder,
      attempt: (dropped, ts, {force = false}) =>
          _plan(palette, type, dropped, ts, force: force),
    );
    return AlarmLayoutClock(
      builder: (context, t) {
        // One wall after another: he throws himself at it, the blocks on
        // that side give, and they come back.
        const period = 0.62;
        final time = math.max(0, t ?? 0).toDouble();
        final i = (time / period).floor() % 4;
        final b = (time % period) / period;
        final k = t == null
            ? 0.0
            : b < 0.16
            ? b / 0.16
            : b < 0.8
            ? math.pow(1 - (b - 0.16) / 0.64, 2).toDouble()
            : 0.0;
        const dirs = [(0, -1), (-1, 0), (0, 1), (1, 0)];
        const sides = ['u', 'l', 'd', 'r'];
        final (dx, dy) = dirs[i];
        final side = sides[i];
        final a = box.isShort ? 5.0 : 7.0;
        final open = plan.near[side]!.isNotEmpty;
        final d = open ? a + 3 : 6.0;
        Offset shift(String key) => k > 0 && plan.near[side]!.contains(key)
            ? Offset(dx * k * a, dy * k * a)
            : Offset.zero;
        final sx = 1 + (dx != 0 ? -0.04 : 0.035) * k;
        final sy = 1 + (dy != 0 ? -0.04 : 0.035) * k;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            for (final blk in plan.blocks)
              Transform.translate(
                offset: shift(blk.key),
                child: Stack(clipBehavior: Clip.none, children: blk.back),
              ),
            Transform.translate(
              offset: Offset(dx * k * d, dy * k * d),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fromRect(
                    rect: plan.patch,
                    child: Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.diagonal3Values(sx, sy, 1),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: palette.canvas,
                          borderRadius: BorderRadius.circular(
                            math.min(plan.patch.width, plan.patch.height) *
                                0.42,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: plan.faceLeft,
                    top: plan.faceTop,
                    child: Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.diagonal3Values(sx, sy, 1),
                      child: LayoutFace(
                        style: facts.faceStyle,
                        head: plan.faceSize,
                        t: t,
                        outline: palette.isYellowCanvas
                            ? palette.headOutline
                            : palette.canvas,
                        showsProps: false,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            for (final blk in plan.blocks)
              Transform.translate(
                offset: shift(blk.key),
                child: Stack(clipBehavior: Clip.none, children: blk.front),
              ),
          ],
        );
      },
    );
  }

  _BlocksPlan? _plan(
    AlarmLayoutPalette palette,
    AlarmLayoutType type,
    Set<String> dropped,
    double ts, {
    required bool force,
  }) {
    final w = box.width;
    final hh = box.height - 12;
    final short = box.isShort;
    final tight = short && ts > 1.1;
    const m = 12.0;
    final gap = short ? 6.0 : 8.0;
    final moat = short ? 6.0 : 8.0;

    // Slots. A code that the headline already says is not said again, and
    // a count of messages that equals the count of a group is the same
    // number twice.
    final note = facts.note;
    final noteEchoes =
        note != null && facts.noteIsCode && facts.what.contains(note);
    final noteFits =
        note != null &&
        !noteEchoes &&
        !(facts.noteIsMessage && facts.measure != null);
    final joinedEchoes =
        facts.joined != null &&
        facts.share != null &&
        facts.joined!.figure == '${facts.share!.count}';
    final pick = AlarmSlotPicker(facts);
    final slot = <String, AlarmFactKind?>{
      'B': dropped.contains('bad')
          ? null
          : pick.take([
              AlarmFactKind.measure,
              if (noteFits) AlarmFactKind.note,
            ]),
      'D': dropped.contains('next')
          ? null
          : pick.take([if (noteFits) AlarmFactKind.note]),
      'S': dropped.contains('since')
          ? null
          : pick.take(const [
              AlarmFactKind.since,
              AlarmFactKind.ringing,
              AlarmFactKind.lastAlarm,
            ]),
      'N': dropped.contains('extra')
          ? null
          : pick.take([
              AlarmFactKind.lastGood,
              if (!joinedEchoes) AlarmFactKind.joined,
              AlarmFactKind.lastAlarm,
            ]),
    };
    bool has(String k) => k == 'C' || k == 'W' || slot[k] != null;

    // Rows where nothing is left vanish. Crit takes every empty strip
    // beside him first, the neighbours take the rest.
    final grid = <List<String>>[
      for (final (row, n) in _poster)
        for (var i = 0; i < n; i++) row.split(''),
    ].where((r) => r.any(has)).toList();
    final cols = grid.first.length;
    final rects = <String, _Cells>{};
    for (var y = 0; y < grid.length; y++) {
      for (var x = 0; x < cols; x++) {
        final k = grid[y][x];
        final q = rects[k];
        if (q == null) {
          rects[k] = _Cells(x, y, x + 1, y + 1);
        } else {
          q
            ..x0 = math.min(q.x0, x)
            ..y0 = math.min(q.y0, y)
            ..x1 = math.max(q.x1, x + 1)
            ..y1 = math.max(q.y1, y + 1);
        }
      }
    }
    final c = rects['C']!;
    bool empty(int y, int x) =>
        y >= 0 &&
        y < grid.length &&
        x >= 0 &&
        x < cols &&
        grid[y][x] != 'C' &&
        !has(grid[y][x]);
    for (var go = true; go;) {
      go = false;
      final ys = [for (var y = c.y0; y < c.y1; y++) y];
      final xs = [for (var x = c.x0; x < c.x1; x++) x];
      if (ys.every((y) => empty(y, c.x0 - 1))) {
        c.x0--;
        go = true;
      } else if (ys.every((y) => empty(y, c.x1))) {
        c.x1++;
        go = true;
      } else if (xs.every((x) => empty(c.y1, x))) {
        c.y1++;
        go = true;
      } else if (xs.every((x) => empty(c.y0 - 1, x))) {
        c.y0--;
        go = true;
      }
    }
    for (final k in ['N', 'S', 'D', 'B']) {
      if (rects.containsKey(k) && !has(k)) _close(rects, k);
    }

    final top = box.safeTop + (tight ? 2 : (short ? 4 : 6));
    double gx(int i) => m + (w - m * 2 + gap) * i / cols;
    double gy(int i) => top + (hh - top + gap) * i / grid.length;
    Rect boxOf(_Cells r) {
      final x = gx(r.x0).roundToDouble();
      final y = gy(r.y0).roundToDouble();
      return Rect.fromLTRB(
        x,
        y,
        (gx(r.x1) - gap).roundToDouble(),
        (gy(r.y1) - gap).roundToDouble(),
      );
    }

    // Crit. His room is the space the map left him, plus a bite out of
    // every side that has a block. Over the headline block he bites deeper.
    final bite = tight ? 10.0 : (short ? 16.0 : 24.0);
    final rise = tight ? 16.0 : (short ? 30.0 : 50.0);
    final p = boxOf(c);
    bool touch(_Cells q, String side) => switch (side) {
      'l' => q.x1 == c.x0 && q.y0 < c.y1 && q.y1 > c.y0,
      'r' => q.x0 == c.x1 && q.y0 < c.y1 && q.y1 > c.y0,
      'u' => q.y1 == c.y0 && q.x0 < c.x1 && q.x1 > c.x0,
      _ => q.y0 == c.y1 && q.x0 < c.x1 && q.x1 > c.x0,
    };
    final near = <String, List<String>>{'l': [], 'r': [], 'u': [], 'd': []};
    for (final e in rects.entries) {
      if (e.key == 'C') continue;
      for (final s in near.keys) {
        if (touch(e.value, s)) near[s]!.add(e.key);
      }
    }
    var rx0 = p.left - (near['l']!.isNotEmpty ? bite + gap : 0);
    var rx1 = p.right + (near['r']!.isNotEmpty ? bite + gap : 0);
    final ry0 =
        p.top -
        (near['u']!.isNotEmpty
            ? (near['u']!.contains('W') ? rise : bite) + gap
            : 0);
    final ry1 = p.bottom + (near['d']!.isNotEmpty ? bite + gap : 0);
    if (near['l']!.isEmpty) rx0 += 4;
    if (near['r']!.isEmpty) rx1 -= 4;

    final bounds = FaceBounds.of(facts.faceStyle);
    final crest = switch (facts.faceStyle) {
      RingingStyle.bellHead => 0.68,
      RingingStyle.siren => 0.7,
      _ => 0.0,
    };
    final ring = palette.isYellowCanvas;
    final stretch = switch (facts.faceStyle) {
      RingingStyle.spinOut => 1.14,
      RingingStyle.dizzy => 1.06,
      _ => 1.02,
    };
    final uw =
        (math.max(176, bounds.head.width) * stretch + (ring ? 10 : 0)) / 200;
    final ut =
        math.min(
          math.min(bounds.head.top, bounds.browTop),
          crest > 0 ? 100 - crest * 200 : 99,
        ) /
        200;
    final ub = math.max(bounds.head.bottom, bounds.mouth.bottom) / 200;
    final uh = ub - ut;
    var size =
        (math.min(
                  math.min((rx1 - rx0) / uw, (ry1 - ry0) / uh),
                  w * 0.86 / 0.88,
                ) *
                1.02)
            .floorToDouble();
    if (size * 0.88 < (tight ? 108 : 116)) {
      if (!force) return null;
      size = math.max(size, 100);
    }
    final fw = uw * size;
    final fh = uh * size;
    double at(
      double a,
      double b,
      double s, {
      required bool lo,
      required bool hi,
    }) => lo && !hi
        ? a
        : hi && !lo
        ? b - s
        : a + (b - a - s) / 2;
    final hx =
        at(
          rx0,
          rx1,
          fw,
          lo: near['l']!.isNotEmpty,
          hi: near['r']!.isNotEmpty,
        ) +
        fw / 2;
    final hy = at(ry0, ry1, fh, lo: near['u']!.isNotEmpty, hi: false);
    // His outline as the blocks see it: a rounded box with the moat added.
    final bt = math.min(bounds.head.top, 12) / 200 * size;
    final faceTopY = math.max(bt, ut * size);
    var head = Rect.fromLTWH(
      hx - fw / 2 - moat,
      hy + (faceTopY - ut * size) - moat,
      fw + moat * 2,
      ub * size - faceTopY + moat * 2,
    );
    if (crest > 0) {
      head = Rect.fromLTWH(head.left, hy - moat, head.width, fh + moat * 2);
    }
    bool hits(double l, double t, double r, double b) {
      final q = math.min(head.width, head.height) * 0.36;
      final cx0 = head.left + q;
      final cx1 = head.right - q;
      final cy0 = head.top + q;
      final cy1 = head.bottom - q;
      final ddx = math.max(0, math.max(cx0 - r, l - cx1)).toDouble();
      final ddy = math.max(0, math.max(cy0 - b, t - cy1)).toDouble();
      return math.sqrt(ddx * ddx + ddy * ddy) < q + 10;
    }

    /// True when no line of [text] at [left], [top] comes near his head.
    bool clear(LaidText text, double left, double top) {
      for (final r in text.lineRects(left, top)) {
        if (r.width <= 1) continue;
        final pad = r.height * 0.12;
        if (hits(r.left, r.top + pad, r.right, r.bottom - pad)) return false;
      }
      return true;
    }

    // Weight: the headline is the heaviest fill, the measure the next, the
    // rest are only drawn round.
    final yellow = palette.faceFill;
    bool far(Color a, Color b) => AlarmLayoutPalette.contrastOf(a, b) >= 1.4;
    bool warm(Color a) {
      final dr = (a.r - yellow.r) * 255;
      final dg = (a.g - yellow.g) * 255;
      final db = (a.b - yellow.b) * 255;
      return math.sqrt(dr * dr + dg * dg + db * db) < 90;
    }

    final fills = [
      (palette.strong, palette.onStrong),
      (palette.surface, palette.ink),
      (palette.panel, palette.onPanel),
    ].where((f) => far(f.$1, palette.canvas) && !warm(f.$1)).toList();
    final (Color?, Color) line = (null, palette.onCanvas);
    final heavy = fills.isEmpty ? line : fills.first;
    final mid =
        fills
            .skip(1)
            .cast<(Color, Color)?>()
            .firstWhere(
              (f) => heavy.$1 != null && far(f!.$1, heavy.$1!),
              orElse: () => fills.length > 1 ? fills[1] : null,
            ) ??
        line;
    final tone = {'W': heavy, 'B': mid};

    final blocks = <_Block>[];
    var titlePx = 60.0;
    for (final k in ['W', 'B', 'D', 'S', 'N']) {
      final cells = rects[k];
      if (cells == null || !has(k)) continue;
      final b = boxOf(cells);
      final (bg, fg) = tone[k] ?? line;
      final back = <Widget>[
        Positioned.fromRect(
          rect: b,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(8),
              border: bg == null
                  ? Border.all(color: fg, width: k == 'B' || k == 'W' ? 3 : 2)
                  : null,
            ),
          ),
        ),
      ];
      final front = <Widget>[];
      final px = tight ? 10.0 : (short ? 12.0 : 16.0);
      final py = math.max(
        3,
        math.min(tight ? 8.0 : (short ? 9.0 : 14.0), (b.height - 22 * ts) / 2),
      );
      final low = b.center.dy > head.center.dy;
      // A block on his right starts its words where his head ends.
      final onRight = near['r']!.contains(k);
      var x0 = b.left + (onRight ? 12 : px);
      if (onRight) {
        while (x0 < b.left + b.width * 0.5 &&
            hits(x0, b.top + py, x0 + 2, b.bottom - py)) {
          x0 += 2;
        }
      }
      final tw = b.right - px - x0;
      final th = b.height - py * 2;
      final inner = Rect.fromLTWH(x0, b.top + py, tw, th);
      final placed = _Fill(
        inner: inner,
        block: b,
        px: px,
        py: py.toDouble(),
        align: b.height < 64
            ? 0.5
            : low
            ? 1.0
            : 0.0,
        above: b.center.dy < head.top,
        ink: fg,
        ts: ts,
        tight: tight,
        short: short,
        type: type,
        clear: clear,
        hits: hits,
      );
      final double got;
      if (k == 'W') {
        got = _fillTitle(placed, front);
        if (got > 0) titlePx = got;
      } else {
        final kind = slot[k]!;
        got = _fillFact(placed, front, kind, k == 'B', titlePx);
      }
      if (got <= 0) {
        if (!force) return null;
      }
      blocks.add(_Block(k, back, front));
    }

    return _BlocksPlan(
      blocks: blocks,
      near: near,
      faceSize: size,
      faceLeft: hx - size / 2,
      faceTop: hy - ut * size,
      patch: ring
          ? Rect.fromLTWH(
              hx - fw / 2 - size * 0.025 - moat + 5,
              hy + faceTopY - ut * size - size * 0.025 - moat,
              fw + (size * 0.025 + moat) * 2 - 10,
              ub * size - faceTopY + (size * 0.025 + moat) * 2,
            )
          : head,
    );
  }

  /// The headline and the place over it. Returns the headline's size, or 0
  /// when it does not fit.
  double _fillTitle(_Fill o, List<Widget> out) {
    final r = o.inner;
    final whereStyle = o.type.mono(15 * o.ts, o.ink, height: 1.2);
    var where = LaidText(
      facts.where.isNotEmpty && r.width > 250 && !o.tight
          ? facts.where
          : facts.whereShort,
      whereStyle,
      width: r.width,
    );
    if (where.height > 20 * o.ts) {
      where = LaidText(facts.whereShort, whereStyle, width: r.width);
    }
    final gapY = o.tight ? 2.0 : 6.0;
    final min = facts.what.length > 34
        ? 22.0
        : (o.tight ? 24.0 : 28.0) * math.min(1.1, o.ts);
    for (var q = 104.0; q >= min; q -= q > 40 ? 1 : 0.5) {
      final style = o.type.display(q, o.ink, height: 0.9);
      if (!wordsFit(facts.what, style, r.width)) continue;
      final what = LaidText(
        facts.what,
        style,
        width: balancedWidth(facts.what, style, r.width),
      );
      if (what.lineCount > 4) continue;
      final total = where.height + gapY + what.height;
      if (total > r.height + 1) continue;
      // A short headline sits in the middle of what his head leaves of the
      // block.
      final slack = r.height - total;
      double? found;
      if (o.clear(what, r.left - 2, r.top + where.height + gapY) &&
          o.clear(where, r.left, r.top)) {
        found = 0;
      }
      for (var y = math.min(40, slack / 2); y > 2; y -= 2) {
        if (o.clear(what, r.left - 2, r.top + y + where.height + gapY) &&
            o.clear(where, r.left, r.top + y)) {
          found = y.toDouble();
          break;
        }
      }
      if (found == null) continue;
      out
        ..add(where.at(r.left, r.top + found))
        ..add(what.at(r.left - 2, r.top + found + where.height + gapY));
      return q;
    }
    return 0;
  }

  /// One fact in one block. Returns the size of its main line, 0 when it
  /// does not fit.
  double _fillFact(
    _Fill o,
    List<Widget> out,
    AlarmFactKind kind,
    bool big,
    double titlePx,
  ) {
    final r = o.inner;
    final f = facts.factOf(kind)!;
    final thin = r.height < (r.width > 220 ? 46 : 33) * math.max(1, o.ts * 0.9);
    double place(double contentH) => r.top + (r.height - contentH) * o.align;
    TextStyle numAt(double s) => o.type
        .display(s, o.ink, height: 0.95)
        .copyWith(letterSpacing: -0.045 * s);
    final captionStyle = o.type.body(15 * o.ts, o.ink, height: 1.2);

    if (kind != AlarmFactKind.note) {
      if (thin) {
        final cap = LaidText(f.caption, captionStyle, width: 10000).tight();
        for (var q = math.min<double>(r.height * 0.9, 24); q >= 16; q -= 0.5) {
          final n = LaidText(f.figure, numAt(q), width: 10000).tight();
          if (n.usedWidth + cap.usedWidth + 10 > r.width) continue;
          final y = r.top + (r.height - n.height) / 2;
          final cy = r.top + (r.height - cap.height) / 2;
          if (!o.clear(n, r.left, y) ||
              !o.clear(cap, r.right - cap.width, cy)) {
            continue;
          }
          out
            ..add(n.at(r.left, y))
            ..add(cap.at(r.right - cap.width, cy));
          return q;
        }
        final one = LaidText(
          f.line,
          captionStyle,
          width: r.width,
          maxLines: math.max(1, (r.height / (17 * o.ts)).floor()),
        );
        final y = r.top + (r.height - one.height) / 2;
        if (one.height > r.height + 2 || !o.clear(one, r.left, y)) return 0;
        out.add(one.at(r.left, y));
        return 15;
      }
      final gauge = kind == AlarmFactKind.measure ? facts.gauge : null;
      final share = kind == AlarmFactKind.measure ? facts.share : null;
      // A picture beside or under the figure, unless it would squeeze the
      // figure smaller than its own caption.
      final figureFloor = math.max(
        big ? 22.0 : 17.0,
        captionStyle.fontSize ?? 15,
      );
      for (final wantsPlot in [true, false]) {
        final plot =
            wantsPlot &&
            big &&
            ((gauge != null && gauge.series.length > 3) ||
                (share != null && share.total <= 60));
        final beside = plot && r.width > 250;
        final cap = big
            ? math.min(78, titlePx * 0.9)
            : o.short
            ? 25.0
            : r.height > 130
            ? 38.0
            : 30.0;
        final capW = beside ? r.width * 0.46 : r.width;
        final caption = f.caption.isEmpty
            ? null
            : LaidText(
                f.caption,
                captionStyle,
                width: balancedWidth(f.caption, captionStyle, capW),
              );
        final capGap = big ? 5.0 : 3.0;
        for (
          var q = math.min(cap, r.height).toDouble();
          q >= (wantsPlot || !big ? figureFloor : 22);
          q -= q > 40 ? 1 : 0.5
        ) {
          final n = LaidText(f.figure, numAt(q), width: 10000).tight();
          if (n.usedWidth > r.width + 1) continue;
          if (beside && n.usedWidth >= r.width * 0.56) continue;
          final contentH =
              n.height + (caption == null ? 0 : capGap + caption.height);
          if (contentH > r.height + 1) continue;
          final align = beside && !o.above ? 1.0 : o.align;
          final y = r.top + (r.height - contentH) * align;
          if (!o.clear(n, r.left, y)) continue;
          if (caption != null &&
              !o.clear(caption, r.left, y + n.height + capGap)) {
            continue;
          }
          out.add(n.at(r.left, y));
          if (caption != null) {
            out.add(caption.at(r.left, y + n.height + capGap));
          }
          if (plot) {
            final left = beside
                ? math.max(n.usedWidth, caption?.usedWidth ?? 0) + 20
                : 0.0;
            final topOff = beside ? 0.0 : contentH + 14;
            final x0 = o.block.left + o.px + left;
            final pw = r.width - left;
            var y0 = o.block.top + o.py + topOff;
            var y1 = o.block.top + o.py + r.height;
            while (y0 < y1 - 30 && o.hits(x0, y0, x0 + pw, y0 + 2)) {
              y0 += 2;
            }
            if (o.above) {
              while (y1 > y0 + 30 && o.hits(x0, y0, x0 + pw, y1)) {
                y1 -= 2;
              }
            }
            final ph = y1 - y0;
            if (ph > 28 && pw > 60) {
              final rect = Rect.fromLTWH(x0, y0, pw, ph);
              if (gauge != null) {
                out.add(
                  Positioned.fromRect(
                    rect: rect,
                    child: CustomPaint(
                      painter: _SparkPainter(gauge.series, gauge.limit, o.ink),
                    ),
                  ),
                );
              } else if (share != null) {
                final dots = _DotsPainter.fit(share, pw, ph, o.ink);
                if (dots != null) {
                  out.add(
                    Positioned.fromRect(
                      rect: rect,
                      child: CustomPaint(painter: dots),
                    ),
                  );
                }
              }
            }
          }
          return q;
        }
      }
      // No room for a figure bigger than its caption: one plain line.
      final one = LaidText(
        f.line,
        captionStyle,
        width: r.width,
        maxLines: math.max(1, (r.height / (17 * o.ts)).floor()),
      );
      final oy = place(one.height);
      if (one.isCut || one.height > r.height + 2 || !o.clear(one, r.left, oy)) {
        return 0;
      }
      out.add(one.at(r.left, oy));
      return 15;
    }

    // A sentence: a step, a question, the message, or a code.
    final rows = math.max(1, (r.height / (20 * o.ts)).floor());
    if (facts.noteIsCode) {
      final e = LaidText(
        f.line,
        o.type.mono(15 * o.ts, o.ink),
        width: r.width,
        maxLines: math.min(3, rows),
      );
      final y = place(e.height);
      if (e.height > r.height + 3 || !o.clear(e, r.left, y)) return 0;
      out.add(e.at(r.left, y));
      return 15;
    }
    if (thin) {
      for (var q = math.min(22, r.height).toDouble(); q >= 15; q -= 0.5) {
        final e = LaidText(
          f.line,
          o.type.say(q, o.ink, height: 1.05),
          width: r.width,
        );
        if (e.lineCount > 1) continue;
        final y = r.top + (r.height - e.height) / 2;
        if (!o.clear(e, r.left, y)) continue;
        out.add(e.at(r.left, y));
        return q;
      }
    } else {
      final max = big ? math.min(40, titlePx * 0.72) : 24.0;
      for (var q = max.toDouble(); q >= (big ? 18 : 16); q -= 0.5) {
        final style = o.type.say(q, o.ink, height: 1.05);
        if (!wordsFit(f.line, style, r.width)) continue;
        final e = LaidText(
          f.line,
          style,
          width: balancedWidth(f.line, style, r.width),
        );
        if (e.lineCount > 5 || e.height > r.height + 2) continue;
        final y = place(e.height);
        if (!o.clear(e, r.left, y)) continue;
        out.add(e.at(r.left, y));
        return q;
      }
    }
    // Too long for its block: whole lines and an ellipsis.
    for (var l = rows; l > 0; l--) {
      final e = LaidText(
        f.line,
        o.type.say(16, o.ink, height: 1.05),
        width: r.width,
        maxLines: l,
      );
      final y = place(e.height);
      if (e.height <= r.height + 2 && o.clear(e, r.left, y)) {
        out.add(e.at(r.left, y));
        return 16;
      }
    }
    return 0;
  }

  /// Gives the cells of an empty block to whichever neighbours line up
  /// with one of its sides. Crit is never asked to change shape.
  static void _close(Map<String, _Cells> rects, String k) {
    final r = rects.remove(k)!;
    final on = rects.entries.where((e) => e.key != 'C').map((e) => e.value);
    bool inX(_Cells q) => q.x0 >= r.x0 && q.x1 <= r.x1;
    bool inY(_Cells q) => q.y0 >= r.y0 && q.y1 <= r.y1;
    bool over(_Cells q) => q.x0 < r.x1 && q.x1 > r.x0;
    bool beside(_Cells q) => q.y0 < r.y1 && q.y1 > r.y0;
    final sides = [
      ('up', on.where((q) => q.y1 == r.y0 && over(q)).toList(), inX),
      ('down', on.where((q) => q.y0 == r.y1 && over(q)).toList(), inX),
      ('left', on.where((q) => q.x1 == r.x0 && beside(q)).toList(), inY),
      ('right', on.where((q) => q.x0 == r.x1 && beside(q)).toList(), inY),
    ];
    for (final (side, qs, fits) in sides) {
      if (qs.isEmpty || !qs.every(fits)) continue;
      for (final q in qs) {
        switch (side) {
          case 'left':
            q.x1 = r.x1;
          case 'right':
            q.x0 = r.x0;
          case 'up':
            q.y1 = r.y1;
          default:
            q.y0 = r.y0;
        }
      }
      return;
    }
  }
}

class _Cells {
  _Cells(this.x0, this.y0, this.x1, this.y1);
  int x0;
  int y0;
  int x1;
  int y1;
}

class _Fill {
  const _Fill({
    required this.inner,
    required this.block,
    required this.px,
    required this.py,
    required this.align,
    required this.above,
    required this.ink,
    required this.ts,
    required this.tight,
    required this.short,
    required this.type,
    required this.clear,
    required this.hits,
  });

  final Rect inner;
  final Rect block;
  final double px;
  final double py;

  /// 0 sets the words at the top of the block, 1 at the bottom.
  final double align;
  final bool above;
  final Color ink;
  final double ts;
  final bool tight;
  final bool short;
  final AlarmLayoutType type;
  final bool Function(LaidText text, double left, double top) clear;
  final bool Function(double l, double t, double r, double b) hits;
}

class _Block {
  const _Block(this.key, this.back, this.front);
  final String key;
  final List<Widget> back;
  final List<Widget> front;
}

class _BlocksPlan {
  const _BlocksPlan({
    required this.blocks,
    required this.near,
    required this.faceSize,
    required this.faceLeft,
    required this.faceTop,
    required this.patch,
  });

  final List<_Block> blocks;
  final Map<String, List<String>> near;
  final double faceSize;
  final double faceLeft;
  final double faceTop;

  /// The patch of canvas under him that the blocks are cut to.
  final Rect patch;
}

/// The reading over time, with its limit as a thin rule.
class _SparkPainter extends CustomPainter {
  const _SparkPainter(this.values, this.limit, this.color);

  final List<double> values;
  final double? limit;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 8.0;
    final all = [...values, ?limit];
    final lo = all.reduce(math.min);
    final hi = all.reduce(math.max);
    final span = hi - lo == 0 ? 1 : hi - lo;
    double x(int i) =>
        pad + i * (size.width - 2 * pad) / math.max(1, values.length - 1);
    double y(double v) =>
        size.height - pad - (v - lo) / span * (size.height - 2 * pad);
    if (limit case final double l) {
      canvas.drawLine(
        Offset(0, y(l)),
        Offset(size.width, y(l)),
        Paint()
          ..color = color.withValues(alpha: 0.75)
          ..strokeWidth = 1.5,
      );
    }
    final path = Path()..moveTo(x(0), y(values.first));
    for (var i = 1; i < values.length; i++) {
      path.lineTo(x(i), y(values[i]));
    }
    canvas
      ..drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      )
      ..drawCircle(
        Offset(x(values.length - 1), y(values.last)),
        7,
        Paint()..color = color,
      );
  }

  @override
  bool shouldRepaint(_SparkPainter old) =>
      old.values != values || old.color != color;
}

/// One dot per member of the group, filled for each one that is down.
class _DotsPainter extends CustomPainter {
  const _DotsPainter(this.share, this.cols, this.dot, this.color);

  /// The biggest dots that fit [w] by [h], or null when they would be too
  /// small to read.
  static _DotsPainter? fit(AlarmShare share, double w, double h, Color c) {
    (int, double)? best;
    const g = 5.0;
    for (var cl = 4; cl <= 16; cl++) {
      final rw = (share.total / cl).ceil();
      final d = math
          .min(
            24,
            math.min((w - g * (cl - 1)) / cl, (h - g * (rw - 1)) / rw),
          )
          .toDouble();
      if (best == null || d > best.$2 + 0.01) best = (cl, d);
    }
    if (best == null || best.$2 < 7) return null;
    return _DotsPainter(share, best.$1, best.$2, c);
  }

  final AlarmShare share;
  final int cols;
  final double dot;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const g = 5.0;
    final rows = (share.total / cols).ceil();
    final gridW = cols * dot + (cols - 1) * g;
    final gridH = rows * dot + (rows - 1) * g;
    final left = size.width - gridW;
    final top = (size.height - gridH) / 2;
    final fill = Paint()..color = color;
    final ring = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    for (var i = 0; i < share.total; i++) {
      final cx = left + (i % cols) * (dot + g) + dot / 2;
      final cy = top + (i ~/ cols) * (dot + g) + dot / 2;
      if (i < share.count) {
        canvas.drawCircle(Offset(cx, cy), dot / 2, fill);
      } else {
        canvas.drawCircle(Offset(cx, cy), dot / 2 - 1.25, ring);
      }
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) =>
      old.share != share || old.color != color;
}
