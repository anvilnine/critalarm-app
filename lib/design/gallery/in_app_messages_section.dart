import 'package:critalarm/design/components/buttons.dart';
import 'package:critalarm/design/tokens/colors.dart';
import 'package:critalarm/design/tokens/typography.dart';
import 'package:fiam_custom_display/fiam_custom_display.dart';
import 'package:flutter/material.dart';

// Seven sample campaigns, one per real use, shown the way a live campaign
// is, so the layouts can be looked at and captured with no campaign in
// Firebase. The copy is the final sample copy, checked against
// critalarm-planning/features.md. It is dev-only sample data, not app
// strings, so it stays out of LocaleKeys. Pictures are drawn in the app and
// picked with the `art` custom data key. Firebase ignores what the samples
// report, since it did not send their display ids. In a live campaign the
// tap targets (Settings, Language; the Cloud paywall; Will it wake me?;
// Reminders; topic tokens; the privacy policy) are the action URLs set in
// the console.

var _nextId = 0;

FiamMessage _sample(
  FiamMessageType type, {
  String? title,
  String? body,
  FiamAction? primary,
  FiamAction? secondary,
  FiamAction? message,
  Map<String, String> data = const {},
}) => FiamMessage(
  displayId: 'gallery-${_nextId++}',
  campaignId: 'gallery',
  campaignName: 'Gallery',
  isTestMessage: true,
  type: type,
  title: title,
  body: body,
  primaryAction: primary,
  secondaryAction: secondary,
  messageAction: message,
  data: data,
);

FiamAction _button(String text) => FiamAction(button: FiamButton(text: text));

/// A fresh sample each time, so each one has its own display id.
final List<({String label, FiamMessage Function() message})> _samples = [
  // Release announcement. First open after updating to 1.1.0, once.
  (
    label: '1 Release: card',
    message: () => _sample(
      FiamMessageType.card,
      title: 'Crit Alarm in 15 languages', // l10n-ok: sample campaign copy
      body:
          'Switch your app language in ' // l10n-ok: sample campaign copy
          'Settings. Same yellow face, ' // l10n-ok: sample campaign copy
          'fewer things lost in ' // l10n-ok: sample campaign copy
          'translation.', // l10n-ok: sample campaign copy
      primary: _button('Choose language'), // l10n-ok: sample campaign copy
      secondary: _button('Not now'), // l10n-ok: sample campaign copy
      data: const {
        'layout': 'whats_new',
        'version': '1.1.0',
        'art': 'languages',
      },
    ),
  ),
  // Upgrade offer. A free user on the Crit Alarm server acknowledges a
  // third real alarm, never in the first session; once. Opens the in-app
  // Cloud paywall, never a web page.
  (
    label: '2 Upgrade: modal',
    message: () => _sample(
      FiamMessageType.modal,
      title: 'More room for critical topics', // l10n-ok: sample campaign copy
      body:
          'Your phone has been busy. Cloud ' // l10n-ok: sample campaign copy
          'raises the caps on critical topics ' // l10n-ok: sample campaign copy
          'and daily priority pushes.', // l10n-ok: sample campaign copy
      primary: _button('See Cloud'), // l10n-ok: sample campaign copy
      data: const {'paywall': 'critical_limit', 'art': 'cloud'},
    ),
  ),
  // Feature education. 14 days without a test or an alarm; once per 30
  // days. Opens Will it wake me?
  (
    label: '3 Check: banner',
    message: () => _sample(
      FiamMessageType.banner,
      title: 'Will this phone actually ring?', // l10n-ok: sample campaign copy
      body:
          'Settings drift when things are ' // l10n-ok: sample campaign copy
          'quiet. Check what could silence ' // l10n-ok: sample campaign copy
          'your alerts while nothing is ' // l10n-ok: sample campaign copy
          'on fire.', // l10n-ok: sample campaign copy
      message: FiamAction(),
      data: const {'art': 'watching'},
    ),
  ),
  // Survey. 7 days after the first topic; once. A card campaign drawn as
  // Crit's own survey layout through custom data.
  (
    label: '4 Survey: custom data',
    message: () => _sample(
      FiamMessageType.card,
      title:
          'Where do most of your alerts ' // l10n-ok: sample campaign copy
          'start?', // l10n-ok: sample campaign copy
      primary: FiamAction(),
      data: const {
        'layout': 'survey',
        'question_id': 'alert_source',
        'options': 'ci,servers,scripts,other',
        'option_ci': 'CI', // l10n-ok: sample campaign copy
        'option_servers': 'Servers', // l10n-ok: sample campaign copy
        'option_scripts': 'Scripts', // l10n-ok: sample campaign copy
        'option_other': 'Something else', // l10n-ok: sample campaign copy
        'thanks': 'Noted. Crit thanks you.', // l10n-ok: sample campaign copy
      },
    ),
  ),
  // Seasonal campaign. December; once. Opens the fire drill reminder
  // setting, where the user picks when it rings. It never rings by itself.
  (
    label: '5 Season: image only',
    message: () => _sample(
      FiamMessageType.imageOnly,
      message: FiamAction(),
      data: const {
        'campaign': 'oncall_season',
        'art': 'december',
        'headline': 'On-call this December?', // l10n-ok: sample campaign copy
        'cue': 'Set a fire drill', // l10n-ok: sample campaign copy
      },
    ),
  ),
  // Feature discovery. The user has a topic but never sent to it from
  // outside the app; once. Opens topic tokens.
  (
    label: '6 CLI: modal',
    message: () => _sample(
      FiamMessageType.modal,
      title: 'Ping your phone from a shell', // l10n-ok: sample campaign copy
      body:
          'Use the critalarm command with a ' // l10n-ok: sample campaign copy
          'topic token to send alerts to your ' // l10n-ok: sample campaign copy
          'phone from any terminal.', // l10n-ok: sample campaign copy
      primary: _button('Manage tokens'), // l10n-ok: sample campaign copy
      data: const {'layout': 'tip', 'art': 'terminal'},
    ),
  ),
  // Policy notice. When the privacy policy changes; once. Opens the
  // privacy policy on critalarm.app.
  (
    label: '7 Policy: banner',
    message: () => _sample(
      FiamMessageType.banner,
      title: 'Privacy policy changes', // l10n-ok: sample campaign copy
      body:
          'We updated our privacy policy. ' // l10n-ok: sample campaign copy
          'Take a look at what changed.', // l10n-ok: sample campaign copy
      message: FiamAction(),
      data: const {'layout': 'notice', 'art': 'document'},
    ),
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
