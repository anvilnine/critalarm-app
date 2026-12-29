import 'dart:math' as math;

import 'package:critalarm/app/di.dart';
import 'package:critalarm/core/ui_sound/paywall_cues.dart';
import 'package:critalarm/design/design.dart';
import 'package:critalarm/design/fold.dart';
import 'package:critalarm/design/screen_clock.dart';
import 'package:critalarm/design/size_class.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_buy_block.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_buy_cubit.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_buy_rules.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_close_cross.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_cue_rules.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_frame_geometry.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_intro.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_layout_scope.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_tone.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

export 'package:critalarm/core/ui_sound/paywall_cues.dart'
    show PaywallEntranceCue;
export 'package:critalarm/design/screen_clock.dart';
export 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_buy_block.dart';
export 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_close_cross.dart';
export 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_cue_score.dart';
export 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_frame_geometry.dart';
export 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_layout_scope.dart';
export 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_measure.dart';
export 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_one_benefit.dart';
export 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_tone.dart';

/// Draws a layout's own part in the room the frame has left.
typedef PaywallLayoutContentBuilder =
    Widget Function(BuildContext context, PaywallLayoutScope scope);

/// The text scale a layout's own part stops growing at. A one screen
/// composition cannot hold text of any size. The buy block stops sooner,
/// at `paywallBuyMaxTextScale`, and takes the height it needs: the layout
/// gets what is left.
const double paywallLayoutMaxTextScale = 1.5;

/// A handle on the frame for a layout that also draws outside it: a sheet
/// with a scrim to tap, a picture behind that needs the buy block's height.
///
/// Make one in your `State`, hand it to `PaywallFrame` or `PaywallFrameBody`
/// as `controller`, and dispose it. A layout that draws only in the
/// builder needs none: its scope has `close` and `size`.
class PaywallFrameController {
  _PaywallFrameBodyState? _body;
  final ValueNotifier<double?> _buyBlockHeight = ValueNotifier<double?>(null);

  /// The buy block's height in points, as it was last laid out. Null until
  /// the first frame is laid out. It follows the buy state, the text size
  /// and the width, and tells its listeners when it changes.
  ValueListenable<double?> get buyBlockHeight => _buyBlockHeight;

  /// The colour of the close cross, for a layout whose ground changes under
  /// it (the reel's scenes). Null is the frame's tone. The cross stays the
  /// bare cross every paywall draws: only its colour changes.
  final ValueNotifier<Color?> closeInk = ValueNotifier<Color?>(null);

  /// Closes the paywall, as a tap on the cross does: the close cue plays
  /// once and the route goes. Nothing happens while no frame holds this.
  void close() => _body?._close();

  /// Closes the paywall as a tap outside a sheet does. It looks and sounds
  /// like [close], and answers nothing when the paywall is an ask.
  void dismiss() => _body?._close(isCross: false);

  void dispose() {
    _buyBlockHeight.dispose();
    closeInk.dispose();
  }
}

/// The one-screen scaffold of every paywall layout. It never scrolls.
///
/// It paints the tone, keeps the safe areas, puts the close cross on screen
/// from the first frame and pins the buy block at the bottom. The layout
/// draws in what is left, through [builder].
class PaywallFrame extends StatelessWidget {
  const PaywallFrame({
    required this.builder,
    this.tone = PaywallTone.canvas,
    this.closeOnLeft = true,
    this.buyBlockVisible = true,
    this.entranceCue = PaywallEntranceCue.open,
    this.restAt = 0,
    this.buyStyle,
    this.backdrop,
    this.controller,
    this.splits = false,
    super.key,
  });

  final PaywallLayoutContentBuilder builder;

  /// True when the layout can draw its stage and its offer apart. On a
  /// wide window or a half-open foldable the frame then hands the layout a
  /// `PaywallLayoutScope.split`, with the buy block, and the layout places
  /// both parts (see `paywallSplitFor`). False, and everywhere else, the
  /// paywall is one column: the window on a phone, [paywallColumnMaxWidth]
  /// centred from the medium size class up.
  final bool splits;

  /// For a layout that needs the frame from outside its builder.
  final PaywallFrameController? controller;

  /// The background, and with it the colour of the close cross and of the
  /// buy block's text.
  final PaywallTone tone;
  final bool closeOnLeft;

  /// False hides the buy block, for an entrance that plays first. The block
  /// keeps its room, so the layout does not move when it comes in, and the
  /// close cross stays.
  final bool buyBlockVisible;

  /// The cue played once when the layout appears.
  final PaywallEntranceCue entranceCue;

  /// The second the scope's clock rests on when nothing may move.
  final double restAt;

  /// How the buy block is drawn. Null takes the defaults for [tone].
  final PaywallBuyBlockStyle? buyStyle;

  /// Drawn edge to edge behind everything, under the status bar and the
  /// buy block. For a layout whose background is more than one tone.
  final Widget? backdrop;

  /// Whether the phone under [context] is compact. For a choice the frame
  /// needs before its builder runs, such as the picker style.
  static bool isCompactOf(BuildContext context) =>
      MediaQuery.sizeOf(context).height <= PaywallLayoutScope.compactHeight;

  @override
  Widget build(BuildContext context) {
    // An intro over this layout keeps its own cross in the same corner.
    PaywallIntroPlay.maybeOf(context)?.handle.closeOnLeft = closeOnLeft;
    final background = PaywallToneColors.of(context, tone).background;
    final isDarkBackground =
        ThemeData.estimateBrightnessForColor(background) == Brightness.dark;
    // A thumbnail draws the phone layout whatever the window is. A
    // layout that does not split still splits on a half-open foldable:
    // the frame puts the layout's part in one pane and the buy block in
    // the other, so nothing that reads crosses the fold.
    final fold = PaywallMuted.of(context) ? AppFold.none : AppFold.of(context);
    final split = paywallFrameSplitFor(
      window: MediaQuery.sizeOf(context),
      size: AppSize.of(context),
      fold: fold,
      splits: splits,
      direction: Directionality.of(context),
    );
    final body = PaywallFrameBody(
      builder: builder,
      tone: tone,
      closeOnLeft: closeOnLeft,
      buyBlockVisible: buyBlockVisible,
      entranceCue: entranceCue,
      restAt: restAt,
      buyStyle: buyStyle,
      controller: controller,
      split: split,
      layoutPlacesParts: splits,
      columnMaxHeight: splits ? paywallColumnMaxHeight : null,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: isDarkBackground
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: background,
        resizeToAvoidBottomInset: false,
        // A split body fills the window and keeps the safe areas in each
        // of its parts.
        body: Stack(
          fit: StackFit.expand,
          children: [
            ?backdrop,
            if (split != null) body else PaywallSafeArea(child: body),
          ],
        ),
      ),
    );
  }
}

/// The safe areas the frame keeps around a paywall's content. A split
/// layout puts each of its parts in one, inside the part's own MediaQuery.
class PaywallSafeArea extends StatelessWidget {
  const PaywallSafeArea({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => SafeArea(
    // The links row ends in blank tap area, so it may reach a little into
    // the home indicator's inset.
    bottom: false,
    minimum: EdgeInsets.only(
      bottom: math.max(
        0,
        MediaQuery.viewPaddingOf(context).bottom - Spacing.s3,
      ),
    ),
    child: child,
  );
}

/// The frame's content without the full screen: the layout's part, the
/// close cross and the buy block. A sheet-style layout puts this inside its
/// own sheet, with a bounded height.
class PaywallFrameBody extends StatefulWidget {
  const PaywallFrameBody({
    required this.builder,
    this.tone = PaywallTone.canvas,
    this.closeOnLeft = true,
    this.buyBlockVisible = true,
    this.entranceCue = PaywallEntranceCue.open,
    this.restAt = 0,
    this.buyStyle,
    this.controller,
    this.split,
    this.layoutPlacesParts = true,
    this.columnMaxHeight,
    super.key,
  });

  /// Whether the layout places the parts of a [split] itself (it reads
  /// `PaywallLayoutScope.split`). False, the frame does: the layout's part
  /// fills the stage box as it would a phone of that size, and the buy
  /// block stands centred in the offer box.
  final bool layoutPlacesParts;

  /// The tallest the one column grows from the medium size class up, for a
  /// layout whose words and plans belong together: past it the column
  /// centres in the height. Null keeps the whole height, with the buy block
  /// at the foot.
  final double? columnMaxHeight;

  final PaywallLayoutContentBuilder builder;

  /// Where the stage and the offer go, in the body's own box, which then
  /// fills the window. Null is the one column. See `PaywallFrame.splits`.
  final PaywallSplit? split;
  final PaywallTone tone;
  final bool closeOnLeft;
  final bool buyBlockVisible;
  final PaywallEntranceCue entranceCue;
  final double restAt;
  final PaywallBuyBlockStyle? buyStyle;
  final PaywallFrameController? controller;

  @override
  State<PaywallFrameBody> createState() => _PaywallFrameBodyState();
}

class _PaywallFrameBodyState extends PaywallClockState<PaywallFrameBody> {
  late final _FrameClock _clock = _FrameClock(
    read: () => t,
    readIsStill: () => isStill,
    onRestart: restart,
  );
  late final PaywallCues _cues;
  late final PaywallBuyCubit _buy;
  final _offerScroll = ScrollController(keepScrollOffset: false);

  /// True once the close cue played, so leaving plays it once.
  bool _saidClose = false;

  /// True in a thumbnail: no cue is played.
  bool _isMuted = false;

  @override
  double get restAt => widget.restAt;

  // The frame does not redraw on a tick. Only what listens to the clock
  // does.
  @override
  void onTick() => _clock.tell();

  @override
  void initState() {
    super.initState();
    _cues = getIt<PaywallCues>();
    _buy = context.read<PaywallBuyCubit>();
    widget.controller?._body = this;
    _isMuted = PaywallMuted.of(context);
    // An intro plays its own cue, and that is the entrance's sound.
    final play = PaywallIntroPlay.peek(context);
    final followsIntro = play != null && play.intro != PaywallIntroId.none;
    if (!_isMuted && !followsIntro) {
      playPaywallEntranceCue(_cues, widget.entranceCue);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Stillness may have changed, and with it what the clock reads. So may
    // an intro have let the clock go. A layout that listens from outside
    // this body cannot be told while a build is under way.
    if (!_clock.isHeard) return;
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase != SchedulerPhase.persistentCallbacks) return _clock.tell();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _clock.tell();
    });
  }

  @override
  void didUpdateWidget(PaywallFrameBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    if (oldWidget.controller?._body == this) oldWidget.controller?._body = null;
    widget.controller?._body = this;
  }

  void _sayClose() {
    if (_saidClose) return;
    _saidClose = true;
    final says = paywallSaysClose(
      status: _buy.state.status,
      isMuted: _isMuted,
    );
    if (says) _cues.close();
  }

  void _close({bool isCross = true}) {
    if (!mounted) return;
    _sayClose();
    if (context.canPop()) {
      final isAsk = PaywallRouteInfo.maybeOf(context)?.ask != null;
      context.pop(
        isAsk && isCross ? paywallAskCrossAnswer(_buy.state.status) : null,
      );
    } else {
      context.go('/');
    }
  }

  void _reportBuyBlockHeight(double height) {
    if (mounted) widget.controller?._buyBlockHeight.value = height;
  }

  @override
  void dispose() {
    // A route taken away without a pop, such as a jump to another screen.
    _sayClose();
    if (widget.controller?._body == this) widget.controller?._body = null;
    _offerScroll.dispose();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tone = PaywallToneColors.of(context, widget.tone);
    final offer = PaywallOffer.of(context);
    final isCompact = PaywallFrame.isCompactOf(context);
    final intro =
        PaywallIntroPlay.maybeOf(context)?.intro ?? PaywallIntroId.none;

    return PopScope<Object?>(
      // Back and a swipe leave without the cross. The cue plays as the
      // route starts to go, so it is heard with the leaving and not after.
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _sayClose();
      },
      child: _buildBody(context, tone, offer, isCompact, intro),
    );
  }

  Widget _buildBody(
    BuildContext context,
    PaywallToneColors tone,
    PaywallOffer offer,
    bool isCompact,
    PaywallIntroId intro,
  ) {
    final split = widget.split;
    final style = widget.buyStyle ?? PaywallBuyBlockStyle(tone: widget.tone);
    final buyBlock = _HeightReport(
      onHeight: _reportBuyBlockHeight,
      child: _Reveal(
        isVisible: widget.buyBlockVisible,
        child: PaywallBuyBlock(
          style: split != null && paywallSplitStacksPlans(split)
              ? style.copyWith(pickerStyle: PaywallPlanPickerStyle.rows)
              : style,
        ),
      ),
    );
    final offerView = BlocListener<PaywallBuyCubit, PaywallBuyState>(
      listenWhen: (before, after) =>
          after.messageKey != null && before.messageKey != after.messageKey,
      listener: (_, _) {
        // Restore can be at the bottom of a short sheet or foldable pane.
        if (_offerScroll.hasClients) _offerScroll.jumpTo(0);
      },
      child: SingleChildScrollView(
        controller: _offerScroll,
        child: buyBlock,
      ),
    );
    Widget layout(PaywallSplitScope? splitScope) => LayoutBuilder(
      builder: (context, constraints) {
        final scope = PaywallLayoutScope(
          product: offer.product,
          benefits: offer.benefits,
          size: constraints.biggest,
          // In a pane, the pane's height says whether it is compact.
          isCompact: splitScope == null && split != null
              ? PaywallFrame.isCompactOf(context)
              : isCompact,
          source: offer.source,
          clock: _clock,
          closeOnLeft: widget.closeOnLeft,
          close: _close,
          intro: intro,
          lead: offer.lead,
          split: splitScope,
        );
        return PaywallLayoutScopeProvider(
          scope: scope,
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: paywallLayoutMaxTextScale,
            child: Builder(
              builder: (context) => widget.builder(context, scope),
            ),
          ),
        );
      },
    );

    // The cross stays in the top corner of the window, over the layout, so
    // it is there from the first frame whatever the layout is doing. A
    // split body fills the window, so it keeps the safe area itself.
    final inset = split == null
        ? EdgeInsets.zero
        : MediaQuery.paddingOf(context);
    final cross = Positioned(
      top: inset.top,
      left: widget.closeOnLeft
          ? PaywallCloseCross.edgeInset + inset.left
          : null,
      right: widget.closeOnLeft
          ? null
          : PaywallCloseCross.edgeInset + inset.right,
      child: ValueListenableBuilder<Color?>(
        valueListenable:
            widget.controller?.closeInk ??
            const AlwaysStoppedAnimation<Color?>(null),
        builder: (context, ink, _) =>
            PaywallCloseCross(color: ink ?? tone.ink, onPressed: _close),
      ),
    );

    if (split != null && !widget.layoutPlacesParts) {
      final window = MediaQuery.of(context);
      return Stack(
        clipBehavior: Clip.none,
        children: [
          AppFoldPane(
            rect: split.stage,
            window: window,
            child: PaywallSafeArea(child: layout(null)),
          ),
          AppFoldPane(
            rect: split.offer,
            window: window,
            child: PaywallSafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  top: split.kind == PaywallSplitKind.book ? kMinTapTarget : 0,
                ),
                child: Center(child: offerView),
              ),
            ),
          ),
          cross,
        ],
      );
    }

    if (split != null) {
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: layout(
              PaywallSplitScope(geometry: split, buyBlock: offerView),
            ),
          ),
          cross,
        ],
      );
    }

    // One column: the window on a phone, centred and capped from the
    // medium size class up, so the plans and the button never stretch.
    double columnHeight(BoxConstraints constraints) =>
        widget.columnMaxHeight == null
        ? constraints.maxHeight
        : math.min(
            widget.columnMaxHeight!,
            paywallColumnHeightFor(
              width: constraints.maxWidth,
              height: constraints.maxHeight,
            ),
          );

    return LayoutBuilder(
      builder: (context, constraints) => Stack(
        clipBehavior: Clip.none,
        children: [
          Align(
            alignment: widget.columnMaxHeight == null
                ? Alignment.topCenter
                : Alignment.center,
            child: SizedBox(
              width: paywallColumnWidthFor(constraints.maxWidth),
              height: columnHeight(constraints),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: layout(null)),
                  _capped(
                    paywallBuyBlockMaxWidthFor(
                      width: constraints.maxWidth,
                      padding: style.horizontalPadding,
                    ),
                    // Keep Close clear when a failure adds a report or
                    // the sheet has little height in landscape.
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: math.max(
                          0,
                          columnHeight(constraints) - kMinTapTarget,
                        ),
                      ),
                      child: offerView,
                    ),
                  ),
                ],
              ),
            ),
          ),
          cross,
        ],
      ),
    );
  }
}

/// [child] centred and at most [maxWidth] wide. Null is [child] as it is.
Widget _capped(double? maxWidth, Widget child) => maxWidth == null
    ? child
    : Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: child,
        ),
      );

/// Brings the buy block in. It always takes its room, so nothing above it
/// moves. Under reduce motion it is simply there.
class _Reveal extends StatelessWidget {
  const _Reveal({required this.isVisible, required this.child});

  final bool isVisible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final duration = context.motion(AppDurations.slow);

    return IgnorePointer(
      ignoring: !isVisible,
      child: ExcludeSemantics(
        excluding: !isVisible,
        child: AnimatedSlide(
          offset: isVisible ? Offset.zero : const Offset(0, 0.2),
          duration: duration,
          curve: AppCurves.easeOut,
          child: AnimatedOpacity(
            opacity: isVisible ? 1 : 0,
            duration: duration,
            curve: AppCurves.easeOut,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Tells [onHeight] the height its child was laid out at, after the frame
/// in which that height changed.
class _HeightReport extends SingleChildRenderObjectWidget {
  const _HeightReport({required this.onHeight, required super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderHeightReport(onHeight);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderHeightReport renderObject,
  ) => renderObject.onHeight = onHeight;
}

class _RenderHeightReport extends RenderProxyBox {
  _RenderHeightReport(this.onHeight);

  ValueChanged<double> onHeight;
  double? _told;

  @override
  void performLayout() {
    super.performLayout();
    final height = size.height;
    if (height == _told) return;
    _told = height;
    // A listener may rebuild, which a layout pass does not allow.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached && _told == height) onHeight(height);
    });
  }
}

class _FrameClock extends ChangeNotifier implements PaywallClock {
  _FrameClock({
    required this.read,
    required this.readIsStill,
    required this.onRestart,
  });

  final double Function() read;
  final bool Function() readIsStill;
  final VoidCallback onRestart;

  @override
  double get value => read();

  @override
  bool get isStill => readIsStill();

  @override
  void restart() => onRestart();

  /// Whether anything listens yet.
  bool get isHeard => hasListeners;

  void tell() => notifyListeners();
}
