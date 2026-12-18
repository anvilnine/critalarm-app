import 'package:critalarm/design/design.dart';
import 'package:critalarm/features/incidents/domain/alarm_bar.dart';
import 'package:critalarm/features/incidents/domain/ringing_layout_rules.dart';
import 'package:critalarm/features/incidents/presentation/alarm_style/alarm_style.dart';
import 'package:critalarm/gen/locale_keys.g.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// The ringing alarm's pinned buttons, in one of the two [AlarmBar]s.
///
/// The order of weight is the same in both: "I'm up" is filled and largest,
/// then Silence, then Read message, both quiet. A screen reader walks them
/// in that order, whatever the arrangement, through the sort keys the
/// screen hands in.
///
/// A setup test has no Read message ([onReadMessage] is then left out by
/// [showsReadMessage]). Bar A keeps Silence alone in the row under "I'm
/// up", bar B keeps the Silence icon beside it. Neither bar changes height,
/// so the rules in `ringing_layout_rules.dart` hold for both.
class AlarmBottomBar extends StatelessWidget {
  const AlarmBottomBar({
    required this.bar,
    required this.look,
    required this.ackButtonKey,
    required this.onAcknowledge,
    required this.onSilence,
    required this.onReadMessage,
    required this.showsReadMessage,
    required this.acknowledgeOrder,
    required this.silenceOrder,
    required this.readMessageOrder,
    this.quietEdge,
    this.isAcknowledging = false,
    super.key,
  });

  final AlarmBar bar;
  final AlarmRingingLook look;

  /// On "I'm up", for the screen reader to land on first.
  final GlobalKey ackButtonKey;

  final VoidCallback onAcknowledge;

  /// Silence is not an acknowledge. The noise stops, the incident stays
  /// open, and the phone sets its own next ring for the same id.
  final VoidCallback onSilence;

  /// Reading is not acknowledging. Null draws the button with nothing to
  /// open.
  final VoidCallback? onReadMessage;

  /// False for a setup test, which has no Read message.
  final bool showsReadMessage;

  final SemanticsSortKey acknowledgeOrder;
  final SemanticsSortKey silenceOrder;
  final SemanticsSortKey readMessageOrder;

  /// The thin edge a look asks for around the quiet buttons, when its quiet
  /// wash cannot be seen on its canvas. Null draws none.
  final Color? quietEdge;

  /// Holds a spinner in "I'm up" while the acknowledge is on its way.
  final bool isAcknowledging;

  /// Marks the edge of a quiet button, so a test can find it.
  @visibleForTesting
  static const Key quietButtonEdgeKey = ValueKey('ringing-quiet-button-edge');

  /// The size of a round icon button in bar B.
  static const double _iconButtonSize = 56;

  /// The icon inside it.
  static const double _iconSize = 26;

  @override
  Widget build(BuildContext context) {
    final acknowledge = Semantics(
      key: ackButtonKey,
      sortKey: acknowledgeOrder,
      child: AppButton(
        label: LocaleKeys.critical_alarm_acknowledge_button.tr(),
        variant: look.acknowledgeButton,
        size: AppButtonSize.alarm,
        isFullWidth: true,
        isLoading: isAcknowledging,
        onPressed: onAcknowledge,
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: alarmBarTopRoom),
      child: switch (bar) {
        AlarmBar.a => _splitRow(acknowledge),
        AlarmBar.b => _iconRow(acknowledge),
      },
    );
  }

  /// Bar A: "I'm up" across the bar, Silence and Read message side by side
  /// under it.
  Widget _splitRow(Widget acknowledge) {
    Widget quiet(String label, VoidCallback? onPressed) => _edged(
      AppButton(
        label: label,
        variant: look.quietButton,
        size: AppButtonSize.alarmQuiet,
        isFullWidth: true,
        onPressed: onPressed,
      ),
    );
    final silence = Semantics(
      sortKey: silenceOrder,
      child: quiet(
        LocaleKeys.critical_alarm_silence_ringing_button.tr(),
        onSilence,
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        acknowledge,
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: silence),
            if (showsReadMessage) ...[
              const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                  sortKey: readMessageOrder,
                  child: quiet(
                    LocaleKeys.critical_alarm_read_message_button.tr(),
                    onReadMessage,
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  /// Bar B: a round Silence icon, "I'm up" taking the rest of the row, a
  /// round Read message icon. The icons carry their names for a screen
  /// reader.
  Widget _iconRow(Widget acknowledge) {
    Widget icon(GlyphType glyph, String label, VoidCallback? onPressed) =>
        SizedBox.square(
          dimension: _iconButtonSize,
          child: _edged(
            AppButton(
              label: label,
              showsLabel: false,
              icon: AppGlyph(glyph, size: _iconSize, strokeWidth: 2.2),
              variant: look.quietButton,
              size: AppButtonSize.alarm,
              onPressed: onPressed,
            ),
          ),
        );
    return Row(
      children: [
        Semantics(
          sortKey: silenceOrder,
          child: icon(
            GlyphType.bellOff,
            LocaleKeys.critical_alarm_silence_ringing_button.tr(),
            onSilence,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(child: acknowledge),
        if (showsReadMessage) ...[
          const SizedBox(width: 16),
          Semantics(
            sortKey: readMessageOrder,
            child: icon(
              GlyphType.list,
              LocaleKeys.critical_alarm_read_message_button.tr(),
              onReadMessage,
            ),
          ),
        ],
      ],
    );
  }

  /// [button] with a thin edge in [quietEdge] around its pill, or [button]
  /// as it is when the look asks for none.
  ///
  /// The edge is drawn over the button and takes no touch. It is one and a
  /// half pixels of a faint colour, so "I'm up", which is filled, stays the
  /// heaviest thing in the bar.
  Widget _edged(Widget button) {
    final edge = quietEdge;
    if (edge == null) return button;
    return DecoratedBox(
      key: quietButtonEdgeKey,
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: Radii.fullAll,
        border: Border.all(color: edge, width: 1.5),
      ),
      child: button,
    );
  }
}
