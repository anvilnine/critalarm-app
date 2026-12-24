package app.critalarm.alarm

import app.critalarm.sound.AlarmSoundSource
import app.critalarm.sound.AlarmSoundStore
import app.critalarm.storage.BootMigration
import app.critalarm.storage.InMemoryPreferences
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

class AlarmFallbackTest {
    @get:Rule
    val temp = TemporaryFolder()

    private val default = "assets/sounds/classic_siren.ogg"

    @Test
    fun aBrokenImportFallsBackToTheBundledDefault() {
        assertEquals(
            AlarmSoundSource.Asset(default),
            AlarmFallback.next(AlarmSoundSource.Imported("/data/user_1.mp3"), default),
        )
    }

    @Test
    fun aBrokenBundledSoundFallsBackToTheDefault() {
        assertEquals(
            AlarmSoundSource.Asset(default),
            AlarmFallback.next(AlarmSoundSource.Asset("assets/sounds/submarine_dive_horn.ogg"), default),
        )
    }

    @Test
    fun aDrawnSoundThatWillNotOpenFallsBackToTheRealDefault() {
        // There, so it is drawn, but no decoder reads it.
        val broken = File(temp.root, "user_1.wav").apply { writeText("not audio") }
        val prefs = InMemoryPreferences()
        prefs.edit().apply {
            BootMigration.putValue(this, "flutter.alarm_sound_default", "random_liked")
            BootMigration.putValue(this, "flutter.alarm_sound_liked", """["user_1"]""")
            BootMigration.putValue(this, "flutter.alarm_sound_user_list", """[{"id":"user_1","path":"${broken.path}"}]""")
        }.commit()

        val drawn = AlarmSoundStore.resolveFromPrefs(prefs, temp.root, null).picked.second
        assertEquals(AlarmSoundSource.Imported(broken.path), drawn)
        val real = AlarmSoundStore.assetPathFor(AlarmSoundStore.FALLBACK_ID)
        assertEquals(AlarmSoundSource.Asset(real), AlarmFallback.next(drawn, real))
    }

    @Test
    fun whenTheDefaultFailsThereIsNothingLeft() {
        assertNull(AlarmFallback.next(AlarmSoundSource.Asset(default), default))
    }
}
