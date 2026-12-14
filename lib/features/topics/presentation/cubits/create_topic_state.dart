import 'package:critalarm/core/alarm/alarm_host.dart';
import 'package:critalarm/core/failures/cap_reached.dart';
import 'package:critalarm/core/models/device_registration.dart';
import 'package:critalarm/core/models/topic.dart';
import 'package:critalarm/features/topics/domain/first_topic_rules.dart';
import 'package:critalarm/features/topics/domain/tool_template.dart';
import 'package:flutter/foundation.dart';

enum CreateTopicStatus { initial, submitting, success, failure }

/// Which of the two steps the screen is on.
///
/// Nothing is created until [CreateTopicStep.token] submits, so backing out
/// of step 2 leaves no orphan topic behind.
enum CreateTopicStep { topic, token }

/// State for CreateTopicScreen.
/// Commitment made to Apple: [isCritical] MUST default to `false`.
@immutable
class CreateTopicState {
  const CreateTopicState({
    this.capReached,
    this.status = CreateTopicStatus.initial,
    this.step = CreateTopicStep.topic,
    this.name = '',
    this.tokenName = '',
    this.isCritical = Topic.defaultCritical,
    this.alarm = AlarmAuthorization.notDetermined,
    this.createdToken,
    this.createdTopic,
    this.errorMessage,
    this.serverUrl = '',
    this.isFreeTier = true,
    this.criticalLimit = AccountCaps.freeCriticalTopics,
    this.criticalUsed = 0,
    this.existingNames = const <String>{},
    this.isPlanConfirming = false,
    this.isListReady = false,
    this.toolPick = const ToolTemplatePick(),
  });

  final CapReached? capReached;
  final CreateTopicStatus status;
  final CreateTopicStep step;
  final String name;

  /// What to call the token the server mints with the topic. Optional: an
  /// empty one leaves the server to call it `Token 1`.
  final String tokenName;

  /// Base URL of the server this app is connected to. The result card needs
  /// it to show the address the user points their script at; the token on its
  /// own is not enough to send anything.
  final String serverUrl;

  /// Critical delivery / Ring through silent mode. MUST DEFAULT TO FALSE.
  final bool isCritical;

  /// Whether this phone can set an AlarmKit alarm. Only picks the words under
  /// the critical switch; it does not gate the switch here.
  final AlarmAuthorization alarm;
  final String? createdToken;
  final Topic? createdTopic;
  final String? errorMessage;

  /// Whether the user is on the free tier.
  final bool isFreeTier;

  /// Limit of critical topics allowed on this plan (null for unlimited).
  final int? criticalLimit;

  /// Current number of critical topics the user has.
  final int criticalUsed;

  /// Names of the topics the app already holds, trimmed and lowercased. Fed in
  /// from the shared topic list, so nothing here asks the server again.
  final Set<String> existingNames;

  /// True when the last create was refused while the store already said Pro
  /// and the server had not caught up yet.
  final bool isPlanConfirming;

  /// The shared topic list has loaded, so [existingNames] is the real answer
  /// and not just the empty list before the first fetch.
  final bool isListReady;

  /// The tool chip picked on the first topic, and the name a chip last put in
  /// the name field.
  final ToolTemplatePick toolPick;

  /// The chip that is picked, or null.
  ToolTemplate? get selectedTool => toolPick.selected;

  /// This is the user's first topic: the list has loaded and is empty. False
  /// while it loads, so a returning user never sees the first-topic card.
  bool get isFirstTopic =>
      isFirstTopicFor(existingNames: existingNames, isListReady: isListReady);

  /// The plan card under the Critical row: the free plan, with a critical
  /// topic already made. The first topic has its own card with the plan line.
  bool get showsCriticalCountCard => isFreeTier && criticalUsed >= 1;

  /// True when the typed name matches a topic the app already holds. The
  /// server still checks on create: this list can be stale and two devices can
  /// race, so it only saves the user a round trip through step 2.
  bool get isDuplicateName {
    final trimmed = name.trim().toLowerCase();
    return trimmed.isNotEmpty && existingNames.contains(trimmed);
  }

  int get freeCriticalLimit => criticalLimit ?? AccountCaps.freeCriticalTopics;

  /// Remaining critical topics allowance, or null if unlimited.
  int? get criticalRemaining => criticalLimit == null
      ? null
      : (criticalLimit! - criticalUsed).clamp(0, criticalLimit!);

  CreateTopicState copyWith({
    CapReached? capReached,
    CreateTopicStatus? status,
    CreateTopicStep? step,
    String? name,
    String? tokenName,
    bool? isCritical,
    AlarmAuthorization? alarm,
    String? createdToken,
    Topic? createdTopic,
    String? errorMessage,
    String? serverUrl,
    bool? isFreeTier,
    int? criticalLimit,
    int? criticalUsed,
    Set<String>? existingNames,
    bool? isPlanConfirming,
    bool? isListReady,
    ToolTemplatePick? toolPick,
    bool clearError = false,
  }) {
    return CreateTopicState(
      capReached: clearError ? null : (capReached ?? this.capReached),
      status: status ?? this.status,
      step: step ?? this.step,
      name: name ?? this.name,
      tokenName: tokenName ?? this.tokenName,
      isCritical: isCritical ?? this.isCritical,
      alarm: alarm ?? this.alarm,
      createdToken: createdToken ?? this.createdToken,
      createdTopic: createdTopic ?? this.createdTopic,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      serverUrl: serverUrl ?? this.serverUrl,
      isFreeTier: isFreeTier ?? this.isFreeTier,
      criticalLimit: criticalLimit ?? this.criticalLimit,
      criticalUsed: criticalUsed ?? this.criticalUsed,
      existingNames: existingNames ?? this.existingNames,
      isPlanConfirming: isPlanConfirming ?? this.isPlanConfirming,
      isListReady: isListReady ?? this.isListReady,
      toolPick: toolPick ?? this.toolPick,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CreateTopicState &&
          runtimeType == other.runtimeType &&
          capReached == other.capReached &&
          status == other.status &&
          step == other.step &&
          name == other.name &&
          tokenName == other.tokenName &&
          isCritical == other.isCritical &&
          alarm == other.alarm &&
          createdToken == other.createdToken &&
          createdTopic == other.createdTopic &&
          errorMessage == other.errorMessage &&
          serverUrl == other.serverUrl &&
          isFreeTier == other.isFreeTier &&
          criticalLimit == other.criticalLimit &&
          criticalUsed == other.criticalUsed &&
          setEquals(existingNames, other.existingNames) &&
          isPlanConfirming == other.isPlanConfirming &&
          isListReady == other.isListReady &&
          toolPick == other.toolPick;

  @override
  int get hashCode => Object.hash(
    capReached,
    status,
    step,
    name,
    tokenName,
    isCritical,
    alarm,
    createdToken,
    createdTopic,
    errorMessage,
    serverUrl,
    isFreeTier,
    criticalLimit,
    criticalUsed,
    Object.hashAllUnordered(existingNames),
    isPlanConfirming,
    isListReady,
    toolPick,
  );
}
