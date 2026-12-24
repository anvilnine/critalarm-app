import AVFoundation
import Flutter
import Security
import UIKit
import UserNotifications
#if canImport(AlarmKit)
import AlarmKit
#endif

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  /// The `INCIDENT` category in api.md §5.1, with its single `ACK` action.
  static let incidentCategory = "INCIDENT"
  static let ackAction = "ACK"

  private var pushChannel: FlutterMethodChannel?
  private var alarmChannel: FlutterMethodChannel?

  /// True only while the ringing alarm screen is in front. Dart sets it over
  /// the alarm channel, because the answer to a magic tap is due at once and
  /// cannot wait for Dart to be asked. Cleared here whenever the app stops
  /// being active; Dart sets it again when the app is back.
  private var magicTapArmed = false
  private var soundChannel: FlutterMethodChannel?
  private var soundPackChannel: FlutterMethodChannel?
  private var settingsChannel: FlutterMethodChannel?
  private let localReminders = LocalReminderNotifications()
  private var alarmUpdatesTask: Task<Void, Never>?

  /// Held until Dart asks for it, which can be after APNs has already
  /// answered.
  private var apnsToken: String?

  /// A tap or an ack can beat Dart to the channel. They wait here until Dart
  /// asks for them with `takePending`.
  ///
  /// A tap is held even once Dart is listening, and sent live as well. Dart
  /// asks for a pending tap every time the app comes back, before it reloads
  /// anything, so the screen the notification asked for is the first one it
  /// paints. Whichever copy reaches Dart first wins; `tap_id` is what makes
  /// the other a no-op.
  private var pendingTap: [String: String]?
  private var pendingAck: String?
  private var dartIsListening = false

  /// Counts taps, so Dart can tell one from the next.
  private var tapSequence = 0

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Anything the extension logged while the app was not running. Moved
    // before the engine starts, or Dart's drain can run first and miss it.
    let moved = PushEventLog.handOverToDart()
    if moved > 0 { NSLog("CritAlarm: push_events_handed_over count=%d", moved) }

    // Sounds live in the app group now, so the notification extension can
    // play the one the user picked. Both calls are cheap and safe every launch.
    SoundLibrary.migrateToGroupContainer()
    // Publishes the choices now, on the main thread, with no caf conversion.
    // Then one more pass on the sound queue converts any pack sound in use
    // that has no caf (a failed conversion, a lost file), so the topic and
    // the ring agree without waiting for the picker to open.
    SoundLibrary.publishToExtension(convertPackSounds: false)
    SoundLibrary.workQueue.async { SoundLibrary.publishToExtension(convertPackSounds: true) }
    // Shared sound files nobody opened last time. Queued before any scene
    // connects, so it runs before a cold-start share is copied.
    IncomingAudioInbox.startFresh()
    // A person's own sounds are in no backup. Flagged at import, and again
    // here for the files that were on the phone before the flag existed.
    SoundLibrary.workQueue.async {
      if let directory = SoundLibrary.soundsDirectory {
        BackupExclusion.excludeOwnSounds(in: directory)
      }
    }

    let started = super.application(application, didFinishLaunchingWithOptions: launchOptions)

    startAlarmAndActivityStreams()
    startChainSweeps()
    localReminders.registerCategories = { [weak self] in self?.registerNotificationCategories() }
    registerNotificationCategories()
    // The engine owns the delegate by default. Take it back so the ACK action
    // and the in-app banner land here.
    UNUserNotificationCenter.current().delegate = self
    application.registerForRemoteNotifications()

    // The app runs on scenes, so `applicationWillResignActive` is not called
    // on this object. The notification still is posted.
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(disarmMagicTap),
      name: UIApplication.willResignActiveNotification,
      object: nil
    )

    return started
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let messenger = engineBridge.pluginRegistry
      .registrar(forPlugin: "CritAlarmPush")?.messenger() else { return }

    let push = FlutterMethodChannel(name: "app.critalarm/push", binaryMessenger: messenger)
    push.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "getApnsToken":
        result(self?.apnsToken)
      case "takePending":
        result(self?.takePending())
      case "setBadgeCount":
        let count = (call.arguments as? [String: Any])?["count"] as? Int ?? 0
        UNUserNotificationCenter.current().setBadgeCount(count)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    pushChannel = push

    soundChannel = attachSoundChannel(messenger: messenger)
    soundPackChannel = attachSoundPackChannel(messenger: messenger)
    UiSoundPlayer.shared.attach(messenger: messenger)
    MotionSensorChannel.shared.attach(messenger: messenger)
    RingScreenEffects.shared.attach(messenger: messenger)

    let alarm = FlutterMethodChannel(name: "app.critalarm/alarm", binaryMessenger: messenger)
    alarm.setMethodCallHandler { [weak self] call, result in
      self?.handleAlarmCall(call, result: result)
    }
    alarmChannel = alarm

    let identity = FlutterMethodChannel(
      name: "app.critalarm/device_identity", binaryMessenger: messenger
    )
    identity.setMethodCallHandler { call, result in
      DeviceIdentityKeychain.handle(call, result: result)
    }

    let backup = FlutterMethodChannel(
      name: "app.critalarm/backup", binaryMessenger: messenger
    )
    backup.setMethodCallHandler { call, result in
      BackupChannel.handle(call, result: result)
    }

    let settings = FlutterMethodChannel(
      name: "app.critalarm/settings", binaryMessenger: messenger
    )
    settings.setMethodCallHandler { call, result in
      AppDelegate.handleSettingsCall(call, result: result)
    }
    settingsChannel = settings

    let appIcon = FlutterMethodChannel(
      name: "app.critalarm/app_icon", binaryMessenger: messenger
    )
    appIcon.setMethodCallHandler { call, result in
      AppDelegate.handleAppIconCall(call, result: result)
    }

    let credentials = FlutterMethodChannel(
      name: "app.critalarm/nse_credentials",
      binaryMessenger: messenger
    )
    credentials.setMethodCallHandler { call, result in
      switch call.method {
      case "write":
        guard let args = call.arguments as? [String: Any],
              let server = args["server"] as? String,
              let token = args["token"] as? String else {
          result(FlutterError(code: "bad_args", message: "server and token required", details: nil))
          return
        }
        NseCredentials.write(server: server, token: token)
        result(nil)
      case "clear":
        NseCredentials.clear()
        // Dart clears the connection on sign-out, account delete, a reset
        // and a disconnect. No incident of the old one may ring here again.
        Task { @MainActor in
          await AlarmSerial.shared.run { await IncidentChain.cancelAll() }
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    // The home and lock screen widgets. Dart hands over a whole snapshot and
    // the store asks WidgetKit to redraw.
    let widgets = FlutterMethodChannel(
      name: "app.critalarm/widgets",
      binaryMessenger: messenger
    )
    widgets.setMethodCallHandler { call, result in
      switch call.method {
      case "write":
        guard let args = call.arguments as? [String: Any],
              let json = args["json"] as? String,
              WidgetSnapshotStore.writeJSON(json) else {
          result(FlutterError(code: "bad_args", message: "json must be a version 1 snapshot", details: nil))
          return
        }
        result(nil)
      case "clear":
        WidgetSnapshotStore.clear()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    // The language picked in the app (lib/core/l10n/native_locale_bridge.dart).
    // The app group carries it to the extensions; the notification button
    // and the widgets are redrawn in it at once. An alarm already set keeps
    // the words it was set with.
    let locale = FlutterMethodChannel(
      name: "app.critalarm/locale",
      binaryMessenger: messenger
    )
    locale.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "setAppLocale":
        let tag = (call.arguments as? [String: Any])?["tag"] as? String
        NativeL10n.write(tag: tag, to: NativeL10n.groupDefaults)
        NSLog("CritAlarm: app_locale_set tag=%@", tag ?? "system")
        self?.registerNotificationCategories()
        WidgetSnapshotStore.reloadWidgets()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    localReminders.attach(messenger: messenger)
  }

  // MARK: - APNs registration

  override func application(
    _ application: UIApplication,
    didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
  ) {
    super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
    let token = deviceToken.map { String(format: "%02x", $0) }.joined()
    NSLog("CritAlarm: apns_token_registered length=%d", token.count)
    #if DEBUG
    // Needed to aim a real push at this handset. Debug only: the token is
    // what lets anyone with the relay's key ring this device.
    NSLog("CritAlarm: apns_token=%@", token)
    #endif
    apnsToken = token
    pushChannel?.invokeMethod("onApnsToken", arguments: token)
  }

  override func application(
    _ application: UIApplication,
    didFailToRegisterForRemoteNotificationsWithError error: Error
  ) {
    super.application(application, didFailToRegisterForRemoteNotificationsWithError: error)
    NSLog("CritAlarm: apns_registration_failed reason=%@", "\(error)")
  }

  // MARK: - Notifications

  /// api.md §5.1: the INCIDENT category with its single ACK action, plus the
  /// reminder categories Dart has asked for. One call sets all of them,
  /// because `setNotificationCategories` replaces whatever was there.
  /// `.foreground` opens the app so the user acknowledges inside Crit Alarm.
  func registerNotificationCategories() {
    // Registered again on a language switch (`setAppLocale`), so the button
    // follows the language picked in the app.
    let ack = UNNotificationAction(
      identifier: Self.ackAction,
      title: NativeL10n.text(.actionImUp),
      options: [.foreground]
    )
    let incident = UNNotificationCategory(
      identifier: Self.incidentCategory,
      actions: [ack],
      intentIdentifiers: [],
      options: [.customDismissAction]
    )
    var categories: Set<UNNotificationCategory> = [incident]
    categories.formUnion(LocalReminderNotifications.storedCategories())
    UNUserNotificationCenter.current().setNotificationCategories(categories)
  }

  /// Banners stay visible while the app is open. A critical alert that only
  /// showed up in the notification list would be missed.
  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    // A reminder is not a push: nothing on the server changed, so Dart is
    // not told to reload.
    let isLocalReminder = LocalReminderNotifications.isLocalReminder(notification.request)
    if !isLocalReminder {
      // Never the title: it is the sender's text, and NSLog keeps it in the
      // system log of a release build.
      let shownPush = IncidentPush(payload: notification.request.content.userInfo)
      NSLog(
        "CritAlarm: push_presented_foreground incident_id=%@",
        shownPush?.incidentId ?? "-"
      )
      if let shown = shownPush,
        shown.kind != .p4, let shownId = shown.incidentId
      {
        ReceivedAlarmPushStore.record(incidentId: shownId)
      }
      // Nobody is going to tap this: the app is already open. Tell Dart so the
      // screen the user is on reloads. What changed is on the server and Dart
      // asks it. The incident id goes over only when this push is one that
      // rings (`AlarmScheduleRule.ringingIncidentId`), so a screen waiting for
      // that alarm never takes an ack, a close or a held ring for it. This
      // happens even when the banner below is dropped, so a second incident
      // still reaches the alarm screen.
      if dartIsListening {
        let push = IncidentPush(payload: notification.request.content.userInfo)
        let quietHours = QuietHours.read(from: QuietHours.groupDefaults)
        pushChannel?.invokeMethod(
          "onPushReceived",
          arguments: AlarmScheduleRule.ringingIncidentId(
            push: push,
            acked: AckedIncidentStore.all(),
            heldByQuietHours: quietHours.holdsRing(
              minuteOfDay: QuietHours.minuteOf(Date()),
              priority: push?.priority ?? 0
            )
          )
        )
      }
    }
    // While an alarm is under way nothing but an alarm gets a banner or a
    // sound. The open list only says whether one is under way; it never
    // decides for an alarm push, whose incident can be new to this phone.
    let options = ForegroundPresentation.options(
      isReminder: isLocalReminder,
      incidentId: notification.request.content.userInfo["incident_id"] as? String,
      focusOn: !OpenIncidentStore.focusedIds().isEmpty,
      ackedIds: AckedIncidentStore.all()
    )
    if options.isEmpty {
      NSLog(
        "CritAlarm: banner_dropped_alarm_focus identifier=%@",
        notification.request.identifier
      )
    }
    completionHandler(options)
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    if LocalReminderNotifications.isLocalReminder(response.notification.request) {
      localReminders.handle(response)
      completionHandler()
      return
    }

    let info = response.notification.request.content.userInfo
    let incidentId = info["incident_id"] as? String
    if let tapped = IncidentPush(payload: info), tapped.kind != .p4, let tappedId = tapped.incidentId {
      ReceivedAlarmPushStore.record(incidentId: tappedId)
    }

    if response.actionIdentifier == Self.ackAction, let incidentId {
      // Tapping "I'm up" opens the app to the active incident screen.
      // It does not acknowledge or stop the alarm in the background.
      var tap: [String: String] = ["incident_id": incidentId]
      if let topic = info["topic"] as? String { tap["topic"] = topic }
      postTap(tap)
      completionHandler()
      return
    }

    // Swiping the banner away, or clearing it, is not an acknowledge. It
    // silences this round and the phone sets its own next ring for the same
    // incident. `.customDismissAction` on the INCIDENT category is what makes
    // iOS call us at all; without this branch the dismiss was ignored.
    if response.actionIdentifier == UNNotificationDismissActionIdentifier, let incidentId {
      Task { @MainActor in
        // On AlarmSerial, like Stop's re-arm, so it never lands between a
        // guarded stop's check and its cancel.
        let seconds = await IncidentRearm.rearmInOrder(incidentId: incidentId)
        NSLog(
          "CritAlarm: notification_dismissed incident_id=%@ rearm_in_s=%d",
          incidentId, seconds ?? -1
        )
        await MainActor.run { completionHandler() }
      }
      return
    }

    if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
      var tap: [String: String] = [:]
      if let incidentId { tap["incident_id"] = incidentId }
      if let topic = info["topic"] as? String { tap["topic"] = topic }
      if !tap.isEmpty { postTap(tap) }
    }

    completionHandler()
  }

  /// Held and sent. See `pendingTap`.
  private func postTap(_ tap: [String: String]) {
    var tap = tap
    tapSequence += 1
    tap["tap_id"] = "\(tapSequence)"
    pendingTap = tap
    if dartIsListening {
      pushChannel?.invokeMethod("onNotificationTap", arguments: tap)
    }
  }

  /// A `critalarm://` link from a widget. Flutter's deep linking is off, so
  /// the link becomes the same tap a notification makes and Dart picks the
  /// screen. Any other link is ignored.
  func openWidgetLink(_ url: URL) {
    guard let tap = WidgetLink.tap(from: url) else {
      NSLog("CritAlarm: widget_link_ignored")
      return
    }
    NSLog("CritAlarm: widget_link_opened")
    postTap(tap)
  }

  /// A link `AppLinkRule` took: an `https://critalarm.app` universal link
  /// or its `critalarm://` form. Dart parses it. The link is never logged,
  /// because a connect link carries a token.
  func openAppLink(_ tap: [String: String]) {
    NSLog("CritAlarm: app_link_opened")
    postTap(tap)
  }

  /// Hands Dart whatever is waiting, once. A cold launch from a tap comes
  /// through here, which is how the app opens on the right screen, and so
  /// does a tap that woke the app: Dart asks again on every resume, before it
  /// reloads anything.
  private func takePending() -> [String: Any] {
    dartIsListening = true
    var pending: [String: Any] = [:]
    if let tap = pendingTap { pending["tap"] = tap }
    if let ack = pendingAck { pending["ack"] = ack }
    pendingTap = nil
    pendingAck = nil
    return pending
  }

  // MARK: - Alarm and Live Activity

  /// Both streams start on every launch: `alarmUpdates` keeps the coordinator's
  /// idea of a live alarm honest, and the activity streams pick up the
  /// push-to-start token and any card the relay started while the app was away.
  private func startAlarmAndActivityStreams() {
    if #available(iOS 16.2, *) {
      IncidentActivityCoordinator.shared.start()
      IncidentActivityCoordinator.shared.onOpenIncident = { [weak self] incidentId in
        self?.openWidgetLink(WidgetLink.url(incidentId: incidentId))
      }
      IncidentActivityCoordinator.shared.onTokenCaptured = { [weak self] kind, token, incidentId, activityId in
        var payload: [String: Any] = ["kind": kind.rawValue, "token": token]
        if let incidentId { payload["incident_id"] = incidentId }
        if let activityId { payload["activity_id"] = activityId }
        self?.alarmChannel?.invokeMethod("onActivityToken", arguments: payload)
      }
      // An incident answered on another device, heard through the Live
      // Activity or by Stop asking the server. The ring is already stopped;
      // Dart only updates the screen and the list.
      IncidentActivityCoordinator.shared.onRemoteState = { [weak self] incidentId, state, openedAt in
        var payload: [String: Any] = ["incident_id": incidentId, "state": state]
        if let openedAt { payload["opened_at"] = Int(openedAt.timeIntervalSince1970) }
        self?.alarmChannel?.invokeMethod("onRemoteState", arguments: payload)
      }
    }
    #if canImport(AlarmKit)
    if #available(iOS 26.0, *) {
      alarmUpdatesTask?.cancel()
      alarmUpdatesTask = IncidentAlarmScheduler.observeAlarmUpdates()
    }
    #endif
  }

  /// The phone's own ring chains (`IncidentChain`). At launch every chain
  /// whose incident is no longer active goes, and the rest are topped up.
  /// After that the stale ones go again whenever the app's preferences
  /// change, because that is where Dart writes a topic's Critical switch
  /// and drops a deleted topic (`TopicTimerCache`).
  private func startChainSweeps() {
    Task { @MainActor in
      await AlarmSerial.shared.run { await IncidentChain.sweep() }
    }
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(preferencesChanged),
      name: UserDefaults.didChangeNotification,
      object: UserDefaults.standard
    )
  }

  private var chainSweepQueued = false

  /// Shared preferences writes one key at a time, so one sweep follows the
  /// whole burst. This sweep only drops chains; it never sets a slot.
  @objc private func preferencesChanged() {
    DispatchQueue.main.async { [weak self] in
      guard let self, !self.chainSweepQueued else { return }
      self.chainSweepQueued = true
      DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
        self?.chainSweepQueued = false
        Task { @MainActor in
          await AlarmSerial.shared.run { await IncidentChain.sweep(topUp: false) }
        }
      }
    }
  }

  /// VoiceOver's magic tap, a two-finger double tap on the glass. While the
  /// ringing alarm screen is in front it does what the "I'm up" button does:
  /// Dart is told, and acknowledges through the button's own path.
  ///
  /// It is received here because the app delegate is the end of the
  /// responder chain. The system offers the tap to the focused element
  /// first and walks up from there, and Flutter's view and view controller
  /// do not take it, so it arrives here from wherever VoiceOver is on the
  /// screen.
  ///
  /// Anywhere else this answers false and the system keeps its default. The
  /// tap exists only with VoiceOver on and is a touch, never a spoken
  /// command of the app's own: nothing here is an intent, a shortcut or a
  /// named accessibility action.
  ///
  /// It also answers false whenever the app is not active (Control Center,
  /// the notification shade, a call, the app switcher), whatever Dart last
  /// said: the ringing screen is not in front then.
  override func accessibilityPerformMagicTap() -> Bool {
    guard magicTapArmed,
          UIApplication.shared.applicationState == .active,
          let channel = alarmChannel else {
      return super.accessibilityPerformMagicTap()
    }
    channel.invokeMethod("onMagicTap", arguments: nil)
    return true
  }

  /// The app is no longer active. Dart arms the tap again on resume if the
  /// ringing screen is still in front.
  @objc private func disarmMagicTap() {
    magicTapArmed = false
  }

  private func handleAlarmCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "authorizationStatus":
      result(alarmAuthorizationName())

    case "requestAuthorization":
      #if canImport(AlarmKit)
      if #available(iOS 26.0, *) {
        Task {
          _ = await IncidentAlarmScheduler.requestAuthorization()
          await MainActor.run { result(self.alarmAuthorizationName()) }
        }
        return
      }
      #endif
      result("unsupported")

    case "scheduleAlarm":
      guard let incidentId = args["incident_id"] as? String else {
        result(FlutterError(code: "bad_args", message: "incident_id required", details: nil))
        return
      }
      scheduleAlarm(
        incidentId: incidentId,
        topic: args["topic"] as? String ?? "",
        server: args["server"] as? String ?? "",
        title: args["title"] as? String ?? "Crit Alarm",
        sound: args["sound"] as? String,
        delaySeconds: args["delay_seconds"] as? Int
      ) { ok in result(ok) }

    case "closeFromDone":
      // "At my desk" on the screen a Done button opened and could not load.
      // This is that Done button, pressed late: the same intent, which
      // queues the close, sends it, and updates the card and the widgets
      // when the server says the incident is over. Nothing else happens
      // here. The answer goes back once it is handed over: the intent
      // writes the queue first and may then wait on the network.
      guard let incidentId = args["incident_id"] as? String, !incidentId.isEmpty else {
        result(FlutterError(code: "bad_args", message: "incident_id required", details: nil))
        return
      }
      guard #available(iOS 16.2, *) else {
        result(FlutterMethodNotImplemented)
        return
      }
      // The link that brought the app here can be forged, so it is not
      // what decides. This phone's own record is: only an incident
      // acknowledged here and quiet has a Done to press. Anything else is
      // refused before a single thing is touched.
      var alarmUnderWay = false
      #if canImport(AlarmKit)
      if #available(iOS 26.0, *) {
        let alarmId = IncidentAlarmScheduler.alarmId(for: incidentId)
        // Alarms that cannot be read count as one under way.
        alarmUnderWay = (try? AlarmManager.shared.alarms)?.contains { $0.id == alarmId } ?? true
      }
      #endif
      let mayClose = DoneHandOffRule.mayClose(
        acked: AckedIncidentStore.contains(incidentId: incidentId),
        alarmUnderWay: alarmUnderWay,
        cardState: IncidentActivityCoordinator.shared.cardState(incidentId: incidentId),
        widgetState: DoneHandOffRule.widgetState(
          incidentId: incidentId, in: WidgetSnapshotStore.read()
        )
      )
      guard mayClose else {
        NSLog("CritAlarmAlarm: close_from_done_refused incident_id=%@", incidentId)
        result(FlutterError(
          code: "not_acknowledged", message: "not acknowledged on this phone", details: nil
        ))
        return
      }
      Task { _ = try? await CloseIncidentIntent(incidentId: incidentId).perform() }
      result(nil)

    case "cancelAlarm":
      guard let incidentId = args["incident_id"] as? String else {
        result(FlutterError(code: "bad_args", message: "incident_id required", details: nil))
        return
      }
      // True only for an acknowledge in the app ("I'm up"): the ring chain
      // goes and the desk timer chain is set. Anything else (a close, the
      // challenge passed, an expiry, the demo) ends every ring this phone
      // set for the incident.
      let acknowledged = args["hand_over_to_status_card"] as? Bool ?? false
      #if canImport(AlarmKit)
      if #available(iOS 26.0, *) {
        Task {
          if acknowledged {
            await IncidentRearm.acknowledged(incidentId: incidentId)
          } else {
            await IncidentRearm.cancel(incidentId: incidentId, for: .atMyDesk)
          }
          if #available(iOS 16.2, *) {
            await IncidentActivityCoordinator.shared.end(incidentId: incidentId, finalState: .closed)
          }
          await MainActor.run { result(true) }
        }
        return
      }
      #endif
      Task {
        if acknowledged {
          await IncidentRearm.acknowledged(incidentId: incidentId)
        } else {
          await IncidentRearm.cancel(incidentId: incidentId, for: .atMyDesk)
        }
        await MainActor.run { result(false) }
      }

    case "startLocalActivity":
      guard #available(iOS 16.2, *), let incidentId = args["incident_id"] as? String else {
        result(false)
        return
      }
      let started = IncidentActivityCoordinator.shared.startLocalActivity(
        incidentId: incidentId,
        topic: args["topic"] as? String ?? "",
        server: args["server"] as? String ?? "",
        title: args["title"] as? String ?? "Crit Alarm",
        state: IncidentActivityState(rawValue: args["state"] as? String ?? "open") ?? .open
      )
      result(started)

    case "endActivity":
      guard #available(iOS 16.2, *), let incidentId = args["incident_id"] as? String else {
        result(false)
        return
      }
      let state = IncidentActivityState(rawValue: args["state"] as? String ?? "closed") ?? .closed
      IncidentActivityCoordinator.shared.end(incidentId: incidentId, finalState: state)
      result(true)

    case "rearmAlarm":
      // Silence, from the in-app ringing screen. The incident stays open and
      // the phone sets its own next ring for it; only "I'm up" ends the loop.
      // Answers the seconds until that ring, or nil when nothing was set.
      guard let incidentId = args["incident_id"] as? String, !incidentId.isEmpty else {
        result(nil)
        return
      }
      Task {
        // On AlarmSerial, so it never lands between a guarded stop's check
        // and its cancel.
        let seconds = await IncidentRearm.rearmInOrder(incidentId: incidentId)
        if #available(iOS 16.2, *), let seconds {
          await IncidentActivityCoordinator.shared.setRingsAgainIn(seconds, incidentId: incidentId)
        }
        await MainActor.run { result(seconds) }
      }

    case "cancelRearm":
      guard let incidentId = args["incident_id"] as? String, !incidentId.isEmpty else {
        result(nil)
        return
      }
      Task {
        await IncidentRearm.cancel(incidentId: incidentId)
        await MainActor.run { result(nil) }
      }

    case "applyRemoteState":
      // The server says the incident is acked, closed or expired, in answer
      // to a question Dart asked under ring generation `generation`. The
      // check and the cancel run as one step on AlarmSerial, the queue push
      // arming goes through: a push that armed a ring since the question
      // went out moves the generation on, and the answer is refused.
      // Answers "stopped", "nothing" or "refused".
      guard #available(iOS 16.2, *),
            let incidentId = args["incident_id"] as? String, !incidentId.isEmpty,
            let raw = RemoteStateCheck.endingState(args["state"] as? String),
            let state = IncidentActivityState(rawValue: raw)
      else {
        result(RingGeneration.Outcome.refused.rawValue)
        return
      }
      let expected = (args["generation"] as? NSNumber)?.intValue
      // Launch reconcile: fix the card in the same step when nothing is set,
      // and for a 404 never stop a ring that is.
      let applyWhenNothing = (args["apply_when_nothing"] as? Bool) ?? false
      let keepLive = (args["keep_live"] as? Bool) ?? false
      Task { @MainActor in
        let outcome = await RingGeneration.applyIfCurrent(
          state, incidentId: incidentId, expected: expected,
          applyWhenNothingSet: applyWhenNothing, keepLive: keepLive
        )
        NSLog(
          "CritAlarmAlarm: remote_state_from_app incident_id=%@ state=%@ outcome=%@",
          incidentId, raw, outcome.rawValue
        )
        result(outcome.rawValue)
      }

    case "ringGeneration":
      guard let incidentId = args["incident_id"] as? String, !incidentId.isEmpty else {
        result(nil)
        return
      }
      result(RingGeneration.current(incidentId: incidentId))

    case "liveIncidentIds":
      result(PendingIncidentStore.all().keys.filter { RingGeneration.ringIsSet(incidentId: $0) }.sorted())

    case "markAcked":
      // Dart acknowledged this incident (in the app, or from its queue). A
      // repeat push for it must not ring while the ack is still on its way.
      guard let incidentId = args["incident_id"] as? String, !incidentId.isEmpty else {
        result(FlutterError(code: "bad_args", message: "incident_id required", details: nil))
        return
      }
      AckedIncidentStore.mark(incidentId: incidentId)
      // The ring chain goes. A desk timer chain stays: this also runs when
      // the ack queue reaches the server, long after "I'm up" set it.
      Task { await IncidentRearm.cancel(incidentId: incidentId, for: .ackSent) }
      result(nil)

    case "setMagicTapArmed":
      magicTapArmed = args["armed"] as? Bool ?? false
      result(nil)

    case "hasTorch":
      // Whether the phone has a flash unit. Dart hides the flash switch on a
      // device without one, such as most iPads.
      result(AlarmScreenTorch.hasTorch)

    case "setScreenFlash":
      // The flash that goes with the Flutter alarm screen. Dart turns it on
      // when the screen is ringing a topic with the flash switch on, and off
      // when the alarm is acknowledged or the screen leaves.
      if args["on"] as? Bool == true {
        AlarmScreenTorch.shared.start(topics: args["topics"] as? [String] ?? [])
      } else {
        AlarmScreenTorch.shared.stop(reason: "dart")
      }
      result(nil)

    case "receivedAlarmFor":
      // Whether an alarm push reached this phone for the incident. A setup
      // test ticks "the push arrived" only on this answer.
      let incidentId = args["incident_id"] as? String ?? ""
      result(!incidentId.isEmpty && ReceivedAlarmPushStore.contains(incidentId: incidentId))

    case "isRinging":
      // True while an AlarmKit alarm is going off. Dart holds a shared sound
      // file until this is false, so the cropper never covers an alarm.
      #if canImport(AlarmKit)
      if #available(iOS 26.0, *) {
        result((try? AlarmManager.shared.alarms)?.contains { $0.state == .alerting } ?? false)
        return
      }
      #endif
      result(false)

    case "debugSnapshot":
      Task {
        let snapshot = await AlarmDebug.snapshot()
        await MainActor.run { result(snapshot) }
      }

    case "probeAlarmCapacity":
      // Developer screen only. Sets 60 alarms an hour out, lists them back
      // and cancels them, to learn how many AlarmKit holds for one app.
      #if DEBUG
      Task {
        let found = await AlarmDebug.probeAlarmCapacity()
        await MainActor.run { result(found) }
      }
      #else
      result(FlutterMethodNotImplemented)
      #endif

    case "cancelAllRearms":
      Task {
        await AlarmDebug.cancelAllRearms()
        await MainActor.run { result(nil) }
      }

    case "clearContentCache":
      AlarmDebug.clearContentCache()
      result(nil)

    case "clearAckedSet":
      AlarmDebug.clearAckedSet()
      result(nil)

    case "showingIncidentIds":
      guard #available(iOS 16.2, *) else { result([String]()); return }
      result(IncidentActivityCoordinator.shared.showingIncidentIds())

    case "takePendingActivityTokens":
      guard #available(iOS 16.2, *) else { result([[String: Any]]()); return }
      result(IncidentActivityCoordinator.shared.takePendingTokens())

    case "pushToStartReady":
      result(UserDefaults.standard.bool(forKey: "flutter.live_activity_push_to_start_ready"))

    case "publishQuietHours":
      // Dart owns the window. This copy is here so the notification
      // extension, which cannot read the app's preferences, can see it too.
      QuietHours.write(
        QuietHours(
          isEnabled: args["enabled"] as? Bool ?? QuietHours.defaults.isEnabled,
          startMinutes: args["start_minutes"] as? Int ?? QuietHours.defaults.startMinutes,
          endMinutes: args["end_minutes"] as? Int ?? QuietHours.defaults.endMinutes,
          criticalRingsThrough: args["critical_rings"] as? Bool
            ?? QuietHours.defaults.criticalRingsThrough
        ),
        to: QuietHours.groupDefaults
      )
      result(nil)

    case "setOpenIncidents":
      // Dart's `AlarmFocus` list. The delegate above reads it to know an
      // alarm is under way, which it cannot work out on its own.
      OpenIncidentStore.write(incidentIds: args["incident_ids"] as? [String] ?? [])
      result(nil)

    case "cacheIncidentContent":
      // The app loaded this incident in the foreground, so the extension does
      // not have to call the server for it when the next repeat lands.
      guard let incidentId = args["incident_id"] as? String,
            let title = args["title"] as? String,
            let body = args["body"] as? String else {
        result(FlutterError(
          code: "bad_args", message: "incident_id, title and body required", details: nil
        ))
        return
      }
      IncidentContentCache.write(
        IncidentContent(
          title: title,
          body: body,
          tags: args["tags"] as? [String] ?? [],
          click: args["click"] as? String,
          topic: args["topic"] as? String
        ),
        for: incidentId,
        lastMessageAt: args["last_message_at"] as? Int
      )
      result(nil)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func alarmAuthorizationName() -> String {
    #if canImport(AlarmKit)
    if #available(iOS 26.0, *) {
      switch IncidentAlarmScheduler.authorization {
      case .authorized: return "authorized"
      case .denied: return "denied"
      case .notDetermined: return "notDetermined"
      @unknown default: return "notDetermined"
      }
    }
    #endif
    return "unsupported"
  }

  private func scheduleAlarm(
    incidentId: String,
    topic: String,
    server: String,
    title: String,
    sound: String?,
    // A push-driven alarm keeps the short default; only onboarding's test
    // alarm passes a delay of its own.
    delaySeconds: Int? = nil,
    ringUntil: Date? = nil,
    completion: @escaping (Bool) -> Void
  ) {
    #if canImport(AlarmKit)
    if #available(iOS 26.0, *) {
      Task {
        let ok = await AlarmSerial.shared.run {
          await IncidentAlarmScheduler.schedule(
            incidentId: incidentId, topic: topic, server: server, title: title, sound: sound,
            delay: delaySeconds.map(TimeInterval.init) ?? IncidentAlarmScheduler.leadTime,
            ringUntil: ringUntil
          )
        }
        await MainActor.run {
          if ok {
            self.alarmChannel?.invokeMethod("onAlarmScheduled", arguments: incidentId)
          }
          completion(ok)
        }
      }
      return
    }
    #endif
    NSLog("CritAlarmAlarm: alarm_not_scheduled reason=alarmkit_unavailable incident_id=%@", incidentId)
    completion(false)
  }

  /// The path-2 trigger. A push with `content-available: 1` wakes the app here
  /// with no UI, and the alarm is scheduled from the main process.
  ///
  /// Which of this and the extension actually does the scheduling is decided by
  /// `AlarmTriggerPath` (docs/specs/remote-alarm-ios-spike.md). Both are wired;
  /// the losing one logs and returns.
  override func application(
    _ application: UIApplication,
    didReceiveRemoteNotification userInfo: [AnyHashable: Any],
    fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
  ) {
    // The weekly check (api.md §5.4) is not an incident push. It is answered
    // and nothing else happens: no notification, no sound, no Live Activity,
    // no alarm, and nothing below this line runs for it. Every other push is
    // not a check and goes on exactly as before.
    if let check = CheckPush(payload: userInfo) {
      WeeklyCheckResponder.answer(check) { sent in
        DispatchQueue.main.async { completionHandler(sent ? .newData : .noData) }
      }
      return
    }

    guard let push = IncidentPush(payload: userInfo) else {
      completionHandler(.noData)
      return
    }
    NSLog(
      "CritAlarm: background_push kind=%@ priority=%d incident_id=%@",
      push.kind.rawValue, push.priority, push.incidentId ?? "-"
    )

    guard let incidentId = push.incidentId else {
      completionHandler(.noData)
      return
    }
    // What a setup test proves reads this (W4): the push reached this phone.
    if push.kind != .p4 { ReceivedAlarmPushStore.record(incidentId: incidentId) }

    // A push that says the incident is done cancels the alarm and ends the card.
    if push.kind == .p4 {
      completionHandler(.noData)
      return
    }

    guard AlarmTriggerPath.chosen == .appBackgroundPush else {
      NSLog("CritAlarm: background_push_ignored reason=extension_owns_scheduling")
      completionHandler(.noData)
      return
    }

    // What the user already stopped on this phone. A repeat for one of those
    // must not ring again while the ack is still on its way to the server.
    // A reopen is a new stage, so it drops the mark and rings. Old marks are
    // pruned on every run so the set never outlives the incident.
    AckedIncidentStore.prune(
      olderThan: AckedIncidentStore.pruneWindow(topic: push.topic)
    )
    if AlarmScheduleRule.clearsAck(kind: push.kind) {
      AckedIncidentStore.clear(incidentId: incidentId)
    }
    if !AlarmScheduleRule.shouldSchedule(
      kind: push.kind, incidentId: incidentId, acked: AckedIncidentStore.all()
    ) {
      NSLog("CritAlarm: background_push_ignored reason=acked_locally incident_id=%@", incidentId)
      completionHandler(.noData)
      return
    }

    // Quiet hours holds the ring and nothing else. This is the live gate: it
    // is this handler that schedules the alarm on a real phone, so the same
    // check in Dart and in the extension does nothing until one of those
    // paths is the one in use. The notification has already been delivered by
    // the time iOS calls this, so the page still arrives, the incident still
    // opens and the card still shows; only the schedule call is skipped.
    let quietHours = QuietHours.read(from: QuietHours.groupDefaults)
    if quietHours.holdsRing(
      minuteOfDay: QuietHours.minuteOf(Date()),
      priority: push.priority
    ) {
      NSLog("CritAlarm: background_push_ignored reason=quiet_hours")
      completionHandler(.noData)
      return
    }

    // The one push arming path. The generation moves on now, before the
    // arming step is queued, so a stop that asked before this push is
    // refused, and one already running finishes before the new ring is set.
    RingGeneration.bump(incidentId: incidentId)
    // api.md §5.1 since 1.27.0. With it the chain uses this topic's timers and
    // sees its critical switch; an older server leaves it out.
    let topic = push.topic ?? ""
    let title = push.title ?? "Crit Alarm"
    let sound = userInfo["sound"] as? String
    let alarmKit = IncidentChain.usesAlarmKit
    let plan = ChainRule.pushPlan(
      kind: push.kind,
      ringChainHeld: IncidentChainStore.holdsRing(incidentId: incidentId),
      alarmKit: alarmKit,
      repeatIntervalS: TopicTimers.read(topic: topic)?.repeatIntervalS
        ?? RearmRule.defaultRepeatIntervalS
    )
    NSLog(
      "CritAlarm: push_chain_plan incident_id=%@ own_alarm=%d chain=%@",
      incidentId, plan.setsOwnAlarm ? 1 : 0, "\(plan.chain)"
    )
    // After the push's own alarm (or none), the chain, as one more serial
    // step. Only then is iOS told the push is handled.
    let setChain: (Bool) -> Void = { ok in
      Task { @MainActor in
        await AlarmSerial.shared.run {
          if !alarmKit {
            // Below iOS 26 no alarm wrote the incident down, and the chain
            // and Stop both read it from here.
            PendingIncidentStore.write(
              incidentId: incidentId, topic: topic, server: push.server.absoluteString,
              title: title, openedAt: PendingIncidentStore.read(incidentId: incidentId)?.openedAt ?? Date(),
              ringUntil: push.ringUntil, sound: sound
            )
          }
          switch plan.chain {
          case .none:
            break
          case .topUp:
            await IncidentChain.topUp(incidentId: incidentId)
          case .reset(let offsetS):
            await IncidentChain.armRing(incidentId: incidentId, offsetS: offsetS)
          }
        }
        completionHandler(ok ? .newData : .noData)
      }
    }
    guard plan.setsOwnAlarm else {
      setChain(true)
      return
    }
    scheduleAlarm(
      incidentId: incidentId,
      topic: topic,
      server: push.server.absoluteString,
      title: title,
      sound: sound,
      // Stored with the incident by the scheduler, so a Stop tapped seconds
      // later can decide whether to re-arm without a network call.
      ringUntil: push.ringUntil
    ) { ok in
      setChain(ok || !alarmKit)
    }
  }
}

// MARK: - Sound library

/// The native half of the sound picker.
///
/// iOS has no alarm audio stream. Both the alarm API and the notification API
/// take a file *name* and look for it in the app bundle and in a
/// `Library/Sounds` folder. Flutter assets live inside `App.framework`, which
/// is neither, so every bundled sound is copied out to `Library/Sounds` on
/// launch and referenced by name from then on. The folder is the app group's
/// one (`SharedSounds`), so the notification extension can see the files too.
///
/// `UNNotificationSound` reads caf, wav and aiff only, never mp3, so the copy
/// is also a conversion.
enum SoundLibrary {
  /// Every read and write of a sound file runs here, one at a time and in
  /// the order asked, so none of it blocks the main thread.
  static let workQueue = DispatchQueue(label: "app.critalarm.sound.files", qos: .userInitiated)

  /// Runs [work] on [workQueue] and hands its answer to Flutter on the main
  /// thread.
  static func inBackground(_ result: @escaping FlutterResult, _ work: @escaping () -> Any?) {
    workQueue.async {
      let answer = work()
      DispatchQueue.main.async { result(answer) }
    }
  }

  /// The app's own `Library/Sounds`. Where sounds lived before they moved to
  /// the app group, and the fallback if the group is missing.
  static var appSoundsDirectory: URL? {
    FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first?
      .appendingPathComponent("Sounds", isDirectory: true)
  }

  /// The app group's `Library/Sounds`, created if it is not there yet.
  static var soundsDirectory: URL? {
    guard let directory = SharedSounds.groupSoundsDirectory ?? appSoundsDirectory else { return nil }
    try? FileManager.default.createDirectory(
      at: directory, withIntermediateDirectories: true
    )
    return directory
  }

  /// Moves every sound out of the app's own `Library/Sounds` into the app
  /// group's. Safe to run more than once: a file already in the group is kept
  /// and the old copy is dropped.
  static func migrateToGroupContainer() {
    guard let old = appSoundsDirectory,
          let new = soundsDirectory,
          old.standardizedFileURL != new.standardizedFileURL,
          let names = try? FileManager.default.contentsOfDirectory(atPath: old.path)
    else { return }
    var moved = 0
    for name in names {
      let from = old.appendingPathComponent(name)
      let to = new.appendingPathComponent(name)
      if FileManager.default.fileExists(atPath: to.path) {
        try? FileManager.default.removeItem(at: from)
      } else if (try? FileManager.default.moveItem(at: from, to: to)) != nil {
        moved += 1
      }
    }
    if moved > 0 { NSLog("CritAlarmSound: sounds_moved_to_group count=%d", moved) }
  }

  /// Dart keeps the absolute path it got at import time. That path goes stale
  /// when the files move to the group, or when iOS moves the app's container
  /// on an update, so a missing file is looked up by name in the sounds folder.
  static func localURL(forStoredPath path: String) -> URL {
    let stored = URL(fileURLWithPath: path)
    if FileManager.default.fileExists(atPath: stored.path) { return stored }
    guard let directory = soundsDirectory else { return stored }
    let byName = directory.appendingPathComponent(stored.lastPathComponent)
    return FileManager.default.fileExists(atPath: byName.path) ? byName : stored
  }

  /// Turns `assets/sounds/classic_siren.mp3` into a real file inside the bundle.
  static func bundleURL(forFlutterAsset asset: String) -> URL? {
    let key = FlutterDartProject.lookupKey(forAsset: asset)
    guard let path = Bundle.main.path(forResource: key, ofType: nil) else { return nil }
    return URL(fileURLWithPath: path)
  }

  /// Raised when the bundled sounds must be converted again on phones that
  /// already hold them. 2: the silent padding at the two ends is cut.
  static let bundledCafRevision = 2
  private static let bundledCafRevisionKey = "sound.bundled_caf_revision"

  /// Copies the bundled sounds into `Library/Sounds` as caf.
  ///
  /// Cheap to call on every launch: a file already there is left alone,
  /// unless it was written before [bundledCafRevision]. Then every bundled
  /// sound is converted once more.
  @discardableResult
  static func prepare(assets: [String]) -> Bool {
    guard let directory = soundsDirectory else { return false }
    let defaults = UserDefaults.standard
    let redo = defaults.integer(forKey: bundledCafRevisionKey) < bundledCafRevision
    var allDone = true
    for asset in assets {
      let name = (asset as NSString).lastPathComponent
      let id = (name as NSString).deletingPathExtension
      let destination = directory.appendingPathComponent("\(id).caf")
      let exists = FileManager.default.fileExists(atPath: destination.path)
      if exists && !redo { continue }
      // Written beside the caf and moved over it, so a conversion that
      // fails leaves the old caf to ring.
      let fresh = directory.appendingPathComponent("\(id).new.caf")
      guard let source = bundleURL(forFlutterAsset: asset),
            convertToCAF(source: source, destination: fresh, trimPadding: true),
            install(fresh, over: destination, exists: exists) else {
        NSLog("CritAlarmSound: prepare_failed asset=%@", asset)
        try? FileManager.default.removeItem(at: fresh)
        allDone = false
        continue
      }
    }
    if redo && allDone && !assets.isEmpty {
      defaults.set(bundledCafRevision, forKey: bundledCafRevisionKey)
    }
    NSLog("CritAlarmSound: prepared count=%d ok=%@ redo=%@", assets.count, "\(allDone)", "\(redo)")
    return allDone
  }

  private static func install(_ fresh: URL, over destination: URL, exists: Bool) -> Bool {
    do {
      if exists {
        _ = try FileManager.default.replaceItemAt(destination, withItemAt: fresh)
      } else {
        try FileManager.default.moveItem(at: fresh, to: destination)
      }
      return true
    } catch {
      NSLog("CritAlarmSound: install_failed path=%@ error=%@", destination.path, "\(error)")
      return false
    }
  }

  /// The caf [prepare] made for a bundled [asset], nil when it is not there.
  static func preparedURL(forFlutterAsset asset: String) -> URL? {
    let name = (asset as NSString).lastPathComponent
    let id = (name as NSString).deletingPathExtension
    guard let caf = soundsDirectory?.appendingPathComponent("\(id).caf"),
          FileManager.default.fileExists(atPath: caf.path) else { return nil }
    return caf
  }

  /// Decodes anything AVFoundation can read and writes 16-bit mono PCM in a
  /// caf, at the source's own sample rate. With a [range], only that part is
  /// written, with a 50 ms fade at each end so the cut does not click.
  ///
  /// `GaplessCaf` does the work, so the caf is exactly as long as the
  /// decoded source: no MP3 encoder delay or padding, no AAC priming. A file
  /// `AVAudioFile` cannot read goes through AVAssetReader instead, which
  /// keeps whatever priming and padding the source carries.
  ///
  /// [trimPadding] is for bundled sounds: it leaves out the silent padding
  /// at the two ends, so the sound loops with no hole.
  static func convertToCAF(
    source: URL, destination: URL, range: CMTimeRange? = nil, trimPadding: Bool = false
  ) -> Bool {
    if GaplessCaf.convert(
      source: source, destination: destination,
      start: range.map { CMTimeGetSeconds($0.start) },
      end: range.map { CMTimeGetSeconds($0.end) },
      trimPadding: trimPadding
    ) {
      return true
    }
    NSLog("CritAlarmSound: convert_fallback reader=asset_reader path=%@", source.lastPathComponent)
    return convertWithAssetReader(source: source, destination: destination, range: range)
  }

  /// The older conversion, for a file only AVAssetReader can open.
  private static func convertWithAssetReader(source: URL, destination: URL, range: CMTimeRange?) -> Bool {
    // Exact timing, so a cut in a VBR mp3 lands where the user put it.
    let asset = AVURLAsset(url: source, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
    guard let track = asset.tracks(withMediaType: .audio).first,
          let reader = try? AVAssetReader(asset: asset),
          let writer = try? AVAssetWriter(outputURL: destination, fileType: .caf)
    else { return false }
    if let range { reader.timeRange = range }

    // The source's own rate, so nothing is resampled.
    let sourceRate: Double = {
      guard let first = track.formatDescriptions.first else { return 44100 }
      // AVFoundation hands format descriptions over as Any; this is a CF type.
      let description = first as! CMFormatDescription
      let rate = CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee.mSampleRate ?? 0
      return rate > 0 ? rate : 44100
    }()

    // The reader hands over mono Int16 at that rate, the same as what is
    // written, so the fade can work on the samples directly.
    let pcm = GaplessCaf.settings(sampleRate: sourceRate)
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: pcm)
    let input = AVAssetWriterInput(mediaType: .audio, outputSettings: pcm)
    input.expectsMediaDataInRealTime = false
    guard reader.canAdd(output), writer.canAdd(input) else { return false }
    reader.add(output)
    writer.add(input)

    guard writer.startWriting() else { return false }
    writer.startSession(atSourceTime: range?.start ?? .zero)
    guard reader.startReading() else {
      writer.cancelWriting()
      try? FileManager.default.removeItem(at: destination)
      return false
    }

    let fade = range.map { ClipFade(range: $0, seconds: 0.05) }
    let queue = DispatchQueue(label: "app.critalarm.sound.convert")
    let done = DispatchSemaphore(value: 0)
    input.requestMediaDataWhenReady(on: queue) {
      while input.isReadyForMoreMediaData {
        if let buffer = output.copyNextSampleBuffer() {
          input.append(fade?.apply(to: buffer) ?? buffer)
        } else {
          input.markAsFinished()
          if let range { writer.endSession(atSourceTime: range.end) }
          writer.finishWriting { done.signal() }
          return
        }
      }
    }
    if done.wait(timeout: .now() + 60) == .timedOut {
      // Stop both first, so a late finishWriting cannot put a partial file
      // back after it is deleted.
      reader.cancelReading()
      writer.cancelWriting()
      NSLog("CritAlarmSound: convert_timed_out path=%@", destination.path)
      try? FileManager.default.removeItem(at: destination)
      return false
    }
    let ok = writer.status == .completed && reader.status == .completed
    if !ok { try? FileManager.default.removeItem(at: destination) }
    return ok
  }

  /// Length in whole milliseconds. Zero when nothing could read the file.
  static func durationMs(of url: URL) -> Int {
    let seconds = CMTimeGetSeconds(AVURLAsset(url: url).duration)
    guard seconds.isFinite, seconds > 0 else { return 0 }
    return Int(seconds * 1000)
  }

  /// How loud [url] is across [count] even slices: RMS per slice, the loudest
  /// at 1. Decoded at 8 kHz mono one buffer at a time, keeping only a running
  /// sum per slice, so a long file never sits in memory. Empty on failure.
  static func readPeaks(url: URL, count: Int, token: String? = nil) -> [Double] {
    guard count > 0 else { return [] }
    defer { forgetToken(token) }
    let asset = AVURLAsset(url: url)
    let seconds = CMTimeGetSeconds(asset.duration)
    guard seconds.isFinite, seconds > 0,
          let track = asset.tracks(withMediaType: .audio).first,
          let reader = try? AVAssetReader(asset: asset)
    else { return [] }

    let rate = 8000.0
    let settings: [String: Any] = [
      AVFormatIDKey: kAudioFormatLinearPCM,
      AVSampleRateKey: rate,
      AVNumberOfChannelsKey: 1,
      AVLinearPCMBitDepthKey: 16,
      AVLinearPCMIsFloatKey: false,
      AVLinearPCMIsBigEndianKey: false,
      AVLinearPCMIsNonInterleaved: false,
    ]
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
    output.alwaysCopiesSampleData = false
    guard reader.canAdd(output) else { return [] }
    reader.add(output)
    guard reader.startReading() else { return [] }

    let totalFrames = max(1.0, seconds * rate)
    var sums = [Double](repeating: 0, count: count)
    var frames = [Int](repeating: 0, count: count)
    var frameIndex = 0
    var samples = [Int16]()
    while true {
      if isCancelled(token) {
        reader.cancelReading()
        NSLog("CritAlarmSound: peaks_cancelled")
        return []
      }
      let more: Bool = autoreleasepool {
        guard let buffer = output.copyNextSampleBuffer() else { return false }
        guard let block = CMSampleBufferGetDataBuffer(buffer) else { return true }
        let sampleCount = CMBlockBufferGetDataLength(block) / 2
        guard sampleCount > 0 else { return true }
        if samples.count < sampleCount {
          samples = [Int16](repeating: 0, count: sampleCount)
        }
        let copied = samples.withUnsafeMutableBytes { raw in
          CMBlockBufferCopyDataBytes(
            block, atOffset: 0, dataLength: sampleCount * 2, destination: raw.baseAddress!
          )
        }
        guard copied == kCMBlockBufferNoErr else { return true }
        for i in 0..<sampleCount {
          let value = Double(samples[i]) / 32768
          let slice = min(count - 1, Int(Double(frameIndex) * Double(count) / totalFrames))
          sums[slice] += value * value
          frames[slice] += 1
          frameIndex += 1
        }
        return true
      }
      if !more { break }
    }
    guard reader.status == .completed else { return [] }

    let rms = (0..<count).map { frames[$0] > 0 ? (sums[$0] / Double(frames[$0])).squareRoot() : 0 }
    let loudest = rms.max() ?? 0
    return loudest > 0 ? rms.map { $0 / loudest } : rms
  }

  /// Tokens of peak reads Dart has asked to stop. Written from the main
  /// thread, read from the work queue.
  private static let cancelLock = NSLock()
  private static var cancelledTokens = Set<String>()

  static func cancelPeaks(token: String) {
    cancelLock.lock()
    cancelledTokens.insert(token)
    cancelLock.unlock()
  }

  private static func isCancelled(_ token: String?) -> Bool {
    guard let token else { return false }
    cancelLock.lock()
    defer { cancelLock.unlock() }
    return cancelledTokens.contains(token)
  }

  private static func forgetToken(_ token: String?) {
    guard let token else { return }
    cancelLock.lock()
    cancelledTokens.remove(token)
    cancelLock.unlock()
  }

  /// Cuts [startMs] to [endMs] out of a file the user picked and saves it in
  /// `Library/Sounds` as caf, under [id]. With no range the whole file is
  /// kept. The result must be under 30 seconds, or iOS would play the
  /// default sound instead, so anything longer is deleted.
  static func importSound(source: URL, id: String, startMs: Int?, endMs: Int?) -> [String: Any]? {
    guard let directory = soundsDirectory else { return nil }
    let destination = directory.appendingPathComponent("\(id).caf")
    try? FileManager.default.removeItem(at: destination)
    var range: CMTimeRange?
    if startMs != nil || endMs != nil {
      // A range was sent. A bad one fails rather than keeping the whole file.
      guard let startMs, let endMs, endMs > startMs, startMs >= 0 else {
        NSLog("CritAlarmSound: import_bad_range id=%@", id)
        return nil
      }
      range = CMTimeRange(
        start: CMTime(value: CMTimeValue(startMs), timescale: 1000),
        end: CMTime(value: CMTimeValue(endMs), timescale: 1000)
      )
    }
    guard convertToCAF(source: source, destination: destination, range: range) else {
      NSLog("CritAlarmSound: import_failed id=%@", id)
      return nil
    }
    let ms = durationMs(of: destination)
    guard ms > 0, SharedSounds.ringsOnIphone(durationMs: ms) else {
      NSLog("CritAlarmSound: import_rejected id=%@ duration_ms=%d", id, ms)
      try? FileManager.default.removeItem(at: destination)
      return nil
    }
    // The conversion wrote a new file, and a new file starts unflagged.
    BackupExclusion.exclude(destination)
    let size = (try? FileManager.default.attributesOfItem(atPath: destination.path)[.size] as? Int) ?? 0
    NSLog("CritAlarmSound: sound_imported id=%@ path=%@ duration_ms=%d size_bytes=%d", id, destination.path, ms, size)
    return ["path": destination.path, "duration_ms": ms, "size_bytes": size]
  }

  /// The file name the alarm and notification APIs are handed.
  static func fileName(forSoundId id: String) -> String { SharedSounds.fileNameFor(soundID: id) }

  /// The file name for [id], or nil when the id is empty or the file on disk
  /// runs 30 seconds or more. A missing file is still published; the
  /// extension checks that itself when the push arrives.
  static func ringableFileName(forSoundId id: String) -> String? {
    guard !id.isEmpty else { return nil }
    let name = fileName(forSoundId: id)
    if let directory = soundsDirectory {
      let url = directory.appendingPathComponent(name)
      if FileManager.default.fileExists(atPath: url.path),
         !SharedSounds.ringsOnIphone(durationMs: durationMs(of: url)) {
        NSLog("CritAlarmSound: not_published_too_long name=%@", name)
        return nil
      }
    }
    return name
  }

  /// Hands the notification extension the current choices. The extension
  /// runs in its own process and cannot read the app's defaults, so it reads
  /// these from the app group instead.
  ///
  /// `shared_preferences` on iOS writes into the standard user defaults with a
  /// `flutter.` prefix, which is where the choices are read from here. No
  /// choice, or a sound too long for iOS to play, publishes nothing, so the
  /// push keeps its own `alarm.caf`.
  @discardableResult
  static func publishToExtension(convertPackSounds: Bool = true) -> Bool {
    guard let shared = SharedSounds.groupDefaults else { return false }
    let defaults = UserDefaults.standard
    // Pack sounds ring from a caf made only while a choice uses them.
    let storedDefault = defaults.string(forKey: "flutter.alarm_sound_default")
    let storedPerTopic = defaults.string(forKey: "flutter.alarm_sound_per_topic")
    var inUse = Set<String>()
    if let id = storedDefault { inUse.insert(id) }
    if let raw = storedPerTopic,
       let data = raw.data(using: .utf8),
       let map = try? JSONSerialization.jsonObject(with: data) as? [String: String] {
      inUse.formUnion(map.values)
    }
    var published = false
    SoundPackBridge.live.sync(
      inUse: inUse,
      drawn: packSoundsToDraw(choices: inUse, defaults: defaults),
      // With neither key readable, nothing may be deleted.
      choicesReadable: storedDefault != nil || storedPerTopic != nil,
      convertMissing: convertPackSounds
    ) {
      published = publishChoices(defaults: defaults, to: shared)
    }
    // Not on the main thread pass: it reads the length of every sound.
    if convertPackSounds { publishRandomPool(); makeDrawnPackSounds() }
    return published
  }

  /// Whether [defaults] holds anything Dart wrote. `shared_preferences`
  /// writes every key with the `flutter.` prefix, and the app has written
  /// some by the end of its first launch. None at all means the store
  /// could not be read (the phone has not been unlocked since it started)
  /// or nothing was ever written, and then there is nothing to publish
  /// either way.
  static func defaultsWereRead(_ defaults: UserDefaults) -> Bool {
    defaults.dictionaryRepresentation().keys.contains { $0.hasPrefix("flutter.") }
  }

  /// Writes the ringable file names into the group for the extension.
  ///
  /// The lock flag Dart wrote goes with them. While it is set no own sound
  /// is published (`SharedSounds.choicesToPublish`), and the saved choices
  /// stay as they are, so they ring again once the flag clears.
  ///
  /// Not private, so the unit tests can hand it two defaults of their own.
  @discardableResult
  static func publishChoices(defaults: UserDefaults, to shared: UserDefaults) -> Bool {
    // A launch before the phone's first unlock reads the app's defaults as
    // empty. Publishing that would wipe the own sound lock and every
    // challenge flag in the group until the next publish. What could not
    // be read never replaces what is written: the group stays as it is,
    // and the caller is told nothing was published so it tries again.
    guard defaultsWereRead(defaults) else {
      NSLog("CritAlarmSound: assignments_not_published reason=defaults_unread")
      return false
    }
    var perTopicIds: [String: String] = [:]
    if let raw = defaults.string(forKey: "flutter.alarm_sound_per_topic"),
       let data = raw.data(using: .utf8),
       let map = try? JSONSerialization.jsonObject(with: data) as? [String: String] {
      perTopicIds = map
    }
    // False when Dart has not written it yet, or it is not a boolean.
    let ownLocked = defaults.bool(forKey: OwnSoundLock.appKey)
    let choices = SharedSounds.choicesToPublish(
      defaultId: defaults.string(forKey: "flutter.alarm_sound_default"),
      perTopicIds: perTopicIds,
      ownLocked: ownLocked,
      ringableFileName: ringableFileName(forSoundId:)
    )
    SharedSounds.publish(
      defaultFile: choices.defaultFile,
      perTopicFiles: choices.perTopicFiles,
      ownLocked: ownLocked,
      to: shared
    )
    publishRandomInputs(defaults: defaults, to: shared)
    // The topics that owe a wake-up challenge go the same way, for the
    // Done button on the Live Activity.
    ChallengeFlag.publish(from: defaults, to: shared)
    NSLog(
      "CritAlarmSound: assignments_published topics=%d own_locked=%@",
      choices.perTopicFiles.count, ownLocked ? "yes" : "no"
    )
    return true
  }
}

/// Ramps the first and last part of a cut from silence and back, so the clip
/// starts and stops without a click. Expects mono Int16 buffers, which is what
/// `convertToCAF` asks the reader for.
struct ClipFade {
  let start: Double
  let end: Double
  let seconds: Double

  init(range: CMTimeRange, seconds: Double) {
    start = CMTimeGetSeconds(range.start)
    end = CMTimeGetSeconds(range.end)
    self.seconds = seconds
  }

  func gain(at time: Double) -> Double {
    min(1, max(0, (time - start) / seconds), max(0, (end - time) / seconds))
  }

  /// A copy of [buffer] with the gain applied, or [buffer] itself when none
  /// of it falls inside a fade.
  func apply(to buffer: CMSampleBuffer) -> CMSampleBuffer {
    let startTime = CMSampleBufferGetPresentationTimeStamp(buffer)
    let frames = CMSampleBufferGetNumSamples(buffer)
    guard frames > 0,
          let format = CMSampleBufferGetFormatDescription(buffer),
          let stream = CMAudioFormatDescriptionGetStreamBasicDescription(format)?.pointee,
          stream.mChannelsPerFrame == 1, stream.mBitsPerChannel == 16,
          let block = CMSampleBufferGetDataBuffer(buffer)
    else { return buffer }
    let rate = stream.mSampleRate
    let first = CMTimeGetSeconds(startTime)
    let last = first + Double(frames) / rate
    if first >= start + seconds && last <= end - seconds { return buffer }

    let byteCount = CMBlockBufferGetDataLength(block)
    var samples = [Int16](repeating: 0, count: byteCount / 2)
    let copied = samples.withUnsafeMutableBytes { raw in
      CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: byteCount, destination: raw.baseAddress!)
    }
    guard copied == kCMBlockBufferNoErr else { return buffer }
    for i in samples.indices {
      let g = gain(at: first + Double(i) / rate)
      if g < 1 { samples[i] = Int16(Double(samples[i]) * g) }
    }

    var faded: CMBlockBuffer?
    guard CMBlockBufferCreateWithMemoryBlock(
      allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: byteCount,
      blockAllocator: kCFAllocatorDefault, customBlockSource: nil, offsetToData: 0,
      dataLength: byteCount, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &faded
    ) == kCMBlockBufferNoErr, let faded else { return buffer }
    let written = samples.withUnsafeBytes { raw in
      CMBlockBufferReplaceDataBytes(
        with: raw.baseAddress!, blockBuffer: faded, offsetIntoDestination: 0, dataLength: byteCount
      )
    }
    guard written == kCMBlockBufferNoErr else { return buffer }
    var out: CMSampleBuffer?
    let status = CMAudioSampleBufferCreateReadyWithPacketDescriptions(
      allocator: kCFAllocatorDefault, dataBuffer: faded, formatDescription: format,
      sampleCount: frames, presentationTimeStamp: startTime, packetDescriptions: nil,
      sampleBufferOut: &out
    )
    guard status == noErr, let out else { return buffer }
    return out
  }
}

/// Plays one sound in the picker.
///
/// `.playback` rather than `.ambient`, so a preview is audible with the ring
/// switch on silent, which is the point of an alarm sound.
final class SoundPreviewPlayer: NSObject, AVAudioPlayerDelegate {
  static let shared = SoundPreviewPlayer()

  private var player: AVAudioPlayer?

  /// Stops a clip preview at the end of its range. Invalidated in [stop].
  private var stopTimer: Timer?

  /// The path Dart asked to play, handed back when it ends so Dart can tell
  /// a late event for an old preview from one for the current preview.
  private var playingPath: String?

  /// Called on the main thread with the playing path when a preview stops
  /// without Dart asking: it played to the end, or a call or another app took
  /// the audio.
  var onEnded: ((String) -> Void)?

  override init() {
    super.init()
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(interrupted(_:)),
      name: AVAudioSession.interruptionNotification,
      object: nil
    )
  }

  @objc private func interrupted(_ note: Notification) {
    guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
          AVAudioSession.InterruptionType(rawValue: raw) == .began else { return }
    DispatchQueue.main.async { self.end() }
  }

  private func end() {
    guard player != nil else { return }
    let path = playingPath ?? ""
    stop()
    onEnded?(path)
  }

  /// Plays [url] once, or over and over with [loop]. With [from] and [to]
  /// (seconds), plays only that part, for a file open in the cropper.
  func start(
    url: URL, path: String, from: TimeInterval? = nil, to: TimeInterval? = nil, loop: Bool = false
  ) -> Bool {
    stop()
    playingPath = path
    do {
      try AVAudioSession.sharedInstance().setCategory(.playback, options: [.duckOthers])
      try AVAudioSession.sharedInstance().setActive(true)
      let player = try AVAudioPlayer(contentsOf: url)
      player.delegate = self
      // One pass, unless the picker asked for a loop. A clip range never
      // loops. -1 plays again from the start until stop().
      player.numberOfLoops = loop && from == nil && to == nil ? -1 : 0
      player.prepareToPlay()
      if let from { player.currentTime = from }
      self.player = player
      let playing = player.play()
      if playing, let from, let to, to > from {
        stopTimer = Timer.scheduledTimer(withTimeInterval: to - from, repeats: false) { [weak self] _ in
          self?.end()
        }
      }
      return playing
    } catch {
      NSLog("CritAlarmSound: preview_failed url=%@ error=%@", url.path, "\(error)")
      return false
    }
  }

  func stop() {
    stopTimer?.invalidate()
    stopTimer = nil
    player?.stop()
    player = nil
    playingPath = nil
    try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
  }

  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    end()
  }

  func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
    end()
  }
}

extension AppDelegate {
  /// Wires `app.critalarm/sound`. Called from the engine setup.
  func attachSoundChannel(messenger: FlutterBinaryMessenger) -> FlutterMethodChannel {
    let channel = FlutterMethodChannel(name: "app.critalarm/sound", binaryMessenger: messenger)
    SoundPreviewPlayer.shared.onEnded = { [weak channel] path in
      channel?.invokeMethod("previewEnded", arguments: ["path": path])
    }
    IncomingAudioInbox.channel = channel
    channel.setMethodCallHandler { call, result in
      let args = call.arguments as? [String: Any] ?? [:]
      switch call.method {
      case "capabilities":
        result([
          // Answered by the measurement in
          // docs/specs/remote-alarm-ios-spike.md.
          "user_sounds_ring_alarm": AlarmSoundPolicy.librarySoundsRingAlarm,
          "bundled_sounds_ring_alarm": AlarmSoundPolicy.librarySoundsRingAlarm,
          "can_import_sounds": true,
        ])
      case "prepareBundledSounds":
        let assets = args["assets"] as? [String] ?? []
        SoundLibrary.inBackground(result) { SoundLibrary.prepare(assets: assets) }
        // A sound that came with an update joins the random choices.
        SoundLibrary.workQueue.async { SoundLibrary.publishRandomPool() }
      case "startPreview":
        guard let path = args["path"] as? String else { result(false); return }
        let isAsset = args["is_asset"] as? Bool ?? false
        let loop = args["loop"] as? Bool ?? false
        // A looping preview of a bundled sound plays the caf the alarm
        // rings, so the picker has the same seam. The file in the bundle is
        // the fallback, and its loop has a gap at every wrap.
        let url = isAsset
          ? (loop ? SoundLibrary.preparedURL(forFlutterAsset: path) : nil)
            ?? SoundLibrary.bundleURL(forFlutterAsset: path)
          : SoundLibrary.localURL(forStoredPath: path)
        guard let url else { result(false); return }
        let from = (args["start_ms"] as? Int).map { TimeInterval($0) / 1000 }
        let to = (args["end_ms"] as? Int).map { TimeInterval($0) / 1000 }
        result(SoundPreviewPlayer.shared.start(url: url, path: path, from: from, to: to, loop: loop))
      case "stopPreview":
        SoundPreviewPlayer.shared.stop()
        result(true)
      case "probeDuration":
        guard let path = args["path"] as? String else { result(0); return }
        SoundLibrary.inBackground(result) {
          SoundLibrary.durationMs(of: URL(fileURLWithPath: path))
        }
      case "importSound":
        guard let source = args["source_path"] as? String,
              let id = args["id"] as? String else { result(nil); return }
        let startMs = args["start_ms"] as? Int
        let endMs = args["end_ms"] as? Int
        SoundLibrary.inBackground(result) {
          SoundLibrary.importSound(
            source: URL(fileURLWithPath: source), id: id, startMs: startMs, endMs: endMs
          )
        }
      case "readPeaks":
        guard let path = args["path"] as? String else { result([Double]()); return }
        let isAsset = args["is_asset"] as? Bool ?? false
        let count = args["count"] as? Int ?? 0
        let token = args["token"] as? String
        SoundLibrary.inBackground(result) {
          // Dart's stored path can point at an old container, so user sounds
          // are found by file name, the same way the preview finds them.
          let url = isAsset
            ? SoundLibrary.bundleURL(forFlutterAsset: path)
            : SoundLibrary.localURL(forStoredPath: path)
          guard let url else { return [Double]() }
          return SoundLibrary.readPeaks(url: url, count: count, token: token)
        }
      case "cancelPeaks":
        // Answered at once, not queued: the read it stops is what holds the
        // queue.
        if let token = args["token"] as? String { SoundLibrary.cancelPeaks(token: token) }
        result(nil)
      case "deleteSound":
        guard let path = args["path"] as? String else { result(false); return }
        SoundLibrary.inBackground(result) {
          (try? FileManager.default.removeItem(at: SoundLibrary.localURL(forStoredPath: path))) != nil
        }
      case "publishSoundAssignments":
        SoundLibrary.inBackground(result) { SoundLibrary.publishToExtension() }
      case "takeIncomingAudio":
        result(IncomingAudioInbox.take())
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    return channel
  }
}

extension AppDelegate {
  /// Wires `app.critalarm/sound_packs`, the store-hosted sound packs. The
  /// calls and answers match Android's `SoundPackChannel`.
  func attachSoundPackChannel(messenger: FlutterBinaryMessenger) -> FlutterMethodChannel {
    let channel = FlutterMethodChannel(name: "app.critalarm/sound_packs", binaryMessenger: messenger)
    let bridge = SoundPackBridge.live
    channel.setMethodCallHandler { [weak channel] call, result in
      let args = call.arguments as? [String: Any] ?? [:]
      let pack = args["pack"] as? String ?? ""
      let ids = args["ids"] as? [String] ?? []
      switch call.method {
      case "packState":
        Task {
          let state = await bridge.packState(pack)
          await MainActor.run { result(state.dictionary) }
        }
      case "download":
        // Answers once the pack is on the device or the download failed.
        // Progress goes out as `packStateChanged` meanwhile, and stops once
        // the answer is sent, so a late update cannot undo it.
        let answered = AnsweredFlag()
        Task {
          let state = await bridge.download(pack) { fraction in
            DispatchQueue.main.async {
              guard !answered.value else { return }
              var update = SoundPackWire.downloading(fraction).dictionary
              update["pack"] = pack
              channel?.invokeMethod("packStateChanged", arguments: update)
            }
          }
          await MainActor.run {
            answered.value = true
            result(state.dictionary)
          }
        }
      case "packPath":
        result(bridge.packPath(pack, anySoundID: ids.first))
      case "installPack":
        SoundLibrary.inBackground(result) { bridge.install(pack, soundIDs: ids) }
        // A pack that has arrived joins the random choices.
        SoundLibrary.workQueue.async { SoundLibrary.makeDrawnPackSounds() }
      case "installedPackSounds":
        SoundLibrary.inBackground(result) { bridge.installed(pack, ids) }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    return channel
  }
}

/// Set on the main thread once a download call has answered.
final class AnsweredFlag {
  var value = false
}

extension SoundPackBridge {
  /// The real one: Apple's `AssetPackManager` on iOS 26 and later, no store
  /// below that, and the same sounds folder and caf conversion imported
  /// sounds use.
  static let live: SoundPackBridge = {
    var store: SoundPackStore?
    #if canImport(BackgroundAssets) && os(iOS)
    if #available(iOS 26.0, *) { store = AppleSoundPackStore() }
    #endif
    return SoundPackBridge(
      store: store,
      soundsDirectory: { SoundLibrary.soundsDirectory },
      convert: { SoundLibrary.convertToCAF(source: $0, destination: $1) },
      defaults: .standard
    )
  }()
}

/// What the spike found out about where AlarmKit will read a sound from.
///
/// One flag, one place, so flipping the answer flips the picker, the alarm and
/// the "notifications only" line together.
enum AlarmSoundPolicy {
  /// True when `AlertConfiguration.AlertSound.named(_:)` resolves a file in
  /// `Library/Sounds`. False means only a compiled-in bundle resource rings,
  /// and every picked sound is a notification sound only.
  ///
  /// Measured on device. See docs/specs/remote-alarm-ios-spike.md.
  static let librarySoundsRingAlarm = false
}

/// Two items, not one (api.md §4.2). Dart names the item it wants on every
/// call: the service, and whether that item syncs through iCloud. The account
/// item syncs so every handset on one Apple ID lands on the same account; the
/// device item does not, so each handset keeps its own device id.
///
/// `kSecAttrSynchronizable` is part of the lookup, so an item written when the
/// flag was true is invisible to a read asking for false. Dart passes "any" to
/// find both, which is how the old single item is still reachable after the
/// split. Updates never delete the old secret.
///
/// The same channel holds the sign-in session (`identity_session`), an
/// unsynced item that Dart writes with `this_device_only`. That item never
/// leaves the phone: no iCloud Keychain, no backup, no phone to phone
/// transfer.
enum DeviceIdentityKeychain {
  /// How readable the item is. Every item is readable after the first unlock,
  /// because pushes arrive with the phone locked. `this_device_only: true`
  /// adds ThisDeviceOnly, which an unsynced item needs to stay out of
  /// backups. A synced item cannot carry it, so the flag is ignored there.
  static func accessibility(_ arguments: Any?) -> CFString {
    let args = arguments as? [String: Any]
    let thisDeviceOnly = args?["this_device_only"] as? Bool ?? false
    let synced = args?["synchronizable"] as? Bool ?? false
    return thisDeviceOnly && !synced
      ? kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
      : kSecAttrAccessibleAfterFirstUnlock
  }

  /// What `synchronizable` may be on a call from Dart: true, false, or the
  /// string "any", which reads a synced and an unsynced copy at once.
  static func syncAttribute(_ value: Any?) -> Any? {
    if let flag = value as? Bool { return flag as NSNumber }
    if let name = value as? String, name == "any" { return kSecAttrSynchronizableAny }
    return nil
  }

  /// The query that names one Keychain item. Nil when Dart asked for an item
  /// this build does not know how to address.
  static func itemQuery(_ arguments: Any?) -> [String: Any]? {
    guard let args = arguments as? [String: Any],
          let service = args["service"] as? String,
          let sync = syncAttribute(args["synchronizable"]) else { return nil }
    var query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: "identity",
      kSecAttrSynchronizable as String: sync,
    ]
    if let group = NseCredentials.accessGroup {
      query[kSecAttrAccessGroup as String] = group
    }
    return query
  }

  static func handle(_ call: FlutterMethodCall, result: FlutterResult) {
    guard var query = itemQuery(call.arguments) else {
      result(FlutterError(code: "bad_args", message: "Keychain item required", details: nil))
      return
    }
    switch call.method {
    case "read":
      query[kSecReturnData as String] = true
      query[kSecMatchLimit as String] = kSecMatchLimitOne
      var item: CFTypeRef?
      let status = SecItemCopyMatching(query as CFDictionary, &item)
      if status == errSecItemNotFound { result(nil); return }
      guard status == errSecSuccess, let data = item as? Data,
            let value = String(data: data, encoding: .utf8) else {
        result(FlutterError(code: "keychain_read", message: "Identity read failed", details: status))
        return
      }
      result(value)
    case "write":
      guard let args = call.arguments as? [String: Any],
            let value = args["value"] as? String,
            let data = value.data(using: .utf8) else {
        result(FlutterError(code: "bad_args", message: "Identity required", details: nil))
        return
      }
      let attributes: [String: Any] = [
        kSecValueData as String: data,
        kSecAttrAccessible as String: accessibility(call.arguments),
      ]
      var status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
      if status == errSecItemNotFound {
        query.merge(attributes) { _, new in new }
        status = SecItemAdd(query as CFDictionary, nil)
      }
      guard status == errSecSuccess else {
        result(FlutterError(code: "keychain_write", message: "Identity write failed", details: status))
        return
      }
      result(nil)
    case "delete":
      let status = SecItemDelete(query as CFDictionary)
      // Nothing there is the outcome the caller wanted anyway.
      guard status == errSecSuccess || status == errSecItemNotFound else {
        result(FlutterError(code: "keychain_delete", message: "Identity delete failed", details: status))
        return
      }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

/// `app.critalarm/backup`: what Dart asks about backups and restores.
///
/// - `installMarker` answers `first`, `same`, `moved` or `unknown`
///   (`InstallMarkerRule.Verdict`).
/// - `settleInstallMarker` is called once what came from another phone has
///   been dropped.
/// - `excludeFromBackup` flags the file or folder at `path`.
enum BackupChannel {
  static func handle(_ call: FlutterMethodCall, result: FlutterResult) {
    switch call.method {
    case "installMarker":
      result(InstallMarker().check().rawValue)
    case "settleInstallMarker":
      result(InstallMarker().settle())
    case "excludeFromBackup":
      guard let args = call.arguments as? [String: Any],
            let path = args["path"] as? String, !path.isEmpty
      else { result(false); return }
      result(BackupExclusion.exclude(URL(fileURLWithPath: path)))
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

// MARK: - Settings channel

/// What the app can read back about how iOS will deliver its notifications,
/// and how to send the user to the switch that changes it.
///
/// Full-screen intent and battery optimisation are Android ideas. They answer
/// true here so one shared Dart repository can ask about them either way.
extension AppDelegate {
  /// Dart's name for each app icon, and the alternate icon set that shows it
  /// (`ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES`). The default icon is
  /// the primary `AppIcon`, which UIKit calls nil.
  static let alternateIcons: [String: String] = [
    "pro_crowned": "AppIconProCrowned",
    "pro_shades": "AppIconProShades",
    "pro_shades_crown": "AppIconProShadesCrown",
  ]

  /// Dart's side is `lib/core/app_icon/app_icon_host.dart`. iOS shows its own
  /// "You have changed the icon" alert after every `set`, which is why Dart
  /// only calls it from a tap in the picker or when Pro has ended.
  static func handleAppIconCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "current":
      let name = UIApplication.shared.alternateIconName
      result(alternateIcons.first { $0.value == name }?.key ?? "default")
    case "set":
      guard UIApplication.shared.supportsAlternateIcons else {
        result(FlutterError(code: "unavailable", message: "alternate icons not supported", details: nil))
        return
      }
      let icon = (call.arguments as? [String: Any])?["icon"] as? String
      guard let icon, icon == "default" || alternateIcons[icon] != nil else {
        result(FlutterError(code: "bad_args", message: "unknown icon", details: nil))
        return
      }
      UIApplication.shared.setAlternateIconName(alternateIcons[icon]) { error in
        DispatchQueue.main.async {
          if let error {
            result(FlutterError(code: "unavailable", message: error.localizedDescription, details: nil))
          } else {
            result(nil)
          }
        }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  static func handleSettingsCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "checkNotificationPermission":
      readSettings(result) { settings in
        settings.authorizationStatus == .authorized
          || settings.authorizationStatus == .provisional
      }

    case "checkTimeSensitive":
      // The one switch that quietly breaks an alarm app: with it off, iOS
      // holds a time-sensitive page for the next Scheduled Summary.
      readSettings(result) { settings in
        switch settings.timeSensitiveSetting {
        case .enabled: return true
        case .disabled: return false
        // .notSupported means this iOS has no such switch, so nothing is wrong.
        default: return true
        }
      }

    case "checkScheduledSummary":
      readSettings(result) { $0.scheduledDeliverySetting == .enabled }

    case "checkFullScreenIntent", "checkBatteryOptimization":
      result(true)

    case "openNotificationSettings":
      openNotificationSettings(result)

    case "openFullScreenIntentSettings", "openBatteryOptimizationSettings",
         "openAppSettings":
      openAppSettings(result)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static func readSettings(
    _ result: @escaping FlutterResult,
    _ read: @escaping (UNNotificationSettings) -> Bool
  ) {
    UNUserNotificationCenter.current().getNotificationSettings { settings in
      let value = read(settings)
      DispatchQueue.main.async { result(value) }
    }
  }

  /// iOS 16 and up opens this app's own notification page. Older versions only
  /// reach the app's settings page, which is one tap away from the same thing.
  private static func openNotificationSettings(_ result: @escaping FlutterResult) {
    if #available(iOS 16.0, *),
       let url = URL(string: UIApplication.openNotificationSettingsURLString) {
      open(url, result)
      return
    }
    openAppSettings(result)
  }

  private static func openAppSettings(_ result: @escaping FlutterResult) {
    guard let url = URL(string: UIApplication.openSettingsURLString) else {
      result(false)
      return
    }
    open(url, result)
  }

  private static func open(_ url: URL, _ result: @escaping FlutterResult) {
    DispatchQueue.main.async {
      UIApplication.shared.open(url, options: [:]) { opened in
        result(opened)
      }
    }
  }
}

// MARK: - Local reminders

/// The native half of Dart's `NativeLocalReminderScheduler`, on the
/// `app.critalarm/local_reminders` channel.
///
/// Reminders are local notifications the app plans for itself. They never
/// look or sound like an alarm: interruption level `.active` and the default
/// sound, nothing louder. Every request id starts with `reminder_`, which is
/// how the delegate methods tell one from an incident.
final class LocalReminderNotifications {
  static let channelName = "app.critalarm/local_reminders"
  static let identifierPrefix = "reminder_"
  static let categoriesKey = "critalarm.reminder_categories"

  /// Read by Dart's `SharedPrefsReminderStore` as
  /// `reminder_pending_pro_dismiss`. `shared_preferences` keeps its values
  /// in the standard defaults with a `flutter.` prefix.
  static let pendingProDismissKey = "flutter.reminder_pending_pro_dismiss"
  static let notNowAction = "not_now"
  static let openAction = "open"

  /// Set by AppDelegate. Registers INCIDENT and every stored reminder
  /// category in one `setNotificationCategories` call.
  var registerCategories: (() -> Void)?

  private var channel: FlutterMethodChannel?

  /// A tap can beat Dart to the channel. It waits here until Dart asks with
  /// `takePendingTap`, and is sent live as well once Dart is listening.
  private var pendingTap: [String: Any]?
  private var dartIsListening = false
  private var tapSequence = 0

  static func isLocalReminder(_ request: UNNotificationRequest) -> Bool {
    request.identifier.hasPrefix(identifierPrefix)
  }

  static func identifier(for id: Int) -> String { "\(identifierPrefix)\(id)" }

  func attach(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: Self.channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
    self.channel = channel
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let center = UNUserNotificationCenter.current()
    switch call.method {
    case "schedule":
      guard let args = call.arguments as? [String: Any] else {
        result(FlutterError(code: "bad_args", message: "schedule needs a map", details: nil))
        return
      }
      schedule(args, result: result)

    case "cancel":
      let ids = (call.arguments as? [String: Any])?["ids"] as? [Int] ?? []
      // Pending requests only. Delivered reminders stay in Notification Center.
      center.removePendingNotificationRequests(withIdentifiers: ids.map(Self.identifier(for:)))
      result(nil)

    case "pending":
      center.getPendingNotificationRequests { requests in
        let list = requests.filter(Self.isLocalReminder).compactMap(Self.describe)
        DispatchQueue.main.async { result(list) }
      }

    case "systemState":
      center.getNotificationSettings { settings in
        let allowed: Bool
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: allowed = true
        default: allowed = false
        }
        DispatchQueue.main.async { result(["notifications_allowed": allowed]) }
      }

    case "deviceTimeZone":
      let zone = TimeZone.current
      result(["name": zone.identifier, "offset_minutes": zone.secondsFromGMT() / 60])

    case "takePendingTap":
      dartIsListening = true
      let tap = pendingTap
      pendingTap = nil
      result(tap)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func schedule(_ args: [String: Any], result: @escaping FlutterResult) {
    guard let id = args["id"] as? Int,
          let kind = args["kind"] as? String,
          let category = args["category"] as? String,
          let year = args["year"] as? Int,
          let month = args["month"] as? Int,
          let day = args["day"] as? Int,
          let hour = args["hour"] as? Int,
          let minute = args["minute"] as? Int else {
      result(FlutterError(code: "bad_args", message: "schedule needs id, kind and a time", details: nil))
      return
    }

    Self.storeCategory(
      id: category,
      actions: args["actions"] as? [[String: Any]] ?? [],
      placeholder: args["hidden_preview"] as? String ?? ""
    )
    registerCategories?()

    let content = UNMutableNotificationContent()
    content.title = args["title"] as? String ?? ""
    content.body = args["body"] as? String ?? ""
    content.sound = .default
    content.categoryIdentifier = category
    content.interruptionLevel = .active
    content.userInfo = [
      "reminder_kind": kind,
      "reminder_id": id,
      "reminder_payload": args["payload"] as? [String: String] ?? [:],
    ]
    if let asset = args["face_asset"] as? String,
       let attachment = Self.faceAttachment(asset: asset) {
      content.attachments = [attachment]
    }

    // Wall-clock fields with no time zone: the trigger fires at this time on
    // the phone's clock, wherever the phone is.
    var components = DateComponents()
    components.year = year
    components.month = month
    components.day = day
    components.hour = hour
    components.minute = minute
    components.second = args["second"] as? Int ?? 0
    let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
    let request = UNNotificationRequest(
      identifier: Self.identifier(for: id),
      content: content,
      trigger: trigger
    )
    UNUserNotificationCenter.current().add(request) { error in
      if let error {
        NSLog("CritAlarm: reminder_schedule_failed id=%d reason=%@", id, "\(error)")
      }
      DispatchQueue.main.async { result(error == nil) }
    }
  }

  /// A tap on a reminder. "Not now" never opens the app: it leaves a flag
  /// the next plan pass turns into a dismissal of the Pro prompt.
  func handle(_ response: UNNotificationResponse) {
    let info = response.notification.request.content.userInfo
    guard let kind = info["reminder_kind"] as? String else { return }

    let action: String
    switch response.actionIdentifier {
    case UNNotificationDismissActionIdentifier:
      return
    case UNNotificationDefaultActionIdentifier:
      action = Self.openAction
    default:
      action = response.actionIdentifier
    }

    if action == Self.notNowAction {
      UserDefaults.standard.set(true, forKey: Self.pendingProDismissKey)
      return
    }

    tapSequence += 1
    let tap: [String: Any] = [
      "kind": kind,
      "action": action,
      "tap_id": "r\(tapSequence)",
      "payload": info["reminder_payload"] as? [String: String] ?? [:],
    ]
    pendingTap = tap
    if dartIsListening {
      channel?.invokeMethod("onReminderTap", arguments: tap)
    }
  }

  private static func describe(_ request: UNNotificationRequest) -> [String: Any]? {
    guard let id = request.content.userInfo["reminder_id"] as? Int else { return nil }
    var item: [String: Any] = ["id": id]
    if let kind = request.content.userInfo["reminder_kind"] as? String {
      item["kind"] = kind
    }
    if let trigger = request.trigger as? UNCalendarNotificationTrigger {
      let c = trigger.dateComponents
      if let year = c.year, let month = c.month, let day = c.day,
         let hour = c.hour, let minute = c.minute {
        item["year"] = year
        item["month"] = month
        item["day"] = day
        item["hour"] = hour
        item["minute"] = minute
        item["second"] = c.second ?? 0
      }
    }
    return item
  }

  /// Dart sends the action titles in the user's language, so each category
  /// is kept here and registered again on the next launch.
  private static func storeCategory(id: String, actions: [[String: Any]], placeholder: String) {
    var all = UserDefaults.standard.dictionary(forKey: categoriesKey) ?? [:]
    all[id] = ["actions": actions, "placeholder": placeholder]
    UserDefaults.standard.set(all, forKey: categoriesKey)
  }

  static func storedCategories() -> Set<UNNotificationCategory> {
    let all = UserDefaults.standard.dictionary(forKey: categoriesKey) ?? [:]
    var categories = Set<UNNotificationCategory>()
    for (id, value) in all {
      guard let entry = value as? [String: Any] else { continue }
      let actions = (entry["actions"] as? [[String: Any]] ?? []).compactMap { item -> UNNotificationAction? in
        guard let actionId = item["id"] as? String,
              let title = item["title"] as? String else { return nil }
        // `.foreground` opens the app to the right screen. No
        // `.authenticationRequired`: the confirm screen is the second tap.
        let opensApp = item["opens_app"] as? Bool ?? true
        return UNNotificationAction(identifier: actionId, title: title, options: opensApp ? [.foreground] : [])
      }
      // No `.hiddenPreviewsShowTitle`: with previews off, topic names stay
      // hidden behind the placeholder.
      categories.insert(
        UNNotificationCategory(
          identifier: id,
          actions: actions,
          intentIdentifiers: [],
          hiddenPreviewsBodyPlaceholder: entry["placeholder"] as? String ?? "",
          options: []
        )
      )
    }
    return categories
  }

  /// Copies the face from the app bundle to a temp file for this one
  /// request. The system moves an attachment's file into its own store, so
  /// the bundle copy can never be handed over directly.
  private static func faceAttachment(asset: String) -> UNNotificationAttachment? {
    let key = FlutterDartProject.lookupKey(forAsset: asset)
    guard let path = Bundle.main.path(forResource: key, ofType: nil) else { return nil }
    let copy = FileManager.default.temporaryDirectory
      .appendingPathComponent("reminder-face-\(UUID().uuidString).png")
    do {
      try FileManager.default.copyItem(at: URL(fileURLWithPath: path), to: copy)
      return try UNNotificationAttachment(identifier: "face", url: copy, options: nil)
    } catch {
      NSLog("CritAlarm: reminder_face_missing asset=%@", asset)
      return nil
    }
  }
}

/// Reads the per-topic flash switch Dart wrote.
///
/// The `shared_preferences` plugin keeps its rows in the standard user
/// defaults with a `flutter.` prefix. The row is a JSON list of topic names,
/// and a topic that is not in it is off. The Dart side is
/// `lib/core/alarm/alarm_signal_store.dart`; keep the key in step.
///
/// There is no vibration row here. An iPhone alarm is rung by the system and
/// the app cannot add a vibration to it, so that switch is Android only.
enum AlarmSignalStore {
  static let flashKey = "flutter.alarm_flash_topics"

  /// One row to a set of topic names. Anything that is not a JSON list of
  /// names reads as empty, which is off.
  static func parseTopics(_ raw: String?) -> Set<String> {
    guard let raw, let data = raw.data(using: .utf8),
      let list = try? JSONSerialization.jsonObject(with: data) as? [Any]
    else { return [] }
    return Set(list.compactMap { $0 as? String }.filter { !$0.isEmpty })
  }

  static func flashTopics(defaults: UserDefaults = .standard) -> Set<String> {
    parseTopics(defaults.string(forKey: flashKey))
  }
}

/// Blinks the camera flash while the Flutter alarm screen is ringing.
///
/// An iPhone alarm is rung by the system, and the app cannot add a flash to
/// it from the background. So the flash follows the alarm screen: Dart starts
/// it when that screen is ringing a topic with the flash switch on, and stops
/// it on acknowledge and when the screen leaves. It also goes dark whenever
/// the app is not in front, because the system takes the torch away then.
///
/// The torch needs no camera permission and no usage string. No capture
/// session is made and the camera is never opened: only the torch mode of the
/// device is set.
final class AlarmScreenTorch {
  static let shared = AlarmScreenTorch()

  /// One flash a second: on for half a second, then off for half a second.
  ///
  /// The rate is fixed and is not a setting. Flashes at 3 a second or more
  /// can set off a seizure in a person with photosensitive epilepsy, so the
  /// flash stays at 1 a second, well under that limit. Do not make it faster.
  static let halfCycleSeconds: TimeInterval = 0.5

  private var timer: Timer?
  private var wanted = false
  private var lit = false
  private var skipLogged = false
  private var observers: [NSObjectProtocol] = []

  private static var device: AVCaptureDevice? {
    guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else { return nil }
    return device
  }

  /// Whether this device has a flash unit.
  static var hasTorch: Bool { device != nil }

  /// Starts blinking when at least one of [topics] has the flash switch on.
  /// The switches are read again here, so a stale call from Dart can never
  /// turn the light on for a topic that has it off.
  func start(topics: [String]) {
    let on = AlarmSignalStore.flashTopics()
    guard topics.contains(where: on.contains) else {
      stop(reason: "no_topic_has_flash_on")
      return
    }
    guard Self.hasTorch else {
      NSLog("CritAlarm: alarm_flash_skipped reason=no_flash_unit")
      return
    }
    if wanted { return }
    wanted = true
    skipLogged = false
    watchAppState()
    NSLog("CritAlarm: alarm_flash_started flashes_per_second=1")
    resume()
  }

  /// Turns the light off and stops the blink. Safe to call more than once.
  func stop(reason: String) {
    guard wanted else { return }
    wanted = false
    pause()
    observers.forEach(NotificationCenter.default.removeObserver)
    observers = []
    NSLog("CritAlarm: alarm_flash_stopped reason=%@", reason)
  }

  private func resume() {
    guard wanted, timer == nil else { return }
    setTorch(true)
    let blink = Timer(timeInterval: Self.halfCycleSeconds, repeats: true) { [weak self] _ in
      guard let self else { return }
      self.setTorch(!self.lit)
    }
    RunLoop.main.add(blink, forMode: .common)
    timer = blink
  }

  private func pause() {
    timer?.invalidate()
    timer = nil
    // Always asked for, whatever this class believes the light is doing, so
    // no path can leave it on.
    setTorch(false)
  }

  private func watchAppState() {
    guard observers.isEmpty else { return }
    let center = NotificationCenter.default
    observers = [
      center.addObserver(
        forName: UIApplication.willResignActiveNotification, object: nil, queue: .main
      ) { [weak self] _ in self?.pause() },
      center.addObserver(
        forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
      ) { [weak self] _ in self?.resume() },
    ]
  }

  /// Sets the light. The torch can be unavailable (another app has the
  /// camera, or the phone is too hot): that blink is skipped, logged once,
  /// and tried again on the next one.
  private func setTorch(_ on: Bool) {
    guard let device = Self.device else { return }
    do {
      try device.lockForConfiguration()
      defer { device.unlockForConfiguration() }
      if on {
        guard device.isTorchAvailable else {
          lit = false
          logSkip("torch_unavailable")
          return
        }
        try device.setTorchModeOn(level: AVCaptureDevice.maxAvailableTorchLevel)
      } else {
        device.torchMode = .off
      }
      lit = on
      skipLogged = false
    } catch {
      lit = false
      logSkip(String(describing: type(of: error)))
    }
  }

  private func logSkip(_ reason: String) {
    guard !skipLogged else { return }
    skipLogged = true
    NSLog("CritAlarm: alarm_flash_skipped reason=%@", reason)
  }
}
