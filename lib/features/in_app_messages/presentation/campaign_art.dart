import 'dart:math' as math;

import 'package:critalarm/design/faces/face_state.dart';
import 'package:critalarm/design/faces/face_widget.dart';
import 'package:critalarm/design/tokens/colors.dart';
import 'package:critalarm/design/tokens/radii.dart';
import 'package:critalarm/design/tokens/typography.dart';
import 'package:flutter/material.dart';

/// A campaign picture drawn in the app, picked by the campaign custom data
/// key [CampaignArt.dataKey]. A campaign with no such key, or with a name this
/// build does not know, uses its image URL instead.
///
/// Each picture is drawn on a fixed design canvas and scaled to the box it is
/// given, so it looks the same at every size. Pictures are flat fills in the
/// light palette in both themes, the way a photo would be.
class CampaignArt extends StatelessWidget {
  const CampaignArt._(this.name, this.data);

  /// The custom data key that names a picture.
  static const dataKey = 'art';

  /// Custom data keys for the words drawn into the [december] picture.
  static const headlineKey = 'headline';
  static const cueKey = 'cue';

  static const languages = 'languages';
  static const cloud = 'cloud';
  static const watching = 'watching';
  static const december = 'december';
  static const terminal = 'terminal';
  static const document = 'document';

  static const Set<String> _names = {
    languages,
    cloud,
    watching,
    december,
    terminal,
    document,
  };

  /// The picture [data] names, or null when it names none this build draws.
  static CampaignArt? fromData(Map<String, String> data) {
    final name = data[dataKey];
    if (name == null || !_names.contains(name)) return null;
    return CampaignArt._(name, data);
  }

  final String name;
  final Map<String, String> data;

  /// Width over height of the picture's own canvas, for boxes that take
  /// their shape from the picture.
  double aspectRatio({bool isWide = false}) => switch (name) {
    languages => isWide ? 2 : 8 / 7,
    cloud => isWide ? 2 : 4 / 3,
    terminal => 16 / 10,
    december => 4 / 5,
    _ => 1,
  };

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final isWide =
            box.hasBoundedHeight && box.maxWidth / box.maxHeight > 1.6;
        final (canvas, child) = switch (name) {
          languages => (
            isWide ? const Size(480, 240) : const Size(320, 280),
            _Languages(isWide: isWide),
          ),
          cloud => (
            isWide ? const Size(480, 240) : const Size(320, 240),
            const _Cloud(),
          ),
          terminal => (const Size(320, 200), const _Terminal()),
          december => (
            const Size(320, 400),
            _December(
              headline: data[headlineKey] ?? '',
              cue: data[cueKey] ?? '',
            ),
          ),
          document => (const Size(120, 120), const _Document()),
          _ => (const Size(120, 120), const _Watching()),
        };
        // The picture is drawn to a fixed canvas, so its words must not
        // grow with the text size. A screen reader skips the decoration and
        // reads only the December words, which carry the message.
        final picture = MediaQuery.withNoTextScaling(
          child: ClipRect(
            child: FittedBox(
              fit: BoxFit.cover,
              child: SizedBox.fromSize(size: canvas, child: child),
            ),
          ),
        );
        if (name != december) return ExcludeSemantics(child: picture);
        final words = [
          data[headlineKey],
          data[cueKey],
        ].whereType<String>().where((text) => text.isNotEmpty).join('. ');
        return Semantics(
          label: words,
          excludeSemantics: true,
          child: picture,
        );
      },
    );
  }
}

const AppColors _palette = AppColors.light;

/// The dark terminal of the [CampaignArt.terminal] picture.
final Color _terminalInk = AppColors.dark.canvas;

/// Smiling Crit ringed by speech bubbles, each one greeting in another
/// script. Bubbles above in a tall box, beside Crit in a wide one.
class _Languages extends StatelessWidget {
  const _Languages({required this.isWide});

  final bool isWide;

  // Greetings in the app's own languages and scripts. Drawn as part of the
  // picture, so they are the same in every locale.
  static const _words = [
    'Hello', // l10n-ok: sample campaign art
    'こんにちは', // l10n-ok: sample campaign art
    'Привіт', // l10n-ok: sample campaign art
    '안녕하세요', // l10n-ok: sample campaign art
    '你好', // l10n-ok: sample campaign art
    'Hola', // l10n-ok: sample campaign art
  ];

  @override
  Widget build(BuildContext context) {
    final bubbles = Wrap(
      alignment: WrapAlignment.center,
      spacing: 10,
      runSpacing: 10,
      children: [
        for (var i = 0; i < _words.length; i++)
          _Bubble(_words[i], tailLeft: i.isEven),
      ],
    );
    const face = FaceWidget(state: FaceState.happy, size: 84);
    return ColoredBox(
      color: _palette.yellow,
      child: Padding(
        // Room at the top right for the close cross over the picture.
        padding: isWide
            ? const EdgeInsets.fromLTRB(20, 20, 56, 20)
            : const EdgeInsets.fromLTRB(16, 52, 16, 18),
        child: isWide
            ? Row(
                children: [
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 24),
                    child: face,
                  ),
                  Expanded(child: Center(child: bubbles)),
                ],
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  bubbles,
                  const SizedBox(height: 14),
                  face,
                ],
              ),
      ),
    );
  }
}

/// A cream speech bubble with a small tail under it.
class _Bubble extends StatelessWidget {
  const _Bubble(this.word, {required this.tailLeft});

  final String word;
  final bool tailLeft;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: tailLeft
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: _palette.cream,
            borderRadius: Radii.lgAll,
            border: Border.all(color: _palette.ink, width: 2),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(
              word,
              style: AppTypography.body(_palette.ink, fontSize: 15).copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: CustomPaint(
            size: const Size(10, 7),
            painter: _TailPainter(fill: _palette.cream, stroke: _palette.ink),
          ),
        ),
      ],
    );
  }
}

class _TailPainter extends CustomPainter {
  const _TailPainter({required this.fill, required this.stroke});

  final Color fill;
  final Color stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, -2)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(size.width, -2);
    canvas
      ..drawPath(path, Paint()..color = fill)
      ..drawPath(
        path,
        Paint()
          ..color = stroke
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
  }

  @override
  bool shouldRepaint(_TailPainter old) =>
      old.fill != fill || old.stroke != stroke;
}

/// Sleepy Crit on a white cloud, with a small cobalt moon.
class _Cloud extends StatelessWidget {
  const _Cloud();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: _palette.yellow,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            top: 28,
            left: 44,
            child: CustomPaint(
              size: const Size(40, 40),
              painter: _MoonPainter(_palette.cobalt, _palette.yellow),
            ),
          ),
          Positioned(
            bottom: 28,
            child: CustomPaint(
              size: const Size(220, 96),
              painter: _CloudPainter(
                fill: _palette.surface,
                stroke: _palette.ink,
              ),
            ),
          ),
          const Positioned(
            bottom: 70,
            child: FaceWidget(state: FaceState.sleepy, size: 92),
          ),
        ],
      ),
    );
  }
}

class _CloudPainter extends CustomPainter {
  const _CloudPainter({required this.fill, required this.stroke});

  final Color fill;
  final Color stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..addOval(
        Rect.fromCircle(center: Offset(w * 0.25, h * 0.6), radius: h * 0.36),
      )
      ..addOval(
        Rect.fromCircle(center: Offset(w * 0.5, h * 0.42), radius: h * 0.42),
      )
      ..addOval(
        Rect.fromCircle(center: Offset(w * 0.75, h * 0.6), radius: h * 0.34),
      )
      ..addRRect(
        RRect.fromLTRBR(
          w * 0.1,
          h * 0.55,
          w * 0.9,
          h,
          Radius.circular(h * 0.22),
        ),
      );
    final shape = Path.combine(PathOperation.union, path, Path());
    canvas
      ..drawPath(shape, Paint()..color = fill)
      ..drawPath(
        shape,
        Paint()
          ..color = stroke
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
  }

  @override
  bool shouldRepaint(_CloudPainter old) =>
      old.fill != fill || old.stroke != stroke;
}

class _MoonPainter extends CustomPainter {
  const _MoonPainter(this.moon, this.sky);

  final Color moon;
  final Color sky;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final full = Path()
      ..addOval(Rect.fromCircle(center: Offset(r, r), radius: r));
    final bite = Path()
      ..addOval(
        Rect.fromCircle(center: Offset(r * 1.55, r * 0.7), radius: r * 0.85),
      );
    canvas.drawPath(
      Path.combine(PathOperation.difference, full, bite),
      Paint()..color = moon,
    );
  }

  @override
  bool shouldRepaint(_MoonPainter old) => old.moon != moon || old.sky != sky;
}

/// A small watching Crit on cream, square.
class _Watching extends StatelessWidget {
  const _Watching();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: _palette.cream,
      child: const Center(
        child: FaceWidget(state: FaceState.watching, size: 84),
      ),
    );
  }
}

/// A calm Crit holding a document, square, on cream.
class _Document extends StatelessWidget {
  const _Document();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: _palette.cream,
      child: Stack(
        children: [
          const Positioned(
            left: 12,
            top: 18,
            child: FaceWidget(state: FaceState.calm, size: 72),
          ),
          Positioned(
            right: 12,
            bottom: 12,
            child: Transform.rotate(
              angle: -0.12,
              child: Container(
                width: 46,
                height: 58,
                padding: const EdgeInsets.fromLTRB(7, 9, 7, 7),
                decoration: BoxDecoration(
                  color: _palette.surface,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: _palette.ink, width: 2.5),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final width in const [28.0, 24.0, 28.0, 16.0]) ...[
                      Container(
                        width: width,
                        height: 3,
                        color: _palette.ink,
                      ),
                      const SizedBox(height: 6),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A dark terminal running the critalarm command with an obviously fake
/// token, and Crit peeking in from the right edge.
class _Terminal extends StatelessWidget {
  const _Terminal();

  // Command lines drawn into the picture. The token is a made-up demo value.
  static const _lines = [
    r'$ export CRITALARM_TOKEN=tk_demo', // l10n-ok: sample campaign art
    r'$ critalarm send prod "db01 down"', // l10n-ok: sample campaign art
    'sent to prod', // l10n-ok: sample campaign art
  ];

  @override
  Widget build(BuildContext context) {
    final mono = AppTypography.mono(_palette.cream, fontSize: 11);
    return ColoredBox(
      color: _terminalInk,
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 52, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    for (var i = 0; i < 3; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: CircleAvatar(
                          radius: 4,
                          backgroundColor: _palette.cream.withValues(
                            alpha: 0.35,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                for (final line in _lines) ...[
                  Text(
                    line,
                    style: line.startsWith(r'$')
                        ? mono
                        : mono.copyWith(color: _palette.yellow),
                  ),
                  const SizedBox(height: 8),
                ],
                Container(width: 8, height: 14, color: _palette.cream),
              ],
            ),
          ),
          Positioned(
            right: -34,
            bottom: 18,
            child: Transform.rotate(
              angle: -math.pi / 14,
              child: const FaceWidget(state: FaceState.curious, size: 92),
            ),
          ),
        ],
      ),
    );
  }
}

/// Crit in a cobalt scarf beside a cream wall calendar, on yellow, with the
/// campaign's headline and a button-like cue drawn in. The words come from
/// the campaign custom data, so the picture carries no fixed copy.
class _December extends StatelessWidget {
  const _December({required this.headline, required this.cue});

  final String headline;
  final String cue;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: _palette.yellow,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (headline.isNotEmpty)
              Text(
                headline,
                style: AppTypography.headline(_palette.ink, fontSize: 34),
              ),
            const Spacer(),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                const _ScarfedCrit(),
                const SizedBox(width: 18),
                Expanded(child: _Calendar(ink: _palette.ink)),
              ],
            ),
            const SizedBox(height: 24),
            if (cue.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: _palette.ink,
                    borderRadius: Radii.pillAll,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 12,
                    ),
                    child: Text(
                      cue,
                      style: AppTypography.body(
                        _palette.cream,
                        fontSize: 17,
                      ).copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ScarfedCrit extends StatelessWidget {
  const _ScarfedCrit();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 112,
      height: 128,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          const FaceWidget(state: FaceState.content, size: 104),
          // The scarf: a band under the face and a tail hanging from it.
          Positioned(
            top: 96,
            child: Container(
              width: 104,
              height: 18,
              decoration: BoxDecoration(
                color: _palette.cobalt,
                borderRadius: Radii.pillAll,
                border: Border.all(color: _palette.ink, width: 2.5),
              ),
            ),
          ),
          Positioned(
            top: 104,
            right: 20,
            child: Container(
              width: 18,
              height: 24,
              decoration: BoxDecoration(
                color: _palette.cobalt,
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(4),
                ),
                border: Border.all(color: _palette.ink, width: 2.5),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A cream wall calendar with an ink header and a grid of days.
class _Calendar extends StatelessWidget {
  const _Calendar({required this.ink});

  final Color ink;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: _palette.cream,
          borderRadius: Radii.smAll,
          border: Border.all(color: ink, width: 2.5),
        ),
        child: Column(
          children: [
            Container(height: 26, color: ink),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (var row = 0; row < 3; row++)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          for (var day = 0; day < 5; day++)
                            Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: row == 2 && day == 2
                                    ? _palette.cobalt
                                    : ink.withValues(alpha: 0.18),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
