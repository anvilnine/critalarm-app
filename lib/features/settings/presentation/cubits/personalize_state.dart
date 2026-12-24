import 'package:critalarm/core/sound/alarm_sound.dart';
import 'package:critalarm/features/settings/domain/personalize/personalize_rules.dart';
import 'package:flutter/foundation.dart';

/// What the Personalize page is showing.
@immutable
class PersonalizeState {
  const PersonalizeState({
    this.isLoading = true,
    this.builtIn = const [],
    this.userSounds = const [],
    this.otherSounds = const [],
    this.defaultSoundId = '',
    this.liked = const {},
    this.playingSoundId,
    this.tried,
  });

  final bool isLoading;

  /// The bundled catalogue, in its own order.
  final List<AlarmSound> builtIn;

  /// The sounds the user brought in, oldest first.
  final List<AlarmSound> userSounds;

  /// What else can be the default: the two draws, then the downloaded
  /// pack sounds.
  final List<AlarmSound> otherSounds;

  /// The ids of the liked sounds.
  final Set<String> liked;

  /// The saved default: what really rings.
  final String defaultSoundId;

  /// The sound playing in the preview right now.
  final String? playingSoundId;

  /// A locked option being tried. Never saved.
  final PersonalizeTry? tried;

  /// The Sound strip, for whether own sounds are locked right now. The
  /// caller asks the access layer; nothing here reads a plan.
  SoundStrip soundStrip({required bool ownSoundsLocked}) => soundStripFor(
    builtIn: builtIn,
    userSounds: userSounds,
    others: otherSounds,
    liked: liked,
    defaultId: defaultSoundId,
    ownSoundsLocked: ownSoundsLocked,
  );

  AlarmSound? soundById(String? id) {
    if (id == null) return null;
    for (final sound in [...builtIn, ...otherSounds, ...userSounds]) {
      if (sound.id == id) return sound;
    }
    return null;
  }

  /// The sound the play button on the preview plays: the one being tried,
  /// or else the sound that really rings.
  AlarmSound? chosenSound({required bool ownSoundsLocked}) {
    final triedSound = soundById(tried?.optionId);
    return triedSound ?? soundStrip(ownSoundsLocked: ownSoundsLocked).current;
  }

  bool get isPlaying => playingSoundId != null;

  PersonalizeState copyWith({
    bool? isLoading,
    List<AlarmSound>? builtIn,
    List<AlarmSound>? userSounds,
    List<AlarmSound>? otherSounds,
    String? defaultSoundId,
    Set<String>? liked,
    String? playingSoundId,
    bool clearPlaying = false,
    PersonalizeTry? tried,
    bool clearTried = false,
  }) => PersonalizeState(
    isLoading: isLoading ?? this.isLoading,
    builtIn: builtIn ?? this.builtIn,
    userSounds: userSounds ?? this.userSounds,
    otherSounds: otherSounds ?? this.otherSounds,
    defaultSoundId: defaultSoundId ?? this.defaultSoundId,
    liked: liked ?? this.liked,
    playingSoundId: clearPlaying ? null : playingSoundId ?? this.playingSoundId,
    tried: clearTried ? null : tried ?? this.tried,
  );
}
