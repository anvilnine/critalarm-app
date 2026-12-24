import 'package:flutter/foundation.dart';

/// Saved in place of a sound id: each alarm rings a sound drawn from every
/// sound the phone can ring. No sound file ever has this id. Native code
/// reads the same word, so it can never change.
const String randomAnySoundId = 'random_any';

/// Saved in place of a sound id: each alarm rings a sound drawn from the
/// liked sounds. No sound file ever has this id. Native code reads the same
/// word, so it can never change.
const String randomLikedSoundId = 'random_liked';

/// True for a saved choice that is a draw, not one sound.
bool isRandomSoundId(String soundId) =>
    soundId == randomAnySoundId || soundId == randomLikedSoundId;

/// Which sound rings for which topic, plus the one used when a topic has no
/// choice of its own, and the sounds the user liked.
///
/// This is a plain value with no storage and no plugins behind it, so the
/// fallback rule can be tested on its own.
@immutable
class SoundAssignments {
  const SoundAssignments({
    required this.defaultSoundId,
    this.perTopic = const {},
    this.liked = const {},
  });

  /// Rings for any topic that has not picked its own sound.
  final String defaultSoundId;

  /// Topic name to sound id. A topic missing from here uses the default.
  final Map<String, String> perTopic;

  /// The ids of the liked sounds: one list for the whole app, and the pool
  /// [randomLikedSoundId] draws from.
  final Set<String> liked;

  String soundIdFor(String topicName) => perTopic[topicName] ?? defaultSoundId;

  SoundAssignments withDefault(String soundId) => SoundAssignments(
    defaultSoundId: soundId,
    perTopic: perTopic,
    liked: liked,
  );

  /// Adds [soundId] to the liked sounds, or takes it out. A draw is not a
  /// sound and is never liked.
  SoundAssignments withLiked(String soundId, {required bool isLiked}) {
    if (isRandomSoundId(soundId)) return this;
    return SoundAssignments(
      defaultSoundId: defaultSoundId,
      perTopic: perTopic,
      liked: isLiked
          ? {...liked, soundId}
          : {
              for (final id in liked)
                if (id != soundId) id,
            },
    );
  }

  /// Passing null for [soundId] puts the topic back on the default.
  SoundAssignments withTopicSound(String topicName, String? soundId) {
    final next = Map<String, String>.from(perTopic);
    if (soundId == null) {
      next.remove(topicName);
    } else {
      next[topicName] = soundId;
    }
    return SoundAssignments(
      defaultSoundId: defaultSoundId,
      perTopic: next,
      liked: liked,
    );
  }

  /// A sound was deleted. Everything still pointing at it falls back.
  ///
  /// A topic falls back to the default. If the deleted sound *was* the
  /// default, the default falls back to [fallbackSoundId], which is the first
  /// bundled sound and can never be deleted. The sound also leaves the
  /// liked sounds.
  SoundAssignments withSoundDeleted(
    String soundId, {
    required String fallbackSoundId,
  }) {
    final nextDefault = defaultSoundId == soundId
        ? fallbackSoundId
        : defaultSoundId;
    final next = <String, String>{
      for (final entry in perTopic.entries)
        if (entry.value != soundId) entry.key: entry.value,
    };
    return SoundAssignments(
      defaultSoundId: nextDefault,
      perTopic: next,
      liked: {
        for (final id in liked)
          if (id != soundId) id,
      },
    );
  }

  /// Sounds that no longer ship. The default and every topic on one of
  /// [removedIds] move to [replacementId]. A topic moves to [replacementId]
  /// itself, not to the default, so it keeps a sound of its own. A removed
  /// sound leaves the liked sounds: nobody liked the replacement.
  SoundAssignments withRemovedSoundsReplaced(
    Set<String> removedIds, {
    required String replacementId,
  }) {
    String replace(String id) => removedIds.contains(id) ? replacementId : id;
    return SoundAssignments(
      defaultSoundId: replace(defaultSoundId),
      perTopic: {
        for (final entry in perTopic.entries) entry.key: replace(entry.value),
      },
      liked: {
        for (final id in liked)
          if (!removedIds.contains(id)) id,
      },
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SoundAssignments &&
      other.defaultSoundId == defaultSoundId &&
      _sameMap(other.perTopic, perTopic) &&
      other.liked.length == liked.length &&
      other.liked.containsAll(liked);

  @override
  int get hashCode => Object.hash(
    defaultSoundId,
    Object.hashAllUnordered(
      perTopic.entries.map((e) => Object.hash(e.key, e.value)),
    ),
    Object.hashAllUnordered(liked),
  );

  @override
  String toString() =>
      'SoundAssignments(default: $defaultSoundId, perTopic: $perTopic, '
      'liked: $liked)';

  static bool _sameMap(Map<String, String> a, Map<String, String> b) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }
}
