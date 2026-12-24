import 'dart:math';

import 'package:critalarm/core/access/feature_decision.dart';
import 'package:critalarm/core/access/holding.dart';
import 'package:critalarm/core/sound/bundled_sounds.dart';
import 'package:critalarm/core/sound/own_sound_rule.dart';
import 'package:critalarm/core/sound/sound_assignments.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const own = 'user_1700000000000000';
  const otherOwn = 'user_1700000000000001';
  const builtIn = 'submarine_dive_horn';
  const pack = 'pack_library_boxing_bell';

  String rings(
    SoundAssignments saved, {
    required bool locked,
    String? topic,
  }) => OwnSoundRule.ringingSoundId(
    saved: saved,
    ownSoundsLocked: locked,
    topicName: topic,
  );

  group('which decision locks', () {
    test('only a sure locked does', () {
      expect(
        ownSoundsLockedBy(const FeatureDecision.locked(Holding.pro)),
        isTrue,
      );
      expect(ownSoundsLockedBy(const FeatureDecision.open()), isFalse);
      expect(
        ownSoundsLockedBy(const FeatureDecision.confirming(Holding.pro)),
        isFalse,
      );
      expect(
        ownSoundsLockedBy(const FeatureDecision.unread(Holding.pro)),
        isFalse,
      );
    });
  });

  group('own sound on the topic, built-in default', () {
    const saved = SoundAssignments(
      defaultSoundId: builtIn,
      perTopic: {'prod': own},
    );

    test('open: the own sound rings', () {
      expect(rings(saved, locked: false, topic: 'prod'), own);
    });

    test('locked: the default rings', () {
      expect(rings(saved, locked: true, topic: 'prod'), builtIn);
    });

    test('unread: the own sound rings', () {
      final locked = ownSoundsLockedBy(
        const FeatureDecision.unread(Holding.pro),
      );
      expect(rings(saved, locked: locked, topic: 'prod'), own);
    });

    test('a topic with no choice rings the default either way', () {
      expect(rings(saved, locked: false, topic: 'staging'), builtIn);
      expect(rings(saved, locked: true, topic: 'staging'), builtIn);
    });
  });

  group('own sound as the default', () {
    const saved = SoundAssignments(
      defaultSoundId: own,
      perTopic: {'prod': builtIn},
    );

    test('open: the own sound rings for the default', () {
      expect(rings(saved, locked: false), own);
      expect(rings(saved, locked: false, topic: 'staging'), own);
    });

    test('locked: the fallback rings for the default', () {
      expect(rings(saved, locked: true), BundledSounds.fallbackId);
      expect(rings(saved, locked: true, topic: 'staging'), 'loop_ascend');
    });

    test('a topic on a built-in sound keeps it either way', () {
      expect(rings(saved, locked: false, topic: 'prod'), builtIn);
      expect(rings(saved, locked: true, topic: 'prod'), builtIn);
    });

    test('unread: the own sound rings', () {
      final locked = ownSoundsLockedBy(
        const FeatureDecision.unread(Holding.pro),
      );
      expect(rings(saved, locked: locked), own);
    });
  });

  group('own sound on the topic and as the default', () {
    const saved = SoundAssignments(
      defaultSoundId: otherOwn,
      perTopic: {'prod': own},
    );

    test('open: each rings its own', () {
      expect(rings(saved, locked: false, topic: 'prod'), own);
      expect(rings(saved, locked: false), otherOwn);
    });

    test('locked: the fallback rings for both', () {
      expect(rings(saved, locked: true, topic: 'prod'), 'loop_ascend');
      expect(rings(saved, locked: true), 'loop_ascend');
    });
  });

  group('no own sound anywhere', () {
    const saved = SoundAssignments(
      defaultSoundId: builtIn,
      perTopic: {'prod': pack},
    );

    test('nothing changes, locked or open', () {
      for (final locked in [true, false]) {
        expect(rings(saved, locked: locked, topic: 'prod'), pack);
        expect(rings(saved, locked: locked), builtIn);
        expect(rings(saved, locked: locked, topic: 'staging'), builtIn);
      }
    });
  });

  group('a store pack sound is free', () {
    test('a locked own topic sound falls to a pack default', () {
      const saved = SoundAssignments(
        defaultSoundId: pack,
        perTopic: {'prod': own},
      );
      expect(rings(saved, locked: true, topic: 'prod'), pack);
    });
  });

  group('the whole set as it rings', () {
    const saved = SoundAssignments(
      defaultSoundId: own,
      perTopic: {'prod': otherOwn, 'staging': builtIn},
    );

    test('locked: no own sound is left, and the saved value is untouched', () {
      final ringing = OwnSoundRule.ringing(saved: saved, ownSoundsLocked: true);
      expect(
        ringing,
        const SoundAssignments(
          defaultSoundId: 'loop_ascend',
          perTopic: {'prod': 'loop_ascend', 'staging': builtIn},
        ),
      );
      expect(saved.defaultSoundId, own);
      expect(saved.perTopic, {'prod': otherOwn, 'staging': builtIn});
    });

    test('open: the same as what is saved', () {
      expect(
        OwnSoundRule.ringing(saved: saved, ownSoundsLocked: false),
        saved,
      );
    });

    test('whatever is saved, a locked ring is never an own sound', () {
      const ids = [own, otherOwn, builtIn, pack, 'classic_siren'];
      for (final defaultId in ids) {
        for (final topicId in ids) {
          final each = SoundAssignments(
            defaultSoundId: defaultId,
            perTopic: {'prod': topicId},
          );
          for (final topic in [null, 'prod', 'other']) {
            final id = rings(each, locked: true, topic: topic);
            expect(isOwnSoundId(id), isFalse, reason: '$each $topic');
          }
        }
      }
    });
  });

  group('a saved draw', () {
    test('the draw from any sound rings as itself, locked or open', () {
      const saved = SoundAssignments(
        defaultSoundId: builtIn,
        perTopic: {'prod': randomAnySoundId},
      );
      for (final locked in [true, false]) {
        expect(rings(saved, locked: locked, topic: 'prod'), randomAnySoundId);
      }
    });

    test('the liked draw rings as itself while open with a sound liked', () {
      const saved = SoundAssignments(
        defaultSoundId: randomLikedSoundId,
        perTopic: {'prod': randomLikedSoundId},
        liked: {builtIn},
      );
      expect(rings(saved, locked: false), randomLikedSoundId);
      expect(rings(saved, locked: false, topic: 'prod'), randomLikedSoundId);
    });

    test('locked, or with nothing liked, it rings as the draw from any '
        'sound and the saved choice stays', () {
      const lapsed = SoundAssignments(
        defaultSoundId: randomLikedSoundId,
        perTopic: {'prod': randomLikedSoundId},
        liked: {builtIn},
      );
      expect(rings(lapsed, locked: true), randomAnySoundId);
      expect(rings(lapsed, locked: true, topic: 'prod'), randomAnySoundId);
      expect(lapsed.defaultSoundId, randomLikedSoundId);

      const empty = SoundAssignments(defaultSoundId: randomLikedSoundId);
      expect(rings(empty, locked: false), randomAnySoundId);
      expect(
        OwnSoundRule.ringing(saved: empty, ownSoundsLocked: false).liked,
        isEmpty,
      );
    });
  });

  group('the pool a draw picks from', () {
    const all = [builtIn, 'classic_siren', pack, own, otherOwn];

    List<String> pool(
      String choice, {
      Set<String> liked = const {},
      bool ownLocked = false,
      bool likedLocked = false,
    }) => RandomSoundRule.pool(
      choiceId: choice,
      soundIds: all,
      liked: liked,
      ownSoundsLocked: ownLocked,
      likedLocked: likedLocked,
    );

    test('any sound: every sound, without own sounds while locked', () {
      expect(pool(randomAnySoundId), all);
      expect(
        pool(randomAnySoundId, ownLocked: true),
        [builtIn, 'classic_siren', pack],
      );
    });

    test('liked: only the liked sounds the phone still has', () {
      expect(
        pool(randomLikedSoundId, liked: {pack, own, 'user_gone'}),
        [pack, own],
      );
    });

    test('liked: a locked own sound is left out even when it is liked', () {
      expect(
        pool(randomLikedSoundId, liked: {pack, own}, ownLocked: true),
        [pack],
      );
    });

    test('liked falls back to any sound: locked, nothing liked, or no '
        'liked sound left to draw', () {
      expect(
        pool(
          randomLikedSoundId,
          liked: {pack},
          ownLocked: true,
          likedLocked: true,
        ),
        [builtIn, 'classic_siren', pack],
      );
      expect(pool(randomLikedSoundId), all);
      expect(pool(randomLikedSoundId, liked: {'user_gone'}), all);
      // The only liked sound is an own one, and own sounds are locked.
      expect(
        pool(randomLikedSoundId, liked: {own}, ownLocked: true),
        [builtIn, 'classic_siren', pack],
      );
    });

    test('a draw is never in a pool', () {
      expect(
        RandomSoundRule.pool(
          choiceId: randomAnySoundId,
          soundIds: [randomAnySoundId, randomLikedSoundId, builtIn],
          liked: const {randomAnySoundId},
          ownSoundsLocked: false,
          likedLocked: false,
        ),
        [builtIn],
      );
    });
  });

  group('one draw', () {
    test('never the sound drawn last while the pool holds another', () {
      for (var seed = 0; seed < 50; seed++) {
        final random = Random(seed);
        var last = builtIn;
        for (var i = 0; i < 20; i++) {
          final next = RandomSoundRule.draw(
            pool: const [builtIn, pack],
            random: random,
            lastId: last,
          );
          expect(next, isNot(last), reason: 'seed $seed draw $i');
          last = next!;
        }
      }
    });

    test('every sound of the pool can be drawn', () {
      final random = Random(7);
      final drawn = {
        for (var i = 0; i < 200; i++)
          RandomSoundRule.draw(
            pool: const [builtIn, pack, own],
            random: random,
          ),
      };
      expect(drawn, {builtIn, pack, own});
    });

    test('a pool of one draws it again, and an empty pool draws nothing', () {
      expect(
        RandomSoundRule.draw(
          pool: const [builtIn],
          random: Random(1),
          lastId: builtIn,
        ),
        builtIn,
      );
      expect(RandomSoundRule.draw(pool: const [], random: Random(1)), isNull);
    });
  });
}
