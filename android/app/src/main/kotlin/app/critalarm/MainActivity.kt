package app.critalarm

import android.app.KeyguardManager
import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.UserManager
import android.provider.Settings
import android.util.Log
import android.view.KeyEvent
import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import app.critalarm.alarm.AlarmChain
import app.critalarm.alarm.AlarmChannel
import app.critalarm.alarm.AlarmForegroundService
import app.critalarm.alarm.AlarmLockRule
import app.critalarm.alarm.LockReleaseAnswers
import app.critalarm.alarm.RingVolumeWatch
import app.critalarm.alarm.RingWindow
import app.critalarm.appicon.AppIconChannel
import app.critalarm.l10n.LocaleChannel
import app.critalarm.notifications.LiveUpdate
import app.critalarm.notifications.NotificationChannels
import app.critalarm.localreminders.LocalReminderChannel
import app.critalarm.links.LinkHandover
import app.critalarm.localreminders.LocalReminderTapIntent
import app.critalarm.makersettings.MakerSettingsChannel
import app.critalarm.motion.MotionSensorChannel
import app.critalarm.sound.IncomingAudioHolder
import app.critalarm.sound.SoundChannel
import app.critalarm.sound.SoundPackChannel
import app.critalarm.storage.BootMirror
import app.critalarm.storage.IncidentDeliveryStore
import app.critalarm.taps.TapGate
import app.critalarm.taps.TapLockRule
import app.critalarm.uisound.UiSoundChannel
import app.critalarm.widgets.WidgetChannel
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity, not FlutterActivity: flutter_local_notifications
// needs a FragmentActivity to show its permission and exact-alarm dialogs, and
// A2's full-screen alarm intent lands on this class.
class MainActivity : FlutterFragmentActivity() {
    private val SETTINGS_CHANNEL = "app.critalarm/settings"
    private var soundChannel: SoundChannel? = null
    private var soundMethods: MethodChannel? = null
    private var soundPacks: SoundPackChannel? = null
    private var uiSounds: UiSoundChannel? = null
    private var motion: MotionSensorChannel? = null

    /**
     * A tap the activity has read off an intent but Dart has not taken yet.
     * Dart asks for it on resume, before it reloads its lists.
     */
    private var pendingTap: Map<String, String>? = null

    /** The route of the tap this activity was created with. See [LaunchTap]. */
    private var launchRoute: String? = null

    private var tapSequence = 0

    /** A reminder tap Dart has not taken yet. Separate from incident taps. */
    private var pendingReminderTap: Map<String, Any>? = null

    private var reminderChannel: MethodChannel? = null

    /**
     * The alarm this window shows over the lock screen for, or null when it
     * does not. See [AlarmLockRule].
     */
    private var lockIncidentId: String? = null

    /** Bumped on every change, so a late unlock answer changes nothing. */
    private var lockGeneration = 0

    /** An unlock prompt is up. The window lets go when it answers. */
    private var unlockPending = false

    /** Full brightness and no volume down while the alarm screen rings. */
    private val ringWindow = RingWindow(this)

    /** Releases that wait for the unlock prompt to answer. */
    private val releaseAnswers = LockReleaseAnswers()

    private val lockScreen = object : AlarmChannel.LockScreen {
        override fun release(incidentId: String?, done: () -> Unit) {
            ringWindow.ended(incidentId)
            releaseLockScreen(incidentId, done)
        }

        override fun hold(incidentId: String) {
            if (owesAck(incidentId)) ringWindow.ringing(incidentId)
            holdLockScreen(incidentId)
        }
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean =
        ringWindow.swallows(event) || super.dispatchKeyEvent(event)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // The same channel iOS uses, with the same two calls Dart makes of it:
        // `takePending` for a tap the platform still holds, and the
        // `onNotificationTap` / `onPushReceived` calls sent the other way.
        val push = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PUSH_CHANNEL)
        push.setMethodCallHandler { call, result ->
            when (call.method) {
                "takePending" -> {
                    val tap = pendingTap
                    pendingTap = null
                    result.success(if (tap == null) null else mapOf("tap" to tap))
                }
                // The APNs token and the app-icon badge are iOS only.
                else -> result.notImplemented()
            }
        }
        pushChannel = push
        val soundMethods = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SoundChannel.NAME)
        val sounds = SoundChannel(applicationContext, soundMethods)
        soundChannel = sounds
        this.soundMethods = soundMethods
        soundMethods.setMethodCallHandler(sounds::handle)
        val packMethods = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SoundPackChannel.NAME)
        val packs = SoundPackChannel(applicationContext, packMethods) { this }
        soundPacks = packs
        packMethods.setMethodCallHandler(packs::handle)
        val interfaceSounds = UiSoundChannel(applicationContext)
        uiSounds = interfaceSounds
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, UiSoundChannel.NAME)
            .setMethodCallHandler(interfaceSounds::handle)
        // The accelerometer for the shake challenge: `start` and `stop`, and
        // a stream of readings. It needs no permission.
        val motionSensor = MotionSensorChannel(applicationContext)
        motion = motionSensor
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, MotionSensorChannel.NAME)
            .setMethodCallHandler(motionSensor::handle)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, MotionSensorChannel.READINGS_NAME)
            .setStreamHandler(motionSensor)
        val alarms = AlarmChannel(applicationContext, lockScreen)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AlarmChannel.NAME)
            .setMethodCallHandler(alarms::handle)
        val widgets = WidgetChannel(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WidgetChannel.NAME)
            .setMethodCallHandler(widgets::handle)
        val makerSettings = MakerSettingsChannel(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, MakerSettingsChannel.NAME)
            .setMethodCallHandler(makerSettings::handle)
        val appIcon = AppIconChannel(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AppIconChannel.NAME)
            .setMethodCallHandler(appIcon::handle)
        val locale = LocaleChannel(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LocaleChannel.NAME)
            .setMethodCallHandler(locale::handle)
        val reminders = LocalReminderChannel(applicationContext) {
            val tap = pendingReminderTap
            pendingReminderTap = null
            tap
        }
        reminderChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LocalReminderChannel.NAME)
            .also { it.setMethodCallHandler(reminders::handle) }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SETTINGS_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "openNotificationSettings" -> {
                    try {
                        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                                putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                            }
                        } else {
                            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                data = Uri.parse("package:$packageName")
                            }
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        try {
                            val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                data = Uri.parse("package:$packageName")
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (e2: Exception) {
                            result.error("UNAVAILABLE", "Cannot open settings", null)
                        }
                    }
                }
                "openAppSettings" -> {
                    try {
                        startActivity(
                            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                data = Uri.parse("package:$packageName")
                            }
                        )
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("UNAVAILABLE", "Cannot open settings", null)
                    }
                }
                "openFullScreenIntentSettings" -> {
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                            val intent = Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT).apply {
                                data = Uri.parse("package:$packageName")
                            }
                            startActivity(intent)
                            result.success(true)
                        } else {
                            val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                data = Uri.parse("package:$packageName")
                            }
                            startActivity(intent)
                            result.success(true)
                        }
                    } catch (e: Exception) {
                        result.error("UNAVAILABLE", "Cannot open settings", null)
                    }
                }
                "openBatteryOptimizationSettings" -> {
                    try {
                        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                                data = Uri.parse("package:$packageName")
                            }
                        } else {
                            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                data = Uri.parse("package:$packageName")
                            }
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        try {
                            val fallback = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                                Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                            } else {
                                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                    data = Uri.parse("package:$packageName")
                                }
                            }
                            startActivity(fallback)
                            result.success(true)
                        } catch (e2: Exception) {
                            result.error("UNAVAILABLE", "Cannot open battery optimization settings", null)
                        }
                    }
                }
                "checkBatteryOptimization" -> {
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
                            val isIgnoring = powerManager.isIgnoringBatteryOptimizations(packageName)
                            result.success(isIgnoring)
                        } else {
                            result.success(true)
                        }
                    } catch (e: Exception) {
                        result.error("UNAVAILABLE", e.message, null)
                    }
                }
                "checkFullScreenIntent" -> {
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                            val notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                            result.success(notificationManager.canUseFullScreenIntent())
                        } else {
                            result.success(true)
                        }
                    } catch (e: Exception) {
                        result.success(true)
                    }
                }
                "checkNotificationPermission" -> {
                    try {
                        val notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                        result.success(notificationManager.areNotificationsEnabled())
                    } catch (e: Exception) {
                        result.success(true)
                    }
                }
                "checkExactAlarms" -> result.success(
                    Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
                        getSystemService(android.app.AlarmManager::class.java).canScheduleExactAlarms(),
                )
                // LiveUpdate is what the notification code asks before it posts
                // a promoted card, so the answer here and the card on screen
                // cannot drift apart. It says no below Android 16, where there
                // is no promotion and so nothing the user could fix, which is
                // what the version check in front of it covers.
                "checkPromotedNotifications" -> result.success(
                    Build.VERSION.SDK_INT < 36 || LiveUpdate.canPromote(this),
                )
                // True when the app runs in a work profile. The public read
                // starts at Android 11; older phones answer false.
                "checkWorkProfile" -> result.success(
                    try {
                        Build.VERSION.SDK_INT >= Build.VERSION_CODES.R &&
                            getSystemService(UserManager::class.java).isManagedProfile
                    } catch (e: Exception) {
                        false
                    },
                )
                "checkDndAccess" -> result.success(
                    getSystemService(NotificationManager::class.java).isNotificationPolicyAccessGranted,
                )
                "openExactAlarmsSettings" -> {
                    startActivity(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM).apply { data = Uri.parse("package:$packageName") })
                    result.success(true)
                }
                // Settings.ACTION_MANAGE_APP_PROMOTED_NOTIFICATIONS does not
                // exist at compileSdk 36. The screen behind the constant below
                // is the Android 16 one, and it is missing on every older
                // release, so a miss lands on the app's own notification page.
                "openPromotedNotificationsSettings" -> {
                    try {
                        startActivity(
                            // An app-scoped notification screen reads the
                            // package off EXTRA_APP_PACKAGE. The data URI alone
                            // opens Settings on the wrong page and throws
                            // nothing, so the catch below never sees it.
                            Intent(Settings.ACTION_APP_NOTIFICATION_PROMOTION_SETTINGS).apply {
                                data = Uri.parse("package:$packageName")
                                putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                            },
                        )
                        result.success(true)
                    } catch (e: ActivityNotFoundException) {
                        try {
                            startActivity(
                                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                    data = Uri.parse("package:$packageName")
                                },
                            )
                            result.success(true)
                        } catch (e2: ActivityNotFoundException) {
                            result.error("UNAVAILABLE", "Cannot open promoted notification settings", null)
                        }
                    }
                }
                "openDndSettings" -> {
                    startActivity(Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS))
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        // The push service checks this to decide whether anyone is listening.
        // Leaving it set after the engine goes keeps the activity alive.
        pushChannel = null
        reminderChannel = null
        soundMethods = null
        soundPacks?.dispose()
        soundPacks = null
        uiSounds?.stop()
        uiSounds = null
        motion?.dispose()
        motion = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onStart() {
        checkLockScreen()
        super.onStart()
    }

    override fun onResume() {
        checkLockScreen()
        // First, so a start Dart sends as the Flutter fragment resumes is
        // not refused.
        motion?.appCameToFront()
        super.onResume()
    }

    override fun onPause() {
        // The accelerometer never runs behind another app or a locked screen.
        motion?.appLeftFront()
        super.onPause()
    }

    override fun onStop() {
        // Leaving the picker on screen must not leave a preview ringing.
        soundChannel?.endPreview()
        uiSounds?.stop()
        checkLockScreen()
        BootMirror.sync(this)
        super.onStop()
    }

    /**
     * True while [incidentId] still needs its alarm screen: the service holds
     * it, ringing or waiting its turn, or it is open and not acknowledged.
     */
    private fun owesAck(incidentId: String): Boolean {
        if (AlarmForegroundService.isHolding(incidentId)) return true
        val deliveries = IncidentDeliveryStore(this)
        return deliveries.isActive(incidentId) && !deliveries.isAcknowledged(incidentId)
    }

    /**
     * An alarm start shows this window over the lock screen. Only for an
     * intent the app built ([signed], from [TapGate.admit]) and an incident
     * that rings or owes an ack, because any app can start this activity
     * with the extra. Read before [readTap] takes the extra off.
     */
    private fun showOverLockFor(intent: Intent?, signed: Boolean) {
        if (intent == null || !signed) return
        if ((intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0) return
        val incidentId = intent.getStringExtra(EXTRA_ALARM_INCIDENT_ID) ?: return
        if (!TapLockRule.showsFor(signed, incidentId, ::owesAck)) {
            Log.w(TAG, "lock_screen_refused incident_id=$incidentId")
            return
        }
        setOverLock(incidentId)
    }

    private fun setOverLock(incidentId: String?) {
        lockIncidentId = incidentId
        lockGeneration += 1
        unlockPending = false
        val on = incidentId != null
        setShowWhenLocked(on)
        setTurnScreenOn(on)
    }

    /**
     * Dart: the alarm screen let go of [incidentId]. With the phone locked,
     * the unlock prompt comes up, and the window leaves the lock screen
     * whatever the answer. Without a lock it leaves at once. [done] is
     * called once the window has left, or at once when it stays: Dart keeps
     * the ringing layout until then.
     */
    private fun releaseLockScreen(incidentId: String?, done: () -> Unit) {
        val shown = lockIncidentId
        if (shown == null) {
            done()
            return
        }
        if (unlockPending) {
            releaseAnswers.add(done)
            return
        }
        val keeps = AlarmLockRule.keepsOnRelease(
            released = incidentId ?: shown,
            shownFor = shown,
            ringingNow = AlarmForegroundService.ringingNow,
            shownForOwesAck = owesAck(shown),
        )
        if (keeps) {
            done()
            return
        }
        Log.i(TAG, "lock_screen_released incident_id=$shown")
        val keyguard = getSystemService(KeyguardManager::class.java)
        if (keyguard == null || !keyguard.isKeyguardLocked) {
            setOverLock(null)
            done()
            return
        }
        unlockPending = true
        releaseAnswers.add(done)
        val generation = lockGeneration
        val settle = {
            if (generation == lockGeneration) setOverLock(null)
            releaseAnswers.answerAll()
        }
        keyguard.requestDismissKeyguard(
            this,
            object : KeyguardManager.KeyguardDismissCallback() {
                override fun onDismissSucceeded() = settle()
                override fun onDismissCancelled() = settle()
                override fun onDismissError() = settle()
            },
        )
    }

    /**
     * Dart: the alarm screen for [incidentId] rings, or is in front again. An
     * alarm that reached the app while it was in front came through no
     * alarm start, so this is what lets its screen show over the lock.
     */
    private fun holdLockScreen(incidentId: String) {
        if (lockIncidentId == incidentId && !unlockPending) return
        if (!AlarmLockRule.showsFor(incidentId, owesAck(incidentId))) return
        setOverLock(incidentId)
    }

    /** An alarm answered where Dart did not see it, such as the notification. */
    private fun checkLockScreen() {
        val shown = lockIncidentId ?: return
        if (unlockPending) return
        if (AlarmLockRule.keepsOnCheck(AlarmForegroundService.ringingNow, owesAck(shown))) return
        Log.i(TAG, "lock_screen_released incident_id=$shown reason=answered")
        setOverLock(null)
    }

    /**
     * A notification tapped while the app is already running. The tap intents
     * carry SINGLE_TOP, so the tap lands here instead of in onCreate and
     * `getInitialRoute` never sees it. iOS hands a warm tap over the same way.
     */
    override fun onNewIntent(intent: Intent) {
        // Before anything reads the intent. Another app's intent loses its
        // routing extras here and goes on as a plain launch.
        val signed = TapGate.admit(this, intent)
        // A second alarm reaches a running activity here, and the window has
        // to come over the lock screen for it as well.
        showOverLockFor(intent, signed)
        val reminderTap = LocalReminderTapIntent.read(this, intent, signed)
        val tap = readTap(intent, signed)
        readIncomingAudio(intent)
        setIntent(intent)
        super.onNewIntent(intent)
        if (reminderTap != null) {
            // Held as well as sent, like an incident tap: Dart asks again on
            // resume, and the tap id makes the second copy a no-op.
            pendingReminderTap = reminderTap
            reminderChannel?.invokeMethod("onReminderTap", reminderTap)
        }
        if (tap == null) return
        // Held as well as sent. Dart asks for a tap on resume, before it
        // reloads its lists, so the same tap can reach it twice; the id on it
        // is what makes the second copy a no-op.
        pendingTap = tap
        pushChannel?.invokeMethod("onNotificationTap", tap)
    }

    /**
     * Never let Flutter turn an intent's data URI into a route.
     *
     * The default reads `flutter_deeplinking_enabled` off the activity's
     * manifest entry, looked up by `getComponentName()`. That is the component
     * the intent named, and the launcher starts us through an activity-alias,
     * so the lookup finds the alias, which has no such meta-data, and the
     * answer falls back to true. The tap intents' `critalarm://` URI then went
     * to go_router as a location. Answering here does not depend on which
     * entry started us.
     */
    override fun shouldHandleDeeplinking(): Boolean = false

    override fun onCreate(savedInstanceState: Bundle?) {
        // First launch is where the six channels come from. Creating one that
        // already exists changes nothing, so this is safe to run every time.
        NotificationChannels.ensureCreated(this)
        // A ring the process died in left the alarm volume at full.
        RingVolumeWatch.recoverOnLaunch(this)
        // Any ring chain whose incident is over goes, which heals a slot a
        // cancel missed.
        AlarmChain.of(this).sweep(System.currentTimeMillis())
        // The copy of the ring settings a reboot reads before the first
        // unlock, kept in step with every change Dart makes from here on.
        BootMirror.follow(this)
        // Before anything reads the intent. Another app's intent loses its
        // routing extras here and goes on as a plain launch.
        val signed = TapGate.admit(this, intent)
        pendingReminderTap = LocalReminderTapIntent.read(this, intent, signed)
        showOverLockFor(intent, signed)
        // Read once, before Flutter asks for the initial route. Dart's
        // takePending at startup gets the same tap; its tap_id is what stops
        // the resume that follows from opening the screen a second time.
        val launch = LaunchTap { readTap(intent, signed) }
        pendingTap = launch.tap
        launchRoute = launch.route
        super.onCreate(savedInstanceState)
        // The app draws behind the navigation bar. On an unfolded or large
        // display Android lays a pale scrim over that strip to keep the bar
        // readable, which reads as a band cut off the bottom of the app.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isNavigationBarContrastEnforced = false
        }
        val shared = readIncomingAudio(intent)
        if (savedInstanceState == null) {
            IncomingAudioHolder.clearLeftovers(cacheDir, keep = shared?.get("path") as String?)
        }
    }

    /**
     * A sound file ShareReceiverActivity copied in. Held for Dart's
     * `takeIncomingAudio` and sent live as well, the same way a tap is.
     */
    private fun readIncomingAudio(intent: Intent?): Map<String, Any>? {
        val file = IncomingAudioHolder.read(intent, cacheDir) ?: return null
        soundMethods?.invokeMethod("incomingAudio", file)
        return file
    }

    /**
     * A tapped notification opens the incident it belongs to. A priority 1-3
     * message has no incident (api.md §1.7), so its notification carries the
     * topic and opens that instead. Flutter asks more than once, so this
     * never reads the intent itself: [onCreate] already did.
     *
     * Never the default either. That one reads Flutter's `route` extra, which
     * any app can set, so a start without a tap opens Home.
     */
    override fun getInitialRoute(): String = TapRoute.initialRoute(launchRoute)

    // The four below are Flutter's own start options, which the default reads
    // off the intent. The app uses none of them: no cached engine, an opaque
    // window, a `main` that takes no arguments. Any app can set the extras,
    // and a bad value throws inside onCreate, which takes down the whole
    // process, the ringing alarm service with it. Each answers the app's
    // fixed choice and never reads the intent.

    override fun getCachedEngineId(): String? = null

    override fun getCachedEngineGroupId(): String? = null

    override fun getBackgroundMode(): BackgroundMode = BackgroundMode.opaque

    override fun getDartEntrypointArgs(): List<String>? = null

    /**
     * The tap a notification put on an intent, read once.
     *
     * The extras come off as they are read and the activity keeps the intent
     * without them, so nothing reopens the same screen later. The routing
     * extras count only on an intent the app built ([signed], from
     * [TapGate.admit]). A link opened from outside the app is held by
     * [LinkHandover], and [EXTRA_LINK] carries the pass for it. Any other
     * value there gives no link. An intent the system replayed out of the
     * recents list is ignored outright: the user asked for the app, not for
     * a notification they already dealt with.
     */
    private fun readTap(intent: Intent?, signed: Boolean): Map<String, String>? {
        if (intent == null) return null
        if ((intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0) return null
        fun routing(name: String): String? = if (signed) intent.getStringExtra(name) else null
        val incidentId = routing(EXTRA_ALARM_INCIDENT_ID) ?: routing(EXTRA_INCIDENT_ID)
        val topic = routing(EXTRA_TOPIC)
        val open = routing(EXTRA_OPEN)
        // Off the intent whether or not it gives a link.
        val pass = intent.getStringExtra(EXTRA_LINK)
        intent.removeExtra(EXTRA_LINK)
        val link = LinkHandover.take(pass)
        val from = routing(EXTRA_FROM)
        if (incidentId == null && topic == null && open == null && link == null) return null
        intent.removeExtra(EXTRA_ALARM_INCIDENT_ID)
        intent.removeExtra(EXTRA_INCIDENT_ID)
        intent.removeExtra(EXTRA_TOPIC)
        intent.removeExtra(EXTRA_OPEN)
        intent.removeExtra(EXTRA_FROM)
        tapSequence += 1
        return TapRoute.tapFor(tapSequence, incidentId, topic, open, link, from)
    }

    companion object {
        private const val TAG = "CritAlarmLock"

        const val EXTRA_ALARM_INCIDENT_ID = "alarm_incident_id"
        const val EXTRA_INCIDENT_ID = "incident_id"
        const val EXTRA_TOPIC = "topic"

        /** `open=home` comes from the open count widget and opens Home. */
        const val EXTRA_OPEN = "open"
        const val OPEN_HOME = "home"

        /**
         * On an intent: the [LinkHandover] pass for a link AppLinkActivity
         * holds. In the tap Dart gets: that link, whole. Dart parses it. A
         * connect link carries a token, so neither value is logged here.
         * Matches PushHost.linkKey in Dart.
         */
        const val EXTRA_LINK = "link"

        /**
         * `from=done` rides on an incident tap that a Done button made: the
         * Done on an acknowledged card or widget whose topic owes a wake-up
         * challenge, which opens the app where it used to close. Done is
         * only ever drawn on an acknowledged incident, so the marker tells
         * Dart "native holds this one as acknowledged". A plain tap on a
         * card never carries it. Matches PushDeepLink.fromKey and fromDone
         * in Dart.
         */
        const val EXTRA_FROM = "from"
        const val FROM_DONE = "done"

        /** open=paywall comes from a locked widget. */
        const val OPEN_PAYWALL = "paywall"

        /** Matches PushHost.channelName in Dart and the channel in AppDelegate. */
        const val PUSH_CHANNEL = "app.critalarm/push"

        /** Matches PushHost.tapIdKey in Dart. */
        const val KEY_TAP_ID = "tap_id"

        /**
         * The push channel of the running app, or null when no engine is
         * attached. The push service runs in both cases.
         */
        @Volatile
        private var pushChannel: MethodChannel? = null

        /**
         * Tells a running app that a push landed, so the screen the user is
         * looking at can catch up without being left and come back to. Does
         * nothing when the app is not running, and never blocks the caller:
         * the push service is on a background thread and a channel call has
         * to be made on the main one. [alarmIncidentId] is set when the push
         * was one that rings, and null for every other push.
         */
        fun notifyPushReceived(alarmIncidentId: String? = null) {
            if (pushChannel == null) return
            Handler(Looper.getMainLooper()).post {
                pushChannel?.invokeMethod("onPushReceived", alarmIncidentId)
            }
        }
    }
}
