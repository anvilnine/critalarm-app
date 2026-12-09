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
import 'package:critalarm/features/in_app_messages/presentation/campaign_art.dart';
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
/// top or Crit's face when there is none. A banner is a dark card at the top
/// of the screen. An image-only campaign is the image with a close cross.
///
/// Campaign custom data changes the drawing:
/// - `art` names a picture drawn in the app ([CampaignArt]), used in place
///   of the image URL.
/// - `layout: sheet` draws a card or modal as a bottom sheet.
/// - `layout: survey` draws a card or modal as a one-question survey. The
///   title is the question, `options` lists the answer ids, `option_<id>`
///   holds each answer's words and `thanks` the reply. `question_id` names
///   the question in analytics.
/// - `layout: whats_new` with `version` shows the version above the title.
///
/// A campaign that cannot be drawn reports a display error, which closes it.
class CritInAppMessage extends StatelessWidget {
  const CritInAppMessage({
    required this.message,
    required this.controller,
    this.onSurveyAnswer,
    super.key,
  });

  /// For `FiamCustomDisplay.initialize(builder: ...)`.
  static Widget builder(
    BuildContext context,
    FiamMessage message,
    FiamMessageController controller,
  ) => CritInAppMessage(message: message, controller: controller);

  /// [builder], with [onSurveyAnswer] told each survey answer.
  static FiamMessageBuilder builderWith({
    SurveyAnswerCallback? onSurveyAnswer,
  }) =>
      (context, message, controller) => CritInAppMessage(
        message: message,
        controller: controller,
        onSurveyAnswer: onSurveyAnswer,
      );

  /// The campaign custom data key that picks another layout.
  static const layoutKey = 'layout';

  /// [layoutKey] value for a card or modal drawn as a bottom sheet.
  static const sheetLayout = 'sheet';

  /// [layoutKey] value for a card or modal drawn as a survey.
  static const surveyLayout = 'survey';

  /// [layoutKey] value for a release card, which shows `version`.
  static const whatsNewLayout = 'whats_new';

  final FiamMessage message;
  final FiamMessageController controller;

  /// Told the question id and the answer id when a survey is answered.
  final SurveyAnswerCallback? onSurveyAnswer;

  @override
  Widget build(BuildContext context) {
    final imageUrl = message.imageUrl;
    final art = CampaignArt.fromData(message.data);
    final layout = message.data[layoutKey];
    return switch (message.type) {
      FiamMessageType.banner => _BannerMessage(message, controller),
      FiamMessageType.card || FiamMessageType.modal
          when layout == sheetLayout =>
        _SheetMessage(message, controller),
      FiamMessageType.card || FiamMessageType.modal
          when layout == surveyLayout =>
        _SurveyMessage(message, controller, onSurveyAnswer),
      FiamMessageType.card ||
      FiamMessageType.modal => _CardMessage(message, controller),
      FiamMessageType.imageOnly when art != null || imageUrl != null =>
        _ImageMessage(message, controller),
      FiamMessageType.imageOnly ||
      FiamMessageType.unsupported => _Failed(controller),
    };
  }
}

/// Told a survey's question id and the chosen answer id.
typedef SurveyAnswerCallback = void Function(String questionId, String option);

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

/// Whether [button] has words to show. Firebase can send a button with no
/// text, which would draw a button a screen reader announces as nothing.
bool hasLabel(FiamButton? button) => (button?.text ?? '').isNotEmpty;

/// How tall a card's picture is drawn: the card's [width] at the picture's
/// own [aspectRatio] (width over height), but never taller than [maxHeight].
@visibleForTesting
double cardImageHeight({
  required double width,
  required double aspectRatio,
  required double maxHeight,
}) {
  if (aspectRatio <= 0) return maxHeight;
  final natural = width / aspectRatio;
  return natural < maxHeight ? natural : maxHeight;
}

/// A campaign picture that always fills the card's width.
///
/// The picture's shape is only known once it loads, so a square placeholder
/// (up to [maxHeight]) holds the space until then.
class _FullWidthImage extends StatefulWidget {
  const _FullWidthImage(
    this.url,
    this.controller, {
    required this.maxHeight,
  });

  final String url;
  final FiamMessageController controller;
  final double maxHeight;

  @override
  State<_FullWidthImage> createState() => _FullWidthImageState();
}

class _FullWidthImageState extends State<_FullWidthImage> {
  late final NetworkImage _image = NetworkImage(widget.url);
  ImageStream? _stream;
  late final ImageStreamListener _listener = ImageStreamListener(
    _loaded,
    onError: (error, stack) => _failed(),
  );
  double? _aspectRatio;
  bool _hasFailed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final stream = _image.resolve(createLocalImageConfiguration(context));
    if (stream.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = stream..addListener(_listener);
  }

  void _loaded(ImageInfo info, bool synchronousCall) {
    final ratio = info.image.width / info.image.height;
    info.dispose();
    if (!mounted || ratio == _aspectRatio) return;
    setState(() => _aspectRatio = ratio);
  }

  void _failed() {
    if (!mounted || _hasFailed) return;
    setState(() => _hasFailed = true);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => widget.controller.fail(FiamDisplayError.imageFetch),
    );
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_hasFailed) return const SizedBox.shrink();
    final colors = context.appColors;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final ratio = _aspectRatio;
        if (ratio == null) {
          final side = width < widget.maxHeight ? width : widget.maxHeight;
          return SizedBox(
            width: width,
            height: side,
            child: ColoredBox(color: colors.canvasGhost),
          );
        }
        return SizedBox(
          width: width,
          height: cardImageHeight(
            width: width,
            aspectRatio: ratio,
            maxHeight: widget.maxHeight,
          ),
          child: Image(image: _image, fit: BoxFit.cover),
        );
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
          tapSize: 48,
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
    final art = CampaignArt.fromData(message.data);
    final imageUrl =
        (isLandscape ? message.landscapeImageUrl : null) ?? message.imageUrl;
    final version =
        message.data[CritInAppMessage.layoutKey] ==
            CritInAppMessage.whatsNewLayout
        ? message.data['version']
        : null;
    final title = message.title;
    final body = message.body;
    final primary = message.primaryAction?.button;
    final secondary = message.secondaryAction?.button;
    final hasPrimary = hasLabel(primary);
    final hasSecondary = hasLabel(secondary);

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
                if (art != null)
                  Stack(
                    children: [
                      AspectRatio(
                        aspectRatio: art.aspectRatio(isWide: isLandscape),
                        child: art,
                      ),
                      Positioned(
                        top: 0,
                        right: 0,
                        child: _CrossOnImage(controller),
                      ),
                    ],
                  )
                else if (imageUrl != null)
                  Stack(
                    children: [
                      // As wide as the card. A wide picture keeps its
                      // whole frame; a tall one is cropped from the centre
                      // at a third of the screen tall.
                      _FullWidthImage(
                        imageUrl,
                        controller,
                        maxHeight: MediaQuery.sizeOf(context).height / 3,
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
                      if (version != null && version.isNotEmpty) ...[
                        Align(
                          alignment: Alignment.centerLeft,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: colors.yellow,
                              borderRadius: Radii.pillAll,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 3,
                              ),
                              child: Text(
                                version,
                                style: AppTypography.monoBold(
                                  colors.inkFixed,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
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
                      if (hasPrimary || hasSecondary) ...[
                        const SizedBox(height: 12),
                        // Full width, the main action first.
                        if (hasPrimary)
                          AppButton(
                            label: primary!.text ?? '',
                            isFullWidth: true,
                            onPressed: () =>
                                controller.click(FiamActionKind.primary),
                          ),
                        if (hasPrimary && hasSecondary)
                          const SizedBox(height: 8),
                        if (hasSecondary)
                          AppButton(
                            label: secondary!.text ?? '',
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
    final art = CampaignArt.fromData(message.data);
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
                              if (art != null)
                                ClipRRect(
                                  borderRadius: Radii.smAll,
                                  child: SizedBox.square(
                                    dimension: 44,
                                    child: art,
                                  ),
                                )
                              else if (imageUrl != null)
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
  const _ImageMessage(this.message, this.controller);

  final FiamMessage message;
  final FiamMessageController controller;

  @override
  Widget build(BuildContext context) {
    final art = CampaignArt.fromData(message.data);
    final url = message.imageUrl;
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
                    child: art != null
                        ? AspectRatio(
                            aspectRatio: art.aspectRatio(),
                            child: art,
                          )
                        : _CampaignImage(
                            url!,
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
              // Scrolls on a short screen with large text.
              child: SingleChildScrollView(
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
                    if (hasLabel(primary)) ...[
                      AppButton(
                        label: primary!.text ?? '',
                        isFullWidth: true,
                        onPressed: () =>
                            controller.click(FiamActionKind.primary),
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (hasLabel(secondary))
                      AppButton(
                        label: secondary!.text ?? '',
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
      ),
    );
  }
}

/// A card or modal campaign with the custom data `layout: survey`: one
/// question on a cream card, answered with one tap on a chip. The answer
/// goes to analytics (which sends only with the user's consent), the card
/// says thanks and then closes as a click on the primary action. It never
/// asks for a store review.
class _SurveyMessage extends StatefulWidget {
  const _SurveyMessage(this.message, this.controller, this.onAnswer);

  final FiamMessage message;
  final FiamMessageController controller;
  final SurveyAnswerCallback? onAnswer;

  /// How long the thanks shows before the card closes.
  static const thanksHold = Duration(milliseconds: 1400);

  @override
  State<_SurveyMessage> createState() => _SurveyMessageState();
}

class _SurveyMessageState extends State<_SurveyMessage> {
  bool _isAnswered = false;

  Map<String, String> get _data => widget.message.data;

  List<String> get _options => (_data['options'] ?? '')
      .split(',')
      .map((id) => id.trim())
      .where((id) => id.isNotEmpty)
      .toList();

  Future<void> _answer(String option) async {
    if (_isAnswered) return;
    widget.onAnswer?.call(_data['question_id'] ?? '', option);
    final thanks = _data['thanks'] ?? '';
    if (thanks.isEmpty) {
      widget.controller.click(FiamActionKind.primary);
      return;
    }
    setState(() => _isAnswered = true);
    await Future<void>.delayed(_SurveyMessage.thanksHold);
    widget.controller.click(FiamActionKind.primary);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final question = widget.message.title ?? '';
    final thanks = _data['thanks'] ?? '';

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: dialogInsetPaddingFor(MediaQuery.paddingOf(context)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.cream,
            borderRadius: Radii.xlAll,
            boxShadow: AppShadows.shadowLg(isDark: isDark),
          ),
          // Scrolls on a short screen with large text.
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 6, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FaceWidget(
                      state: _isAnswered ? FaceState.happy : FaceState.calm,
                      size: 40,
                    ),
                    const Spacer(),
                    AppDismissCross(
                      label: LocaleKeys.common_close.tr(),
                      onPressed: widget.controller.dismiss,
                      tapSize: 48,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: AnimatedSwitcher(
                    duration: context.motion(AppDurations.base),
                    child: _isAnswered
                        ? Semantics(
                            key: const ValueKey('thanks'),
                            liveRegion: true,
                            child: Text(
                              thanks,
                              style: AppTypography.title(
                                colors.ink,
                                fontSize: 22,
                              ),
                            ),
                          )
                        : Column(
                            key: const ValueKey('question'),
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                question,
                                style: AppTypography.title(
                                  colors.ink,
                                  fontSize: 22,
                                ),
                              ),
                              const SizedBox(height: 16),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final option in _options)
                                    _SurveyChip(
                                      label: _data['option_$option'] ?? option,
                                      onTap: () => _answer(option),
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
        ),
      ),
    );
  }
}

/// One survey answer: an ink-outlined chip, at least 44 tall.
class _SurveyChip extends StatelessWidget {
  const _SurveyChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      button: true,
      child: Material(
        color: Colors.transparent,
        shape: StadiumBorder(side: BorderSide(color: colors.ink, width: 2)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  style: AppTypography.body(
                    colors.ink,
                    fontSize: 15,
                  ).copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
