import 'package:flutter/widgets.dart';

/// How much room the display gives a screen.
///
/// Every screen picks its layout from this and nothing else. The steps match
/// the layout proposal: a phone is compact, an iPad mini upright is medium,
/// an iPad on its side is expanded.
enum AppSizeClass {
  /// One column, edge to edge, tab bar along the bottom.
  compact,

  /// One column capped at [AppSize.contentMaxWidth] and centred.
  medium,

  /// Two panes, list beside detail, tab bar stood up as a rail. A desktop
  /// window is expanded too: past [AppSize.frameMaxWidth] the frame stops
  /// growing and centres instead.
  expanded,
}

/// Where the tab bar sits.
enum AppNavPlacement {
  /// The floating pill along the bottom edge.
  bottom,

  /// Stood up as a rail down the left edge.
  left,

  /// Stood up as a rail down the right edge.
  right,
}

/// Tells [AppSize] whether the app is running on an iPhone, which is the one
/// thing about the device its width and height cannot answer: an unfolded
/// iPhone Fold and an iPad mini are about the same size. Placed once above the
/// router, so every screen reads the same answer.
///
/// A device that is rendered as an iPhone Duo (a developer switch on an
/// Android foldable) answers as an iPhone here, so its layout is the iPhone
/// Duo layout. That is a layout answer only: what the platform can do is
/// asked of `PlatformCapabilities`.
class AppDeviceScope extends InheritedWidget {
  const AppDeviceScope({
    required this.isIphone,
    required super.child,
    super.key,
  });

  final bool isIphone;

  static bool isIphoneOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppDeviceScope>()?.isIphone ??
      false;

  @override
  bool updateShouldNotify(AppDeviceScope oldWidget) =>
      oldWidget.isIphone != isIphone;
}

/// What a screen needs to know about the display it is drawn on.
///
/// Read it with `AppSize.of(context)`. The thresholds live here so no screen
/// hardcodes a width of its own.
@immutable
class AppSize {
  const AppSize(this.width, this.height, {this.isIphone = false});

  AppSize.from(Size size, {bool isIphone = false})
    : this(size.width, size.height, isIphone: isIphone);

  AppSize.of(BuildContext context)
    : this.from(
        MediaQuery.sizeOf(context),
        isIphone: AppDeviceScope.isIphoneOf(context),
      );

  /// Below this the display is compact.
  static const double mediumMinWidth = 600;

  /// Two panes need this much width and this much height. A big phone on its
  /// side is wide enough but far too short, so it stays on one column. 840 is
  /// the Material 3 expanded step: the 841 inner screen of a Pixel Fold gets
  /// two panes, an iPad 11 upright (834) stays on one column.
  static const double expandedMinWidth = 840;
  static const double expandedMinHeight = 600;

  /// A folded Razr cover screen and any phone on its side land here.
  static const double shortMaxHeight = 500;

  /// Below this a tall page with a pinned button tightens its spacing: a
  /// foldable's cover screen or a small phone.
  static const double tightMaxHeight = 700;

  /// A Galaxy Fold cover screen lands here.
  static const double narrowMaxWidth = 360;

  /// Both sides under this is a cover screen, such as the Razr cover. A phone
  /// on its side is short but much wider than this, so it is not a cover.
  static const double coverMaxSide = 500;

  /// How wide a single column of content is allowed to get.
  static const double contentMaxWidth = 560;

  /// How wide the content inside an expanded detail pane gets. It centres in
  /// the pane.
  static const double detailMaxWidth = 680;

  /// How wide the rail and both panes get together. Past it the canvas shows
  /// on both sides and the frame centres in the window.
  static const double frameMaxWidth = 1600;

  /// How wide a pinned action (Next, I'm up, Get Cloud) and the quiet buttons
  /// beside or under it get on medium and expanded displays.
  static const double actionMaxWidth = 480;

  /// No iPhone that does not fold has a short side this long, so an iPhone
  /// display past it is an unfolded iPhone Fold. The biggest Pro Max is 440.
  static const double foldMinShortSide = 600;

  final double width;
  final double height;

  /// True on an iPhone. Only used to tell an unfolded iPhone Fold apart from
  /// an iPad, which is about the same size.
  final bool isIphone;

  AppSizeClass get sizeClass {
    if (width >= expandedMinWidth && height >= expandedMinHeight) {
      return AppSizeClass.expanded;
    }
    if (width >= mediumMinWidth) return AppSizeClass.medium;
    return AppSizeClass.compact;
  }

  bool get isCompact => sizeClass == AppSizeClass.compact;
  bool get isMedium => sizeClass == AppSizeClass.medium;
  bool get isExpanded => sizeClass == AppSizeClass.expanded;

  /// A tablet, an unfolded foldable or a desktop window: both sides are at
  /// least [mediumMinWidth]. A phone on its side is wide but not this tall.
  ///
  /// Bars here have no blur and no wash behind them. Ask it of the window
  /// (`appWindowMediaOf`), not of a fold pane, which is phone sized.
  bool get isLarge => width >= mediumMinWidth && height >= mediumMinWidth;

  /// Too short to stand the face above the words.
  bool get isShort => height < shortMaxHeight;

  /// Not tall enough for a roomy page above a pinned button.
  bool get isTight => height < tightMaxHeight;

  /// Too narrow to spell out the tab labels.
  bool get isNarrow => width < narrowMaxWidth;

  /// A small cover screen, short and narrow at once (the Razr cover). The tab
  /// bar goes icons-only and sits closer to the edge, and hero faces shrink
  /// to 72, so the list keeps two rows in view.
  bool get isCover => width < coverMaxSide && height < coverMaxSide;

  /// An iPhone Fold opened up.
  bool get isUnfoldedIphone =>
      isIphone && (width < height ? width : height) >= foldMinShortSide;

  /// Where the tab bar goes. An unfolded iPhone Fold stands it up on the
  /// right. Anything on its side, and anything wide enough for two panes,
  /// stands it up on the left, so a short landscape display keeps its height
  /// for content. Everything else keeps it along the bottom.
  AppNavPlacement get navPlacement {
    if (isUnfoldedIphone) return AppNavPlacement.right;
    if (isExpanded || width > height) return AppNavPlacement.left;
    return AppNavPlacement.bottom;
  }

  /// True when the tab bar is stood up as a rail on either side.
  bool get hasRail => navPlacement != AppNavPlacement.bottom;

  /// Empty space to leave either side so the column sits in the middle.
  double get sideGutter =>
      width <= contentMaxWidth ? 0 : (width - contentMaxWidth) / 2;

  /// Canvas either side of the frame on a window wider than
  /// [frameMaxWidth], 0 otherwise. The rail sits this far in from the window
  /// edge, and two panes sit inside what is left.
  double get frameInset =>
      width <= frameMaxWidth ? 0 : (width - frameMaxWidth) / 2;

  @override
  bool operator ==(Object other) =>
      other is AppSize &&
      other.width == width &&
      other.height == height &&
      other.isIphone == isIphone;

  @override
  int get hashCode => Object.hash(width, height, isIphone);
}
