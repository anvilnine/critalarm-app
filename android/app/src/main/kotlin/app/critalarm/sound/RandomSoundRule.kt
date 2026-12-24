package app.critalarm.sound

import kotlin.random.Random

/**
 * The two saved choices that are a draw and not one sound, and how a draw is
 * made. `RandomSoundRule` in lib/core/sound/own_sound_rule.dart is the same
 * rule for the preview on the sound page; keep the two in step.
 *
 * No Android and no storage here, so the JVM tests can run it.
 */
object RandomSoundRule {
    /** Draws from every sound the phone can ring. `randomAnySoundId` in Dart. */
    const val ANY_ID = "random_any"

    /** Draws from the liked sounds. `randomLikedSoundId` in Dart. */
    const val LIKED_ID = "random_liked"

    fun isRandom(soundId: String): Boolean = soundId == ANY_ID || soundId == LIKED_ID

    /**
     * The ids [choiceId] draws from. [soundIds] is every sound that can ring
     * right now: the caller leaves out a sound whose file is gone.
     *
     * The liked draw is the draw from any sound while it is locked or when no
     * liked sound is left, so an alarm always has something to ring.
     */
    fun pool(
        choiceId: String,
        soundIds: List<String>,
        liked: Set<String>,
        ownLocked: Boolean,
        likedLocked: Boolean,
    ): List<String> {
        val any = soundIds.distinct().filter { !(ownLocked && AlarmSoundStore.isOwnSound(it)) }
        if (choiceId != LIKED_ID || likedLocked) return any
        return any.filter(liked::contains).ifEmpty { any }
    }

    /**
     * One id out of [pool], or null when it is empty. [lastId] rang last, and
     * is not drawn again while the pool holds another.
     */
    fun draw(pool: List<String>, random: Random, lastId: String?): String? {
        val from = if (pool.size < 2) pool else pool.filter { it != lastId }
        return from.randomOrNull(random)
    }
}
