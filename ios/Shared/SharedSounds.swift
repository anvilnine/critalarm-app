import Foundation

/// Where alarm sounds live so both the app and the notification extension can
/// reach them, and which one each topic uses.
///
/// `UNNotificationSound(named:)` looks in the app's `Library/Sounds`, in the
/// app group's `Library/Sounds`, and in the main bundle. The extension runs in
/// its own sandbox and cannot see the app's own container, so it could never
/// check a file there. The group container is the one folder both processes
/// can read, so the sounds go there.
enum SharedSounds {
    static let appGroup = "group.app.critalarm"

    /// File name ("loop_ascend.caf") used when a topic has no choice of its own.
    static let defaultFileKey = "sound_default_file"

    /// Topic name to file name, written by the app on every change.
    static let perTopicFilesKey = "sound_per_topic_files"

    static var groupDefaults: UserDefaults? { UserDefaults(suiteName: appGroup) }

    /// `Library/Sounds` inside the app group container. Nil when the
    /// entitlement is missing.
    static var groupSoundsDirectory: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Sounds", isDirectory: true)
    }

    /// iOS swaps any notification sound of 30 seconds or more for the system
    /// default, so those are never published and `alarm.caf` plays instead.
    static let maxRingMs = 30_000

    static func ringsOnIphone(durationMs: Int) -> Bool { durationMs < maxRingMs }

    /// What to publish for the saved choices.
    ///
    /// [ringableFileName] turns a sound id into the file name to publish, or
    /// nil for one that cannot ring (no id, or too long for iOS).
    ///
    /// While own sounds are locked no own file is published:
    /// - a topic on an own sound is left out, so it rings the default;
    /// - a default that is an own sound becomes the bundled Endless climb.
    ///
    /// A saved id in [removedSoundIds] is read as [fallbackSoundId] first.
    ///
    /// A saved draw (`RandomSoundRule.isRandom`) has no file. Its id is
    /// published as it is, and the sound is drawn when the alarm rings.
    ///
    /// The same rule as `OwnSoundRule` in lib/core/sound/own_sound_rule.dart
    /// and `AlarmSoundStore.resolveChain` on Android. The ids handed in are
    /// the saved ones and are not changed.
    static func choicesToPublish(
        defaultId: String?,
        perTopicIds: [String: String],
        ownLocked: Bool,
        ringableFileName: (String) -> String?
    ) -> (defaultFile: String?, perTopicFiles: [String: String]) {
        let defaultId = defaultId.map(replacingRemoved)
        func published(_ id: String) -> String? {
            RandomSoundRule.isRandom(id) ? id : ringableFileName(id)
        }
        var defaultFile = defaultId.flatMap(published)
        if ownLocked, let id = defaultId, OwnSoundLock.isOwn(id) {
            defaultFile = packFallbackFile
        }
        var perTopic: [String: String] = [:]
        for (topic, saved) in perTopicIds {
            let id = replacingRemoved(saved)
            if ownLocked && OwnSoundLock.isOwn(id) { continue }
            if let name = published(id) { perTopic[topic] = name }
        }
        return (defaultFile, perTopic)
    }

    /// Writes the current choices where the extension reads them. A nil
    /// default clears it, so the payload's own sound plays. [ownLocked] goes
    /// with them, so the extension and the alarm scheduler can tell. Left
    /// out, the flag already there stays as it is.
    static func publish(
        defaultFile: String?,
        perTopicFiles: [String: String],
        ownLocked: Bool? = nil,
        to defaults: UserDefaults
    ) {
        if let ownLocked { defaults.set(ownLocked, forKey: OwnSoundLock.groupKey) }
        if let defaultFile {
            defaults.set(defaultFile, forKey: defaultFileKey)
        } else {
            defaults.removeObject(forKey: defaultFileKey)
        }
        defaults.set(perTopicFiles, forKey: perTopicFilesKey)
    }

    /// The file name a sound id is stored under in `Library/Sounds`.
    static func fileNameFor(soundID: String) -> String { "\(soundID).caf" }

    /// Every sound from a downloaded sound pack has an id, and so a file
    /// name, starting with this.
    static let packSoundPrefix = "pack_"

    /// The bundled default, Endless climb. `BundledSounds.fallbackId` in
    /// Dart and `AlarmSoundStore.FALLBACK_ID` on Android; keep them in step.
    static let fallbackSoundId = "loop_ascend"

    /// Bundled sounds that were taken out of the app. A choice still saved
    /// against one rings [fallbackSoundId]. `BundledSounds.removedIds` in
    /// Dart and `AlarmSoundStore.REMOVED_IDS` on Android.
    static let removedSoundIds: Set<String> = ["pulsing_klaxon", "pager_beep", "emergency_tone_ladder"]

    /// [id] as it rings today: a removed sound is [fallbackSoundId].
    static func replacingRemoved(_ id: String) -> String {
        removedSoundIds.contains(id) ? fallbackSoundId : id
    }

    /// What a pack sound whose file has gone rings instead: the bundled
    /// default, which the app copies into the group on every launch.
    static let packFallbackFile = "\(fallbackSoundId).caf"

    /// The file name to play for [topic], or nil when nothing was published
    /// or no file is on disk. Nil means leave the payload's sound alone.
    ///
    /// The topic's own choice comes first, then the default, the same order
    /// as the Android alarm and the picker. When the choices that are left
    /// include a pack sound whose file is gone, [packFallbackFile] plays.
    ///
    /// While own sounds are locked an own file is never the answer, even if
    /// one is still published from before the lock and still on disk. The
    /// next choice plays, then [packFallbackFile], then the payload's own
    /// `alarm.caf`, which ships in the app.
    ///
    /// When the choice is a draw, the answer is the sound drawn for
    /// [incidentId] (`RandomSound.fileName`).
    static func fileName(
        forTopic topic: String?,
        incidentId: String? = nil,
        defaults: UserDefaults?,
        draws: RandomDrawStore? = .group,
        pickIndex: (Int) -> Int = { Int.random(in: 0..<$0) },
        fileExists: (String) -> Bool
    ) -> String? {
        guard let defaults else { return nil }
        if let choice = savedDraw(forTopic: topic, defaults: defaults, fileExists: fileExists) {
            return RandomSound.fileName(
                choice: choice, incidentId: incidentId, defaults: defaults,
                draws: draws, pickIndex: pickIndex, fileExists: fileExists
            )
        }
        let picks = savedPicks(forTopic: topic, defaults: defaults)
        if let found = picks.names.first(where: fileExists) { return found }
        if picks.skippedOwn || picks.names.contains(where: { $0.hasPrefix(packSoundPrefix) }),
           fileExists(packFallbackFile) {
            return packFallbackFile
        }
        return nil
    }

    /// The draw [topic] is on, or nil when a plain sound rings for it. A
    /// plain choice whose file is gone is passed over, as in [fileName].
    static func savedDraw(
        forTopic topic: String?,
        defaults: UserDefaults?,
        fileExists: (String) -> Bool
    ) -> String? {
        guard let defaults else { return nil }
        let first = savedPicks(forTopic: topic, defaults: defaults).names
            .first { RandomSoundRule.isRandom($0) || fileExists($0) }
        return first.flatMap { RandomSoundRule.isRandom($0) ? $0 : nil }
    }

    /// The published choices for [topic] in the order they are tried, and
    /// whether a locked own sound was left out of them.
    private static func savedPicks(
        forTopic topic: String?,
        defaults: UserDefaults
    ) -> (names: [String], skippedOwn: Bool) {
        let perTopic = defaults.dictionary(forKey: perTopicFilesKey) as? [String: String] ?? [:]
        let saved = [
            topic.flatMap { perTopic[$0] },
            defaults.string(forKey: defaultFileKey),
        ].compactMap { $0 }.filter { !$0.isEmpty }
        let ownLocked = OwnSoundLock.isLocked(in: defaults)
        let picks = ownLocked ? saved.filter { !OwnSoundLock.isOwn($0) } : saved
        return (picks, picks.count != saved.count)
    }

    /// The file the haptics follow on the ring screen, which knows its topic
    /// and not its incident. Draws nothing.
    ///
    /// For a draw it is what was drawn for the first of [incidentIds] that
    /// has a draw. With none of them known here (the app was not running
    /// when the push came) it is the last sound drawn.
    static func ringingFileName(
        forTopic topic: String?,
        incidentIds: [String],
        defaults: UserDefaults?,
        draws: RandomDrawStore? = .group,
        fileExists: (String) -> Bool
    ) -> String? {
        guard savedDraw(forTopic: topic, defaults: defaults, fileExists: fileExists) != nil else {
            return fileName(forTopic: topic, defaults: defaults, fileExists: fileExists)
        }
        let drawn = incidentIds.lazy.compactMap { draws?.soundId(incidentId: $0) }.first
            ?? defaults?.string(forKey: RandomSoundInputs.lastKey)
        return drawn.map(fileNameFor(soundID:))
    }

    /// True when [name] is in the group's `Library/Sounds`.
    static func existsInGroup(_ name: String) -> Bool {
        guard let directory = groupSoundsDirectory else { return false }
        return FileManager.default.fileExists(atPath: directory.appendingPathComponent(name).path)
    }
}
