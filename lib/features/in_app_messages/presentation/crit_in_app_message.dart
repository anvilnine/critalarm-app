import 'package:critalarm/design/components/bottom_sheets.dart';
import 'package:critalarm/design/components/buttons.dart';
import 'package:critalarm/design/components/dialogs.dart';
import 'package:critalarm/design/components/dismiss_cross.dart';
import 'package:critalarm/design/faces/face_state.dart';
import 'package:critalarm/design/faces/face_widget.dart';
import 'package:critalarm/design/motion.dart';
import 'package:critalarm/design/tokens/colors.dart';
import 'package:critalarm/design/tokens/curves.dart';
import 'package:critalarm/design/tokens/durations.dart';
import 'package:critalarm/design/tokens/radii.dart';
import 'package:critalarm/design/tokens/shadows.dart';
import 'package:critalarm/design/tokens/typography.dart';
import 'package:critalarm/gen/locale_keys.g.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:fiam_custom_display/fiam_custom_display.dart';
import 'package:flutter/material.dart';

/// A Firebase In-App Messaging campaign drawn in Crit Alarm's own design.
///
/// Campaign text is shown as the campaign gives it. The colours set in the
/// Firebase console are ignored: every layout takes the design system's
/// colours, so a campaign reads the same in both themes and keeps its
/// contrast.
///
/// Card and modal campaigns are a dialog card, with the campaign image on
/// top or Crit's face when there is none. A card or modal whose campaign
/// custom data has `layout: sheet` is a bottom sheet instead. A banner is a
/// dark card at the top of the screen. An image-only campaign is the image
/// with a close cross.
/// A campaign that cannot be drawn reports a display error, which closes it.
class CritInAppMessage extends StatelessWidget {
  const CritInAppMessage({
    required this.message,
    required this.controller,
    super.key,
  });

  /// For `FiamCustomDisplay.initialize(builder: ...)`.
  static Widget builder(
    BuildContext context,
    FiamMessage message,
    FiamMessageController controller,
  ) => CritInAppMessage(message: message, controller: controller);

  /// The campaign custom data key that picks another layout.
  static const layoutKey = 'layout';

  /// [layoutKey] value for a card or modal drawn as a bottom sheet.
  static const sheetLayout = 'sheet';

  final FiamMessage message;
  final FiamMessageController controller;

  @override
  Widget build(BuildContext context) {
    final imageUrl = message.imageUrl;
    return switch (message.type) {
      FiamMessageType.banner => _BannerMessage(message, controller),
      FiamMessageType.card || FiamMessageType.modal
          when message.data[layoutKey] == sheetLayout =>
        _SheetMessage(message, controller),
      FiamMessageType.card ||
      FiamMessageType.modal => _CardMessage(message, controller),
      FiamMessageType.imageOnly when imageUrl != null => _ImageMessage(
        imageUrl,
        controller,
      ),
      FiamMessageType.imageOnly ||
      FiamMessageType.unsupported => _Failed(controller),
    };
  }
}

/// Reports a display error after the first frame, which closes the message.
class _Failed extends StatefulWidget {
  const _Failed(this.controller);

  final FiamMessageController controller;

  @override
  State<_Failed> createState() => _FailedState();
}

class _FailedState extends State<_Failed> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => widget.controller.fail(FiamDisplayError.render),
    );
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// The campaign image. A load that fails reports the error, which closes the
/// message. While it loads, a quiet tint holds its place.
class _CampaignImage extends StatelessWidget {
  const _CampaignImage(
    this.url,
    this.controller, {
    this.fit = BoxFit.cover,
  });

  final String url;
  final FiamMessageController controller;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Image.network(
      url,
      fit: fit,
      // Square while it loads: an image-only campaign has no box of its own
      // until the image's size is known. A box that sets its own size wins.
      loadingBuilder: (context, child, progress) => progress == null
          ? child
          : AspectRatio(
              aspectRatio: 1,
              child: ColoredBox(color: colors.canvasGhost),
            ),
      errorBuilder: (context, error, stack) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => controller.fail(FiamDisplayError.imageFetch),
        );
        return const SizedBox.shrink();
      },
    );
  }
}

/// The close cross on a round surface, so it reads over a picture.
class _CrossOnImage extends StatelessWidget {
  const _CrossOnImage(this.controller);

  final FiamMessageController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.all(6),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface,
          shape: BoxShape.circle,
        ),
        child: AppDismissCross(
          label: LocaleKeys.common_close.tr(),
          onPressed: controller.dismiss,
        ),
      ),
    );
  }
}

/// Card and modal campaigns: one dialog card.
class _CardMessage extends StatelessWidget {
  const _CardMessage(this.message, this.controller);

  final FiamMessage message;
  final FiamMessageController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final imageUrl =
        (isLandscape ? message.landscapeImageUrl : null) ?? message.imageUrl;
    final title = message.title;
    final body = message.body;
    final primary = message.primaryAction?.button;
    final secondary = message.secondaryAction?.button;

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: dialogInsetPaddingFor(MediaQuery.paddingOf(context)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: Radii.xlAll,
            boxShadow: AppShadows.shadowLg(isDark: isDark),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (imageUrl != null)
                  Stack(
                    children: [
                      // The whole image at its own shape, up to a third
                      // of the screen tall, so a wide picture keeps its
                      // edges.
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          minWidth: double.infinity,
                          maxHeight: MediaQuery.sizeOf(context).height / 3,
                        ),
                        child: _CampaignImage(
                          imageUrl,
                          controller,
                          fit: BoxFit.contain,
                        ),
                      ),
                      Positioned(
                        top: 0,
                        right: 0,
                        child: _CrossOnImage(controller),
                      ),
                    ],
                  )
                else
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 6, 0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _PoppingFace(),
                        const Spacer(),
                        AppDismissCross(
                          label: LocaleKeys.common_close.tr(),
                          onPressed: controller.dismiss,
                          tapSize: 48,
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (title != null && title.isNotEmpty) ...[
                        Text(
                          title,
                          style: TextStyle(
                            fontFamily: AppTypography.fontDisplay,
                            fontFamilyFallback:
                                AppTypography.fontDisplayFallbacks,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.02 * 22,
                            height: 1.15,
                            color: colors.ink,
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      if (body != null && body.isNotEmpty)
                        Text(
                          body,
                          style: TextStyle(
                            fontFamily: AppTypography.fontBody,
                            fontFamilyFallback: AppTypography.fontBodyFallbacks,
                            fontSize: 15,
                            height: 1.45,
                            color: colors.ink2,
                          ),
                        ),
                      if (primary != null || secondary != null) ...[
                        const SizedBox(height: 12),
                        // Full width, the main action first.
                        if (primary != null)
                          AppButton(
                            label: primary.text ?? '',
                            isFullWidth: true,
                            onPressed: () =>
                                controller.click(FiamActionKind.primary),
                          ),
                        if (primary != null && secondary != null)
                          const SizedBox(height: 8),
                        if (secondary != null)
                          AppButton(
                            label: secondary.text ?? '',
                            variant: AppButtonVariant.ghost,
                            isFullWidth: true,
                            onPressed: () =>
                                controller.click(FiamActionKind.secondary),
                          ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Crit's face on a card with no image. The one moving thing on the card:
/// it pops in once. Under reduce motion it is there from the first frame.
class _PoppingFace extends StatelessWidget {
  const _PoppingFace();

  static const double size = 64;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: context.reduceMotion ? 1 : 0.6, end: 1),
      duration: context.motion(AppDurations.slow),
      curve: AppCurves.easeBack,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: const FaceWidget(state: FaceState.happy, size: size),
    );
  }
}

/// A banner campaign: a dark card at the top of the screen. A tap opens its
/// action, a swipe up puts it away, and it closes by itself after the time
/// the plugin gives it.
class _BannerMessage extends StatelessWidget {
  const _BannerMessage(this.message, this.controller);

  final FiamMessage message;
  final FiamMessageController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final imageUrl = message.imageUrl;
    final title = message.title;
    final body = message.body;

    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: context.reduceMotion ? 0 : -1, end: 0),
              duration: context.motion(AppDurations.base),
              curve: AppCurves.easeOut,
              builder: (context, offset, child) => FractionalTranslation(
                translation: Offset(0, offset),
                child: child,
              ),
              child: Dismissible(
                key: ValueKey(message.displayId),
                direction: DismissDirection.up,
                onDismissed: (_) => controller.dismiss(FiamDismissType.swipe),
                child: Semantics(
                  container: true,
                  liveRegion: true,
                  child: Material(
                    color: colors.panel,
                    borderRadius: Radii.lgAll,
                    clipBehavior: Clip.antiAlias,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: Radii.lgAll,
                        border: Border.all(color: colors.panelLine),
                        boxShadow: AppShadows.lg,
                      ),
                      child: InkWell(
                        onTap: () => controller.click(FiamActionKind.message),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 2, 12),
                          child: Row(
                            children: [
                              if (imageUrl != null)
                                ClipRRect(
                                  borderRadius: Radii.smAll,
                                  child: SizedBox.square(
                                    dimension: 44,
                                    child: _CampaignImage(imageUrl, controller),
                                  ),
                                )
                              else
                                const FaceWidget(
                                  state: FaceState.calm,
                                  size: 36,
                                ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (title != null && title.isNotEmpty)
                                      Text(
                                        title,
                                        style: TextStyle(
                                          fontFamily: AppTypography.fontBody,
                                          fontFamilyFallback:
                                              AppTypography.fontBodyFallbacks,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          color: colors.onPanel,
                                        ),
                                      ),
                                    if (body != null && body.isNotEmpty)
                                      Text(
                                        body,
                                        style: TextStyle(
                                          fontFamily: AppTypography.fontBody,
                                          fontFamilyFallback:
                                              AppTypography.fontBodyFallbacks,
                                          fontSize: 14,
                                          height: 1.35,
                                          color: colors.onPanelMuted,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              AppDismissCross(
                                label: LocaleKeys.common_close.tr(),
                                onPressed: controller.dismiss,
                                color: colors.onPanelMuted,
                                tapSize: 48,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// An image-only campaign: the image, a tap to open its action, and the
/// close cross.
class _ImageMessage extends StatelessWidget {
  const _ImageMessage(this.url, this.controller);

  final String url;
  final FiamMessageController controller;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final height = MediaQuery.sizeOf(context).height;

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: dialogInsetPaddingFor(MediaQuery.paddingOf(context)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 360, maxHeight: height * 0.7),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: Radii.xlAll,
            boxShadow: AppShadows.shadowLg(isDark: isDark),
          ),
          child: ClipRRect(
            borderRadius: Radii.xlAll,
            child: Stack(
              children: [
                Semantics(
                  button: true,
                  image: true,
                  label: LocaleKeys.in_app_messages_open_image.tr(),
                  child: GestureDetector(
                    onTap: () => controller.click(FiamActionKind.message),
                    child: _CampaignImage(
                      url,
                      controller,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  right: 0,
                  child: _CrossOnImage(controller),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A card or modal campaign with the custom data `layout: sheet`: a bottom
/// sheet with Crit's face, the text and full-width buttons. With no second
/// button, Not now puts it away.
class _SheetMessage extends StatelessWidget {
  const _SheetMessage(this.message, this.controller);

  final FiamMessage message;
  final FiamMessageController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final title = message.title;
    final body = message.body;
    final primary = message.primaryAction?.button;
    final secondary = message.secondaryAction?.button;

    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: context.reduceMotion ? 0 : 1, end: 0),
          duration: context.motion(AppDurations.slow),
          curve: AppCurves.easeOut,
          builder: (context, offset, child) => FractionalTranslation(
            translation: Offset(0, offset),
            child: child,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: AppBottomSheet(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: _PoppingFace()),
                  const SizedBox(height: 16),
                  if (title != null && title.isNotEmpty) ...[
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: AppTypography.headline(colors.ink, fontSize: 26),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (body != null && body.isNotEmpty)
                    Text(
                      body,
                      textAlign: TextAlign.center,
                      style: AppTypography.body(colors.ink2, fontSize: 15),
                    ),
                  const SizedBox(height: 20),
                  if (primary != null)
                    AppButton(
                      label: primary.text ?? '',
                      isFullWidth: true,
                      onPressed: () => controller.click(FiamActionKind.primary),
                    ),
                  const SizedBox(height: 8),
                  if (secondary != null)
                    AppButton(
                      label: secondary.text ?? '',
                      variant: AppButtonVariant.ghost,
                      isFullWidth: true,
                      onPressed: () =>
                          controller.click(FiamActionKind.secondary),
                    )
                  else
                    AppButton(
                      label: LocaleKeys.common_not_now.tr(),
                      variant: AppButtonVariant.ghost,
                      isFullWidth: true,
                      onPressed: controller.dismiss,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
