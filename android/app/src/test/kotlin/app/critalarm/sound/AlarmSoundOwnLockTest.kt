package app.critalarm.sound

import android.content.SharedPreferences
import app.critalarm.storage.InMemoryPreferences
import app.critalarm.storage.IncidentDeliveryStore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import kotlin.random.Random

/**
 * What rings while own sounds are locked. The same cases as
 * test/core/sound/own_sound_rule_test.dart, run on the resolver the alarm
 * service calls.
 */
class AlarmSoundOwnLockTest {
    @get:Rule
    val temp = TemporaryFolder()

    // What every chain ends at: Endless climb.
    private val fallback = "loop_ascend" to AlarmSoundSource.Asset("assets/sounds/loop_ascend.ogg")
    private val beep = "submarine_dive_horn" to AlarmSoundSource.Asset("assets/sounds/submarine_dive_horn.ogg")
    private val pack = "pack_library_boxing_bell"

    private lateinit var sounds: File
    private lateinit var own: File
    private lateinit var otherOwn: File

    /** Both own files are on disk, so only the lock can turn them away. */
    private val paths: (String) -> String? = {
        when (it) {
            "user_1" -> own.path
            "user_2" -> otherOwn.path
            else -> null
        }
    }

    private fun rings(ids: List<String>, ownLocked: Boolean) =
        AlarmSoundStore.resolveChain(sounds, ids, ownLocked, importedPath = paths)

    @Before
    fun setUp() {
        sounds = temp.newFolder("sounds")
        own = File(sounds, "user_1.wav").apply { writeBytes(byteArrayOf(1)) }
        otherOwn = File(sounds, "user_2.wav").apply { writeBytes(byteArrayOf(1)) }
    }

    @Test
    fun openAnOwnTopicSoundRings() {
        assertEquals("user_1" to AlarmSoundSource.Imported(own.path), rings(listOf("user_1", "submarine_dive_horn"), false))
    }

    @Test
    fun lockedAnOwnTopicSoundRingsTheBuiltInDefault() {
        assertEquals(beep, rings(listOf("user_1", "submarine_dive_horn"), true))
    }

    @Test
    fun openAnOwnDefaultRings() {
        assertEquals("user_1" to AlarmSoundSource.Imported(own.path), rings(listOf("user_1"), false))
    }

    @Test
    fun lockedAnOwnDefaultRingsTheClassicSiren() {
        assertEquals(fallback, rings(listOf("user_1"), true))
    }

    @Test
    fun lockedOwnOnTheTopicAndAsTheDefaultRingsTheClassicSiren() {
        assertEquals(fallback, rings(listOf("user_1", "user_2"), true))
        assertEquals(
            "user_1" to AlarmSoundSource.Imported(own.path),
            rings(listOf("user_1", "user_2"), false),
        )
    }

    @Test
    fun aBuiltInTopicSoundKeepsRingingOverALockedOwnDefault() {
        assertEquals(beep, rings(listOf("submarine_dive_horn", "user_1"), true))
    }

    @Test
    fun noOwnSoundAnywhereRingsTheSameLockedOrOpen() {
        for (locked in listOf(true, false)) {
            assertEquals(beep, rings(listOf("submarine_dive_horn", "classic_siren"), locked))
            assertEquals("classic_siren" to AlarmSoundSource.Asset("assets/sounds/classic_siren.ogg"), rings(listOf("classic_siren"), locked))
        }
    }

    @Test
    fun aStorePackSoundRingsWhileOwnSoundsAreLocked() {
        File(sounds, "$pack.ogg").writeBytes(byteArrayOf(1))
        assertEquals(pack, rings(listOf(pack, "submarine_dive_horn"), true).first)
        // A locked own topic sound falls to a pack default.
        assertEquals(pack, rings(listOf("user_1", pack), true).first)
    }

    @Test
    fun lockedAnOwnTopicSoundOverAMissingPackDefaultRingsTheClassicSiren() {
        assertEquals(fallback, rings(listOf("user_1", pack), true))
    }

    @Test
    fun lockedNeverRingsAnOwnSoundWhateverIsSaved() {
        val ids = listOf("user_1", "user_2", "submarine_dive_horn", pack, "classic_siren")
        val ownSources = listOf(AlarmSoundSource.Imported(own.path), AlarmSoundSource.Imported(otherOwn.path))
        for (topic in ids + listOf<String?>(null)) {
            for (default in ids) {
                val picked = rings(listOfNotNull(topic, default), true)
                assertFalse("$topic $default", AlarmSoundStore.isOwnSound(picked.first))
                assertFalse("$topic $default", picked.second in ownSources)
            }
        }
    }

    @Test
    fun anEmptyChainStillRingsTheClassicSiren() {
        assertEquals(fallback, rings(emptyList(), true))
        assertEquals(fallback, rings(emptyList(), false))
    }

    @Test
    fun aFlagThatIsMissingOrUnreadableIsNotLocked() {
        assertTrue(AlarmSoundStore.readOwnLocked { true })
        assertFalse(AlarmSoundStore.readOwnLocked { false })
        // SharedPreferences throws this when the key holds another type.
        assertFalse(AlarmSoundStore.readOwnLocked { throw ClassCastException("not a boolean") })
    }

    @Test
    fun theOwnPrefixIsTheOneImportsUse() {
        assertEquals("user_", AlarmSoundStore.OWN_PREFIX)
        assertTrue(AlarmSoundStore.isOwnSound("user_1700000000000000"))
        assertFalse(AlarmSoundStore.isOwnSound("classic_siren"))
        assertFalse(AlarmSoundStore.isOwnSound(pack))
    }

    /** The last step of every chain is a file that ships in the apk. */
    @Test
    fun theFallbackIsBundled() {
        val assetPath = AlarmSoundStore.assetPathFor(AlarmSoundStore.FALLBACK_ID)
        assertTrue("$assetPath is not in the Flutter project", File(flutterProject(), assetPath).exists())
    }

    private fun flutterProject(): File =
        generateSequence(File("").absoluteFile) { it.parentFile }.first { File(it, "pubspec.yaml").exists() }

    /**
     * A sound added to the app and not here would never be drawn. One taken
     * out and left here would be drawn and not open.
     */
    @Test
    fun theBundledListIsTheOneTheAppShipsAndLists() {
        val bundled = AlarmSoundStore.BUNDLED_IDS
        val files = File(flutterProject(), "assets/sounds").listFiles { file -> file.extension == "ogg" }!!
        assertEquals(files.map { it.nameWithoutExtension }.sorted(), bundled.sorted())

        val dart = File(flutterProject(), "lib/core/sound/bundled_sounds.dart").readText()
        val listed = Regex("'([a-z0-9_]+)': Duration\\(").findAll(dart).map { it.groupValues[1] }.toList()
        assertEquals(listed, bundled)
    }

    // The same, read from preferences under the names Dart writes. A key
    // spelled differently on this side would read as "never locked".

    /** `FlutterSharedPreferences` as the alarm service finds it. */
    private fun prefs(
        topicSound: String? = "user_1",
        default: String? = "submarine_dive_horn",
        ownLocked: Any? = null,
        liked: String? = null,
        likedLocked: Boolean? = null,
    ): SharedPreferences {
        val values = mutableMapOf<String, Any?>(
            "flutter.alarm_sound_user_list" to
                """[{"id":"user_1","path":"${own.path}"},{"id":"user_2","path":"${otherOwn.path}"}]""",
        )
        if (default != null) values["flutter.alarm_sound_default"] = default
        if (topicSound != null) values["flutter.alarm_sound_per_topic"] = """{"prod":"$topicSound"}"""
        if (ownLocked != null) values["flutter.alarm_sound_own_locked"] = ownLocked
        if (liked != null) values["flutter.alarm_sound_liked"] = liked
        if (likedLocked != null) values["flutter.alarm_sound_liked_locked"] = likedLocked
        return FakePrefs(values)
    }

    private fun ringsFor(prefs: SharedPreferences, topic: String?) =
        AlarmSoundStore.resolveFromPrefs(prefs, sounds, topic)

    @Test
    fun aRemovedBundledSoundRingsTheFallback() {
        for (removed in listOf("pulsing_klaxon", "pager_beep", "emergency_tone_ladder")) {
            val onTopic = ringsFor(prefs(topicSound = removed), "prod")
            assertEquals(fallback, onTopic.picked)
            val asDefault = ringsFor(prefs(topicSound = null, default = removed), null)
            assertEquals(fallback, asDefault.picked)
            assertTrue(AlarmSoundStore.resolveIn(sounds, removed) { null }.fellBack)
        }
    }

    @Test
    fun theFallbackIsEndlessClimbAndNotARemovedSound() {
        assertEquals("loop_ascend", AlarmSoundStore.FALLBACK_ID)
        assertFalse(AlarmSoundStore.FALLBACK_ID in AlarmSoundStore.REMOVED_IDS)
    }

    @Test
    fun theFlagUnderTheKeyDartWritesLocksATopicOnAnOwnSound() {
        val choice = ringsFor(prefs(ownLocked = true), "prod")
        assertEquals(beep, choice.picked)
        assertEquals("user_1", choice.wanted)
        assertTrue(choice.ownLocked)
    }

    @Test
    fun theSamePrefsWithTheFlagFalseRingTheOwnSound() {
        val choice = ringsFor(prefs(ownLocked = false), "prod")
        assertEquals("user_1" to AlarmSoundSource.Imported(own.path), choice.picked)
        assertFalse(choice.ownLocked)
    }

    @Test
    fun theSamePrefsWithNoFlagRingTheOwnSound() {
        val choice = ringsFor(prefs(), "prod")
        assertEquals("user_1" to AlarmSoundSource.Imported(own.path), choice.picked)
        assertFalse(choice.ownLocked)
    }

    @Test
    fun theFlagLocksAnOwnDefaultForAPushWithNoTopic() {
        val locked = prefs(topicSound = null, default = "user_2", ownLocked = true)
        assertEquals(fallback, ringsFor(locked, null).picked)
        assertEquals(fallback, ringsFor(locked, "staging").picked)
        val open = prefs(topicSound = null, default = "user_2", ownLocked = false)
        assertEquals("user_2" to AlarmSoundSource.Imported(otherOwn.path), ringsFor(open, null).picked)
    }

    @Test
    fun aFlagStoredAsAStringIsNotLockedAndTheAlarmStillResolves() {
        val choice = ringsFor(prefs(ownLocked = "true"), "prod")
        assertFalse(choice.ownLocked)
        assertEquals("user_1" to AlarmSoundSource.Imported(own.path), choice.picked)
    }

    @Test
    fun emptyPreferencesRingTheFallbackLockedOrNot() {
        assertEquals(fallback, ringsFor(FakePrefs(mutableMapOf()), "prod").picked)
        assertEquals(
            fallback,
            ringsFor(FakePrefs(mutableMapOf("flutter.alarm_sound_own_locked" to true)), null).picked,
        )
    }

    // Random choices: the default is a draw, as the service asks for it.

    private fun randomPrefs(
        choice: String,
        liked: String? = null,
        ownLocked: Boolean? = null,
        likedLocked: Boolean? = null,
    ) = prefs(topicSound = null, default = choice, ownLocked = ownLocked, liked = liked, likedLocked = likedLocked)

    /** Every id [prefs] ever rings: enough draws that a sound left out was left out by a rule. */
    private fun drawnFrom(prefs: SharedPreferences): Set<String> {
        val random = Random(1)
        return (1..2000).map {
            AlarmSoundStore.resolveFromPrefs(prefs, sounds, null, random = random).picked.first
        }.toSet()
    }

    private val bundled = AlarmSoundStore.BUNDLED_IDS.toSet()

    @Test
    fun randomAnyDrawsEverySoundWithAFileAndNothingElse() {
        otherOwn.delete()
        File(sounds, "$pack.ogg").writeBytes(byteArrayOf(1))
        // An empty copy, a half-written one and files no list names.
        File(sounds, "pack_library_buzzer_1.ogg").createNewFile()
        File(sounds, "pack_library_buzzer_2.ogg.part").writeBytes(byteArrayOf(1))
        File(sounds, "user_9.wav").writeBytes(byteArrayOf(1))
        File(sounds, "stray.ogg").writeBytes(byteArrayOf(1))

        assertEquals(bundled + "user_1" + pack, drawnFrom(randomPrefs("random_any")))
    }

    @Test
    fun aDrawnSoundComesWithItsOwnFileAndSaysItWasDrawn() {
        val own = ringsFor(randomPrefs("random_liked", liked = """["user_1"]"""), null)
        assertEquals("user_1" to AlarmSoundSource.Imported(this.own.path), own.picked)
        assertEquals("random_liked", own.drawnFrom)
        assertNull(ringsFor(prefs(), "prod").drawnFrom)
    }

    @Test
    fun lockedOwnSoundsAreNeverDrawn() {
        assertEquals(bundled, drawnFrom(randomPrefs("random_any", ownLocked = true)))
        val liked = """["user_1","classic_siren","user_2"]"""
        assertEquals(setOf("classic_siren"), drawnFrom(randomPrefs("random_liked", liked, ownLocked = true)))
    }

    @Test
    fun randomLikedDrawsOnlyLikedSoundsThatAreThere() {
        otherOwn.delete()
        val liked = """["user_1","user_2","$pack","loop_dread","ui_tap","random_any"]"""
        assertEquals(setOf("user_1", "loop_dread"), drawnFrom(randomPrefs("random_liked", liked)))
    }

    @Test
    fun randomLikedWithNothingToDrawOrLockedRingsAsRandomAny() {
        val any = bundled + "user_1" + "user_2"
        for (liked in listOf(null, "", "[]", "not json", """{"a":1}""", """["$pack","user_7"]""")) {
            assertEquals("liked=$liked", any, drawnFrom(randomPrefs("random_liked", liked)))
        }
        assertEquals(any, drawnFrom(randomPrefs("random_liked", """["loop_dread"]""", likedLocked = true)))
        assertEquals(
            setOf("loop_dread"),
            drawnFrom(randomPrefs("random_liked", """["loop_dread"]""", likedLocked = false)),
        )
    }

    private fun ringFor(prefs: SharedPreferences, incident: String?, saved: SharedPreferences, random: Random) =
        AlarmSoundStore.resolveFromPrefs(
            prefs,
            sounds,
            null,
            incidentId = incident,
            // A new store each time, as after the process died.
            draws = IncidentDeliveryStore(saved),
            random = random,
        ).picked.first

    @Test
    fun noSoundRingsForTwoIncidentsInARow() {
        val saved = InMemoryPreferences()
        val random = Random(1)
        val two = randomPrefs("random_liked", """["loop_dread","classic_siren"]""")
        val rung = (1..50).map { ringFor(two, "inc_$it", saved, random) }
        rung.zipWithNext { a, b -> assertNotEquals(a, b) }

        // A pool of one has nothing else to ring.
        val one = randomPrefs("random_liked", """["loop_dread"]""")
        repeat(3) { assertEquals("loop_dread", ringFor(one, "inc_one_$it", saved, random)) }
    }

    @Test
    fun everyRingOfAnIncidentPlaysTheSoundItDrewFirst() {
        val saved = InMemoryPreferences()
        val random = Random(1)
        val any = randomPrefs("random_any")
        val first = ringFor(any, "inc_a", saved, random)
        val second = ringFor(any, "inc_b", saved, random)
        assertNotEquals(first, second)
        // The two overlap and take turns.
        repeat(20) {
            assertEquals(first, ringFor(any, "inc_a", saved, random))
            assertEquals(second, ringFor(any, "inc_b", saved, random))
        }
        // A repeat is what rang last, so the next incident gets another sound.
        repeat(100) {
            assertEquals(first, ringFor(any, "inc_a", saved, random))
            assertNotEquals(first, ringFor(any, "inc_new_$it", saved, random))
        }
    }

    @Test
    fun aDrawThatCanNoLongerRingIsReplacedOnce() {
        val saved = InMemoryPreferences()
        val random = Random(1)
        val liked = """["user_1"]"""
        assertEquals("user_1", ringFor(randomPrefs("random_liked", liked), "inc_a", saved, random))

        val locked = randomPrefs("random_liked", liked, ownLocked = true, likedLocked = true)
        val next = ringFor(locked, "inc_a", saved, random)
        assertTrue(next in bundled)
        repeat(20) { assertEquals(next, ringFor(locked, "inc_a", saved, random)) }
    }

    @Test
    fun aPlainChoiceIgnoresAnEarlierDraw() {
        val saved = InMemoryPreferences()
        ringFor(randomPrefs("random_any"), "inc_a", saved, Random(1))
        val plain = prefs(topicSound = null, default = "submarine_dive_horn")
        repeat(5) { assertEquals("submarine_dive_horn", ringFor(plain, "inc_a", saved, Random(it))) }
    }

    @Test
    fun aTopicCanBeOnADraw() {
        val liked = """["loop_dread"]"""
        val onTopic = ringsFor(prefs(topicSound = "random_liked", default = "classic_siren", liked = liked), "prod")
        assertEquals("loop_dread", onTopic.picked.first)
        // A topic whose own sound is gone rings the default, here a draw.
        val gone = ringsFor(prefs(topicSound = pack, default = "random_liked", liked = liked), "prod")
        assertEquals("loop_dread", gone.picked.first)
        assertEquals("random_liked", gone.drawnFrom)
    }

    @Test
    fun aDrawThatGoesWrongStillRings() {
        // Nothing can be written: the draw rings anyway.
        val readOnly = FakePrefs(emptyMap())
        val liked = randomPrefs("random_liked", """["loop_dread"]""")
        assertEquals("loop_dread", ringFor(liked, "inc_a", readOnly, Random(1)))

        val broken = object : Random() {
            override fun nextBits(bitCount: Int): Int = throw IllegalStateException("no random")
        }
        val choice = AlarmSoundStore.resolveFromPrefs(randomPrefs("random_any"), sounds, null, random = broken)
        assertEquals(fallback, choice.picked)
        assertNull(choice.drawnFrom)
    }

    /** Read-only preferences over a map, typed the way Android's are. */
    private class FakePrefs(private val values: Map<String, Any?>) : SharedPreferences {
        override fun getAll(): MutableMap<String, *> = values.toMutableMap()

        override fun getString(key: String?, defValue: String?): String? =
            if (values.containsKey(key)) values[key] as String? else defValue

        // Throws ClassCastException for another type, as the real one does.
        override fun getBoolean(key: String?, defValue: Boolean): Boolean =
            if (values.containsKey(key)) values[key] as Boolean else defValue

        override fun getStringSet(key: String?, defValues: MutableSet<String>?): MutableSet<String>? = defValues

        override fun getInt(key: String?, defValue: Int): Int = defValue

        override fun getLong(key: String?, defValue: Long): Long = defValue

        override fun getFloat(key: String?, defValue: Float): Float = defValue

        override fun contains(key: String?): Boolean = values.containsKey(key)

        override fun edit(): SharedPreferences.Editor = throw UnsupportedOperationException()

        override fun registerOnSharedPreferenceChangeListener(
            listener: SharedPreferences.OnSharedPreferenceChangeListener?,
        ) = Unit

        override fun unregisterOnSharedPreferenceChangeListener(
            listener: SharedPreferences.OnSharedPreferenceChangeListener?,
        ) = Unit
    }
}
