import Foundation

/// What the app gets ready so the notification extension can draw a sound:
/// the liked list, the lock on it, and the sounds that can ring now.
///
/// Bundled and own sounds already have a caf in the app group, so a draw
/// costs them nothing. Pack sounds have one only while a choice uses them.
/// A draw from any sound uses the whole pack, which is some 30 MB of caf,
/// so those are made on the sound queue, one at a time, after the choice is
/// published. Until a caf is there the draw leaves its sound out.
extension SoundLibrary {
  /// Copies the liked list and its lock into the group, with the choices.
  static func publishRandomInputs(defaults: UserDefaults, to shared: UserDefaults) {
    shared.set(savedLiked(in: defaults).sorted(), forKey: RandomSoundInputs.likedKey)
    // False when Dart has not written it, or it is not a boolean.
    shared.set(
      defaults.bool(forKey: RandomSoundInputs.appLikedLockedKey),
      forKey: RandomSoundInputs.likedLockedKey
    )
  }

  /// Writes the ids of the sounds a draw may ring now. Takes the list away
  /// while no saved choice is a draw. Reads the length of every file, so
  /// call it on [workQueue].
  static func publishRandomPool(
    defaults: UserDefaults = .standard,
    to shared: UserDefaults? = SharedSounds.groupDefaults,
    directory: URL? = soundsDirectory
  ) {
    // Defaults that could not be read never replace what is published.
    guard let shared, defaultsWereRead(defaults) else { return }
    guard savedChoices(in: defaults).contains(where: RandomSoundRule.isRandom) else {
      shared.removeObject(forKey: RandomSoundInputs.poolKey)
      RandomDrawStore.group?.prune()
      return
    }
    guard let directory,
          let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path)
    else { return }
    let pool = RandomSoundRule.ringableIds(
      fileNames: names,
      ownIds: savedOwnIds(in: defaults),
      durationMs: { durationMs(of: directory.appendingPathComponent($0)) }
    )
    shared.set(pool, forKey: RandomSoundInputs.poolKey)
    RandomDrawStore.group?.prune()
    NSLog("CritAlarmSound: random_pool_published count=%d", pool.count)
  }

  /// Makes the caf of every pack sound a saved draw may ring, one per turn
  /// of [workQueue], so a preview or an import waits for one sound at most.
  /// Publishes the pool again once they are done. The choices are read again
  /// on every turn, so a change stops it. [tried] keeps a sound that cannot
  /// be converted from being tried twice.
  static func makeDrawnPackSounds(tried: Set<String> = []) {
    workQueue.async {
      let defaults = UserDefaults.standard
      let drawn = packSoundsToDraw(choices: savedChoices(in: defaults), defaults: defaults)
      if let next = SoundPackBridge.live.makeNextCopy(of: drawn.subtracting(tried)) {
        makeDrawnPackSounds(tried: tried.union([next]))
      } else if !tried.isEmpty {
        publishRandomPool()
      }
    }
  }

  static func packSoundsToDraw(choices: Set<String>, defaults: UserDefaults) -> Set<String> {
    RandomSoundRule.packSoundsToDraw(
      choices: choices,
      held: SoundPackBridge.live.heldSoundIDs,
      liked: savedLiked(in: defaults),
      likedLocked: defaults.bool(forKey: RandomSoundInputs.appLikedLockedKey)
    )
  }

  /// The default and every topic's choice, as Dart saved them.
  static func savedChoices(in defaults: UserDefaults) -> Set<String> {
    var ids = Set<String>()
    if let id = defaults.string(forKey: "flutter.alarm_sound_default") { ids.insert(id) }
    if let map = json(defaults, "flutter.alarm_sound_per_topic") as? [String: String] {
      ids.formUnion(map.values)
    }
    return ids
  }

  private static func savedLiked(in defaults: UserDefaults) -> Set<String> {
    RandomSoundInputs.liked(json: defaults.string(forKey: RandomSoundInputs.appLikedKey))
  }

  private static func savedOwnIds(in defaults: UserDefaults) -> Set<String> {
    let list = json(defaults, "flutter.alarm_sound_user_list") as? [[String: Any]] ?? []
    return Set(list.compactMap { $0["id"] as? String })
  }

  private static func json(_ defaults: UserDefaults, _ key: String) -> Any? {
    defaults.string(forKey: key)?.data(using: .utf8)
      .flatMap { try? JSONSerialization.jsonObject(with: $0) }
  }
}
