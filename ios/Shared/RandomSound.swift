import Foundation

/// Which sound a saved draw rings.
///
/// The same rule as `RandomSoundRule` in lib/core/sound/own_sound_rule.dart,
/// which draws for the preview. Keep the two in step.
enum RandomSoundRule {
    /// Saved in place of a sound id: a draw from every sound the phone can
    /// ring. `randomAnySoundId` in Dart.
    static let anyId = "random_any"

    /// Saved in place of a sound id: a draw from the liked sounds.
    /// `randomLikedSoundId` in Dart.
    static let likedId = "random_liked"

    static func isRandom(_ id: String) -> Bool { id == anyId || id == likedId }

    /// The ids [choice] draws from, in the order of [soundIds], which is
    /// every sound that can ring right now.
    ///
    /// Own sounds are left out while they are locked. The liked draw is the
    /// draw from any sound while it is locked, or when no liked sound is
    /// left, so there is always something to ring.
    static func pool(
        choice: String,
        soundIds: [String],
        liked: Set<String>,
        ownLocked: Bool,
        likedLocked: Bool
    ) -> [String] {
        let any = soundIds.filter { !isRandom($0) && !(ownLocked && OwnSoundLock.isOwn($0)) }
        guard choice == likedId, !likedLocked else { return any }
        let fromLiked = any.filter(liked.contains)
        return fromLiked.isEmpty ? any : fromLiked
    }

    /// One id out of [pool], or nil when it is empty. [last] is not drawn
    /// again while the pool holds another. [pickIndex] answers a number from
    /// zero up to, and not including, the count it is handed.
    static func draw(from pool: [String], last: String?, pickIndex: (Int) -> Int) -> String? {
        let others = pool.filter { $0 != last }
        let from = others.isEmpty ? pool : others
        guard !from.isEmpty else { return nil }
        let index = pickIndex(from.count)
        return from.indices.contains(index) ? from[index] : nil
    }

    /// The ids of the files in the sound folder that a draw may ring.
    ///
    /// Left out: anything that is not a finished `<id>.caf`, bundled sounds
    /// that no longer ship, own files the user's list no longer holds, and
    /// files iOS would swap for its default sound ([durationMs], 0 when the
    /// file cannot be read).
    static func ringableIds(
        fileNames: [String],
        ownIds: Set<String>,
        durationMs: (String) -> Int
    ) -> [String] {
        fileNames.sorted().compactMap { name in
            guard name.hasSuffix(".caf") else { return nil }
            let id = String(name.dropLast(".caf".count))
            // A file still being written has a second dot in its name.
            guard !id.isEmpty, !id.contains("."),
                  !SharedSounds.removedSoundIds.contains(id),
                  !OwnSoundLock.isOwn(id) || ownIds.contains(id)
            else { return nil }
            let ms = durationMs(name)
            return ms > 0 && SharedSounds.ringsOnIphone(durationMs: ms) ? id : nil
        }
    }

    /// The pack sounds that need a caf because a saved choice may draw them.
    /// [choices] is every saved choice, [held] every pack sound this phone
    /// has.
    static func packSoundsToDraw(
        choices: Set<String>,
        held: Set<String>,
        liked: Set<String>,
        likedLocked: Bool
    ) -> Set<String> {
        let likedDraws = choices.contains(likedId)
        if choices.contains(anyId) || (likedDraws && (likedLocked || liked.isEmpty)) { return held }
        return likedDraws ? liked.filter { $0.hasPrefix(SharedSounds.packSoundPrefix) } : []
    }
}

/// What the app hands the notification extension so it can draw, in the app
/// group. Ids, not file names.
enum RandomSoundInputs {
    /// Where Dart writes the liked list, as a JSON list.
    /// `SharedPrefsAlarmSoundRepository.likedKey`.
    static let appLikedKey = "flutter.alarm_sound_liked"

    /// Where Dart writes that the liked draw is locked.
    /// `likedSoundsLockedKey` in lib/core/sound/own_sound_rule.dart.
    static let appLikedLockedKey = "flutter.alarm_sound_liked_locked"

    static let likedKey = "sound_liked"
    static let likedLockedKey = "sound_liked_locked"

    /// Every sound a draw may ring. Only there while a draw is a saved choice.
    static let poolKey = "sound_random_pool"

    /// The sound drawn last, for any incident.
    static let lastKey = "sound_random_last"

    /// The liked list as Dart wrote it. One that will not read is empty.
    static func liked(json: String?) -> Set<String> {
        guard let data = json?.data(using: .utf8),
              let list = try? JSONSerialization.jsonObject(with: data) as? [Any]
        else { return [] }
        return Set(list.compactMap { $0 as? String }.filter { !$0.isEmpty })
            .subtracting(SharedSounds.removedSoundIds)
    }
}

/// The sound drawn for each incident: one small file per incident in the app
/// group.
///
/// The notification extension and the app handle the same push at the same
/// time in two processes. A file can be put in place by only one of them,
/// so both ring what the first one drew. A dictionary in the group's
/// defaults cannot promise that.
///
/// It is not `PendingIncidentStore.sound`: AlarmKit rings that name, and it
/// cannot read a sound outside the app bundle.
struct RandomDrawStore {
    private struct Draw: Codable {
        let soundId: String
        let at: Date
    }

    /// How long a draw is kept. Longer than an incident rings, reopens
    /// included.
    static let keepFor: TimeInterval = 7 * 24 * 3_600

    let directory: URL

    /// Nil when the app group is missing.
    static var group: RandomDrawStore? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: SharedSounds.appGroup)
            .map {
                RandomDrawStore(directory: $0
                    .appendingPathComponent("Library", isDirectory: true)
                    .appendingPathComponent("SoundDraws", isDirectory: true))
            }
    }

    /// The sound id drawn for [incidentId], or nil.
    func soundId(incidentId: String) -> String? {
        read(url(incidentId))?.soundId
    }

    /// Stores [soundId] for [incidentId] unless another process got there
    /// first. Answers the id that is stored.
    func claim(_ soundId: String, incidentId: String, now: Date = Date()) -> String {
        guard let data = try? JSONEncoder().encode(Draw(soundId: soundId, at: now)) else { return soundId }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // Written whole beside the real name, so nobody reads half a draw.
        let fresh = directory.appendingPathComponent("\(UUID().uuidString).new")
        guard (try? data.write(to: fresh)) != nil else { return soundId }
        defer { try? FileManager.default.removeItem(at: fresh) }
        let place = url(incidentId)
        if renamex_np(fresh.path, place.path, UInt32(RENAME_EXCL)) == 0 { return soundId }
        return read(place)?.soundId ?? soundId
    }

    /// Forgets a draw that cannot ring any more, so [claim] can store another.
    func drop(incidentId: String) {
        try? FileManager.default.removeItem(at: url(incidentId))
    }

    /// Deletes every draw older than [keepFor], and anything unreadable.
    func prune(now: Date = Date()) {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil
        )) ?? []
        for file in files {
            if let draw = read(file), now.timeIntervalSince(draw.at) < Self.keepFor { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }

    private func read(_ file: URL) -> Draw? {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Draw.self, from: $0) }
    }

    /// The id comes from a server, so it is hashed before it names a file.
    private func url(_ incidentId: String) -> URL {
        directory.appendingPathComponent(IncidentAlarmScheduler.alarmId(for: incidentId).uuidString)
    }
}

/// The draw as it happens when a notification is about to ring.
enum RandomSound {
    /// The file name to ring for the saved draw [choice], or nil when there
    /// is nothing to draw. Nil means leave the payload's sound alone.
    ///
    /// An incident that already has a draw rings it again, whatever the pool
    /// holds now, unless its file is gone or it is an own sound that has
    /// been locked since. A push with no incident draws every time.
    static func fileName(
        choice: String,
        incidentId: String?,
        defaults: UserDefaults,
        draws: RandomDrawStore?,
        pickIndex: (Int) -> Int,
        fileExists: (String) -> Bool
    ) -> String? {
        let ownLocked = OwnSoundLock.isLocked(in: defaults)
        func rings(_ id: String) -> Bool {
            !(ownLocked && OwnSoundLock.isOwn(id)) && fileExists(SharedSounds.fileNameFor(soundID: id))
        }

        if let incidentId, let drawn = draws?.soundId(incidentId: incidentId) {
            if rings(drawn) { return SharedSounds.fileNameFor(soundID: drawn) }
            draws?.drop(incidentId: incidentId)
        }

        let pool = RandomSoundRule.pool(
            choice: choice,
            soundIds: (defaults.stringArray(forKey: RandomSoundInputs.poolKey) ?? []).filter(rings),
            liked: Set(defaults.stringArray(forKey: RandomSoundInputs.likedKey) ?? []),
            ownLocked: ownLocked,
            likedLocked: defaults.bool(forKey: RandomSoundInputs.likedLockedKey)
        )
        guard let drawn = RandomSoundRule.draw(
            from: pool,
            last: defaults.string(forKey: RandomSoundInputs.lastKey),
            pickIndex: pickIndex
        ) else { return nil }

        var stored = drawn
        if let incidentId, let draws { stored = draws.claim(drawn, incidentId: incidentId) }
        if stored == drawn { defaults.set(drawn, forKey: RandomSoundInputs.lastKey) }
        return SharedSounds.fileNameFor(soundID: stored)
    }
}
