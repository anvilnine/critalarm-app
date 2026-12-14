# critalarm-app

The Crit Alarm mobile app. It subscribes to your Crit Alarm server, and when a
critical incident opens it rings your phone until you acknowledge it: an
AlarmKit alarm through silent mode on iOS 26 or later, a Time-Sensitive
notification with sound on older iPhones, and a full-screen alarm on Android.
Two stages: "I'm up" stops the noise, "At my desk" closes the incident. Miss
the second one and it starts ringing again.

Status: Crit Alarm 1.1.0 is live on the [App Store](https://apps.apple.com/us/app/crit-alarm/id6810356497) for iPhone. Android is in open testing on Google Play and launching soon; join the waitlist on [critalarm.app](https://critalarm.app/).

## Run it

Flutter is pinned in `.fvmrc`. Use `fvm` so you get the same version CI does.

```bash
fvm flutter pub get
make gen        # freezed, json_serializable, flutter_gen
make l10n       # locale keys, a separate generator
make run        # or: fvm flutter run --flavor play --dart-define=STORE=play
```

Generated files are not committed. Skip `make gen` or `make l10n` and nothing
compiles.

### Store flavors

Android builds come in three store flavors. Each one is a Gradle flavor plus
the same name as `--dart-define=STORE`, which the app reads into `StoreKind`.

| Flavor | Package | Firebase config |
|---|---|---|
| `play` | `app.critalarm` | `android/app/src/play/google-services.json` |
| `galaxy` | `app.critalarm.galaxy` | `android/app/src/galaxy/google-services.json` |
| `huawei` | `app.critalarm.huawei` | `android/app/src/huawei/google-services.json` |

The three install side by side. Only `play` has Play Asset Delivery and the
store-hosted sound pack. A bare `fvm flutter run` on an Android device stops
with "You must specify a --flavor option", so use the Make targets, which pass
`--flavor` and `STORE` for you (`STORE=play` unless you say otherwise). An
iPhone run takes no flavor and its store is `apple`.

`make run-store`, `make build-store-apk` and `make build-store-appbundle` are
desk builds. They send no analytics and are never uploaded to a store. The two
build targets delete `build/release-android.stamp`, so
`scripts/release-android.sh --upload-only` refuses until a real release build.
Store builds come only from `make release-android` and `make release-ios`. An
iOS archive for the store is never made by hand in Xcode after `make run-store`.

```bash
make build-store-apk STORE=galaxy        # build/app/outputs/flutter-apk/app-galaxy-release.apk
make build-store-appbundle STORE=huawei  # build/app/outputs/bundle/huaweiRelease/app-huawei-release.aab
sh tool/store_leak_check.sh build/app/outputs/flutter-apk/app-galaxy-release.apk galaxy \
  build/app/outputs/mapping/galaxyRelease/mapping.txt
```

`tool/store_leak_check.sh` fails when a build carries another store's SDK.
`make check-store-leaks` runs it on every store build it finds under `build/`.

```bash
make test           # unit tests
make analyze        # flutter analyze
make check-layers   # clean-architecture direction
make sync-contract  # refresh docs/api.md from critalarm-server
```

Generated files also go stale after a merge, so run `make gen` and `make l10n`
again if a pull leaves the analyzer complaining about `LocaleKeys`.

### Testing an alarm without waking the neighbours

A critical page rings at full volume, overrides whatever the volume was set to,
and keeps going until it is acknowledged. That is the product, and it is
unpleasant to test at a desk.

```bash
make run-quiet DEVICE=R5CXB30NDRV   # attached run
make build-quiet-apk                # installable artifact
```

Both pass `--dart-define=QUIET_ALARM=true`, which skips the volume override and
stops the ring after five seconds. The flag defaults to false, so a build that
does not ask for it behaves exactly like a store build.

### The Mac app

`macos/` is a sandboxed macOS 13+ target built from the same Dart code, bundle
id `app.critalarm`. It runs the screens that need no push and no ringer. On a
Mac the app registers no push token, rings nothing and has no quick actions,
alternate icons, widgets or Customer Center yet. `PlatformCapabilities.isMacos`
and the getters next to it say which is which.

```bash
make run-macos                  # debug run on this Mac
make build-macos                # sandboxed release app
make run-macos SIGN=local       # a Mac with no macOS profile for app.critalarm
```

Sign in with Apple and the keychain group Google Sign-In uses need a macOS
provisioning profile. `SIGN=local` signs with the Apple Development certificate
and no profile, and leaves those two entitlements out
(`macos/Runner/DebugProfileLocal.entitlements`, `ReleaseLocal.entitlements`). Both
sign-in buttons fail in that build. Everything else runs.

The Mac reads `GOOGLE_IOS_CLIENT_ID` from `.env` through
`macos/gen-google-xcconfig.sh`, which the make targets run first.

## Docs

- `docs/api.md` is a generated copy of the server's contract. Do not edit it
  here. The source is `critalarm-server/docs/api.md`.
- `docs/ARCHITECTURE.md` is a generated copy too.
- See [Feature architecture](docs/features/architecture.md) for code examples
  and [the design system](docs/design-system/NOTES.md) for components in `lib/design/`.

## Firebase Setup & Privacy Architecture

The app uses official Firebase plugins for Analytics, Crashlytics, and Remote Config (`firebase_core`, `firebase_analytics`, `firebase_crashlytics`, and `firebase_remote_config`).

### Configuration Files

Firebase configuration files are intentionally gitignored and must never be committed to the repository:

- **Android**: one `google-services.json` per store flavor, in `android/app/src/<flavor>/`. The `play` one is the file that used to sit at `android/app/google-services.json`; Gradle stops when a copy is left there. The `galaxy` and `huawei` ones are symlinks into `secrets/`. Until those two exist, their builds go without one and start Firebase from `lib/firebase_options.dart`.
- **iOS**: Place `GoogleService-Info.plist` in `ios/Runner/GoogleService-Info.plist`
- **macOS**: nothing extra to place. The Mac app has the iPhone's bundle id, so it is the same Firebase iOS app: the Xcode project bundles `ios/Runner/GoogleService-Info.plist`, and Dart uses `DefaultFirebaseOptions.macos` in `lib/firebase_options.dart`.

If these configuration files are absent (e.g. during local tests or CI builds), the telemetry subsystem initializes gracefully into a safe, disabled state without crashing.

### Strict Opt-In Privacy & Telemetry Policy

Telemetry collection is strictly opt-in:

- **Disabled by default**: Analytics and Crashlytics collection are explicitly disabled at startup before any events or metrics can be transmitted (`setAnalyticsCollectionEnabled(false)` and `setCrashlyticsCollectionEnabled(false)`).
- **Explicit user consent**: Telemetry collection is only enabled when the user explicitly toggles Analytics or Crash Reporting ON in **Settings > Privacy**.
- **Instant disable & purge**: Toggling Analytics OFF immediately halts collection and invokes `resetAnalyticsData()` to purge cached client-side analytics identifiers.
- **Remote Config defaults**: Remote Config runs with a 1-hour fetch interval (`minimumFetchInterval: const Duration(hours: 1)`) and typed defaults for its two keys, `onboarding_flow` and `onboarding_offer`, both empty. No paywall value is remote: the paywall layouts and what plays around them are coded in the app.

## Security

No push credential, keystore or store key belongs in this repo. Report anything
you find to security@critalarm.app.

A note for anyone forking this: Crit Alarm does not use Apple's Critical Alerts
entitlement. Apple turned the request down for `app.critalarm`. On iOS 26 or
later a priority-5 page rings as an AlarmKit alarm, through the silent switch
and Do Not Disturb. On older iPhones it arrives as a Time-Sensitive
notification with sound, which the silent switch mutes. On Android it takes the
whole screen and rings. If Apple ever approves the request, wiring it back up
is its own piece of work.

## Licence

[GPL-3.0](LICENSE). You can run it, read it, change it and share it. If you
share a changed version, share the source under the same licence.
