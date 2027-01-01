# Dev notes
Changes developers need to know about: new tokens and components, prefs keys, build flags, tooling, tests, refactors and small UI polish too minor for the user changelog. Added with cider (`make devlog`), one line each. Versions match the app's `pubspec.yaml`. This repo is public: no prices, keys, task numbers or planning links.

## Unreleased
### Changed
- build.yaml limits freezed, json\_serializable, envied and the combining builder to lib/core/\*\* with generate\_for, so make gen reads 184 files instead of every Dart file in lib, test and tool. An annotated file outside lib/core needs that list widened.
- Full test suites run one at a time across worktrees. Gradle stops idle daemons after 15 minutes.
- Worktree preps take turns through tool/heavy\_lock.sh on a separate lock (HEAVY\_LOCK\_NAME=prep), so several new worktrees no longer run pub get, make gen and make l10n side by side, and a queued worktree's log says waiting for prep. HEAVY\_LOCK\_NAME picks the lock name and defaults to heavy, the full test lock.
- LocalStore schema 5 indexes the sync cursor and linked messages within each account.
- TopicGlance formats message timestamps when the Topic screen first reads the rows.
- IncidentStore skips the linked message scan when no incidents qualify for auto-delete.
- HistoryCubit reads incident pages from the archive without loading their messages.
- SearchRanking splits a query into words only once per search.
- SearchCubit skips catalogue updates for changed lists while the search query is empty.
- TopicStore.replaceAll writes up to 90 topics per SQLite insert and keeps the whole list in one transaction.
- HistoryCubit stops at the first incident when checking whether the current account has any saved history.
- RingingFacePainter reuses the same outline for each puff of steam.
- The topic messages screen now creates one time formatter per list build instead of one per dated message.
- FaceWidget stops requesting frames when Reduce Motion or a fixed pose keeps the face still.
- IncidentStore and MessageStore save up to 80 rows per insert in the same archive transaction.
- Home groups incidents by topic once per inbox update.
- FaceWidget reuses its painted child while shaking, bouncing or tilting the whole face.
- PulseRingWidget stops ticking under Reduce Motion and reuses one circle while the rings expand.
- JumpingText stops animating hidden letters under Reduce Motion and handles a static result on first display.
- HistoryCubit reads a ready archive once and ignores late results after a newer read or a close.
- Type Alert Title stops scanning after the requested words and draws the rest of the title in one dim text span.
- MessagesPageRow sizes the priority mark from the text height and skips a second pass over the message.
- AppIconPreview decodes the Appearance thumbnail at twice its displayed pixel width and height.

## 1.2.0+22 - 2026-12-25
### Changed
- AppScreenScaffold draws no bar blur or wash on AppSize.isLarge windows; rows fade out through a mask instead.
- PassOrigin carries the card's tilt and the cards over it (PassCover), so a pass page opens from and closes into a loose card without a jump.
- AppInboxSheet.filled drops the hairline beside rows and cards that draw a shape of their own.

## 1.2.0+21 - 2026-12-25
### Added
- Sound choices can be the reserved ids random\_any and random\_liked, the liked sounds are the prefs key alarm\_sound\_liked, and alarm\_sound\_liked\_locked is written with alarm\_sound\_own\_locked. RandomSoundRule draws the preview, GlyphType has heart and heartFilled, and capture\_pass\_sound.dart has a random part.
- On Android a saved random\_any or random\_liked is drawn when the alarm starts to ring (RandomSoundRule in Kotlin, AlarmSoundStore.resolveFromPrefs). Each incident keeps its draw in IncidentDeliveryStore as drawn\_sound:<id>, with last\_drawn\_sound beside it, and the alarm\_sound log line ends in drawn\_from. AlarmSoundStore.BUNDLED\_IDS is a copy of BundledSounds.ids, held in step by a JVM test. BootMirror copies alarm\_sound\_liked and alarm\_sound\_liked\_locked.
- iOS draws a random\_any or random\_liked choice in RandomSound (ios/Shared/RandomSound.swift) when a notification rings. The app publishes sound\_random\_pool, sound\_liked and sound\_liked\_locked to the app group, and each incident keeps its draw in a file under Library/SoundDraws there, so the extension and the local chain ring the same sound. Pack sounds a draw may ring get a caf (about 32 MB for the whole library pack).
- ReadHostedTrialUsecase decides whether a paywall may name the yearly trial. Any doubt means no trial text.

### Changed
- setupStageGivesWay drops the big setup face under 700 points of height, and AppSize.isTight tightens Will it wake me at the same height.
- showProAsk opens the Sheet or the Reel paywall as the Cloud ask, and ProAskSheet is gone. The close cross counts as Not now.

### Fixed
- The 1 point line on a pass card's top edge fades out through the rounded corners, so it no longer stops at a hard end.
- PcmMath.loopSpan on Android and GaplessTrim.loopRange on iOS cut the silent padding from the two ends of a bundled sound, down to 1 ms an end, when it is decoded or converted to caf. Silence over 170 ms in all is a rest and is kept, so the first six sounds are untouched. SoundChannel loops a picker preview through PcmLoopPlayer, with MediaPlayer as the fallback and for cropper ranges. On iOS SoundLibrary.bundledCafRevision makes each phone convert its bundled caf files once more, and a looping preview of a bundled sound plays that caf.

## 1.2.0+20 - 2026-12-23
### Added
- Firebase In-App Messaging campaigns draw with Crit Alarm's own widgets through fiam\_custom\_display (lib/features/in\_app\_messages/), on the Play and App Store phone builds only. Fetching follows the analytics switch, stays off in debug and desk builds, and is held while an alarm is under way, during onboarding and on the paywall. Custom data picks a layout (`layout: sheet`, `layout: survey`) and a picture drawn in the app (`art`). The debug /gallery route shows seven sample campaigns.
- Widgetbook app in widgetbook/ shows the ringing screen, the acknowledged screen and the message views alone, with device, text scale, theme and language addons and placeholders for the new alarm layouts and bottom bars A and B. Run it with make widgetbook or make widgetbook-macos.
- AlarmBottomBar draws the ringing screen's two bottom bars, picked per user by the alarm\_bar Remote Config key through TelemetryGate.alarmBar (a unless analytics is on and the value is b; always a on web and macOS) and sent as the alarm\_bar user property. AppButtonSize.alarm and alarmQuiet, AppButton.showsLabel for round icon buttons, AppBarBackingScope.bottomStyle, ringingAlarmBarHeightFor, RingingScreen.bar, RingingPreview.bar and BAR in tool/capture\_alarm\_screen.dart. Widgetbook shows both bars, a bar knob on Ringing, and phone on its side and flip phone cover viewports.
- widgetbook/tool/capture\_widgetbook.dart draws Widgetbook use cases off the device and lays them out on contact sheets: every alarm look, light and dark, text 1, 1.3 and 2, per device, book and tabletop folds included. USE\_CASE picks the use case by its Widgetbook path, PLAN=bottom-bars adds both bars and extra sheets. Widgetbook's fixture gains a Setup test knob, and the package gains flutter\_test.
- lib/features/incidents/presentation/alarm\_layouts/ holds five ported alarm layouts (FloodLayout, JawLayout, LineupLayout, PanelsLayout, BlocksLayout) and their shared kit (AlarmLayoutFacts, AlarmLayoutScaffold, FaceBounds, LaidText, solveLayout). They are not wired to the live alarm yet. Widgetbook shows each under Alarm, next, with a Report (proposed field) knob whose presets fill the fields the contract does not carry yet.
- Widgetbook shows four more ported alarm layouts under Alarm / next: Sandwich board, All arms, Sunny side up and Unplugged. The capture tool gains an iPhone 13 device and PLAN=presets.
- Widgetbook shows four more ported alarm layouts under Alarm / next: Fuse, Unzip, Comet and Spin cycle. Unzip opens its coat on every fact when Crit is dragged down or tapped, and has a Coat open knob.

### Changed
- The test suite keeps only tests that catch a real bug: 265 test files instead of 740, 4,684 tests instead of 10,673. Widget tests, tests that pin copy, layout numbers or animation timings, dev tool tests and tests that only echo a mock are gone. make test caps parallel test processes at 4 (TEST\_JOBS), and make test-changed runs only the tests that cover the files a branch changed.
- API repositories share failure mapping, Topic and AccountCaps own defaults, and shared widgets and motion live in lib/design.
- On a phone on its side the ringing screen puts the bottom bar in the end column under the card when ringingSidewaysBarInColumn says the window has the height, so the band no longer covers the face or the message. The face gives way to ringingSidewaysColumnMinWidth and the word keeps ringingSidewaysWordHeight. At large text sizes the bar stays pinned.

## 1.1.1+19 - 2026-11-26
### Changed
- TopicDetailState adds olderMessages, TopicMessageWindow.outside returns the held messages past the plan window, and the Topic screen draws those messages blurred under a pill that opens the longHistory paywall.

## 1.1.0+18 - 2026-11-18
### Added
- AppTitledCard and AppCardRow in lib/design for titled groups of one-line rows, and a person glyph.
- GET /v1/account/identities on ApiClient and the mock server, SignInRestore, HeldSession and AccountIdentitiesRepository. AccountState gains unfinished, leave and ringClaim; the account.error\_other\_identity keys are removed.
- DELETE /v1/account/identities/{id}, proof\_token on intent link, and the proof required and identity cap results on ApiClient and the mock server. SignInMethodsCubit and its page; AccountCubit drops addProvider and gains signInWays. A restore only reads the identities list, and an unknown 409 on sign-in is its own result.
- Developer options gain a Folding display section on Android (PlatformCapabilities.canEmulateFoldDivision): iPhone Duo division, keep it on a flat device, and its overlay. DevFoldDivisionSwitches keeps them in the prefs keys dev.fold\_division.on, dev.fold\_division.flat and dev.fold\_division.overlay, all off by default.
- appWindowMediaOf and appWindowRectOf in lib/core/device/fold\_scope.dart answer for the window MediaQuery describes. Use them in place of MediaQueryData.fromView(View.of(context)) and of RenderBox.localToGlobal for a rect drawn in window coordinates: the view and global coordinates are the real screen while the app is rendered as an iPhone Duo. edgeBlurRows places the edge blur shader on a strip that is drawn scaled.

### Changed
- The fold of a folding phone comes from the foldable\_ext package on both platforms: AppFoldScope in lib/core/device/fold\_scope.dart replaces NativeFoldScope, and DisplayFoldChannel (app.critalarm/display) and lib/core/device/native\_fold.dart are removed.
- The first Folding display developer switch is now Render as an iPhone Duo: with foldable\_ext 0.2.0 an Android foldable lays the app out in the iPhone Duo window (size, safe area, fold), scaled to fit the screen, and AppDeviceScope.isIphone is true under it (layoutIsIphone, AppFoldScope.isRenderedAsIphoneOf). A fourth switch, Match the iPhone Duo screen size, is on by default and keeps false in the prefs key dev.fold\_division.match\_size.
- The notification extension and the foreground push handler log the incident id, never the notification title, which is the sender's text.
- CI pins actions/checkout, subosito/flutter-action and actions/cache to commit SHAs, with the version in a comment.

### Fixed
- Tablets and open foldables: the edge blur draws in landscape and inside an emulated iPhone Duo window, card shadows fade out past list pane edges, the detail pane backs its bars with its surface, and nested corners follow their container

## 1.1.0+17 - 2026-11-11
### Added
- assets/translations has de.json and ja.json. make check-l10n runs tool/l10n\_parity.dart and checks the native strings tool/l10n\_native.dart generates.
- make l10n-pseudo writes a debug-only en-XA pseudo-locale, loaded with --dart-define=PSEUDO\_LOCALE=true.
- DateLabel in lib/core/format/date\_label.dart formats every date label for the current locale and keeps the English patterns unchanged.
- The relay that issued the device token is kept beside it: prefs key device\_token\_relay on Android and the same field in the iOS Keychain device item. deviceTokenRelayTrust in lib/core/push/device\_token\_relay.dart is the rule RegisterDeviceUsecase and EstablishApiSessionUsecase follow.
- The server a device token is the credential for is kept beside it: prefs key device\_token\_server on Android and the same field in the iOS Keychain device item. EstablishApiSessionUsecase refuses a non-selfhosted session for another address, and undoes its writes when it throws (DeviceIdentityStore.snapshot and restore, SessionCheckpoint).
- Per-topic flash and strong vibration switches, kept on the phone in the prefs keys alarm\_flash\_topics and alarm\_strong\_vibration\_topics. Android runs both from RingSignals in the alarm service, iOS blinks the torch from AlarmScreenTorch while the alarm screen rings.
- test/core/links/android\_link\_filters\_test.dart fails when an Android manifest gains a scheme other than https, a critalarm:// one included.
- A sandboxed macOS target in macos/ (macOS 13, app.critalarm) runs every screen that needs no push or ringer. make run-macos and make build-macos build it, SIGN=local without a macOS profile. PlatformCapabilities gains isMacos, isApple and the phone-only getters, and OffPlatformChannel keeps phone-only channels in Dart on a Mac.
- Android store flavors play, galaxy and huawei (app.critalarm, app.critalarm.galaxy, app.critalarm.huawei). Every Android build passes --flavor and --dart-define=STORE, read into StoreKind. The Play bundle is now build/app/outputs/bundle/playRelease/app-play-release.aab.
- tool/store\_leak\_check.sh fails when a store build carries another store's SDK. make quality runs it on the Play build, and the Android release script runs it on the bundle before upload.
- PushTokenKind.hms, unused until the Huawei build hands out Push Kit tokens.
- Settings detail pane: SettingsPage, settingsPaneSelection, settingsRowTapFor and SettingsPaneScope in settings\_pane.dart, AppPassStack.showsBack, and tap captures in the responsive capture matrix (tapScreenRoutes, capture\_settings\_checks.dart).
- Layout API for tablets, foldables and wide windows: AppFold, AppPosture, AppFoldSplit, AppFoldPane, foldPaneMediaQuery and navPlacementFor in lib/design/fold.dart; AppScreenScaffold.foldStage, showsDetail, showsDetailFor, its frame and detail panes, and AppScreenColumns; the AppSize caps and isCover; ScreenFrame for setup and New topic; PaywallLayoutScope split and paywallSplitFor; the capture matrix (make screens-responsive, tool/capture\_responsive\_matrix.dart).
- DisplayFoldChannel (app.critalarm/display, events on app.critalarm/display/fold) sends the iPhone Duo's division reserved region on iOS 27.1 or later, and NativeFoldScope in lib/core/device/native\_fold.dart adds it to MediaQuery.displayFeatures as a half-opened fold, so AppFold works on iOS.
- ReceivedAlarmPushStore (iOS) and RingAudibility (Android) record what a setup test proves; AlarmHost gains ringWasMuted, canAckFromScreen and ackFromScreen.
- DeviceWord (lib/core/platform/device\_word.dart) names the device at launch, and DeviceWordAssetLoader swaps in the \_ipad, \_tablet and \_computer sibling of every key listed in deviceVariantKeys as the translations load. make screens draws an Android tablet (playtablet10), takes SCREENS\_LOCALE, and draws setup.\* screens when SCREENS\_ONLY names them.

### Changed
- IncidentAlarmScheduler sets the iOS AlarmKit secondary button text to Open Crit Alarm.
- The iOS system alarm in the onboarding stories shows Open Crit Alarm on its button.
- Android: TapKeyFile makes a key only when tap\_mark\_key is missing. A failed read keeps the file and signs with a key for that process only, so marks already posted stay good after a restart.
- A server error during a connect becomes NetworkFaultKind.server and keeps its status, numeric code, cap and a known error word (NetworkFault.knownWireErrors), so it reads with the same line as elsewhere. DeviceIdentityStore.restore notifies changes listeners.
- ConnectToServerUsecase checks the whole /v1/info answer and makes one authenticated read (ManagementCredentialProbe, GET /v1/incidents?limit=1) before it writes the session or the connection. New outcomes: ServerAnswerInvalid, LinkServerNotSelfHosted, AdminTokenRefused, RelayDiffers and RegisteredElsewhere.
- SettingsCubit.saveConnection goes through ConnectToServerUsecase and answers a ConnectOutcome. The proof and the relay check are built into ConnectToServerUsecase (GetServerInfoUsecase.proveAdminToken, EstablishApiSessionUsecase.relayTrust) and no longer need wiring. ConnectTransportError keeps a NetworkFault (the kind of error) in place of the thrown object.
- A relay credential with no relay written beside it (a device token from an older version, the synced iPhone join token, the old shared iPhone row) counts as issued by hostedRelayUrl in lib/core/push/device\_token\_relay.dart and goes only there. On any other relay RegisterDeviceUsecase calls DeviceIdentityStore.startFresh and registers as a new device. The join token and the shared row release go to the hosted relay only, and the iPhone synced account item is written only from it. The relay of the saved session no longer stands in for a missing issuer.
- A device token with no server written beside it counts as the management credential for hostedServerUrl (https://api.critalarm.app) only. EstablishApiSessionUsecase starts the identity fresh (DeviceIdentityStore.startFresh, inside the checkpoint) for a token whose relay or server does not match when no server is saved, and refuses as before when one is. The join token is used, and the iPhone synced account item written (saveRegistration isHostedAccount), only for the hosted relay and the hosted server. RegisterDeviceUsecase takes readSession and forServer, and writes the hosted server beside a token used on its own session.
- The native weekly check receipt (RelayDevice.parse in CheckReceipt.kt and WeeklyCheckResponder.swift) sends the device token only when its saved device\_token\_relay, or the hosted relay when none is saved, is the relay of the saved session.
- The incidents and messages tables carry a scope column, the primary key is scope and id, and the local store is at schema version 4. IncidentStore and MessageStore read the current scope only, and ArchiveScope drops a write that lands after an account change. AccountData.forgetDeleted removes an account's rows on delete.
- Every store call goes through StoreServices (lib/core/store/services/), picked by StoreKind in lib/app/di.dart. The Google Play and App Store set lives in lib/core/store/play\_apple/: RevenueCatBilling, the Customer Center, in\_app\_review and the native Google sheet.
- The paywall, the Pro pack shop and the plan status source read StoreCatalogEntry, StoreOfferings and StoreCustomer instead of RevenueCat types. RevenueCatSubscriptionRepository, RevenueCatStoreCatalog, RevenueCatProPackShop and RevenueCatPlanStatusSource are now StoreSubscriptionRepository, BillingStoreCatalog, StoreProPackShop and StorePlanStatusSource.
- tool/check\_layers.sh fails when a file under lib/features/ imports purchases\_flutter, purchases\_ui\_flutter, in\_app\_review or google\_sign\_in.
- New topic scrolls Next with the form on a cover screen and a tabletop fold (actionsFlowFor). Setup faces are 120 in book panes 360 or wider (setupFaceBaseFor). The setup tracker starts on the 480 group edge on wide windows (trackerGutterFor). The book alarm lifts its pinned buttons so card and buttons sit mid pane (ringingBookLiftFor), and the book acknowledged screen keeps its hint with the card above the pinned buttons. The paywall one column is 520 wide (paywallColumnMaxWidth), the Razr paywall pips start 16 under the top (heroPipsTopInsetFor), and a folded sheet paywall plays no landing cue.
- Debug, profile and desk builds (SKIP\_PAYWALL, QUIET\_ALARM, MOCK, PAYWALL\_LAB, NO\_TELEMETRY) and web pages off critalarm.app send no analytics or crash reports. Firebase collection starts off on Android and iOS until the app turns it on.
- AppScreenColumns has gutterLeft and gutterRight, each the gutter or that side's safe area inset where it is deeper. Two panes, AppDetailPane, the pinned bottom bar, the shell's nav area (navAreaInsideSides), AppBottomSheet.sheetPaddingFor and dialogInsetPaddingFor count each side's inset on its own side only.
- The responsive capture matrix washes the iPhone Duo inset strips in translucent grey.
- AppNavRail.fitsInside: a side inset of 76 or more holds the rail, and navPlacementFor(padding:) puts the rail on that side in every posture. AppScreenColumns centres the column in the room left between uneven side insets. In book posture a page with no stage or detail draws in the end pane. The responsive capture matrix covers 40 more screens (remainingScreenRoutes).
- SubscriptionTier.proEntitlement is now cloudEntitlement. The RevenueCat id stays hosted.
- FeatureAccess keeps the last sure answer per feature. FeatureDecision.unread is usable only when that answer was open, and lockTapFor does nothing on an unread with no sure yes.
- One shared quietly helper replaces three private copies, and 16 empty catches now print a debug-only trace
- Paywall frame tools no longer point at the site checkout; the site takes only cloud-proof.webp from them, copied by hand.
- The iOS alarm push carries topic (api.md 1.27.0); IncidentPush parses it in Swift and Dart.
- RingVolumeWatch raises once more when the sound starts and logs a refused put-back once per run.
- Android: TapGate.admit also takes Flutter's engine start extras (FlutterShellExtras.NAMES) off every intent in a build that is not debuggable, and clears all extras if one cannot be read back. FlutterShellExtrasTest fails when a Flutter upgrade adds a start option that is not listed.
- AppTopBar.isTabRoot hides a tab root's title while the bottom tab bar shows its labels; AppTopBar.collapsesOn then tells AppScreenScaffold to give the bar's row to the content, and the bar's empty area lets taps through. HistoryState.hasEnoughToFilter (6 alarms, another page, or an active filter) shows the History filter button. AppPassBands.isLoose and AppPassStack.isLoose give each overlapped card a fixed tilt and shift (looseCard, kLooseCardOffsets); covered cards run to the stack's bottom (looseCoveredHeight) with round feet. The topic stack and Personalize turn it on. The hero face takes 38 percent of the width beside the card, with kHeroCardGap between them. HistoryHero.gap replaces its overlap. Topic names line up with the critical bell after the name. History rows drop zero seconds (formatPastRingDuration). About hides the AI translation line in English.

### Fixed
- MovedPhoneReset calls IdentityRepository.forgetRestoredSignIn, which drops identity\_provider, identity\_email, identity\_account\_id and identity\_providers when the phone holds no session token.
- IncomingAudio answers a shared path that fails isShareCopyPath with the unreadable rejection, so an iOS share copy that could not be made shows the could not read message. The path is still never opened or deleted.
- SettingsState.adminToken, which fills the Edit server form, holds the credential only for a self-hosted server. On any other server the device token stays out of it.

### Security
- Android: MainActivity takes pending\_audio\_path only when ShareReceiverActivity issued it in this process and it names a file directly inside cache/incoming\_audio (ShareCopyRule). Dart checks the same before it opens or deletes a shared file (isShareCopyPath), so another app can no longer make Crit Alarm delete one of its own files.
- Android: MainActivity shows over the lock screen only for an alarm\_incident\_id the alarm service holds or the delivery store has open and unacknowledged (AlarmLockRule), on a cold start and on onNewIntent. The alarm screen calls AlarmHost.releaseLockScreen when it stops ringing, opens the topic or goes away (LockScreenHold), and the window then asks for the unlock and stops showing over the lock screen. onStart, onResume and onStop let go of an alarm answered from the notification.
- iOS: the sign-in session token (identity\_session\_token) moved from the preferences to an unsynced, ThisDeviceOnly Keychain item, service app.critalarm.identity\_session (KeychainIdentityTokenStore). The first read moves an existing token and removes the old key once the Keychain write succeeds. DeviceIdentityKeychain takes a this\_device\_only flag on write. Android keeps the preferences key, which no backup carries.
- iOS: MovedPhoneReset deletes the flutter.identity\_session\_token preferences key that a backup made before the Keychain move still carries, and never moves it into the Keychain (IdentityTokenStore.readAfterMove). The one-time move on the same phone is unchanged.
- Android: the alarm screen keeps its ringing layout until releaseLockScreen answers (LockScreenHold.mayShowOverLock), and MainActivity answers it only once the window has left the lock screen, after the unlock prompt on a locked phone (LockReleaseAnswers). The acknowledged, answered elsewhere and failure layouts no longer draw over the lock screen.
- Android: every intent the app builds for MainActivity (notifications, widgets, reminders) carries tap\_mark, an HMAC-SHA256 of its routing extras under a per-install key in no\_backup/tap\_mark\_key (TapSignature, TapGate). MainActivity checks it before reading anything: a missing or wrong mark drops alarm\_incident\_id, incident\_id, topic, open, from and the reminder extras, so the start opens Home and never shows over the lock screen. getInitialRoute no longer falls back to Flutter's route extra. A notification posted by an older build has no mark and opens Home.
- Android: MainActivity answers Flutter's start options itself (no cached engine or engine group, opaque window, no Dart entrypoint arguments) and no longer reads cached\_engine\_id, cached\_engine\_group\_id, background\_mode or dart\_entrypoint\_args off the intent, where a bad value from another app crashed the process. The home screen shortcuts' quick\_actions extra is not covered by tap\_mark: any app can still open a shortcut's screen (/ring, /history, /topics/new).

## 1.0.0+15 - 2026-10-16
### Added
- Release builds hide Dart names with --obfuscate. Both release scripts keep each build's symbol files under symbols/<version>/ and send them to Crashlytics before the store upload. New flags --symbols-only and --skip-symbols, new target make release-symbols, shared steps in scripts/release-lib.sh.
- TelemetryGate.recordError and installCrashHooks send uncaught Dart errors to Crashlytics while crash reporting is on. The report holds the error's type and stack trace, never its message.
- tool/capture\_offer\_sequence.dart takes ONLY=tag\_ to capture just the tag frame for every answer, phone, theme and text size.
- AppTextField.fitText steps the typed text down to the default size before the line scrolls, and keeps the box height; setup's topic name field uses it.
- LocalStore schema version 3 adds a topics table (TopicStore, scoped by a hash of the saved server and the account id with heldScopeFor, no token columns, no row for an empty list). TopicsCubit.loadHeld reads it before runApp and sets TopicsState.isKept until the first server answer. Every list change is written back, AccountData.forget and LocalStore.clearServerData clear it, and HomeCubit and TopicDetailCubit wait for the server's list before their full build. configureDependencies takes an openedStore for tests and captures, and tool/capture\_home\_waiting.dart has two scenes that start from a stored list.
- OfferSaleProbe starts the offer's store check when the real alarm step opens and caches the answer. OnboardingOfferGate.outlook() (coming, none, unsure) and hasNoOffer() read it without waiting, and the offer step takes the loaded buy model with takeOnSale. The It works screen now throws its confetti unless the offer follows and the store said on sale (ackConfettiMayFly takes an OfferOutlook), so a session is never left with no celebration. A cached not on sale answer also makes the engine skip the step.
- Each success outro can name a score (PaywallOutro.score, scoreSeconds): one m4a that the host starts with the outro clock in place of PaywallCue.bought, plays the purchase cue if the outro is given up first, stops on a skip before the swap, and keeps end state sounds out of its tail.
- PaywallOutroId.breakLift (key break\_lift), Break and lift: a calm success outro that breaks the paywall and rises into the night in one eased move, with no flash, rings or popping words. Its pieces of the wall are shared with Break, lift, ring through outros/break\_pieces.dart.
- Break and lift has its own score, PaywallCue.scoreBreakLift (ui\_score\_break\_lift.m4a, 3.698 s, 0.9 s tail past the swap), and its backdrop now eases from the screen's colour into the night with no paper step, under a soft yellow glow instead of a trail.
- Topics on a self-hosted server subscribe by the server's relay\_name when it sends one, and a device already subscribed by name moves over once (add the new hash, then remove the old). Without one, nothing changes. The done mark (prefs key relay\_hash\_moved.<server>\|<topic>) names the device id and the hash, so a phone that registers again or a topic made again under the same name subscribes again.
- Paywalls route by place: PaywallPlace and paywallRowFor pick the layout, the lead benefit and the intro, and the location carries lead, headline, the person's own facts and history rows.
- Sheet and Proof draw the lead on its own and the other benefits under paywall\_also.label. The Sheet shows the person's own critical topic count, and Proof and Wipe show their own older alarms, hidden on Free.
- A Hosted plan that is ending opens a leaving Receipt or a Wipe run backwards, picked on the phone by LeavingNumbers and leaving\_floors.dart. HeroFace gains sad and calm.
- A paywall with no outro set takes its product's own: cloudClimb for Hosted, breakLiftRing for Pro. It still plays only when a thanks is set.
- Display prices come from assets/config/price\_book.json through PriceBook. The store's price wins when the store returns the plan. Buying a plan the store did not return fails with a plain message.
- StoreCatalog and RevenueCatStoreCatalog: read plans, buy and restore over the RevenueCat API in app types. Tested, not registered.
- Settings plan section has a Pro row (SettingsProRow) that follows Holdings. ProPackSheetSource.settingsPlan maps to the plan place.
- tool/capture\_paywall\_walk.dart captures what each paywall place opens with no settings.
- make run-store and make build-store-apk build a release that sells through the real store with the RevenueCat keys in .env, for a sandbox or licence tester purchase. make run-release still passes SKIP\_PAYWALL and buys nothing.
- ProPackStoreResult.pending: RevenueCatProPackShop maps paymentPendingError to it, and ProPaywallBuyCubit rests on a paused check with the pending line and keeps the purchase written down. paywall\_store\_wiring\_test.dart runs both buy models over the real RevenueCat repository and Pro shop with a faked RevenueCatService.
- tool/capture\_search\_panel.dart draws the search panel with every result kind, light and dark, into build/search\_shots.

### Changed
- The success outros hand over exactly: PaywallThanks.mascotPoseAt gives the lift and stretch the end state draws its mascot with, the outro lands on thanksCritSeen of its box, Confetti is picked up at 0.2 s so it does not lean at the swap, and the Pro flight is tested by its leaning box and starts further in. The Hosted outro's words use the on-panel colour so they read in dark. The developer picker capture takes PICKER=outro and both text sizes.
- release --bump runs the gates first, commits the new build number, and a finished upload tags the commit. --upload-only refuses a build whose stamp does not match pubspec.yaml. The gates also run check-l10n and check-access. release-android.sh refuses a bundle signed with the debug key.
- Added the setup answer data: a SetupUse enum, its per-answer table, a prefs store with an in-memory replay holder, and curl as a tool template with no snippet.
- The setup test's It works screen throws no confetti and plays no success haptic when the offer step follows.
- The alarm screen of the setup test shows a sample message for the answer picked on the use step. The title and body the server sent stay in the history, the notification and the extension cache.
- Paywall pieces for a lead benefit: a route lead on the reel, the Hosted weekly check as a fifth benefit, a topic name on the topics picture, a thanks button label and an intro hint line.
- Setup has a use step between permissions and the first topic (What should wake you?), on a new flow 2026-10-c that is now the default. One tap saves the answer on the phone, a skip saves Something else, and a pick event (onboarding\_use\_picked) goes through the same consent buffer as the other setup events. Phones pinned to 2026-10-b keep running it.
- The hook-up step leads with numbered steps, Copy URL, Copy token and a curl chip when the saved tool is Uptime Kuma, Healthchecks or Home Assistant (toolStepsFor, maskToken, HookUpStepsLayout). Any other tool keeps the curl screen, and the replay reads ?use=<wire id> in a developer build.
- The Home card that waits for the first message names the step for the saved answer and tool, and its line can wrap to three lines.
- The first topic in setup arrives filled from the answer to the question step, with other names and the tools as one-line chips that scroll sideways, and the Terms and Privacy links sit at the end of the page so rows no longer run under them.
- The offer setup step plays the false alarm, a reel that opens on the answer from the use step and the confetti thanks, and its thanks button opens hook up. It asks the store what is on sale first and skips with no intro when nothing is. cloud\_product takes auto, the bundled layout is reel, the three offer funnel events carry use, and Developer options replay the step on one answer.
- Setup stats line on the hook-up step now names the answer to the question step. The hero, receipt, reel and sentence paywall layouts and the thanks tick call the Hosted weekly check Weekly delivery check, the name Settings uses.
- tool/capture\_works\_screen.dart fails on an overflow at 320 wide and text scale 2.0 like every other size, instead of printing it.
- The alarm screen's three error strings (acknowledge failed on a topic and on the alarm, and the alarm failing to load) say the alarm is still open, not the page.
- Settings analytics line also names the setup answer, which the same switch sends.
- capture\_home\_waiting.dart writes the first frame, 16 ms and 120 ms frames, fails on overflow for the walkthrough sheet at every size, and has scenes for a phone the checklist has not looked at and for a card that changes its words.
- Setup steps with no top bar of their own now back the tracker with the app's default bar backing (AppBarBackingScope.barOverTop), and the shell no longer paints its own gradient.
- The Crit face is yellow with a dark outline and dark features in every theme and on every canvas. AppColors.dark has the light face tokens, withSeverity leaves them alone, and FaceWidget and RingingFaceWidget no longer take a fill, stroke or ink colour.
- FaceRipple draws only yellow heads and tells them apart with rippleCellLook (size, tilt and a ring), so the It works wall of faces is not one flat block.
- The offer setup step ships switched on: OnboardingOfferConfig.bundled has enabled true, so a remote value that leaves enabled out keeps it on and only enabled false switches it off. Remote Config and the developer value still override it.
- The offer setup step no longer plays the false alarm intro, its tag or its skip hint, and no longer writes paywall.false\_alarm\_shown, so the Settings plan row keeps its false alarm. The reel rises over the setup step, opaque, from the bottom edge in 400 ms (buildOfferLayerTransition). The kit keeps the intro, the tag rule and the hint parameter for other triggers. Removed offerIntro, offerUsesUpFalseAlarm and OnboardingOfferGate.markFalseAlarmShown.
- Older strings that used page for an alarm say alarm, ring or wake instead (create\_critical\_body, critical\_alarm fallback title and body, no\_alarm\_body, the disconnect and server stage lines, the permission descriptions and the battery explanation).
- tool/capture\_offer\_sequence.dart captures the new sequence (It works, Continue, the rise in four frames, thanks, hook up) and no longer captures the intro or tag. tool/capture\_works\_screen.dart has a works\_store\_unsure scene.
- Redo onboarding in a build that skips the store plays on through the offer, on the answer picked in that replay, with the made-up buy model, and saves nothing. A build with the real store skips the offer in a replay as before.
- The face in the iOS Live Activity, the iOS widgets and the Android widgets is brand yellow with ink features in every state. The surface around it keeps the state colour.
- Break and lift now flies like a rocket: a crouch before the lift, a lean and a slight stretch on an arcing path, a soft tapered plume that follows the lift speed, and three layers of cloud plus the stars falling past at fixed multiples of the one eased lift (BreakLiftTimeline.reach, cloudAt, plumeLength).
- Break and lift draws its 56 wall pieces with one Canvas.drawVertices (the wall picture as an ImageShader, the fade in the vertex colours) and one outline path through BreakLiftPieceBatch, with no layer, clip, blur or picture draw per piece, no piece shadow, and a plume and stars that need no blur or star path.
- The false alarm intro plays at the critical topic limit, once per install, Hosted only. A layout value that names doors opens hero.
- Paywall defaults: Hosted ends on Cloud climb then Receipt party, Pro on Break, lift, ring then Stamp. Developer options pickers start at Auto. paywall\_\* events no longer carry variant.
- Pro lists four benefits with wake-up challenges first. A place whose lead the product has no benefit for opens the product's plan place.
- FeatureGuideCubit.takesScreenFor tells a screen to hold its own keyboard when a guide is up or about to start; FeatureGuideHost takes the Android back button while a guide runs and answers for the screens underneath
- The False Alarm paywall intro has an entrance: the red floods out from the mascot (FalseAlarmTimeline.flood), the mascot pops up (arrive) and the word lands (wordIn) before the ringing starts at ringStart. The intro is 2.3 seconds, and its score rises in with the red and no longer stops dead before the arrival.
- Display word for the paid plan is Cloud (paywall\_kit.name\_hosted and every plan string). Code names, keys, routes, analytics and store ids keep hosted. plan\_name\_copy\_test fails on a visible Hosted or a server called Crit Alarm Cloud.
- Every paywall draws PaywallCloseCross: the bare cross with a 48 point tap area. The Sheet and Reel lost the disc behind it. The Reel passes its ink through PaywallFrameController.closeInk.
- Problem reports send plan as cloud or free, and a separate pro field as yes, no or unknown.
- tool/capture\_paywall\_walk.dart takes TEXT\_SCALE and NARROW. Sheets need SETTLE=40 to capture after their entrance.

### Fixed
- toolStepsFor takes isCritical, so the last hook up step says it lands on this phone for a topic with Critical off, and FirstTopicHandoffEntry carries isCritical so the first frame has it.
- The reel draws no picture and no placeholder when the stage is under reelStageMinHeight, and the lead line stands under the headline, so a lead at 320 wide and text scale 2.0 no longer leaves a grey dot.
- The setup test's acknowledged screen steps its title down until the longest word fits (AppFittedTitle at setupTitleMinFontSize) and scrolls its words above the pinned button when they are taller than the room, so Continue and Finish stay on screen at 320 wide and text scale 2.0. ackedDemoRippleHeightFor gives the ripple what is left.
- RingingScreen scrolls the message card inside the room above the pinned buttons once the face is gone and the card is still too tall (ringingCardScrollRoomFor, ringingCardMinRoom). Cards that fit are drawn as before.
- alarmMetaLine joins the time and the tags with a slash only when the message has tags.
- The intro's tag stands where paywallIntroTagPlace finds room clear of the layout's paragraphs, previews and buttons (it slides along the mascot, tries both sides) and is left out where there is none. IntroHost collects those rects a few times a second.
- Home's status card draws the waiting card on its first frame when the phone's own records say setup waits on the first message (firstMessageExpected), and AppStatusCard fades the old label and foot out before the new ones fade in, so two texts are never drawn over each other.
- Home's status card picks the waiting card or the setup card for its first frame from the topic list the app already holds in memory (expectedSetupFor), so a first topic with Critical delivery off starts on the setup card. Without a held list the waiting card stays the guess.

### Removed
- Ringing faces no longer flush toward red or swap head and ink: RingingFrame.flush, RingingFrame.flash, ringingFaceColors, RingingFacePainter.keepsFill and RingingFaceFill are gone. FaceState.characteristicColor and the palette modes of the face gallery are gone too.
- Paywalls are coded. Removed Remote Config keys paywall\_layout, pro\_paywall\_layout, paywall\_intro, pro\_paywall\_intro, paywall\_thanks, pro\_paywall\_thanks, paywall\_outro, pro\_paywall\_outro, paywall\_variant, paywall\_enabled. onboarding\_flow and onboarding\_offer stay.
- Route /pro, ProPackSheet, HostedPaywallScreen, PaywallScreen, PaywallVariant and PaywallCubit.presentNativePaywall. /paywall?source= redirects to /plans/<layout>.
- The Alarm Snack paywall intro is gone: PaywallIntroId.alarmSnack, its timeline, PaywallCue.scoreAlarmSnack and its two sound files. A stored or remote value alarm\_snack plays no intro.
- The two unused first pages of the welcome are gone: night falls and stays silent, WelcomeFirstPage, the first= query and their Developer options entries. The welcome is the word page, the curl page and the widgets page.
- HeroComposition no longer drops whole lines (showsWholeLinesOnly, heroWholeLinesFor). Words that do not fit scroll above the buy block.

## 1.0.0+13 - 2026-10-10
### Added
- Setup flow engine in `lib/features/onboarding/domain/flow/`: a flow is an id plus a list of step ids, checked by `validateOnboardingFlow`, chosen from ordered `OnboardingFlowSource`s and pinned when the user taps Get started. `OnboardingStepRegistry` holds one entry per step (route, screen, `isAvailable`, `isSatisfied`, `requires`, canvas step) and the router builds the step routes from it. Screens call `finishOnboardingStep(context, stepId)` and no longer name the next step.
- Prefs keys `onboarding_flow_id`, `onboarding_flow_steps` and `onboarding_flow_completed` hold the pinned setup flow and the steps finished in it. All three are cleared when setup completes.
- Routes `/onboarding/first-topic`, `/onboarding/real-ring` and `/onboarding/test`. `CreateTopicScreen` takes an optional `onDone` callback that replaces its three exits, and `OnboardingConnectScreen` takes a `part` (connect or test).
- `AppHighlightCard` (tones `crit` and `calm`), `AppAnimatedTick` and `AppWaitingFace` in `lib/design/components/`, shown in the gallery. The no-server notice card draws its surface with `AppHighlightCard`.
- BackgroundConnect, one object for the whole app run, connects to Crit Alarm Cloud behind the user. Its pending intent is saved under the prefs key connect\_intent\_v1 and retried on a timer, on resume and on launch
- OnboardingStepGate wraps every setup step route: a step that requires connect shows the waiting face until the connect lands, and any step shows the failure when it gives up
- Developer settings can pick the setup flow (bundled or a typed step list), replay it, open any setup step, and force a step to count as not done. Prefs keys: dev.onboarding\_flow and dev.onboarding\_forced\_unsatisfied. Release builds without the developer flags ignore both.
- Remote Config key onboarding\_flow (default an empty string) feeds the remote slot of the setup flow sources through TelemetryGate.onboardingFlowJson and RemoteOnboardingFlowSource. OnboardingFlowEngine.chooseFlowWithOrigin() says whether the developer override, the remote value or the bundled default won.
- Android battery step in setup, shown only on makers listed in backgroundKillerMakers. DeviceMakerReader reads the maker, and a debug run takes --dart-define=DEVICE\_MAKER=<name> to fake it.
- PermissionStepDots counts the steps a phone draws. OnboardingAmbientStep.battery is the canvas for the battery step.
- Settings variant of the notification step for a spent prompt, with keys onboarding\_permissions.{ios,android}.notifications.settings\_\*. AndroidSdkReader reads the API level.
- Topics: ToolTemplate enum, FirstTopicHandoff (in-memory token, name saved as onboarding\_first\_topic), ToolTemplateStore (topic\_tool\_template.<name>), isFirstTopicFor, AppTopicChip isSelected and hitSlop.
- RealRingCubit and real\_ring\_screen.dart run the real\_ring step: the server sends the test alarm, AlarmArrivals says when it reached this phone, and LocalTestAlarm is the one copy of the phone-only fallback.
- Prefs key onboarding\_real\_ring\_incident (SetupTestRing) holds the incident id of the setup test until setup completes.
- FirstMessageWatcher polls a topic for the first message while a screen waits, with the prefs keys first\_message\_received and first\_message\_since.<topic>.
- ToolSnippet.build returns the paste text or form fields for the tool picked on the first topic, and CurlLine.build takes an optional priority.
- AppCodeBlock isWrapped wraps long commands with the copy button underneath, and AppHighlightTone.pending is a row that is still waiting.
- countsAsRealUse decides whether an alarm is the user's own use or one setup caused, and SetupTestRing.setupIncidentIds keeps those ids under onboarding\_setup\_incidents.
- AppScreenScaffold barBacking puts a solid colour behind the top bar and the pinned bottom bar, and the hook-up token id is saved under onboarding\_hook\_up\_token\_id.
- Home setup content: HomeSetupCubit and HomeSetupSection draw the setup checklist, its one celebration and the widgets card at the top of the Topics list sheet. Prefs keys setup\_checklist\_seeded, setup\_checklist\_done and home\_widgets\_card\_seen, each set once.
- Setup sends onboarding\_step\_viewed and onboarding\_step\_completed (step, flow\_id, ms\_since\_previous). They wait in pending\_onboarding\_events until the user answers the analytics question, are sent on opt-in, and are deleted on opt-out and after 7 days unanswered. The answer is kept in onboarding\_funnel\_state.
- AppHighlightTone.choice: cream with the ink stroke, for the one choice on a screen before it is made. The first-topic Critical card uses it while off.
- AppWaitingFace takes faceState, FaceRipple takes restFaces for a mixed wall, AppTextField takes scrollPadding.
- A replay of the permissions step takes ?skip=<n> to open on a later step in a developer build.
- AckedExits.firstToolAlarm: the alarm the first hook-up message set off gets a setup acknowledged screen with one Finish button, which closes that incident through CriticalAlarmCubit.finishFirstToolAlarm. The id is saved as onboarding\_first\_tool\_incident (SetupTestRing.firstToolIncidentId). Developer options, Other setup states, opens it with made-up values.
- SetupProblemCard: the one widget for a setup step that cannot go on or is waiting. The face, then a card with a title, one line and the action. The real ring problems, the hook-up problems and the setup gate use it.
- Ring me for real waits realRingSendDelay (5 seconds, one constant, zero turns it off) before the server is asked. SendCountdown holds the rule: Cancel sends nothing, and the app leaving the front sends at once. The countdown shows CurlTerminalCard, the terminal from How it rings, typing CurlLine.forTerminal with a masked token. Developer options, Real ring states, has send\_countdown.
- AppButtonVariant.tinted: a soft tint of the canvas with no stroke, for a quiet action on a coloured canvas. Silence on the alarm screen uses it.
- Every paywall entry point reports a source on paywall\_viewed, and the Hosted ask sheet logs hosted\_ask\_shown with its trigger
- AppScreenScaffold.contentSortKey places the scrolling body in the screen reader order against sort keys on the pinned bar. AlarmHost.magicTaps and setMagicTapArmed carry the VoiceOver magic tap
- Pure setup layout rules in setup\_layout\_rules.dart (setupFaceSizeFor, introHeroMinHeightFor, introHeroFits, setupButtonHeightFor, setupPinsFirstMessageRow) and SetupFace, the shared setup face that shrinks and goes away at large text sizes.
- AppBarBackingScope tells the scaffolds under it the canvas colour. Each backs its top bar while a row is scrolled under, with a progressive blur, and its pinned bottom bar too with coversBottomBar. The app shell, the setup shell and the ringing alarm provide one. topBarMaxTextScale caps the text scale inside the top bar, 1.3 in setup.
- AppScreenScaffold.bodyClearsBottomBar for a body that fills the screen and keeps the pinned bar's room itself. The welcome, how it rings and Pick a server steps use it, so they scroll only when the content is taller than the screen.
- ringing\_layout\_rules.dart sizes the ringing alarm: ringingFaceSizeFor shrinks the face, down to hidden, until the measured message card is clear of the pinned buttons, and ringingHeaderIsCompact holds the word, topic and ring time at 1.3 times when the title still would not fit.
- BarBackingConfig in lib/design\_system/bar\_backing.dart sets how a bar is backed while a row is under it: mode (blur, blurAndGradient, gradient, solid, none), blur sigma, fade length, gradient peak and plateau, for the top bar and the pinned bottom bar. Ships as blur with no plateau: the blur is nothing at the inner edge of the zone and rises on the edge blur's own smoothstep curve to its full sigma only at the screen edge. Developer options has a Bar backing screen that tunes it live, saved under dev.bar\_backing. ProgressiveBlurEdge takes maxSigma and plateau, and a larger sigma never adds a slice or a pass.
- Reliability checks as data in lib/features/reliability: a check has an id, a state, a last good time and an optional fix, each source is its own class, and ReliabilityCubit sums them up. Nothing draws them yet. New prefs keys: relay\_push\_confirmed\_at\_ms, relay\_push\_attempt\_at\_ms, relay\_push\_attempt\_outcome, last\_push\_received\_at\_ms, last\_push\_watching\_since\_ms, reliability\_os\_major, reliability\_os\_changed\_at\_ms.
- App links: parseAppLink in lib/core/links/app\_link.dart is the one parser for https://critalarm.app/connect, /open/... and the critalarm:// form. Android takes the https link in AppLinkActivity and iOS in SceneDelegate through AppLinkRule, and both pass it to Dart on the push channel under the link key. A connect link waits in ConnectLinkHolder, in memory only.
- ReliabilityScreen at /settings/reliability, with reliability\_rows.dart for row order, words and faces, and the in\_app\_notices system update notice keyed by the prefs key home\_prompt\_system\_update\_dismissed\_major.
- Server connect sequence is `ConnectToServerUsecase`, shared by the setup connect step and the connect link sheet. The Reliability link opens `/settings/reliability`. A connect to a different server clears the old server's data.
- Missed alarm check: `MissedAlarmReader`, `PhoneRecord` and `MissedAlarmSource`. Prefs keys `missed_alarm_phone_record_v1`, `missed_alarm_dismissed_v1`, `missed_alarm_setup_done_at_ms`, `missed_alarm_connected_server`, `missed_alarm_connected_since_ms` and `missed_alarm_topics_held_v1`. The rule reads no topic switch and no quiet hours setting, keeps arrival apart from a sounding alarm, and queues all writes. `ObservedConnectionRepository` stamps every connection save. `startMissedAlarmWatch()` in `di.dart` starts it.
- Known gap: `PhoneRecord.knowledgeFor` never sets `ringKnownNotStarted`, so `MissedReason.pushButNoRing` cannot happen on a phone yet.
- `lib/features/pro_pack/`: `ProPackAccess` answers whether the install holds the Pro pack, from the relay's `packs` list. It never reads the tier. It shows a kept pack only for the account and relay it came from, and holds nothing from the relay until `ready` completes. Relay answers have one writer, and a registration is numbered with `beginRelayRequest`.
- `PacksApi` on the API clients: `GET /relay/v1/packs` and `POST /relay/v1/packs/refresh`. The mock server answers both and puts `packs` on registration. `ApiException.pack` carries the pack named by a 403 pack error. `RegisterDeviceUsecase.onPacks` hands over the answer, the relay and the request number.
- Route `/pro` (`AppRoute.proPack`) shows the Pro sheet. Prefs keys `pro_pack.relay_packs`, `pro_pack.pending_confirm` (a purchase is confirmed again on launch and resume for up to three days) and `dev.pro_pack`. A kept pack past its `expires_at` stays held for three days (`ProPackAccess.expiredGrace`). Developer options has a Pro pack switch in a `SKIP_PAYWALL` build.
- Analytics events `pro_pack_sheet_opened`, `pro_pack_purchase_finished`, `pro_pack_restore_finished`.
- Weekly check: native handlers answer a kind `check` push on Android (`CheckPush`, `WeeklyCheckResponder`, `CheckReceiptJobService`) and iPhone (`CheckPush`, `WeeklyCheckResponder`) before the incident path. The push callback only hands off (Android single thread, iPhone serial queue), the record has one writer, and the receipt goes to https only (debug builds may reach localhost and 10.0.2.2).
- Weekly check in Dart: feature folder `lib/features/weekly_check`, `WeeklyCheckApi` on both API clients, `MockServer.seedWeeklyCheck`, `InAppNoticeType.weeklyCheck`, route `weeklyCheckRounds`. Prefs keys `weekly_check.kept`, `weekly_check.notice_dismissed_at` and `weekly_check.native` (written by native code).
- After a merge that adds strings, run `make l10n`. `make gen` does not write `lib/gen/locale_keys.g.dart`.
- Reliability rows: `reliabilityRowFace(check)` picks a face from the check and its state, `reliabilityPrimaryRow` picks the one primary button, `reliabilityScreenLayout` places a group in its check's row and skips the plain row, and `ReliabilityGroup` names the check a group draws. New fixes `AskPermissionFix` and `MissedAlarmFix`. `PermissionsSource.notificationsNeverAsked`.
- Weekly check is a `ReliabilityCheckSource` (id `weekly_check`). `weeklyCheckStanding` is the one answer the row, the header and the Settings count read. `WeeklyCheckNoticeRule.twoRoundsMissed` is the notice rule without setup and dismissal.
- `ProPackReliabilityGroup`, `ProPackSheet` and `openProPackSheet` take `isSelfHosted`.
- `AppListRow` takes `nameMaxLines` and `metaMaxLines`. `MakerGuide.notes` holds unnumbered notes under a guide's steps.
- Connect link: `hostFit`, `connectShowsAddress`, `connectHeadSemantics` and `connectReplaces` are the sheet's pure rules. `isPlainHost` and `isAllowedServerUrl` refuse hosts with non-host characters and server addresses with a query or fragment. A pinned connect compares scheme, host, port and base path with the server's reported address. `ConnectLinkState.replacesCloud` is read with the replaced host in one step.
- Home: the hero's expired branch is gone, `heroWhileMissedNoticeShows` quiets the hero under a missed alarm notice, `newestClosed` counts closed incidents only, and `readsNoticeOnReturn` reloads the notice when Home comes back from another tab.
- Removed `SettingsHealthRow`, `reliabilityRowFaces`, and 18 string keys nothing read.
- AppDismissCross, the bare 44 pt close control, and AppNoticeCard with AppNoticeTone (cream, crit) in lib/design/components. Every dismissible Home card and the pinned bar use the cross.
- lib/design/faces/face\_meaning.dart: needsLookFace and brokenFace. A face means one state. Fine rows and rows in the problem card carry none.
- Paywall layout kit: a frame, one buy block for Hosted and Pro, a clock, benefits as data, six feature previews, a /plans route for developer builds and a capture tool. Nothing a user can open yet.
- Paywall layouts sheet, proof and bento at /plans, developer builds only.
- Design system: a lock glyph and AppCurves.easeBack, both in the gallery.
- Setup chapters: bundled flow 2026-10-b is the default, SetupTracker and a small face in the setup shell, a Back rule with the system back gesture, and step changes that slide and fade from the shell
- Setup step offer: a frame that hosts one paywall layout by id, between real\_ring and hook\_up in flow 2026-10-b. It ships switched off. Switches come from dev.onboarding\_offer, then the Remote Config key onboarding\_offer, then the bundled value.
- Setup funnel events onboarding\_offer\_shown, onboarding\_offer\_closed and onboarding\_offer\_bought, each with product, layout and flow\_id. PaywallSource.onboardingOffer names the offer step. AfterAckDecider gives no follow-up while the offer step is still to come. Developer options, Setup flow, has the four offer switches.
- Paywall layouts on one hero pattern: hero, false alarm, reel, sheet, proof, receipt, sentence, doors and wipe, each for Hosted and Pro, with swipe and tap, at /plans.
- Paywall routing: remote values paywall\_layout and pro\_paywall\_layout pick a layout by entry point. Empty by default, so the shipped paywall and Pro sheet stay.
- Paywall intros are their own step: PaywallIntroId (none, false\_alarm, snooze, wake\_up, curtain, countdown), paywallIntroBuilders, remote values paywall\_intro and pro\_paywall\_intro, prefs dev.paywall\_intro and dev.pro\_paywall\_intro. The layout value false\_alarm reads as hero with that intro. paywallLayoutFor became paywallOpeningFor. Layout events carry intro.
- Paywall layouts: plain is removed, bento is built, and each layout picks its own HeroMotion (atmosphere, entrance, idle, card arrival). Doors is redrawn on the canvas colour.
- The developer page for paywall layouts is a two step picker, intro then paywall, with live tiles (PaywallLayoutTile, PaywallIntroTile).
- Interface sounds: PaywallCues.play(PaywallCue) gives a sound and a haptic together from one table, 33 cues, HapticPattern and AppHaptics.play, a Settings switch. Silent while an alarm is up.
- The step after a purchase: PaywallThanksId (none, confetti, unlock, stamp, limits, key, lights), paywallThanksBuilders, PaywallThanksHost, remote values paywall\_thanks and pro\_paywall\_thanks, prefs dev.paywall\_thanks and dev.pro\_paywall\_thanks, events paywall\_thanks\_shown and paywall\_thanks\_left. It starts only on a confirmed purchase. With a version set, a Hosted purchase on a layout paywall no longer opens the welcome page. The developer picker has a third row.
- A motion skill and rule for custom animation: one living hero per screen.
- Two more versions of the step after a purchase, Key and Lights on, and five interface cues for it: settle, lock, key, cord and bulb. Confetti plays the settle as its last piece lands.
- Arriving at a paywall, buying and leaving without buying each have their own sound. The arrival is one tine strike left open, the purchase is the only celebration, and leaving plays a soft falling slide with HapticPattern.fallingPair. The frame plays the leaving cue as the route starts to go (PopScope), by the rule paywallSaysClose.
- Each intro plays one score from its first frame (PaywallIntro.score): a set up, a turn and an arrival, in a piano and a kalimba flavour (IntroSoundFlavour, developer row Intro sound, pref dev.paywall\_intro\_sound). A skipped intro plays introArrive. The gag, kidding and intro one shot cues are gone, intro beats are haptics alone, and the Crit call plays on a purchase alone.
- The Alarm Snack intro (PaywallIntroId.alarmSnack) joins the fake alarm screen with the dodging Snooze button. The Countdown intro is gone; a stored or remote value countdown reads as no intro. Leaving a paywall without buying plays three music box notes that fall and lift.
- The Receipt party step after a purchase (PaywallThanksId.receiptParty, key party): a slip of the lifted limits, a stamp and confetti. Lights on and its cord and bulb cues are gone; a value lights reads as no step. Limits lifted shows its before values as limits. Confetti, slip and limit row parts moved to thanks\_parts.dart.
- Design system: AppHeroScene, AppStatusCard (full and strip), AppReadinessPips, AppInboxSheet and AppInboxRow, AppCreamCard, AppStatCard and the HeroDisc painter, each with a gallery section, a reduce motion switch and tool/capture\_topics\_components.dart.
- AppDurations.ambient (9 s) for the slowest loop, and GlyphType.moon.
- HomeCardCubit, HomeFacts and a missed alarm feed give Home the data for its status card. The feed reads the missed alarm record without the notice slot, and closing an entry from either place closes it in both.
- home\_list\_rules.dart holds the cream card order, the one-topic card rule (prefs key home\_one\_topic\_card\_closed) and nextGlanceCount, which decides when the face glances at the list. /topics/new takes an optional tool=<ToolTemplate id> query that preselects the chip. tool/capture\_topics\_screen.dart captures the real Topics screen against the mock server.
- AmbientShape gains ring (fill to outline) and scales up to 2, AmbientController gains per-route profiles, and the capture tool steps the canvas through a tab change and a push.
- AppSwitch takes a panel variant for the dark status card: 56 by 32, a panelLine outline and a 44 point touch target. It is in the status card gallery.
- topicHeroCardFor and topicSummaryFor are the pure rules behind the Topic card and the line under the topic name. heroDiscSpotOf takes an above height for a screen with a header over its scene.
- tool/capture\_topic\_screen.dart captures the Topic screen on the mock server: on, off, empty, many messages, long name, warning, pane, guide example, resting frame and page end.
- MovedPhoneReset runs first at launch. On an iPhone whose install was restored onto another phone it runs AccountData.forget(), drops the device identity, the session and the connection that hold the old device token, and starts a background connect as a new device. BackupHost (channel app.critalarm/backup) answers where the install stands and flags a path as excluded from backup. Native side: ios/Runner/BackupGuard.swift.
- Pass card, pass stack, pass page and the grow route in the design system, with gallery entries and a capture tool.
- One rule decides what a tap on a locked option does, the lock draws its badge only once the plan is read, option sheets can carry a badge, and the Plans and features lab has a Plan still being read preset
- Widgets page of Personalize: `HomeScreenWidgets` draws the Open incidents, Topic and Topics widgets upright, `widgetsRingAngle` is the one ring of the Open incidents face, `widgetsPageButtonsFor` and `widgetsSheetPlanFor` pick the buttons and the steps sheet's plan, and `tool/capture_pass_widgets.dart` captures it.
- AppPassBands, a compact pass stack with no header or scroll, built from AppPassCard, plus a Tokens pass tone (PassId.tokens)
- Proof log: a small local record of the weeks a test alarm or a weekly check got through (prefs key proof\_log, newest 12 weeks, cleared with the account's local data)
- tool/capture\_screen\_nav.dart captures a Topic and Settings sub screens at 0, 25, 50, 75 and 100 percent of the page change
- AppScrollBarTitle is the bar title that comes in once a header has scrolled under the bar, shared by Will it wake me and the messages page. Day bars, day grouping and the ring line are pure functions in topic\_messages\_page.dart, and tool/capture\_messages\_page.dart captures the page.
- Two other first welcome pages (night falls, stays silent), built behind welcomeFirstPage (default word) and opened from Developer options, Setup flow, Open a step as a replay with first=night or first=silent. tool/capture\_welcome\_first\_pages.dart captures them.

### Changed
- A successful connect finishes the connect step and moves on. `/onboarding/connect` no longer turns into the test screen, and `OnboardingConnectCubit` saves the half-typed form only.
- Locale values and the search keyword for the paid plan say Hosted. Keys, class names, routes and analytics event names keep their pro\_ names. The create-topic limit hint is now the key create\_topic.limit\_review\_plan\_hint.
- `AppEmptyState` has no English defaults: `title` and `description` are required and `buttonLabel` is null unless passed. The Home empty card reads its words from `home.empty_body` and `home.empty_button`.
- A pinned setup flow goes through the validator each time it is read: unknown ids are dropped, and a rejected or empty list is replaced by the bundled default with the completed steps kept. `finishOnboardingStep` does not navigate when the router moved while it was waiting. `CriticalAlarmState.hasOwnedTopic` decides whether the demo celebration offers the first topic.
- A mock build answers for the Crit Alarm Cloud address as hosted, so Continue with Crit Alarm Cloud works under MOCK
- Welcome and the other intro screens show their words and button from the first frame. Removed the staged reveal, the per-animation text delays and the staged flag. The animation keeps its size at large text sizes and the page scrolls when the words need the room. The widgets step is optional: the default flow leaves it out, and its registry entry exists on iOS and Android only.
- A replay of setup no longer saves the connect form draft, and the first-topic step in a replay ends without creating a topic.
- The permissions screen walks a step list built per platform by permissionSetupStepsFor. ReadPermissionSetupUsecase reads every step's status before one is drawn, and the flow engine's permissions check uses the same read.
- Permission copy keys split by platform: onboarding\_permissions.ios.{notifications,alarms,time\_sensitive}.\* and onboarding\_permissions.android.{notifications,full\_screen,battery}.*. The mixed step1\_*, step2\_*, preview\_* and badge\* keys are gone. New keys: checking, step\_progress.
- PermissionDialogPreview is split into IosPermissionDialogPreview, AndroidPermissionDialogPreview and AndroidSettingsSwitchPreview inside a shared PermissionPreviewFrame. The full-screen step now draws a settings switch.
- Permission steps hold still once drawn: freezePermissionSteps only appends. The status read times out after five seconds. The battery dialog's Deny moves on.
- The connect step counts as done only while a connection is saved or a connect is pending, a 429 from device registration is a permanent device cap failure, and the privacy line needs relay\_content present in the answer (ServerInfo.statedRelayContent)
- Setup completion moved: the acknowledged screen finishes the real\_ring step and the flow engine completes setup, legacy-1 keeps its own buttons, and every Set this up later exit calls SetUpLaterUsecase.
- The onPushReceived channel call carries the incident id of an alarm push (PushHost.alarmPushes), and Android answers receivedAlarmFor on the alarm channel.
- SetupTestRing keeps every test incident id of a setup run and the ones a close failed for (prefs keys onboarding\_real\_ring\_incidents and onboarding\_real\_ring\_unclosed), and EndSetupTestUsecase closes leftovers when the app opens.
- The bundled flow 2026-10-a ends with hook\_up, and Developer options lists the hook-up states.
- The hook-up step pins its first-message row above Done up to twice the default text size, and puts it in the body above that.
- CurlLine.build single-quotes the message and the address for a shell, on the topic page too.
- FirstMessageWatcher takes its starting point from the server with since=all and no longer reads the phone clock.
- FirstMessageRow takes showsFace, so a list with its own face can leave the row's out. The paywall pitch lists home screen widgets.
- Every setup step draws one 80 px hero face with the tag onboarding-face at the same top inset. watching is kept for waits, worried for failures.
- CreateTopicCubit.isOneStep creates from the first step and names the token after the picked tool. Setup sets it; the Home screen keeps two steps.
- Home decides it is in front from the router's location (isHomeFrontScreen), backs off its first-message poll, sweeps topics beyond the polled three, and backs off a failed first look.
- The acknowledged screen of a setup test lists what the alarm proved as ticks (ProofList). The phone-only test shows the server and the push as not tested. AppAnimatedTick takes optional colours for the acknowledged canvas.
- The acknowledged screen shows two buttons at most: At my desk (or the topic once the incident is closed) over a paper Back to topics. Its title scales to fit one line (AppFittedTitle), the topic is a tappable pill, and it keeps the acknowledged colours after At my desk.
- The self-host form on the connect step holds its address and token fields, Paste and the helper line in one card.
- The Home setup checklist is HomeSetupPill, a floating card above the tab bar that opens in place to its three rows. A pinned notice takes the spot first (setupPillHasTheSpot) and nothing ticks behind it. The empty Home shows its empty card again. Developer options, Other setup states, opens the pill closed or open with made-up rows.
- AppButtonVariant.tinted is a wash of the surface colour, so ink on the washed critical red is 6.5:1. Read the full message uses it too, under Silence.
- The acknowledged screen sizes its face from the room left, so the details card clears the pinned buttons on a 375 pt phone, moves the hint into the list at a large text size, and reaches the topic by the pill only. The send countdown sits on a card. The failed setup gate has a title. isSetupChecklistInFront holds the rule that nothing ticks behind a pinned notice.
- Feature code asks PlatformCapabilities (lib/core/platform/platform\_capabilities.dart, registered in get\_it) and no longer reads kIsWeb. HomeAskRules and LocalReminderPlanPass take isWeb as a required argument, and tool/check\_layers.sh fails on kIsWeb under lib/features.
- The welcome heroes stop their ticker under reduced motion or once the user taps Stop animation, instead of ignoring it. OnboardingAnimationLoop takes isStopped and isOnItsOwn.
- Local reminder morning-after and plan-ends bodies read their numbers and benefit phrases from HostedBenefit.
- SetupTapRoom gives the Stop animation chip and the two small pills on Pick a server a 44 point tap area. The pills look the same.
- DeviceTokenRegistry sends the unchanged push token to the relay again at most once every 24 hours, on launch or resume, and records when the relay last accepted it and whether the last call was refused. PushEventDrain keeps the time of the newest push\_received row before it empties the list.
- The relay confirmation record is scoped to the device id, relay address and a hash of the token, and is cleared with the device identity. Registration calls are single flight, the daily window counts from the last accepted call, and PushEventDrain no longer loses its backlog if the last push write throws. New prefs keys: relay\_push\_confirmed\_scope, relay\_push\_attempt\_scope. ReliabilityCubit marks the overall state needs a look when a source throws.
- App links: an https link reads the connect address and token from the fragment only, never opens a fixed screen under /topics/ (AppLinkRoutes.reservedTopicNames, checked against the router in test/app/router\_test.dart), and opens Home for a double slash, a dot segment or a user name. iOS no longer passes an app link's user activity or URL context on to Flutter and its plugins.
- Reliability screen: fine rows are plain rows, rows needing action share one card (splitReliabilityRows), ReliabilityFixButton announces its check, reliabilityRowFace is gone, denied lines are picked per check.
- A tinted button washes a light highlight card with ink. Home uses barBacking and shrinks the stage face above 1.3x text.
- Paywall kit: smaller buy block, pickable plan cards, previews in three fixed sizes, five Pro benefits with previews.
- BarBackingConfig.defaults is blur and gradient for both bars (top 40, 45, 0.9, 0.1 and bottom 34.5, 38, 0.15, 0.1), and AppScreenScaffold draws the bottom backing only behind a tab bar or a pinned bar.
- HomeScreen takes its bar backing from AppBarBackingScope and insets its pinned notice by 6 on each side.
- Settings sub screens on the root navigator pass hasTabBar: false, so they leave no tab bar room and draw no bottom blur.
- Setup Back walks the steps shown in this run (OnboardingFlowEngine.shownSteps, in memory), so a step that was passed over is never opened. A screen that moves on by itself finishes with skippedItself. Came back, connect says which server it is connected to and the permissions list each answer (PermissionAnswerList, allowListed); the battery row opens the app's page in Settings through DevicePermissionsRepository.openAppSettings.
- Welcome shows product stories with a caption each (the ring story, the priority ladder, the curl) in place of the face loop, and OnboardingAnimationLoop is gone. welcome\_timing.dart holds the story times. ConnectRoutesPicture draws the two routes on the connect step, with connectRoutesFor in connect\_routes.dart as the rule for which one is lit.
- Welcome is a three page pager (rings, priorities, curl) with page dots, swipe and a Next button. The rules are in welcome\_pages.dart: the button per page, where a finished story hands on, and which page is in front. Only the page in front starts its story and plays haptic cues (\_HeroStage). The tools story is gone, and flow 2026-10-b no longer lists how\_it\_rings. 2026-10-a and legacy-1 still do. PermissionStepDots takes its own screen reader label.
- Paywall layouts and intros play the cue palette at every moment: PaywallCueScore plays a layout's beats from its clock, the loop marks its own changes through the first pass only, the buy block has press, restore, error and refuse cues, and AppButton takes an optional onPressDown.
- Developer options is one grouped list of about two screens. A choice from a list is one row that shows its value and opens a bottom sheet (AppPickerRow, AppValueRow in the design system). The paywall route rows are gone: the Paywall layouts page is the one way in and has a Pin by key row for every layout id. Prefs keys are unchanged.
- The animation clock moved to lib/design\_system/screen\_clock.dart and now stops while the app is not resumed. The paywall's paywall\_clock.dart re-exports it.
- Home orders its topic rows with the inbox rule: rows that need you, pinned, unread, the rest, then muted. HomeTopicItem gains lastMessageAt and rowKind, and HomeState gains facts.
- The Reliability screen and the Home card pick the first check to name and fix with one rule in reliability/domain/attention\_order.dart. The handled window lives in home\_card/handled\_window.dart.
- Home draws AppHeroScene with an AppStatusCard built from HomeCardState.model, then one AppInboxSheet of AppInboxRow. The notice slot, the setup pill, the delivery and priority chips and AppStage are no longer drawn there, and their code stays for a later cleanup. Strings are in the home\_card object of en.json.
- PaywallClockHold takes isWaiting instead of isHeld, so make check-access stops flagging the screen clock.
- Home shows the account backup reminder and the one-topic reminder as a pinned bar above the tab bar, one at a time, instead of cream cards in the list.
- The Topics hero's disc and ring are drawn by the app's ambient canvas (AmbientAppProfiles.topicsHero), so tab changes and pushes morph them. Home registers its profile with AmbientRouteProfile and changes it with the card state; AppHeroScene draws its own disc only outside an ambient scope.
- InAppNoticeCubit picks only the Hosted ending and the account backup reminder, and no longer takes a ShellCubit. Pull to refresh on Home refreshes the shell health itself. HomeState drops the face, word, sub line and severity, and HomeTopicItem drops meta, priority, face, isCrit, isQuiet and isLive. resolveHomeFace and orderTopics are removed: HomeFacts, rowKindFor and orderInbox replace them.
- History screen rebuilt on the Topics design language: still refresh face over AppStatCard, week rule in week\_bars.dart, flat rows with answered and not answered marks, historyHero ambient profile registered through AmbientRouteProfile, history\_hero strings, and history.meta\_expired now says Nobody answered
- AppStatCard puts the numbers in a column on the left and the bars on the right, stacks them on a narrow card or large text, and takes isHidden days with no bar
- Settings drops the Will it wake me? row for AppStatusCard.strip, fed by ReadinessSummary, the same rule the Topics card reads. The count, pips, check lines and fix come from reliability, and tool/capture\_settings\_screen.dart captures every state.
- The Topic screen uses the Topics hero: the face looks at a dark Critical delivery card with the switch in it, and the messages sit on a white sheet under it. The disc behind the face is drawn by the ambient canvas through an AmbientOverride.
- Review fixes on the redesigned screens: formatWhen (lib/core/format/when\_label.dart) is the one date rule, TopicHeader sets a long name on two lines and steps its type down (topicHeaderHeight takes the name and the width), AppScreenScaffold topBackingPlateau, FaceWidget draws the canvas face stroke in every state, AppColors.critText, and the panel switch off track is the muted panel colour at 0.55.
- Topic message rows always show the time (Yesterday 00:45, 8 Oct 00:45), the token line reads Made yesterday, and History keeps its title clear of scrolled rows.
- FeatureLock can seat its badge above the option's edge (FeatureLockSeat.above) or leave it to the child (drawsBadge: false). Personalize strips and rows use both, so a badge covers no label and no picture.
- Personalize: challenge chips are a picture and one word, a tried option has a dashed outline, the picked look has a ring clear of its picture, look thumbnails hold one expression, a lapsed Yours tile shows the saved photo, Widgets shows the widget small, and the wide page uses more width (AppScreenScaffold.contentMaxWidth).
- Locked app icons draw at full colour, and the locked App icon screen has one Unlock button
- Wake-up challenges give one instruction each, and the line under a challenge field stays above the way out on a small phone at a large text size
- A challenge try is drawn in the phone's saved alarm look
- Plans and features lab shows each feature note whole and uses the app's names for Look and Wake-up challenge
- Capture tools: the sound picker shot waits for its lock, try\_page\_pro, and the challenge keyboard comes up after the focus
- Android manifest sets allowBackup false and points at res/xml/data\_extraction\_rules.xml and res/xml/backup\_rules.xml, which leave every domain out. On Android 12 and later allowBackup false alone does not stop a phone to phone transfer, so keep the rules files.
- FileOwnLookStore flags alarm\_look as excluded from backup on an iPhone when the folder is made and at each launch sweep. Own sound files (user\_ prefix) are flagged one by one at import and at launch.
- Personalize root rebuilt on the pass stack: a summary rule for each card, a look tone read from the look registry, thumbnails for the five passes with the Look and Sound ones on one clock, routes and stub pages for Look, Wake-up challenge and Widgets, and the old strips, rows and chips removed.
- The Look page is a deck of phones with its own look\_deck\_rules, a LookFade between two looks, a try bar that hands its button to the page, and no picture slot on RingingPreviewFrame.
- The Wake-up challenge page is a shelf of tiles. challenge\_shelf\_rules.dart holds the tile list, the column count, the pick control state and the answer to each tap through lockTapFor. ChallengePicture, challenge\_chip\_picture.dart and the strip states of tool/capture\_challenge.dart are gone. tool/capture\_pass\_challenge.dart captures the page and checks every tap.
- The App icon page has the shared Personalize header and the pass colour.
- The Look deck lays phones out for an upright screen through RingingPreview.screenSize, centres on wide displays, keeps inactive dots at 3 to 1, and draws an empty Yours cream with a dashed outline.
- Pass pages use the standard bar blur and fade, their header collapses into the bar as you scroll, and closing a page no longer leaves a slab under the card
- The plan tag on a pass card and page header is a small lock badge, yellow where it reads on the ground and the card's own ink where it does not, and a long label is cut with an ellipsis before it
- Every setup step has its own ambient canvas step and arrangement (the offer and the legacy test no longer share one), and the canvas takes a live profile so a pager can drag the shapes. The bundled flows no longer list how\_it\_rings or widgets, since the welcome shows both.
- The Pick a server step is one layout for Crit Alarm Cloud and your own server: the routes picture, titles, card and pinned bar follow one clock (ConnectMorphLayout), so switching grows and fades the parts that differ and keeps the dot travelling. AppButton gains animatesLabel.

### Fixed
- A setup screen opened after setup is over (`OnboardingEntryPoint.connectServer` from Server settings and the no-server card, `OnboardingEntryPoint.testAlarm` from Health) saves nothing, pins nothing and closes back to the screen that opened it. Health opens `/onboarding/test`.
- The denied permissions screen stays on screen through a status read. It used to turn into the stepper as soon as the first read finished.
- The Time-Sensitive explainer no longer shows after notifications were refused, and the Android full-screen step drops its ring chip while notifications are off. The Android notification mock says Don't allow.
- Setup never closes or leaves a real alarm: CriticalAlarmCubit.closeSetupTests acts only on the stored setup test on screen, a server push cancels a running phone-only countdown, and iOS names an incident to Dart only for a push that rings (AlarmScheduleRule.ringingIncidentId).
- The Feature Guide offer is raised after the route change has settled, so it is no longer swept away and counted as declined when setup ends.
- A token made in setup and never shown is taken back if the app is killed before the hook-up step: its id is saved with the handoff.
- The first tool alarm is matched by more than its incident id: SetupTestRing.firstTool keeps what the first ring looked like, and firstToolVerdictFor forgets it when the incident reopens, takes in another message or closes. It is also forgotten on Done, on Set this up later and at the next launch after the first acknowledgement. A Finish button whose record is gone gives way to the normal acknowledged screen.
- Ring me for real sends at once when the phone was locked while its checks ran, so no count starts with the app already in the background. RealRingCubit.appLifecycleChanged holds the rule; inactive alone never sends.
- android/app/proguard-rules.pro keeps the no-arg constructor of Room database classes. R8 removed it from WorkDatabase\_Impl (WorkManager, pulled in by Play asset-delivery), so every release build crashed in androidx.startup.InitializationProvider before Dart started. Debug builds skip R8 and never showed it.
- Faces inside the setup mock-ups are no longer live under reduce motion or once the animation is stopped, so no ticker runs on How it rings.
- Phone defects: the Topics card foot reads the newest alarm held (HomeFacts drops the setup incident ids), Settings row values show in full, the Topic screen sorts messages with newestFirst, and AppStatusCard.strip stacks its numeral under a title that does not fit.
- Pass pages: the card thumbnail is gone before the page body starts, the other cards are pushed by the page edge instead of being cut by it, a one word value steps its size down before it breaks, the last card of a short stack stops at card height, the challenge thumbnail is readable when Off, the widgets thumbnail drops its tiny words, and reduce motion fades the cards out before the page in.
- Bottom sheets from showAppSheet and showExpandingSheet open with no slide under reduce motion, the proof card has a hairline on the dark theme, the path stop names never break inside a word, the pass page fades its label while it grows out of a card
- A one word value on a pass card steps its size down before it breaks inside the word
- The first welcome page no longer shows its face or title cut by the page edge during a swipe: they fade and travel clear of it, driven by the pager's page value.
- The label on the Look page button sits in the middle of the button in every state (it sat near the top)
- Settings screens open and close with the same slide and fade as a Topic: the tab shell now fades and drifts out under them (TabShellPage, AmbientPage.leavesTabBehind)
- The Topic screen opens with Critical delivery, the canvas behind the hero and the sound already right, built from the lists the app holds, so the card no longer shows dots and the canvas no longer changes a moment after the screen opens.
- Messages page: the count stands alone and the 7 day caption sits with the bars, and a message is linked to its alarm by id instead of by matching its words

### Removed
- The `OnboardingStep` enum, `OnboardingDraft.step`, `RememberOnboardingStepUsecase` and `goToOnboardingStep`. The `onboarding_step` prefs key is read once to place a user who was halfway through setup, then removed.
- NotificationPermissionsState.activeSubstep, totalSteps, alarmSupported, fullScreenStep, fullScreenGranted, notificationsGranted and criticalAlertsGranted, replaced by steps, current and granted. The cubit's requestNotifications, requestCriticalAlerts and requestPermissions are one allowCurrentStep.
- OnboardingPermissionsCubit and OnboardingConnectCubit.ringTestAlarm, both unused and holding hardcoded English.
- Setup strings that said a thing twice: permission badges, dialog hints, helper lines, the steps header. Their keys are gone from en.json.
- Developer options no longer has the Bar backing lab or the List edges picker. DevBarBackingSwitch, DevEdgeEffectSwitch, BarBackingLabScreen and AppBarBackingScope.coversBottomBar are gone.
- Home's notice slot and the cards only it drew (no server, missed alarm, phone update, weekly check, setup health), the setup pill, the setup section and the day-0 card widget. The status card, the pinned bars and the cream cards say all of it now. AppNoticeCard and AppNoticeTone go with them.
- AppScreenScaffold.topBackingPlateau. Settings and History use the default bar backing like every other screen.
- Unused strings personalize.challenge\_chips.\*, personalize.sound\_yours, personalize.sound\_more, settings.app\_icon\_title, settings.app\_icon\_header and settings.app\_icon\_in\_use\_tag. App icon body sizing lives in app\_icon\_fit.dart.
- Removed the old ring story hero, the old weekly check rows and the Reliability group list, which nothing draws any more

## 1.0.0+12 - 2026-10-03
### Added
- Prefs keys `home_prompt_first_topic_at` (first time the user owned a topic, set once) and `home_prompt_battery_dismissed_at` (battery notice dismissed for good).
- `InAppNoticeType.batteryOptimization`, priority 3, between critical health and Pro ending.
- Colour tokens `segmentSelected`, `switchOff`, `switchThumbOff`, `tabBar` and `tabBarLine`; dark `cream` is now `#312823`.
- `AppButtonVariant.cream` for primary actions on the acknowledged canvas, and `AppStepBullet` numbered discs in `sheets.dart`.
- `yearlySavingPercent` in `lib/features/paywall/domain/entities/plan_saving.dart`, with tests.
- `HistoryWindow.shownDays` and `HistoryWindows.isLocked`; the history filter default window is 90 days, shown as the widest window the plan allows.
- `make log`, `make devlog` and `make changelog-release` wrap cider for both changelogs.
- tool/caf\_length\_check.sh checks caf length against ffmpeg on a Mac; docs/specs/gapless-loop-check.md says how to check the alarm loop on a phone.
- `tools/sounds/emergency.mjs` rebuilds the 14 `emergency_*` sounds into `assets/sounds/` as mono AAC `.m4a` (iOS) and mono Opus `.ogg` (Android), with byte-identical output and a decoded clip check. `BundledSounds.extensionFor` now takes the sound id, because the iOS extension differs per sound. Settings search finds the sound list by emergency, klaxon, sos, beeper, horn and bell.
- `tools/sounds/loops.mjs` rebuilds the five `loop_*` sounds into `assets/sounds/` as mono AAC `.m4a` (afconvert on macOS) and mono Opus `.ogg`, each exactly 1,382,400 samples at 48 kHz on both platforms, with a decoded length, clip and join check. `AlarmSound.seamlessLoop` (default false) and `BundledSounds.seamlessLoops` mark them for a gapless player.
- Sound packs: an on-demand Play Asset Delivery pack (sound\_pack\_library) and an Apple-hosted Background Assets pack with a downloader extension, bridged on the app.critalarm/sound\_packs channel. Pack sounds are copied into the app's sound folder and ring like imported ones; a missing pack sound falls back to classic\_siren.
- tools/sounds/library\_pack.mjs prepares the library pack sounds with the emergency.mjs mastering chain and writes both packs, their credits and lib/core/sound/library\_pack\_sounds.dart.

### Changed
- Onboarding step 1 on Android asks for notifications only; the full-screen intent is its own step 2 through `DevicePermissionsRepository`.
- Settings sub-page routes sit on the root navigator and are opaque, like `/app-icon`, so the tab bar is hidden there. `/settings/alarms` now holds Storage.
- `AppKeyValueRow` keeps labels at full width, ellipsizes values, and stacks the two when they do not fit.
- `AppListRow` subtitles wrap to two lines; About shows URLs without the scheme.
- Search results list with the best match next to the search bar; no-results shows a face card with example searches.
- List section headers go through `AppSectionHeader`.
- `AppTextField` hints use `ink3` at 60% in every field.
- `AppButtonVariant.destructive` uses `inkFixed` text, so every destructive dialog changes.
- Calm ambient profiles use only `#FFB21F` and `#FFE08A`, at half opacity on dark canvases.
- The Feature Guide card has no close X and no large shadow; "Skip guide" is the one exit.
- The in-app paywall has one heading, Yearly and Monthly plan titles, and no cobalt ring on the face.
- The onboarding screens before Permissions slide in with their text and buttons.
- The onboarding test alarm's acknowledged screen drops its explanatory text and detail sheet and ends on confetti.
- The test alarm's It works screen has a black-ink face, a short line and the ring time, and ripples with faces behind the confetti.
- Redo onboarding in Settings shows in developer-flag builds (SKIP\_PAYWALL or PAYWALL\_LAB), not only debug builds.
- The test alarm's It works screen shows a ripple of happy faces as its picture instead of one big face.
- The test alarm's finish screen now reads Welcome to Crit Alarm! with a four-column face ripple and two buttons, Create your first topic and Finish.
- The Android alarm decodes its sound once to PCM (PcmDecoder) and loops it through a streaming AudioTrack (PcmLoopPlayer). MediaPlayer is the fallback when decoding fails, logged as alarm\_loop\_fallback.
- iOS convertToCAF writes LPCM caf at the source sample rate through GaplessCaf and cuts MP3 encoder delay and padding, so every caf is the exact decoded length.
- The Android alarm falls back to MediaPlayer whenever the loop writer dies, and MediaPlayer tries the bundled default before giving up; logged as alarm\_loop\_fallback, alarm\_media\_player\_failed and alarm\_silent.
- AlarmPlayer runs on the main thread only; a failed AudioTrack is rebuilt once from the decoded PCM (alarm\_track\_retry) before MediaPlayer, and a MediaPlayer that errors while playing retries the chain once after 500 ms (alarm\_media\_player\_retry).
- tools/sounds generators master every bundled sound to at least -9 LUFS on the decoded mono file and fail any decoded file over -1.0 dBTP true peak. Sounds already that loud get gain only; quieter ones get a presence lift, parallel compression, a 4x soft clip with a DC-blocking high-pass, and a 4x limiter. Emergency sounds and loops encode Opus at 48k (12 kHz cutoff for emergency, 16 kHz for loops). generate.py rebuilds byte-identically. AlarmSound.seamlessLoop is derived from the id, never stored.

### Fixed
- The PRO badge uses `inkFixed`, so it stays ink on yellow in dark.
- Unselected radios use the card surface and a theme ink ring instead of a canvas-filled dot.
- MainActivity.shouldHandleDeeplinking returns false: the manifest flag is looked up on the launcher activity-alias, so a launcher start left deep linking on. The router also maps any critalarm:// location to the incident, topic or Home route (PushDeepLink.fromAppUri).
- Align self-host toggle button padding with cloud card using Spacing.s5.
