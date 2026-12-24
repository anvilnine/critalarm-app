package app.critalarm.storage

import android.content.Context
import android.content.SharedPreferences

/**
 * What this device knows about one incident, kept on disk because the cards are
 * built with no Flutter engine running.
 *
 * Kept in device-protected storage ([BootStorage.INCIDENTS]), because a
 * phone that restarted overnight re-sets the chain from here before anyone
 * unlocks it. Nothing in it is a token or account data.
 *
 * Two flags and two instants. The flags are what a late network answer checks
 * before it puts a card back: a fetch started at 0s can land at 10s, by which
 * time the user may have stopped the alarm, closed the incident, or both.
 */
class IncidentDeliveryStore internal constructor(private val preferences: SharedPreferences) {
    constructor(context: Context) :
        this(BootStorage.prefs(context, BootStorage.INCIDENTS))

    fun isActive(incidentId: String) = preferences.getBoolean("active:$incidentId", false)
    fun isAcknowledged(incidentId: String) = preferences.getBoolean("acknowledged:$incidentId", false)

    /** True once a close has gone through. A closed incident has no card at all. */
    fun isClosed(incidentId: String) = preferences.getBoolean("closed:$incidentId", false)

    /** When the user stopped the alarm, or null when they have not. */
    fun acknowledgedAtMillis(incidentId: String): Long? =
        preferences.getLong("acked_at:$incidentId", 0L).takeIf { it > 0L }

    /**
     * The desk timer end the server sent back with the ack, or null when it
     * sent none. An absolute instant beats counting a cached duration from the
     * device clock: a 409 means another device acked earlier and the wait is
     * already part spent.
     */
    fun deskTimerFiresAtMillis(incidentId: String): Long? =
        preferences.getLong("desk_timer_fires_at:$incidentId", 0L).takeIf { it > 0L }

    /**
     * Every incident this device has acked and not closed, which is every
     * incident with a status card still up.
     *
     * Read off the `acknowledged:` keys, the same prefix style the getters
     * above use. Dart asks for this on launch and takes down the cards the
     * server says are over.
     */
    fun acknowledgedIncidentIds(): List<String> = preferences.all.keys
        .filter { it.startsWith("acknowledged:") }
        .map { it.removePrefix("acknowledged:") }
        .filter { it.isNotEmpty() && isAcknowledged(it) && !isClosed(it) }

    /**
     * Every incident this device has open and has not acked: the `active:`
     * flag is set when a push rings one and removed by the ack. While one is
     * in here the phone can still ring for it, even when nothing is playing
     * this second, because a re-arm is waiting.
     */
    fun activeIncidentIds(): List<String> = preferences.all.keys
        .filter { it.startsWith("active:") }
        .map { it.removePrefix("active:") }
        .filter { it.isNotEmpty() && isActive(it) }

    fun activate(incidentId: String, reopen: Boolean = false) {
        preferences.edit().putBoolean("active:$incidentId", true).apply {
            if (reopen) {
                remove("acknowledged:$incidentId")
                remove("closed:$incidentId")
                remove("acked_at:$incidentId")
                remove("desk_timer_fires_at:$incidentId")
                remove("local_acked_at:$incidentId")
            }
        }.apply()
    }

    /**
     * Drops the active flag and nothing else. For an incident this phone can
     * no longer ring for because `ring_until` has passed: it was never acked
     * and it was never closed, so neither of those belongs here.
     */
    fun deactivate(incidentId: String) {
        preferences.edit().remove("active:$incidentId").apply()
    }

    fun markAcknowledged(incidentId: String, atMillis: Long = System.currentTimeMillis()) {
        preferences.edit()
            .putBoolean("acknowledged:$incidentId", true)
            .putLong("acked_at:$incidentId", atMillis)
            .remove("active:$incidentId")
            .apply()
    }

    fun markLocallyAcknowledged(incidentId: String, atMillis: Long = System.currentTimeMillis()) {
        markAcknowledged(incidentId, atMillis)
        preferences.edit().putLong("local_acked_at:$incidentId", atMillis).apply()
    }

    fun locallyAcknowledgedAtMillis(incidentId: String): Long? =
        preferences.getLong("local_acked_at:$incidentId", 0L).takeIf { it > 0L }

    /**
     * A closed incident is also an acknowledged one, so a repeat push that
     * crosses the close still gets dropped instead of ringing.
     */
    fun markClosed(incidentId: String, atMillis: Long = System.currentTimeMillis()) {
        preferences.edit()
            .putBoolean("closed:$incidentId", true)
            .putBoolean("acknowledged:$incidentId", true)
            // Dated, because [prune] reads this to tell an incident that
            // finished weeks ago from one that finished a minute ago. A close
            // that follows an ack keeps the ack's instant.
            .putLong("acked_at:$incidentId", acknowledgedAtMillis(incidentId) ?: atMillis)
            .remove("active:$incidentId")
            .apply()
    }

    fun rememberDeskTimerFiresAt(incidentId: String, millis: Long) {
        preferences.edit().putLong("desk_timer_fires_at:$incidentId", millis).apply()
    }

    /**
     * The last instant this phone may ring for the incident on its own, from
     * `ring_until` on the alarm push (api.md §5.2), or null when no push
     * carried one. The re-arm needs it with no network call, so it is written
     * here the moment the push lands.
     *
     * Null is also the answer for the onboarding demo, which no server sent.
     */
    fun ringUntilMillis(incidentId: String): Long? =
        preferences.getLong("ring_until:$incidentId", 0L).takeIf { it > 0L }

    /**
     * Which topic the incident is on, learned from the content fetch. The push
     * itself does not carry it (api.md §5.2), and it is what the re-arm reads
     * the repeat interval and the critical switch from.
     */
    fun topicOf(incidentId: String): String? =
        preferences.getString("topic:$incidentId", null)?.takeIf(String::isNotEmpty)

    /**
     * The incident's ring generation: a number every push that arms a ring
     * for it moves on. An answer from the server asked for under an older
     * generation may be about an earlier stage (a reopen came since), so it
     * may not end the ring. Stop's own re-arm leaves it alone. Pushes carry
     * no `opened_at` (api.md §5.2), so this is the stage mark the phone has.
     * Read and moved only under [app.critalarm.push.RingLocks].
     *
     * A value never comes back for the same incident. [prune] drops the
     * keys of old incidents, and a reopen can arm one of them again; that
     * restarted from zero, so an answer held since the first stage could
     * match the new ring and stop it. An incident with no stored value reads
     * as the floor instead: the highest generation [prune] ever dropped. The
     * value only ever goes up, and every push moves it on by at least one.
     */
    fun ringGeneration(incidentId: String): Long =
        preferences.getLong("$GENERATION_PREFIX$incidentId", 0L).takeIf { it > 0L }
            ?: preferences.getLong(GENERATION_FLOOR, 0L)

    /** Moves the generation on by one, written before the call returns. */
    fun bumpRingGeneration(incidentId: String): Long {
        val next = ringGeneration(incidentId) + 1
        preferences.edit().putLong("$GENERATION_PREFIX$incidentId", next).commit()
        return next
    }

    fun rememberRingUntil(incidentId: String, millis: Long) {
        preferences.edit().putLong("ring_until:$incidentId", millis).apply()
    }

    fun rememberTopic(incidentId: String, topic: String) {
        if (topic.isEmpty()) return
        preferences.edit().putString("topic:$incidentId", topic).apply()
    }

    /**
     * The title and body the incident's rings were last set with. A reboot
     * drops every alarm and the text that rode on it, so the chain set again
     * after one reads it back from here. A null keeps what was there.
     */
    fun rememberContent(incidentId: String, title: String?, body: String?) {
        if (title == null && body == null) return
        preferences.edit().apply {
            title?.let { putString("$TITLE_PREFIX$incidentId", it) }
            body?.let { putString("$BODY_PREFIX$incidentId", it) }
        }.apply()
    }

    fun titleOf(incidentId: String): String? =
        preferences.getString("$TITLE_PREFIX$incidentId", null)?.takeIf(String::isNotEmpty)

    fun bodyOf(incidentId: String): String? =
        preferences.getString("$BODY_PREFIX$incidentId", null)?.takeIf(String::isNotEmpty)

    /**
     * The server the incident's alarm push came from. A chain set again after
     * a reboot needs it for its rings, before the session can be read.
     */
    fun rememberServer(incidentId: String, server: String) {
        if (server.isEmpty()) return
        preferences.edit().putString("$SERVER_PREFIX$incidentId", server).apply()
    }

    fun serverOf(incidentId: String): String? =
        preferences.getString("$SERVER_PREFIX$incidentId", null)?.takeIf(String::isNotEmpty)

    /**
     * The sound a random choice drew when the incident first rang, or null
     * when none was drawn. Every later ring of the incident plays it again.
     */
    fun drawnSoundOf(incidentId: String): String? =
        preferences.getString("$DRAWN_SOUND_PREFIX$incidentId", null)?.takeIf(String::isNotEmpty)

    /** The drawn sound that rang last, for any incident, so the next draw is another one. */
    fun lastDrawnSound(): String? = preferences.getString(LAST_DRAWN_SOUND, null)

    /** [incidentId] is null for a ring that belongs to no incident. */
    fun rememberDrawnSound(incidentId: String?, soundId: String) {
        preferences.edit().apply {
            incidentId?.let { putString("$DRAWN_SOUND_PREFIX$it", soundId) }
            putString(LAST_DRAWN_SOUND, soundId)
        }.apply()
    }

    /**
     * The boot count the chains were last set again for, so the boot that
     * follows the unlock does not set them a second time.
     */
    fun rearmedBootCount(): Int? =
        preferences.getInt(REARMED_BOOT, -1).takeIf { it >= 0 }

    fun rememberRearmedBoot(bootCount: Int) {
        preferences.edit().putInt(REARMED_BOOT, bootCount).commit()
    }

    internal data class DebugEntry(
        val incidentId: String,
        val active: Boolean,
        val acknowledged: Boolean,
        val closed: Boolean,
        val acknowledgedAtMillis: Long?,
        val locallyAcknowledgedAtMillis: Long?,
        val deskTimerFiresAtMillis: Long?,
        val ringUntilMillis: Long?,
        val chain: StoredChain?,
        val topic: String?,
    )

    internal fun debugEntries(): List<DebugEntry> = incidentIds().map { incidentId ->
        DebugEntry(
            incidentId, isActive(incidentId), isAcknowledged(incidentId), isClosed(incidentId),
            acknowledgedAtMillis(incidentId), locallyAcknowledgedAtMillis(incidentId),
            deskTimerFiresAtMillis(incidentId), ringUntilMillis(incidentId),
            chainOf(incidentId), topicOf(incidentId),
        )
    }

    /**
     * The rings this phone set for itself for the incident, or null when it
     * holds none. One record per incident: a new chain replaces the old one.
     */
    fun chainOf(incidentId: String): StoredChain? =
        StoredChain.parse(preferences.getString("$CHAIN_PREFIX$incidentId", null))

    fun rememberChain(incidentId: String, chain: StoredChain) {
        preferences.edit().putString("$CHAIN_PREFIX$incidentId", chain.format()).apply()
    }

    fun clearChain(incidentId: String) {
        preferences.edit().remove("$CHAIN_PREFIX$incidentId").apply()
    }

    /** Every incident with a chain on record, for the sweeps. */
    fun chainIncidentIds(): List<String> = preferences.all.keys
        .filter { it.startsWith(CHAIN_PREFIX) }
        .map { it.removePrefix(CHAIN_PREFIX) }
        .filter { it.isNotEmpty() }

    internal fun clearAcknowledgedMarks() {
        val edit = preferences.edit()
        incidentIds().forEach { incidentId ->
            edit.remove("local_acked_at:$incidentId")
        }
        edit.apply()
    }

    /**
     * Drops every key of every incident past the retention window. See
     * [DeliveryRetention] for the window and why it is that long.
     *
     * Called on launch, from the same channel call that reads
     * [acknowledgedIncidentIds], because that list is the thing that grew: a
     * purged incident answers 404 for good, and each one cost another server
     * call on every cold start.
     */
    fun prune(nowMillis: Long = System.currentTimeMillis()) = synchronized(PRUNE_LOCK) {
        for (incidentId in incidentIds()) {
            // Under the incident's lock, the one push arming takes, so a
            // reopen cannot move the generation between the read below and
            // the removal.
            synchronized(app.critalarm.push.RingLocks.of(incidentId)) {
                val stale = DeliveryRetention.isStale(
                    acknowledged = isAcknowledged(incidentId),
                    closed = isClosed(incidentId),
                    ackedAtMillis = acknowledgedAtMillis(incidentId),
                    nowMillis = nowMillis,
                )
                if (!stale) return@synchronized
                val edit = preferences.edit()
                // The floor goes up in the same write that drops the value,
                // so no read can see the incident go back to a lower one.
                val floor = maxOf(
                    preferences.getLong(GENERATION_FLOOR, 0L),
                    ringGeneration(incidentId),
                )
                edit.putLong(GENERATION_FLOOR, floor)
                for (prefix in PREFIXES) edit.remove("$prefix$incidentId")
                edit.apply()
            }
        }
    }

    /** Every incident this store holds anything about. */
    private fun incidentIds(): Set<String> = preferences.all.keys
        .mapNotNull { key ->
            PREFIXES.firstOrNull { key.startsWith(it) }?.let { key.removePrefix(it) }
        }
        .filter { it.isNotEmpty() }
        .toSet()

    private companion object {
        const val GENERATION_PREFIX = "ring_generation:"

        const val CHAIN_PREFIX = "chain:"

        const val TITLE_PREFIX = "title:"

        const val BODY_PREFIX = "body:"

        const val SERVER_PREFIX = "server:"

        const val DRAWN_SOUND_PREFIX = "drawn_sound:"

        /** No incident prefix, so [prune] never drops it. */
        const val LAST_DRAWN_SOUND = "last_drawn_sound"

        /** No incident prefix, so [prune] never drops it. */
        const val REARMED_BOOT = "rearmed_boot_count"

        /** No incident prefix, so [prune] never drops it. */
        const val GENERATION_FLOOR = "ring_generation_floor"

        /** One prune at a time, because the floor is shared by every incident. */
        val PRUNE_LOCK = Any()

        val PREFIXES = listOf(
            "active:",
            "acknowledged:",
            "closed:",
            "acked_at:",
            "desk_timer_fires_at:",
            "ring_until:",
            "topic:",
            // Written by the single re-arm before the chain replaced it.
            // Only kept here so a phone that updated drops the old keys.
            "rearm_fires_at:",
            "local_acked_at:",
            GENERATION_PREFIX,
            CHAIN_PREFIX,
            TITLE_PREFIX,
            BODY_PREFIX,
            SERVER_PREFIX,
            DRAWN_SOUND_PREFIX,
        )
    }
}

/**
 * One chain as it is kept on disk: its kind (`ring` or `desk`), the instant
 * it may not ring past, the interval it was set with, and every slot's
 * instant in order. A slot's place in [slots] is its index, which is part of
 * its alarm's request code.
 */
data class StoredChain(
    val kind: String,
    val untilMillis: Long,
    val intervalS: Int,
    val slots: List<Long>,
) {
    fun format(): String = "$kind|$untilMillis|$intervalS|${slots.joinToString(",")}"

    companion object {
        fun parse(raw: String?): StoredChain? {
            val parts = raw?.split('|') ?: return null
            if (parts.size != 4 || parts[0].isEmpty()) return null
            val until = parts[1].toLongOrNull() ?: return null
            val interval = parts[2].toIntOrNull() ?: return null
            val slots = if (parts[3].isEmpty()) {
                emptyList()
            } else {
                parts[3].split(',').map { it.toLongOrNull() ?: return null }
            }
            return StoredChain(parts[0], until, interval, slots)
        }
    }
}
