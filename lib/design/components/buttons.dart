import 'package:critalarm/design/components/glyphs.dart';
import 'package:critalarm/design/components/highlight_card.dart';
import 'package:critalarm/design/components/tap_target.dart';
import 'package:critalarm/design/motion.dart';
import 'package:critalarm/design/tokens/colors.dart';
import 'package:critalarm/design/tokens/curves.dart';
import 'package:critalarm/design/tokens/durations.dart';
import 'package:critalarm/design/tokens/radii.dart';
import 'package:critalarm/design/tokens/shadows.dart';
import 'package:critalarm/design/tokens/typography.dart';
import 'package:critalarm/gen/locale_keys.g.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

/// Button variants defined by the Crit Alarm Design System.
enum AppButtonVariant {
  /// Cobalt fill (#2A3BD8), white text. The primary CTA on every screen.
  primary,

  /// Ink background (#1A140F), canvas/yellow text.
  ink,

  /// Transparent background with 2px stroke. Secondary actions.
  ghost,

  /// A soft wash of the surface colour over the canvas with no stroke, and
  /// the canvas text colour. A quiet action on a coloured canvas: still a
  /// pill with a full tap target, lighter than ghost.
  ///
  /// The wash lightens a light canvas, so the label keeps its contrast: ink
  /// on the washed critical red is 6.5:1, against 5.1:1 on the red itself.
  /// A tint of the ink would darken it and drop the label to 4.2:1.
  tinted,

  /// Paper white/cream surface with ink text and subtle shadow.
  paper,

  /// Dark panel background (#1A140F) with onPanel text (#F7F1EA).
  crit,

  /// Transparent background with critical red text. Destructive text action.
  dangerText,

  /// Critical red fill with white text. Destructive primary action.
  destructive,

  /// Cream fill (#F3EBDD) with ink text in both themes. The primary action on
  /// the acknowledged canvas, where cobalt would vanish into navy.
  cream,
}

const _cream = Color(0xFFF3EBDD);
const _creamHover = Color(0xFFE9DFCB);
const _creamInk = Color(0xFF1A140F);

/// Button sizes defined by the Crit Alarm Design System.
enum AppButtonSize {
  /// Compact 36px height, 14px text. The tap area is still 48 high: the
  /// button sits in the middle of a transparent 48 box.
  sm,

  /// Standard 48px height, 16px text.
  md,

  /// Large hero / alarm action 60px height, 19px text.
  lg,

  /// The answer in the alarm's bottom bar: 56px height, 18px text.
  alarm,

  /// A quiet button beside another in the alarm's bottom bar: 48px height,
  /// 15px text, and less room at the sides so two fit in one row.
  alarmQuiet,
}

/// Snappy, tactile button adhering to the Crit Alarm design specifications.
class AppButton extends StatefulWidget {
  const AppButton({
    required this.label,
    this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.size = AppButtonSize.md,
    this.isLoading = false,
    this.isFullWidth = false,
    this.icon,
    this.trailingIcon,
    this.isFocused = false,
    this.foregroundColor,
    this.onPressDown,
    this.hasTapBox = true,
    this.animatesLabel = false,
    this.showsLabel = true,
    super.key,
  });

  final String label;

  /// False draws a round button that holds only [icon], as wide as it is
  /// tall. [label] is then what a screen reader says for it.
  final bool showsLabel;

  /// True when the label may change while the button stays: the old words
  /// fade out and the new ones fade in, in place. The button itself does not
  /// move or blink.
  final bool animatesLabel;
  final VoidCallback? onPressed;

  /// The room above and below a small button's pill that its tap box adds.
  /// The same at every text size, so a parent gives up the same 6 above and
  /// below whatever the pill's height: at the default size the pill is 36 and
  /// the box is 48, and at a larger one the box is the pill and 12.
  static const double smallTapRoom = 6;

  /// Whether a small button sits in a transparent 48 tap box. False for a
  /// caller that gives the pill its own room, such as `SetupTapRoom`, or that
  /// cannot spare the room without moving what is around it. The pill is the
  /// same either way.
  final bool hasTapBox;

  /// Called as a finger goes down on an enabled button, before the tap is
  /// known to be one. For feedback on the press, such as a sound. It is
  /// never an action: a press that slides off still called it.
  final VoidCallback? onPressDown;
  final AppButtonVariant variant;
  final AppButtonSize size;
  final bool isLoading;
  final bool isFullWidth;
  final Widget? icon;
  final Widget? trailingIcon;
  final bool isFocused;

  /// Overrides the variant's computed foreground colour, and the ghost
  /// variant's border with it. Lets a ghost button sit on the dark panel.
  final Color? foregroundColor;

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton> {
  bool _isHovered = false;
  bool _isActive = false;

  /// Counts the label changes, so words that come back while their last run
  /// is still fading out are a new child of the switcher, not a duplicate.
  int _labelRun = 0;

  @override
  void didUpdateWidget(AppButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.label != widget.label) _labelRun++;
  }

  bool get _isEnabled => widget.onPressed != null && !widget.isLoading;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    // Dimensions based on size
    final (height, horizontalPadding, fontSize) = switch (widget.size) {
      AppButtonSize.sm => (36.0, 14.0, 14.0),
      AppButtonSize.md => (48.0, 22.0, 16.0),
      AppButtonSize.lg => (60.0, 30.0, 19.0),
      AppButtonSize.alarm => (56.0, 24.0, 18.0),
      AppButtonSize.alarmQuiet => (48.0, 10.0, 15.0),
    };
    final isRound = !widget.showsLabel && widget.icon != null;

    // Colors based on variant and hover state
    Color bg;
    Color fg;
    var border = BorderSide.none;
    var shadows = <BoxShadow>[];

    switch (widget.variant) {
      case AppButtonVariant.primary:
        bg = _isHovered ? colors.highlightHover : colors.highlight;
        fg = colors.onHighlight;
        shadows = AppShadows.lightSm;
      case AppButtonVariant.ink:
        bg = _isHovered ? colors.inkHover : colors.ink;
        fg = colors.canvas;
      case AppButtonVariant.ghost:
        bg = _isHovered ? colors.canvasGhost : Colors.transparent;
        fg = colors.onCanvas;
        border = BorderSide(color: fg, width: 2);
      case AppButtonVariant.tinted:
        // Pressed or hovered, the wash deepens: there is no stroke to react.
        final cardFill = AppHighlightSurface.maybeOf(context);
        final onLightCard =
            cardFill != null &&
            ThemeData.estimateBrightnessForColor(cardFill) == Brightness.light;
        // A white wash cannot be seen on a light card (the cream one), so
        // there the wash is ink and the pill keeps its shape.
        bg = onLightCard
            ? colors.ink.withValues(
                alpha: _isHovered || _isActive ? 0.16 : 0.10,
              )
            : colors.surface.withValues(
                alpha: _isHovered || _isActive ? 0.36 : 0.22,
              );
        fg = colors.onCanvas;
      case AppButtonVariant.paper:
        bg = _isHovered ? colors.cream : colors.surface;
        fg = colors.ink;
        shadows = AppShadows.lightSm;
      case AppButtonVariant.crit:
        bg = colors.panel;
        fg = colors.onPanel;
        shadows = AppShadows.lightSm;
      case AppButtonVariant.dangerText:
        bg = _isHovered ? colors.canvasGhost : Colors.transparent;
        fg = colors.critText;
      case AppButtonVariant.destructive:
        bg = _isHovered ? colors.critAlt : colors.crit;
        // Ink on the critical red, not white: red is reserved for critical,
        // and the destructive button is the one other place it appears.
        fg = colors.inkFixed;
        shadows = AppShadows.lightSm;
      case AppButtonVariant.cream:
        bg = _isHovered ? _creamHover : _cream;
        fg = _creamInk;
        shadows = AppShadows.lightSm;
    }

    // An off button keeps flat colours of its own. It used to be wrapped in an
    // Opacity, which made a filled button see-through, so whatever sat behind
    // it showed through the fill.
    if (!_isEnabled) {
      switch (widget.variant) {
        case AppButtonVariant.primary:
        case AppButtonVariant.ink:
        case AppButtonVariant.paper:
        case AppButtonVariant.crit:
          bg = colors.ash;
          fg = colors.ink2;
          shadows = const <BoxShadow>[];
        case AppButtonVariant.ghost:
          // A ghost button has no fill to see through, so it only needs a
          // quieter label and stroke.
          fg = colors.ink3;
          border = BorderSide(color: fg, width: 2);
        case AppButtonVariant.dangerText:
          fg = colors.ink3;
        case AppButtonVariant.tinted:
          // The tint stays, so it is still a shape. Only the label quiets.
          fg = colors.ink3;
        case AppButtonVariant.cream:
        case AppButtonVariant.destructive:
          bg = colors.ash;
          fg = colors.ink2;
          shadows = const <BoxShadow>[];
      }
    }

    if (widget.foregroundColor != null) {
      fg = widget.foregroundColor!;
      if (widget.variant == AppButtonVariant.ghost) {
        border = BorderSide(color: fg, width: 2);
      }
    }

    // Scale / translation transforms for tactile interaction
    final scale = _isActive ? 0.97 : 1.0;
    final translateY = (_isHovered && !_isActive && _isEnabled) ? -1.0 : 0.0;

    // Focus ring if focused
    final decoration = BoxDecoration(
      color: bg,
      borderRadius: Radii.fullAll,
      border: border == BorderSide.none ? null : Border.fromBorderSide(border),
      boxShadow: widget.isFocused
          ? [
              BoxShadow(
                color: colors.focusGap,
                spreadRadius: 3,
              ),
              BoxShadow(
                color: colors.focus,
                spreadRadius: 6,
              ),
              ...shadows,
            ]
          : shadows,
    );

    final textStyle = TextStyle(
      fontFamily: AppTypography.fontDisplay,
      fontFamilyFallback: AppTypography.fontDisplayFallbacks,
      fontWeight: FontWeight.w700,
      fontSize: fontSize,
      letterSpacing: -0.01 * fontSize,
      color: fg,
      height: 1,
    );

    var content = isRound
        ? IconTheme.merge(
            data: IconThemeData(color: fg),
            child: widget.icon!,
          )
        : Row(
            mainAxisSize: widget.isFullWidth
                ? MainAxisSize.max
                : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (widget.icon != null) ...[
                widget.icon!,
                const SizedBox(width: 8),
              ],
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: widget.animatesLabel
                      ? AnimatedSwitcher(
                          duration: context.motion(AppDurations.base),
                          // The old words go first and the new ones come
                          // in once they are gone, so the two never
                          // overprint.
                          switchInCurve: const Interval(
                            0.25,
                            1,
                            curve: AppCurves.easeOut,
                          ),
                          switchOutCurve: Interval(
                            0.5,
                            1,
                            curve: AppCurves.easeOut.flipped,
                          ),
                          child: Text(
                            widget.label,
                            key: ValueKey(_labelRun),
                            style: textStyle,
                            maxLines: 1,
                          ),
                        )
                      : Text(
                          widget.label,
                          style: textStyle,
                          maxLines: 1,
                        ),
                ),
              ),
              if (widget.trailingIcon != null) ...[
                const SizedBox(width: 8),
                widget.trailingIcon!,
              ],
            ],
          );

    if (widget.isLoading) {
      content = Stack(
        alignment: Alignment.center,
        children: [
          Opacity(opacity: 0, child: content),
          SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              valueColor: AlwaysStoppedAnimation<Color>(fg),
            ),
          ),
        ],
      );
    }

    final pressDuration = context.motion(AppDurations.quick);

    final buttonCore = AnimatedSlide(
      duration: pressDuration,
      curve: AppCurves.easeSpring,
      offset: Offset(0, translateY / height),
      child: AnimatedScale(
        duration: pressDuration,
        curve: AppCurves.easeSpring,
        scale: scale,
        // easeOut, not easeSpring: the spring overshoots past 1, and a shadow
        // animating to none then gets a negative blur, which Flutter rejects.
        child: AnimatedContainer(
          duration: pressDuration,
          curve: AppCurves.easeOut,
          constraints: isRound
              ? BoxConstraints.tight(Size.square(height))
              : BoxConstraints(minHeight: height),
          padding: isRound
              ? EdgeInsets.zero
              : EdgeInsets.symmetric(
                  horizontal: horizontalPadding,
                  vertical: 8,
                ),
          decoration: decoration,
          alignment: Alignment.center,
          child: content,
        ),
      ),
    );

    final isSmall = widget.size == AppButtonSize.sm && widget.hasTapBox;
    final sized = widget.isFullWidth && !isRound
        ? SizedBox(width: double.infinity, child: buttonCore)
        : buttonCore;

    // Without this a screen reader reads the label as plain text: it never
    // says "button", never says the button is off, and never mentions that
    // the button is busy.
    return Semantics(
      button: true,
      enabled: _isEnabled,
      label: widget.label,
      value: widget.isLoading ? LocaleKeys.common_loading.tr() : null,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: _isEnabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onEnter: (_) {
          if (_isEnabled) setState(() => _isHovered = true);
        },
        onExit: (_) {
          if (_isEnabled) setState(() => _isHovered = false);
        },
        child: GestureDetector(
          // The small size is 36 high, drawn. Its tap area is a 48 box around
          // the same pill, so the empty room takes the tap too.
          behavior: isSmall ? HitTestBehavior.opaque : null,
          onTapDown: (_) {
            if (!_isEnabled) return;
            widget.onPressDown?.call();
            setState(() => _isActive = true);
          },
          onTapUp: (_) {
            if (_isEnabled) setState(() => _isActive = false);
          },
          onTapCancel: () {
            if (_isEnabled) setState(() => _isActive = false);
          },
          onTap: _isEnabled ? widget.onPressed : null,
          child: isSmall
              ? AppTapTarget(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppButton.smallTapRoom,
                    ),
                    child: sized,
                  ),
                )
              : sized,
        ),
      ),
    );
  }
}

/// Circular icon button (40x40) matching index.html .phone .bar .ib.
///
/// The circle is [size] across, drawn. The tap area is a 48 square around it,
/// so the button takes up 48 in a row. [tapRoom] is the part of that on each
/// side of the circle: a bar that holds this button takes it out of its own
/// padding, so the circle stays where it was.
class AppIconButton extends StatefulWidget {
  const AppIconButton({
    required this.glyph,
    this.onPressed,
    this.ariaLabel,
    this.size = 40.0,
    this.glyphSize = 18.0,
    this.color,
    super.key,
  });

  final GlyphType glyph;
  final VoidCallback? onPressed;
  final String? ariaLabel;
  final double size;
  final double glyphSize;
  final Color? color;

  /// The room the tap area adds on each side of a circle [size] across, or 0
  /// when the circle is already 48.
  static double tapRoom(double size) =>
      size >= kMinTapTarget ? 0 : (kMinTapTarget - size) / 2;

  @override
  State<AppIconButton> createState() => _AppIconButtonState();
}

class _AppIconButtonState extends State<AppIconButton> {
  bool _isHovered = false;
  bool _isActive = false;

  bool get _isEnabled => widget.onPressed != null;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    // An off icon button has no fill to see through, so a quieter glyph and
    // stroke stand in for the Opacity this used to be wrapped in.
    final fg = widget.color ?? (_isEnabled ? colors.onCanvas : colors.ink3);

    final bg = _isActive
        ? colors.canvasGhostStrong
        : (_isHovered ? colors.canvasGhost : Colors.transparent);

    final scale = _isActive ? 0.95 : 1.0;

    final duration = context.motion(AppDurations.quick);

    Widget button = AnimatedScale(
      duration: duration,
      curve: AppCurves.easeSpring,
      scale: scale,
      child: AnimatedContainer(
        duration: duration,
        curve: AppCurves.easeSpring,
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: bg,
          border: Border.all(color: fg, width: 2),
        ),
        alignment: Alignment.center,
        child: AppGlyph(
          widget.glyph,
          size: widget.glyphSize,
          color: fg,
        ),
      ),
    );

    button = AppTapTarget(child: button);

    if (widget.ariaLabel != null) {
      button = Semantics(
        label: widget.ariaLabel,
        button: true,
        enabled: _isEnabled,
        child: button,
      );
    }

    return MouseRegion(
      cursor: _isEnabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) {
        if (_isEnabled) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (_isEnabled) setState(() => _isHovered = false);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) {
          if (_isEnabled) setState(() => _isActive = true);
        },
        onTapUp: (_) {
          if (_isEnabled) setState(() => _isActive = false);
        },
        onTapCancel: () {
          if (_isEnabled) setState(() => _isActive = false);
        },
        onTap: _isEnabled ? widget.onPressed : null,
        child: button,
      ),
    );
  }
}
