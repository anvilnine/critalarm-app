import 'dart:math' as math;

import 'package:critalarm/design/design.dart';
import 'package:critalarm/design/fold.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/hero/hero_arrangement.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/hero/hero_cues.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/hero/hero_entrance.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/hero/hero_lines.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/hero/hero_loop.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/hero/hero_motion.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/hero/hero_pips.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/hero/hero_player.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/hero/hero_stage.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_frame.dart';
import 'package:critalarm/gen/locale_keys.g.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

/// A [HeroStage] that plays: it redraws from a [HeroPlayer] on every tick
/// of the player's clock and answers the hand through a [HeroTouchArea].
///
/// Use it for a stage in a layout of your own. [size] is the stage's box.
/// The other options are the stage's: see [HeroStage]. [label] is what a
/// screen reader says for the picture at a frame.
class HeroLiveStage extends StatelessWidget {
  const HeroLiveStage({
    required this.player,
    required this.size,
    this.label,
    this.bleedTop = 0,
    this.arrange = heroArrangementFor,
    this.tone = PaywallTone.canvas,
    this.sceneBuilder,
    this.beside,
    this.showsShapes,
    this.motion = const HeroMotion(),
    this.swipes = true,
    super.key,
  });

  final HeroPlayer player;
  final Size size;
  final String? Function(HeroFrame frame)? label;
  final double bleedTop;
  final HeroArranger arrange;
  final PaywallTone tone;
  final HeroSceneBuilder? sceneBuilder;
  final Widget? beside;
  final bool? showsShapes;
  final HeroMotion motion;

  /// False leaves sideways drags to the layout. See [HeroTouchArea].
  final bool swipes;

  @override
  Widget build(BuildContext context) {
    return HeroTouchArea(
      player: player,
      swipes: swipes,
      child: PaywallClockBuilder(
        clock: player.clock,
        builder: (context, t, _) {
          final frame = player.frameAt(t);
          return Semantics(
            container: true,
            image: true,
            label: label?.call(frame),
            child: HeroStage(
              size: size,
              frame: frame,
              seconds: player.stageSeconds(t),
              bleedTop: bleedTop,
              pull: player.pullAt(t),
              arrange: arrange,
              tone: tone,
              sceneBuilder: sceneBuilder,
              beside: beside,
              showsShapes: showsShapes,
              motion: motion,
            ),
          );
        },
      ),
    );
  }
}

/// Draws the headline of a [HeroComposition] in the room measured for
/// `headline`, in [style].
typedef HeroHeadlineBuilder =
    Widget Function(BuildContext context, String headline, TextStyle style);

/// The whole approved composition: the stage on top, taking every point of
/// height the words do not need, then the pips, the headline, and the
/// benefits as plain lines. Return it from a `PaywallFrame` builder.
///
/// It answers the hand: a swipe across the stage goes to the next benefit
/// or the previous one, a tap on a line puts that benefit on the stage,
/// and a tap on the stage plays the current one again. The chosen benefit
/// plays its turn, holds, and the loop goes on. While a finger is down on
/// the stage the loop waits.
///
/// With nothing but [scope] it is the Hero layout. A layout that changes
/// one thing passes that one thing:
/// - [headline], or [headlineBuilder] to draw it another way.
/// - [lines], the short line of each benefit.
/// - [loop], a table of turns of its own, or the approved one with a
///   `prelude` so a beat of the layout's own plays first.
/// - [arrange], [tone], [sceneBuilder], [beside], [showsShapes]: the
///   stage's, see [HeroStage].
/// - [alsoIncluded], and [showsLeadLine], to group the benefits after a
///   lead under a label.
/// - [motion], a [HeroMotion] that names another atmosphere, entrance,
///   idle or way for a preview to arrive.
/// - [player], to read the frame from outside: for a backdrop that
///   follows the loop.
/// - [entranceCues] and [turnCue], what the entrance and the loop sound
///   like. Null [entranceCues] is the approved entrance for [motion]: the
///   mascot lands and the card slides in. [turnCue] marks a benefit the
///   loop changed by itself, through its first pass.
///
/// Give the frame `restAt: loop.entranceEnd` ([heroEntranceSeconds] for
/// the approved loop) and a `tone` that matches [tone].
///
/// At the default text size it fits exactly. Where a large text size or a
/// short phone leaves the stage no room, the words scroll in their own box
/// and the frame still does not. Every benefit is drawn, whole: a list that
/// does not fit is never cut or faded, it scrolls.
class HeroComposition extends StatefulWidget {
  const HeroComposition({
    required this.scope,
    this.headline,
    this.headlineBuilder,
    this.headlineAt,
    this.headlineAlternatives = const [],
    this.lines,
    this.loop,
    this.player,
    this.arrange = heroArrangementFor,
    this.tone = PaywallTone.canvas,
    this.sceneBuilder,
    this.beside,
    this.showsShapes,
    this.motion = const HeroMotion(),
    this.entranceCues,
    this.turnCue = PaywallCue.next,
    this.alsoIncluded,
    this.showsLeadLine = true,
    this.headlineEndRoom = 0,
    super.key,
  });

  /// How far from the right edge the headline stops, when that is more than
  /// the side inset: room for a close control the headline would run under.
  /// Zero keeps the side inset.
  final double headlineEndRoom;

  /// The words of the small label that groups every benefit but the first
  /// under it, in a lighter weight. Null is the plain list. It only shows
  /// with two benefits or more, the first being the lead. Pass it with
  /// `heroShowsAlsoIncluded` so a paywall with no lead keeps its list.
  final String? alsoIncluded;

  /// False leaves the lead's own line out when [alsoIncluded] shows: the
  /// words above the list (a tag, the headline) and the stage already say
  /// it. The lead is still the first turn, and the others are still lines.
  final bool showsLeadLine;

  /// The cues of the entrance, by clock second. Null is
  /// [heroEntranceCues] for [motion].
  final List<PaywallCueBeat>? entranceCues;

  /// Played when the loop changes the benefit by itself. Null is silent.
  final PaywallCue? turnCue;

  final PaywallLayoutScope scope;

  /// Null is the approved headline for the scope's product.
  final String? headline;
  final HeroHeadlineBuilder? headlineBuilder;

  /// The headline for the frame on the stage, for a layout whose headline
  /// follows the beat. Null keeps [headline] for every frame. It only
  /// changes the words: no motion goes with the change. The room for the
  /// headline is the tallest of [headline] and [headlineAlternatives], so
  /// the stage never moves when the words do.
  final String Function(HeroFrame frame)? headlineAt;

  /// Every other text [headlineAt] can answer, to measure the room by.
  final List<String> headlineAlternatives;

  /// One short line per benefit. Null is [heroLineFor] each.
  final List<String>? lines;

  /// Null is the approved loop for the scope's benefits.
  final HeroLoop? loop;

  /// Null makes one and keeps it.
  final HeroPlayer? player;
  final HeroArranger arrange;
  final PaywallTone tone;
  final HeroSceneBuilder? sceneBuilder;
  final Widget? beside;
  final bool? showsShapes;

  /// The stage's motion variants. See [HeroMotion].
  final HeroMotion motion;

  @override
  State<HeroComposition> createState() => _HeroCompositionState();
}

class _HeroCompositionState extends State<HeroComposition> {
  HeroPlayer? _own;
  HeroPlayer? _listened;

  PaywallLayoutScope get scope => widget.scope;

  HeroPlayer get _player =>
      widget.player ?? (_own ??= HeroPlayer(clock: scope.clock));

  // A choice of the hand redraws the words: when nothing may move no clock
  // ticks to do it.
  void _onPlayer() => setState(() {});

  void _listen() {
    final player = _player;
    if (identical(player, _listened)) return;
    _listened?.removeListener(_onPlayer);
    _listened = player..addListener(_onPlayer);
  }

  @override
  void dispose() {
    _listened?.removeListener(_onPlayer);
    _own?.dispose();
    super.dispose();
  }

  /// The headline: [fallback] for every frame, or the words
  /// `headlineAt` gives for the frame on the stage, drawn in a box of the
  /// measured height.
  Widget _headlineText(
    HeroPlayer player,
    String fallback,
    TextStyle style,
    double height,
  ) {
    final at = widget.headlineAt;
    if (at == null) return Text(fallback, style: style);
    return SizedBox(
      height: height,
      child: Align(
        alignment: AlignmentDirectional.topStart,
        child: PaywallClockBuilder(
          clock: scope.clock,
          builder: (context, t, _) => Text(at(player.frameAt(t)), style: style),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tones = PaywallToneColors.of(context, widget.tone);
    final split = scope.split;
    // A split paywall sets its words in the offer column, at the sizes for
    // that column's height.
    final sizes = HeroSizes.of(
      isCompact: split == null
          ? scope.isCompact
          : split.geometry.offer.height <= PaywallLayoutScope.compactHeight,
    );
    final width =
        (split?.geometry.offer.width ?? scope.size.width) - heroSideInset * 2;
    final benefits = scope.benefits;
    final isOne = benefits.length == 1;

    final headline =
        widget.headline ??
        (scope.isHosted
            ? LocaleKeys.paywall_hero_headline_hosted.tr()
            : LocaleKeys.paywall_hero_headline_pro.tr());
    final headlineStyle = AppTypography.headline(
      tones.ink,
      fontSize: sizes.headline,
    );
    final sentenceStyle = AppTypography.small(
      tones.muted,
      fontSize: sizes.line,
    ).copyWith(height: 1.35);

    final allLines = widget.lines ?? [for (final b in benefits) heroLineFor(b)];
    HeroLinesMetrics measure(int shown) => HeroLinesMetrics.measure(
      context,
      lines: allLines.take(shown).toList(),
      width: width,
      sizes: sizes,
      tone: widget.tone,
      alsoIncluded: widget.alsoIncluded,
      showsLead: widget.showsLeadLine,
    );
    final headlineWidth = heroHeadlineWidth(
      width: width,
      endRoom: widget.headlineEndRoom,
    );
    final headlineHeight = [
      for (final text in [headline, ...widget.headlineAlternatives])
        paywallTextHeight(context, text, headlineStyle, headlineWidth),
    ].reduce(math.max);
    final sentenceWidth = measure(allLines.length).textWidth;
    final sentence = isOne ? benefits.single.line : null;
    final sentenceHeight = sentence == null
        ? 0.0
        : Spacing.s1 +
              paywallTextHeight(
                context,
                sentence,
                sentenceStyle,
                sentenceWidth,
              );
    final metrics = measure(allLines.length);
    final lines = metrics.lines;
    final words =
        headlineHeight + sizes.headlineGap + metrics.height + sentenceHeight;

    // Where the middle of each line is, down the block of words. A tap is
    // matched to a line with these.
    final centres = metrics.centresFrom(headlineHeight + sizes.headlineGap);

    // The stage takes what the words leave. The room under the last line
    // belongs to the lines, so the last one has its full tap area. It ends
    // where the buy block starts.
    final room = heroStageRoomFor(
      height: scope.size.height,
      words: words,
      gap: sizes.stageGap,
      bottomGap: sizes.bottomGap,
      minGap: allLines.length < 2 ? 0 : heroPipsRow,
    );

    final player = _player
      ..clock = scope.clock
      ..loop = widget.loop ?? HeroLoop([for (final b in benefits) b.previewId]);
    _listen();
    final after = player.loop.prelude;

    // The headline and the benefit lines, with [bottom] clear under the
    // last line. A tap on a line puts that benefit on the stage.
    Widget wordsBlock({required double bottom}) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTapUp: isOne
          ? null
          : (details) {
              final line = heroLineAt(
                details.localPosition.dy,
                centres,
              );
              if (line != null) player.touch(index: line);
            },
      child: Padding(
        padding: EdgeInsets.only(
          left: heroSideInset,
          right: heroSideInset,
          // The last line ends clear of the buy block when the list
          // is scrolled to its foot.
          bottom: bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HeroRise(
              clock: scope.clock,
              index: 0,
              after: after,
              child: Semantics(
                header: true,
                child: Padding(
                  padding: EdgeInsets.only(
                    right: width - headlineWidth,
                  ),
                  child:
                      widget.headlineBuilder?.call(
                        context,
                        headline,
                        headlineStyle,
                      ) ??
                      _headlineText(
                        player,
                        headline,
                        headlineStyle,
                        headlineHeight,
                      ),
                ),
              ),
            ),
            SizedBox(height: sizes.headlineGap),
            HeroBenefitLines(
              player: player,
              metrics: metrics,
              // What the short line leaves out is still said.
              labels: [
                for (final b in benefits.take(lines.length)) b.line,
              ],
              isPickable: !isOne,
              handlesTaps: false,
            ),
            if (sentence != null)
              HeroRise(
                clock: scope.clock,
                index: 2,
                after: after,
                child: Padding(
                  padding: EdgeInsets.only(
                    top: Spacing.s1,
                    left: sizes.check + HeroSizes.checkGap,
                  ),
                  child: Text(sentence, style: sentenceStyle),
                ),
              ),
          ],
        ),
      ),
    );

    if (split != null) {
      return PaywallCueScore(
        clock: scope.clock,
        beats:
            widget.entranceCues ??
            heroEntranceCues(widget.motion, prelude: after),
        player: player,
        turnCue: widget.turnCue,
        child: _HeroSplit(
          split: split,
          stage: (size) => HeroLiveStage(
            player: player,
            size: size,
            label: (frame) => frame.activeIndex >= lines.length
                ? null
                : LocaleKeys.paywall_hero_stage_label.tr(
                    namedArgs: {'benefit': lines[frame.activeIndex]},
                  ),
            arrange: widget.arrange,
            tone: widget.tone,
            sceneBuilder: widget.sceneBuilder,
            beside: widget.beside,
            showsShapes: widget.showsShapes,
            motion: widget.motion,
          ),
          pips: lines.length < 2
              ? null
              : HeroPips(player: player, count: lines.length, color: tones.ink),
          // The upright pane can show the first benefit. A tabletop
          // leaves only half the screen for the headline and checkout.
          introHeight:
              headlineHeight +
              (split.geometry.kind == PaywallSplitKind.book
                  ? sizes.headlineGap + (metrics.rowHeights.firstOrNull ?? 0)
                  : Spacing.s2),
          words: wordsBlock(bottom: sizes.bottomGap),
        ),
      );
    }

    return PaywallCueScore(
      clock: scope.clock,
      beats:
          widget.entranceCues ??
          heroEntranceCues(widget.motion, prelude: after),
      player: player,
      turnCue: widget.turnCue,
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HeroLiveStage(
              player: player,
              size: Size(scope.size.width, room.stage),
              label: (frame) => frame.activeIndex >= lines.length
                  ? null
                  : LocaleKeys.paywall_hero_stage_label.tr(
                      namedArgs: {'benefit': lines[frame.activeIndex]},
                    ),
              bleedTop: MediaQuery.viewPaddingOf(context).top,
              arrange: widget.arrange,
              tone: widget.tone,
              sceneBuilder: widget.sceneBuilder,
              beside: widget.beside,
              showsShapes: widget.showsShapes,
              motion: widget.motion,
            ),
            // With next to no stage (the Razr cover) the pips are the first
            // thing in the column: they start 16 under the safe area, not
            // at the window's edge. Under a real stage this adds nothing.
            if (lines.length >= 2)
              SizedBox(
                height: heroPipsTopInsetFor(
                  safeTop: MediaQuery.paddingOf(context).top,
                  above: room.stage.floorToDouble(),
                  gap: room.gap,
                ),
              ),
            SizedBox(
              height: room.gap,
              child: lines.length < 2
                  ? null
                  : Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: heroSideInset,
                      ),
                      child: HeroPips(
                        player: player,
                        count: lines.length,
                        color: tones.ink,
                      ),
                    ),
            ),
            wordsBlock(bottom: math.max(room.under, sizes.bottomGap)),
          ],
        ),
      ),
    );
  }
}

/// A [HeroComposition] its frame has split: the stage fills one box, and
/// the offer (pips, headline, lines, then the frame's buy block) stands in
/// the other, centred in its height. The words and the pinned offer can
/// scroll independently on a short pane.
///
/// Each part gets its own MediaQuery and keeps its own safe areas, so a
/// pane of a foldable reads as the phone it is the size of.
class _HeroSplit extends StatelessWidget {
  const _HeroSplit({
    required this.split,
    required this.stage,
    required this.pips,
    required this.introHeight,
    required this.words,
  });

  final PaywallSplitScope split;

  /// The stage, drawn at a size: the box it fills, or that box made
  /// smaller and then drawn up to fill it (see [paywallStageScaleFor]).
  final Widget Function(Size size) stage;

  final Widget? pips;
  final double introHeight;
  final Widget words;

  @override
  Widget build(BuildContext context) {
    final window = MediaQuery.of(context);
    final geometry = split.geometry;
    final pips = this.pips;
    final intro = introHeight + (pips == null ? 0 : heroPipsRow + Spacing.s2);

    return Stack(
      children: [
        AppFoldPane(
          rect: geometry.stage,
          window: window,
          child: PaywallSafeArea(
            // In tabletop posture the card's shadow, which paints below
            // the card, keeps clear of the fold too.
            child: _maybePadded(
              geometry.kind == PaywallSplitKind.tabletop
                  ? const EdgeInsets.only(bottom: heroCardShadowDepth)
                  : EdgeInsets.zero,
              LayoutBuilder(
                builder: (context, constraints) {
                  final box = constraints.biggest;
                  final scale = paywallStageScaleFor(box);
                  if (scale == 1) return stage(box);
                  return FittedBox(child: stage(box / scale));
                },
              ),
            ),
          ),
        ),
        AppFoldPane(
          rect: geometry.offer,
          window: window,
          child: PaywallSafeArea(
            child: Padding(
              // In book posture the close cross stands over the end pane.
              padding: EdgeInsets.only(
                top: geometry.kind == PaywallSplitKind.book ? kMinTapTarget : 0,
              ),
              child: LayoutBuilder(
                builder: (context, constraints) => Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Flexible(
                      child: SingleChildScrollView(
                        physics: const ClampingScrollPhysics(),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (pips != null) ...[
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: heroSideInset,
                                ),
                                child: SizedBox(
                                  height: heroPipsRow,
                                  child: pips,
                                ),
                              ),
                              const SizedBox(height: Spacing.s2),
                            ],
                            words,
                          ],
                        ),
                      ),
                    ),
                    // Long translations scroll before they crowd out
                    // the report button and the offer.
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight:
                            constraints.maxHeight -
                            math.min(intro, constraints.maxHeight / 3),
                      ),
                      child: split.buyBlock,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

Widget _maybePadded(EdgeInsets padding, Widget child) =>
    padding == EdgeInsets.zero
    ? child
    : Padding(padding: padding, child: child);

/// How far below the stage's box the card's shadow paints: its offset (18,
/// `AppShadows.lightLg`) and a small margin, so a stage that ends on a fold
/// keeps it off the band.
const double heroCardShadowDepth = 18 + Spacing.s4;
