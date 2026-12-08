import 'package:critalarm/design/components/buttons.dart';
import 'package:critalarm/design/tokens/colors.dart';
import 'package:critalarm/design/tokens/typography.dart';
import 'package:fiam_custom_display/fiam_custom_display.dart';
import 'package:flutter/material.dart';

// One sample campaign of each type, shown the way a live campaign is, so the
// layouts can be looked at and captured with no campaign in Firebase. The
// words are made up for the gallery. Firebase ignores what the samples
// report, since it did not send their display ids.

/// The sample image. Served from critalarm.app, the only host this repo may
/// name besides the API and the relay.
const _image = 'https://critalarm.app/og/how-it-works.png';

var _nextId = 0;

FiamMessage _sample(
  FiamMessageType type, {
  String? title,
  String? body,
  FiamAction? primary,
  FiamAction? secondary,
  FiamAction? message,
  bool hasImage = true,
}) => FiamMessage(
  displayId: 'gallery-${_nextId++}',
  campaignId: 'gallery',
  campaignName: 'Gallery',
  isTestMessage: true,
  type: type,
  title: title,
  body: body,
  imageUrl: hasImage ? _image : null,
  primaryAction: primary,
  secondaryAction: secondary,
  messageAction: message,
  data: const {},
);

FiamAction _button(String text) => FiamAction(button: FiamButton(text: text));

/// A fresh sample each time, so each one has its own display id.
final List<({String label, FiamMessage Function() message})> _samples = [
  (
    label: 'Card',
    message: () => _sample(
      FiamMessageType.card,
      title: 'Your weekly check is ready',
      body: 'See which topics rang and which ones stayed quiet.',
      primary: _button('Open'),
      secondary: _button('Later'),
    ),
  ),
  (
    label: 'Card, no image',
    message: () => _sample(
      FiamMessageType.card,
      title: 'New sounds to try',
      body: 'Three new alarm sounds are in Personalize.',
      primary: _button('Listen'),
      secondary: _button('Later'),
      hasImage: false,
    ),
  ),
  (
    label: 'Modal',
    message: () => _sample(
      FiamMessageType.modal,
      title: 'New: dark mode',
      body: 'Switch it on in Settings.',
      primary: _button('Try it'),
    ),
  ),
  (
    label: 'Banner',
    message: () => _sample(
      FiamMessageType.banner,
      title: 'Back online',
      body: 'Your topics are up to date.',
      message: FiamAction(),
      hasImage: false,
    ),
  ),
  (
    label: 'Banner, image',
    message: () => _sample(
      FiamMessageType.banner,
      title: 'How Crit Alarm works',
      body: 'A two minute tour of topics and rings.',
      message: FiamAction(),
    ),
  ),
  (
    label: 'Image only',
    message: () => _sample(FiamMessageType.imageOnly, message: FiamAction()),
  ),
];

/// Buttons that show each sample campaign. [show] is null where campaigns
/// cannot show (web, the Mac, the Galaxy and Huawei builds), and the section
/// then says so.
class InAppMessagesSection extends StatelessWidget {
  const InAppMessagesSection({required this.show, super.key});

  final void Function(FiamMessage message)? show;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final show = this.show;
    return Column(
      key: const ValueKey('gallery-in-app-messages'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'In-app messages',
          style: AppTypography.headline(colors.onCanvas),
        ),
        const SizedBox(height: 8),
        Text(
          show == null
              ? 'Firebase In-App Messaging campaigns do not show in this build.'
              : 'Each button shows a sample campaign the way a live one shows.',
          style: AppTypography.body(colors.onCanvasMuted),
        ),
        if (show != null) ...[
          const SizedBox(height: 18),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final sample in _samples)
                AppButton(
                  key: ValueKey('gallery-iam-${sample.label}'),
                  label: sample.label,
                  variant: AppButtonVariant.paper,
                  size: AppButtonSize.sm,
                  onPressed: () => show(sample.message()),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
