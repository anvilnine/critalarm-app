import 'package:critalarm/core/result/result.dart';
import 'package:critalarm/core/usecase/usecase.dart';
import 'package:critalarm/features/topics/domain/entities/topic.dart';
import 'package:critalarm/features/topics/domain/repositories/topic_repository.dart';
import 'package:flutter/foundation.dart';

/// Parameters for creating a new topic.
///
/// Commitment made to Apple: [critical] defaults to `false`.
/// Never change this default.
class CreateTopicParams {
  const CreateTopicParams({
    required this.name,
    this.critical = Topic.defaultCritical,
    this.repeatIntervalS = Topic.defaultRepeatIntervalS,
    this.maxRingS = Topic.defaultMaxRingS,
    this.deskTimerS = Topic.defaultDeskTimerS,
    this.relayContent = Topic.defaultRelayContent,
    this.tokenName,
  });

  final String name;
  final bool critical;
  final int repeatIntervalS;
  final int maxRingS;
  final int deskTimerS;
  final String relayContent;

  /// What to call the token the server mints with the topic. Optional: leave
  /// it off and the server calls it `Token 1`.
  final String? tokenName;
}

/// Usecase to create a new topic on the server.
class CreateTopicUsecase implements UseCase<CreateTopicParams, Topic> {
  const CreateTopicUsecase(this._repository, {this.onCreated});

  final TopicRepository _repository;

  /// Told about a topic the server just made from this phone. The silent
  /// topic reminder (idea 2) counts its 24 hours from here.
  final Future<void> Function(Topic topic)? onCreated;

  @override
  Future<AppResult<Topic>> call(CreateTopicParams params) async {
    final result = await _repository.createTopic(
      name: params.name,
      critical: params.critical,
      repeatIntervalS: params.repeatIntervalS,
      maxRingS: params.maxRingS,
      deskTimerS: params.deskTimerS,
      relayContent: params.relayContent,
      tokenName: params.tokenName,
    );
    final topic = result.getOrNull();
    if (topic != null) {
      // The server already made the topic. A failure here (say, a
      // preference write that throws) must not turn that success into a
      // thrown exception for the caller.
      try {
        await onCreated?.call(topic);
      } on Object catch (error) {
        debugPrint(
          'CreateTopicUsecase: onCreated failed: ${error.runtimeType}',
        );
      }
    }
    return result;
  }
}
