import XCTest

@testable import Runner

final class RearmRuleTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_757_462_400)
    private var ringUntil: Date { now.addingTimeInterval(20 * 60) }

    private func ask(
        incidentId: String = "inc_9a8b7c",
        kind: IncidentPush.Kind = .repeat,
        criticalOn: Bool = true,
        ackedLocally: Bool = false,
        ringUntil: Date? = nil,
        quietHoursHold: Bool = false
    ) -> Bool {
        RearmRule.canRearm(
            incidentId: incidentId,
            kind: kind,
            criticalOn: criticalOn,
            ackedLocally: ackedLocally,
            ringUntil: ringUntil ?? self.ringUntil,
            now: now,
            quietHoursHold: quietHoursHold
        )
    }

    func testAllFiveInputsGoodLetsThePhoneSetItsOwnNextRing() {
        XCTAssertTrue(ask())
    }

    func testAnAckedIncidentDoesNotRingAgain() {
        XCTAssertFalse(ask(ackedLocally: true))
    }

    func testARingUntilInThePastStopsTheLoop() {
        XCTAssertFalse(ask(ringUntil: now.addingTimeInterval(-1)))
    }

    func testRingUntilExactlyNowStopsTheLoop() {
        XCTAssertFalse(ask(ringUntil: now))
    }

    func testNoRingUntilMeansTheServerNeverSentThisIncident() {
        XCTAssertFalse(
            RearmRule.canRearm(
                incidentId: "inc_demo",
                kind: .open,
                criticalOn: true,
                ackedLocally: false,
                ringUntil: nil,
                now: now,
                quietHoursHold: false
            )
        )
    }

    func testATopicWhoseCriticalSwitchIsOffDoesNotRing() {
        XCTAssertFalse(ask(criticalOn: false))
    }

    func testQuietHoursHoldsTheRing() {
        XCTAssertFalse(ask(quietHoursHold: true))
    }

    func testAnEmptyIncidentIdNeverRings() {
        XCTAssertFalse(ask(incidentId: ""))
    }

    func testOpenRepeatAndReopenAllRearm() {
        for kind in [IncidentPush.Kind.open, .repeat, .reopen] {
            XCTAssertTrue(ask(kind: kind), kind.rawValue)
        }
    }

    func testAForwardNeverRearms() {
        XCTAssertFalse(ask(kind: .p4))
    }

    func testTheNextRingLandsOneRepeatIntervalOut() {
        XCTAssertEqual(
            RearmRule.nextRingAt(now: now, repeatIntervalS: 30, ringUntil: ringUntil),
            now.addingTimeInterval(30)
        )
    }

    func testTheNextRingNeverLandsAfterRingUntil() {
        XCTAssertNil(
            RearmRule.nextRingAt(
                now: now, repeatIntervalS: 30, ringUntil: now.addingTimeInterval(10)
            )
        )
    }

    func testANonsenseIntervalFallsBackToTheServerDefault() {
        XCTAssertEqual(
            RearmRule.nextRingAt(now: now, repeatIntervalS: 0, ringUntil: ringUntil),
            now.addingTimeInterval(TimeInterval(RearmRule.defaultRepeatIntervalS))
        )
    }
}

/// The two buttons on the alarm, and the one difference that matters: Stop
/// tells the server nothing, "I'm up" tells it everything.
@available(iOS 16.2, *)
final class IncidentIntentsTests: XCTestCase {
    private let incidentId = "inc_intent_test"

    override func setUp() {
        super.setUp()
        clear()
    }

    override func tearDown() {
        clear()
        super.tearDown()
    }

    private func clear() {
        UserDefaults.standard.removeObject(forKey: AckQueueStore.key)
        AckedIncidentStore.clear(incidentId: incidentId)
    }

    /// The queue is a JSON string under one key, the shape Dart's `AckQueue`
    /// writes and reads.
    private func queuedActions() -> [String] {
        guard let json = UserDefaults.standard.string(forKey: AckQueueStore.key),
              let data = json.data(using: .utf8),
              let raw = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
        else { return [] }
        return raw
            .filter { $0["incident_id"] as? String == incidentId }
            .compactMap { $0["action"] as? String }
    }

    func testStopQueuesNothingAndMarksNothing() async throws {
        _ = try await StopAlarmIntent(incidentId: incidentId).perform()

        XCTAssertEqual(queuedActions(), [], "Stop is not an acknowledge")
        XCTAssertFalse(
            AckedIncidentStore.contains(incidentId: incidentId),
            "Stop must leave the incident un-acked, so the next ring still comes"
        )
    }

    func testImUpQueuesTheAckAndMarksTheIncident() async throws {
        _ = try await AckAlarmIntent(incidentId: incidentId).perform()

        XCTAssertEqual(queuedActions(), ["ack"])
        XCTAssertTrue(AckedIncidentStore.contains(incidentId: incidentId))
    }

    func testBothButtonsNameTheSameAlarm() {
        // A re-arm has to replace the alarm it came from rather than stack a
        // second one, and the acknowledge has to be able to cancel it.
        XCTAssertEqual(
            IncidentAlarmScheduler.alarmId(for: incidentId),
            IncidentAlarmScheduler.alarmId(for: incidentId)
        )
    }
}

/// The app's own publish of the sound choices, reading what Dart wrote
/// under its real keys. A key spelled differently here would read as "never
/// locked".
///
/// It sits in this file because `SoundLibrary` is in the app module, and
/// this is one of the two test files that import it.
final class SoundPublishTests: XCTestCase {
    private let appSuite = "app.critalarm.tests.sound-publish.app"
    private let groupSuite = "app.critalarm.tests.sound-publish.group"
    private var app: UserDefaults!
    private var group: UserDefaults!

    private let own = "user_1700000000000000"
    private let otherOwn = "user_1700000000000001"

    override func setUp() {
        super.setUp()
        app = UserDefaults(suiteName: appSuite)
        group = UserDefaults(suiteName: groupSuite)
        app.removePersistentDomain(forName: appSuite)
        group.removePersistentDomain(forName: groupSuite)
        // What `shared_preferences` leaves in the app's standard defaults.
        app.set("submarine_dive_horn", forKey: "flutter.alarm_sound_default")
        app.set("{\"prod\":\"\(own)\"}", forKey: "flutter.alarm_sound_per_topic")
    }

    override func tearDown() {
        app.removePersistentDomain(forName: appSuite)
        group.removePersistentDomain(forName: groupSuite)
        super.tearDown()
    }

    /// What the extension plays, with every file on disk.
    private func rings(_ topic: String?) -> String? {
        SharedSounds.fileName(forTopic: topic, defaults: group) { _ in true }
    }

    func testThePublishReadsTheFlagUnderTheKeyDartWrites() {
        app.set(true, forKey: "flutter.alarm_sound_own_locked")
        SoundLibrary.publishChoices(defaults: app, to: group)
        XCTAssertTrue(group.bool(forKey: "sound_own_locked"))
        XCTAssertEqual(group.dictionary(forKey: "sound_per_topic_files") as? [String: String], [:])
        XCTAssertEqual(group.string(forKey: "sound_default_file"), "submarine_dive_horn.caf")
        XCTAssertEqual(rings("prod"), "submarine_dive_horn.caf")
    }

    /// The same publish carries the wake-up challenge flags, for the Done
    /// button on the Live Activity.
    func testThePublishCarriesTheChallengeFlagsUnderTheKeysDartWrites() {
        app.set(true, forKey: "flutter.topic_challenge_owed.prod")
        SoundLibrary.publishChoices(defaults: app, to: group)
        XCTAssertEqual(group.stringArray(forKey: "challenge_owed_topics"), ["prod"])
        XCTAssertEqual(DoneButton.forCard(topic: "prod", shared: group), .opensApp)
        XCTAssertEqual(DoneButton.forCard(topic: "staging", shared: group), .closes)

        // The flag goes, and the next publish takes the topic out.
        app.removeObject(forKey: "flutter.topic_challenge_owed.prod")
        SoundLibrary.publishChoices(defaults: app, to: group)
        XCTAssertEqual(DoneButton.forCard(topic: "prod", shared: group), .closes)
    }

    /// Before the first unlock the app's defaults read as empty. That
    /// must not wipe what an earlier publish left in the group.
    func testDefaultsThatCouldNotBeReadPublishNothing() {
        app.set(true, forKey: "flutter.alarm_sound_own_locked")
        app.set(true, forKey: "flutter.topic_challenge_owed.prod")
        XCTAssertTrue(SoundLibrary.publishChoices(defaults: app, to: group))
        XCTAssertTrue(group.bool(forKey: "sound_own_locked"))
        XCTAssertEqual(DoneButton.forCard(topic: "prod", shared: group), .opensApp)

        // What a locked phone hands back: nothing at all.
        app.removePersistentDomain(forName: appSuite)
        XCTAssertFalse(SoundLibrary.defaultsWereRead(app))
        XCTAssertFalse(SoundLibrary.publishChoices(defaults: app, to: group))

        XCTAssertTrue(group.bool(forKey: "sound_own_locked"))
        XCTAssertEqual(group.string(forKey: "sound_default_file"), "submarine_dive_horn.caf")
        XCTAssertEqual(DoneButton.forCard(topic: "prod", shared: group), .opensApp)
    }

    func testDefaultsWithAnythingDartWroteCountAsRead() {
        XCTAssertTrue(SoundLibrary.defaultsWereRead(app))
    }

    func testThePublishWithNoChallengeFlagPublishesNone() {
        SoundLibrary.publishChoices(defaults: app, to: group)
        XCTAssertEqual(group.stringArray(forKey: "challenge_owed_topics"), [])
        XCTAssertEqual(DoneButton.forCard(topic: "prod", shared: group), .closes)
    }

    func testThePublishWithTheFlagFalsePublishesTheOwnFile() {
        app.set(false, forKey: "flutter.alarm_sound_own_locked")
        SoundLibrary.publishChoices(defaults: app, to: group)
        XCTAssertFalse(group.bool(forKey: "sound_own_locked"))
        XCTAssertEqual(rings("prod"), "\(own).caf")
    }

    func testThePublishWithNoFlagWrittenPublishesTheOwnFile() {
        SoundLibrary.publishChoices(defaults: app, to: group)
        XCTAssertFalse(group.bool(forKey: "sound_own_locked"))
        XCTAssertEqual(rings("prod"), "\(own).caf")
    }

    func testAPublishAfterTheFlagClearsBringsTheOwnFileBack() {
        app.set(true, forKey: "flutter.alarm_sound_own_locked")
        SoundLibrary.publishChoices(defaults: app, to: group)
        XCTAssertEqual(rings("prod"), "submarine_dive_horn.caf")

        app.set(false, forKey: "flutter.alarm_sound_own_locked")
        SoundLibrary.publishChoices(defaults: app, to: group)
        XCTAssertEqual(rings("prod"), "\(own).caf")
    }

    func testThePublishTurnsALockedOwnDefaultIntoTheFallback() {
        app.set(true, forKey: "flutter.alarm_sound_own_locked")
        app.set(otherOwn, forKey: "flutter.alarm_sound_default")
        SoundLibrary.publishChoices(defaults: app, to: group)
        XCTAssertEqual(group.string(forKey: "sound_default_file"), "loop_ascend.caf")
        XCTAssertEqual(rings("prod"), "loop_ascend.caf")
        XCTAssertEqual(rings(nil), "loop_ascend.caf")
    }

    /// The keys Dart writes for the two random choices, end to end: what
    /// the app publishes is what the extension draws from.
    func testThePublishHandsOverTheLikedListItsLockAndThePool() throws {
        let sounds = FileManager.default.temporaryDirectory.appendingPathComponent("SoundPublish-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: sounds, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: sounds) }
        try Data([1]).write(to: sounds.appendingPathComponent("unreadable.caf"))

        app.set("random_liked", forKey: "flutter.alarm_sound_default")
        app.set("[\"classic_siren\",\"\(own)\"]", forKey: "flutter.alarm_sound_liked")
        app.set(true, forKey: "flutter.alarm_sound_liked_locked")
        SoundLibrary.publishChoices(defaults: app, to: group)
        SoundLibrary.publishRandomPool(defaults: app, to: group, directory: sounds)
        XCTAssertEqual(group.string(forKey: "sound_default_file"), "random_liked")
        XCTAssertEqual(group.stringArray(forKey: "sound_liked"), ["classic_siren", own])
        XCTAssertTrue(group.bool(forKey: "sound_liked_locked"))
        XCTAssertEqual(group.stringArray(forKey: "sound_random_pool"), [])

        // Back on a plain sound, nothing is kept to draw from.
        app.set("classic_siren", forKey: "flutter.alarm_sound_default")
        SoundLibrary.publishRandomPool(defaults: app, to: group, directory: sounds)
        XCTAssertNil(group.stringArray(forKey: "sound_random_pool"))
    }
}
