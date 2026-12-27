.PHONY: screens site-paywalls gen regen l10n l10n-pseudo test test-changed run analyze format quality check-layers check-l10n check-access check-store-leaks check-play-leaks doctor hooks sync-contract run-release run-store build-store-apk build-store-appbundle run-quiet build-quiet-apk build-release-apk build-release-ios cold-start worktree-new worktree-list worktree-clean log devlog changelog-release release-ios release-ios-dry release-android release-android-dry release-both release-symbols screens-responsive widgetbook widgetbook-macos widgetbook-gen widgetbook-build widgetbook-analyze

# One-shot codegen: freezed, json_serializable, flutter_gen.
# Generated output is git-ignored, so run this after a clone and after pulls.
gen:
	fvm dart run build_runner build

# Codegen from scratch. Use this whenever .env changed.
#
# `make gen` is incremental, and build_runner decides what to redo from its own
# cache. On 2026-09-20 that cache went stale against .env: four new keys were
# filled in and envied still reported "no-op", leaving env.g.dart holding
# `<int>[]` for every one of them. That builds an app with no RevenueCat key and
# no Google client id, which fails at runtime with nothing naming the cause.
#
# env.g.dart is gitignored, so git status will not warn you either. After
# touching .env, run this, not `make gen`.
regen:
	fvm dart run build_runner clean
	fvm dart run build_runner build --delete-conflicting-outputs

# Regenerate type-safe locale keys from assets/translations, then the iOS and
# Android string files from the `native` group (tool/l10n_native.dart).
l10n:
	fvm dart run easy_localization:generate -S assets/translations -O lib/gen -o locale_keys.g.dart -f keys
	fvm dart run tool/l10n_native.dart

# Generate the opt-in debug pseudo-locale before a capture or asset test.
l10n-pseudo:
	fvm dart run tool/l10n_pseudo.dart

# Refresh docs/api.md and docs/ARCHITECTURE.md from critalarm-server.
sync-contract:
	./scripts/sync-contract.sh

# Full tests, release builds and worktree prep share a lock. HEAVY_LOCK=0 skips it.
HEAVY = sh tool/heavy_lock.sh $@

# Full suite: the orchestrator's, once per merge. -j caps parallel test
# processes so the suite does not starve a machine that runs other agents.
TEST_JOBS ?= 4
test:
	$(HEAVY) fvm flutter test -j $(TEST_JOBS)

# Implementers: only the tests that cover what this branch changed.
test-changed:
	@TEST_JOBS=$(TEST_JOBS) sh tool/test_changed.sh $(BASE)

# Marketing screenshots from the real widgets in MOCK mode: store and social
# sizes, light and dark, plus manifest.json. A tool, not a test: it never runs
# in `make test` or CI. Output goes outside this repo, by default into the
# content pipeline checkout next to the main checkout of this repo (found from
# the shared .git, so it works from a worktree too). Override with
# SCREENS_OUT=/abs/path, render a subset with
# SCREENS_ONLY=alarm.ringing,home.calm, and only some sizes with
# SCREENS_DEVICES=social916. TZ is pinned so every clock on a screen reads in
# the same zone.
#
# `make screens STORIES=1` draws the alarm stories and nothing else: the
# ringing and the answered alarm screen for each story in the tool, at the
# social size, light and dark, as alarm.ringing.<slug>.png and
# alarm.acked.<slug>.png. It writes stories.json and leaves manifest.json and
# every other shot as they are. SCREENS_ONLY narrows it to some of them.
SCREENS_OUT ?= $(abspath $(dir $(shell git rev-parse --path-format=absolute --git-common-dir))../critalarm-content-pipeline/ui-snapshots)
screens:
	@mkdir -p "$(SCREENS_OUT)"
	TZ=UTC SCREENS_OUT="$(abspath $(SCREENS_OUT))" \
	SCREENS_ONLY="$(SCREENS_ONLY)" \
	SCREENS_DEVICES="$(SCREENS_DEVICES)" \
	SCREENS_STORIES="$(STORIES)" \
	GIT_SHA="$$(git rev-parse --short HEAD)" \
	GIT_DIRTY="$$(test -z "$$(git status --porcelain -- lib assets pubspec.yaml)" && echo false || echo true)" \
	fvm flutter test tool/capture_marketing_screens.dart --reporter=compact

# Every screen at tablet, foldable and desktop sizes, light and dark, plus a
# contact sheet (index.html) and errors.json. A tool, not a test. Narrow it
# with SIZES=ipad-11-landscape,desktop-1440 SCREENS=04_home_face,10_settings
# THEMES=light and pick the folder with OUT=/abs/path. The default folder and
# the size and screen ids are in the header of
# tool/capture_responsive_matrix.dart.
screens-responsive:
	TZ=UTC SIZES="$(SIZES)" SCREENS="$(SCREENS)" THEMES="$(THEMES)" \
	OUT="$(if $(OUT),$(abspath $(OUT)),)" \
	fvm flutter test tool/capture_responsive_matrix.dart --reporter=compact

# Fill ios/Flutter/Google.xcconfig from .env. Google Sign-In on iOS needs the
# reversed client id registered as a URL scheme in the bundle, and Xcode reads
# it from there. Every target that can build iOS depends on this, because a
# missing value builds an app whose sign-in fails silently.
google-xcconfig:
	./scripts/gen-google-xcconfig.sh

# --- Store flavors -------------------------------------------------------------
# Every Android build names its store: a Gradle flavor (android/app/build.gradle.kts)
# and the same name as --dart-define=STORE, which lib/app/di.dart reads into
# StoreKind. play is the Google Play app as it has always been. galaxy and huawei
# are app.critalarm.galaxy and app.critalarm.huawei. Pick one with STORE=<name>.
STORE ?= play
ANDROID_STORE_ARGS = --flavor $(STORE) --dart-define=STORE=$(STORE)

# `flutter run` serves iPhones too, and the iOS project has no flavors: an
# iPhone build gets no --flavor and its StoreKind is apple. So the run targets
# add the flavor only for an Android device: the DEVICE adb knows, or, with no
# DEVICE, whenever adb sees a phone. With an iPhone and an Android phone both
# attached, pass DEVICE. STORE=apple forces the iPhone form.
ADB ?= $(shell command -v adb 2>/dev/null || echo $(HOME)/Library/Android/sdk/platform-tools/adb)
run_on_android = $(if $(filter apple,$(STORE)),,$(shell \
	if [ -n "$(DEVICE)" ]; then \
	  [ "$$($(ADB) -s '$(DEVICE)' get-state 2>/dev/null)" = device ] && echo yes; \
	else \
	  $(ADB) devices 2>/dev/null | awk 'NR > 1 && $$2 == "device" { found = 1 } END { if (found) print "yes" }'; \
	fi))
RUN_STORE_ARGS = $(if $(run_on_android),$(ANDROID_STORE_ARGS),)

run: google-xcconfig
	fvm flutter run $(RUN_STORE_ARGS) $(if $(DEVICE),-d $(DEVICE),)

analyze:
	fvm flutter analyze

format:
	fvm dart format .

# Format, analyze, the access check and the Play leak check in one go. Run
# before every commit.
quality: format analyze check-access check-play-leaks

# tool/store_leak_check.sh on the store builds already under build/: each
# store's release apk and app bundle that exists. A release apk is read with
# its variant's R8 map when that map is not older than the apk. It builds
# nothing, so a store with no build yet is skipped with a line saying so.
# Narrow it with LEAK_STORES="galaxy huawei".
LEAK_STORES ?= play galaxy huawei
check-store-leaks:
	@status=0; \
	for store in $(LEAK_STORES); do \
	  apk=build/app/outputs/flutter-apk/app-$$store-release.apk; \
	  aab=build/app/outputs/bundle/$${store}Release/app-$$store-release.aab; \
	  map=build/app/outputs/mapping/$${store}Release/mapping.txt; \
	  found=0; \
	  if [ -f "$$apk" ]; then \
	    found=1; \
	    if [ -f "$$map" ] && [ ! "$$map" -ot "$$apk" ]; then \
	      sh tool/store_leak_check.sh "$$apk" "$$store" "$$map" || status=1; \
	    else \
	      sh tool/store_leak_check.sh "$$apk" "$$store" || status=1; \
	    fi; \
	  fi; \
	  if [ -f "$$aab" ]; then found=1; sh tool/store_leak_check.sh "$$aab" "$$store" || status=1; fi; \
	  [ "$$found" -eq 1 ] || echo "store-leak-check: no $$store release build under build/, skipped. make build-store-apk STORE=$$store builds one."; \
	done; \
	exit $$status

# The Play build only, which is what make quality runs.
check-play-leaks:
	@$(MAKE) --no-print-directory check-store-leaks LEAK_STORES=play

# Enforce clean-architecture dependency direction.
check-layers:
	sh tool/check_layers.sh

# Fail on an English string literal passed straight to Text, TextSpan or an
# AppButton label. Mark text that must stay with `// l10n-ok: <reason>`.
check-l10n:
	sh tool/check_l10n.sh
	fvm dart run tool/l10n_parity.dart
	fvm dart run tool/l10n_native.dart --check

# Fail on plan access decided anywhere but lib/core/access/: a raw read of
# the tier, the store, the packs or a developer switch outside the allow
# list at the top of the script.
check-access:
	sh tool/check_access.sh

# Install the repo git hooks (pre-commit: format + analyze).
hooks:
	git config core.hooksPath tool/git-hooks
	chmod +x tool/git-hooks/*
	@echo "Git hooks installed (core.hooksPath -> tool/git-hooks)."

# Verifies toolchain, regenerates codegen, analyzes and checks layering and localization.
doctor:
	@test "$$(fvm flutter --version | head -1 | awk '{print $$2}')" = "$$(grep -o '[0-9][0-9.]*' .fvmrc)" \
		|| { echo "FVM version mismatch with .fvmrc"; exit 1; }
	fvm dart run build_runner build
	fvm flutter analyze
	sh tool/check_layers.sh
	sh tool/check_l10n.sh
	sh tool/check_access.sh

# Release build for UI work on a device. SKIP_PAYWALL leaves RevenueCat out:
# every paywall draws price book prices and a purchase is made up, nothing is
# charged and nothing unlocks. Developer options are in. To buy for real, use
# run-store.
# Pass a device with DEVICE=<id>, e.g. make run-release DEVICE=R5CXB30NDRV
run-release: google-xcconfig
	$(HEAVY) fvm flutter run --release --dart-define=SKIP_PAYWALL=true $(RUN_STORE_ARGS) $(if $(DEVICE),-d $(DEVICE),)

# Release build that sells through the real store, as a store build does:
# RevenueCat with the keys in .env, the store's own prices, a real purchase
# and restore. For a test purchase with an App Store sandbox account or a Play
# licence tester. No Developer options and no layout pickers. Not obfuscated
# and sends no symbols, so it never goes to a store: the release scripts do.
# NO_TELEMETRY keeps analytics and crash reports off, as in every build made
# here (lib/core/telemetry/telemetry_build_rule.dart). The release scripts
# never pass it.
# Pass a device with DEVICE=<id>, e.g. make run-store DEVICE=R5CXB30NDRV
NO_TELEMETRY_ARGS = --dart-define=NO_TELEMETRY=true
run-store: google-xcconfig
	$(HEAVY) fvm flutter run --release $(NO_TELEMETRY_ARGS) $(RUN_STORE_ARGS) $(if $(DEVICE),-d $(DEVICE),)

# Same, as an installable APK, for STORE=play (the default), galaxy or huawei.
# Lands in build/app/outputs/flutter-apk/app-<store>-release.apk.
# A desk build: no analytics, never uploaded. It deletes the release stamp,
# so release-android.sh --upload-only refuses until a real release build.
RELEASE_ANDROID_STAMP = build/release-android.stamp
STORE_BUILD = $(HEAVY) sh -c 'rm -f "$(RELEASE_ANDROID_STAMP)" && exec "$$@"' _ fvm flutter build
build-store-apk:
	$(STORE_BUILD) apk --release $(NO_TELEMETRY_ARGS) $(ANDROID_STORE_ARGS)

# Same, as an app bundle: build/app/outputs/bundle/<store>Release/app-<store>-release.aab.
# Not obfuscated and sends no symbols, so it is for checking a build, never for
# a store upload. The Play upload is scripts/release-android.sh. Only the play
# bundle carries the Play sound pack.
build-store-appbundle:
	$(STORE_BUILD) appbundle --release $(NO_TELEMETRY_ARGS) $(ANDROID_STORE_ARGS)

# Release build that rings quietly: no volume override, and a ring that stops
# itself after a few seconds. For testing an alarm at a desk in daylight.
# Pass a device with DEVICE=<id>, e.g. make run-quiet DEVICE=R5CXB30NDRV
run-quiet: google-xcconfig
	$(HEAVY) fvm flutter run --release --dart-define=SKIP_PAYWALL=true --dart-define=QUIET_ALARM=true $(RUN_STORE_ARGS) $(if $(DEVICE),-d $(DEVICE),)

# Same, as an installable artifact.
build-quiet-apk:
	$(HEAVY) fvm flutter build apk --release --dart-define=SKIP_PAYWALL=true --dart-define=QUIET_ALARM=true $(ANDROID_STORE_ARGS)

# Cloud paywall layouts and benefit previews as frames, for marketing media
# (the site uses only cloud-proof.webp from them). Ids,
# env and output are in the header of tool/capture_site_paywalls.dart; then
# `sh tool/site_paywalls_to_web.sh <out-dir>` makes the web assets.
site-paywalls:
	sh tool/capture_site_paywalls.sh

# Never passes --yes-wipe. Fresh runs require an explicit script invocation.
cold-start:
	sh tool/cold_start.sh --apk "$(APK)" $(if $(SERIAL),--serial "$(SERIAL)",) $(if $(RUNS),--runs "$(RUNS)",) $(if $(MODE),--mode "$(MODE)",) $(if $(LABEL),--label "$(LABEL)",)

# Same flag, for an installable artifact instead of an attached run. Buys
# nothing: build-store-apk is the one that sells.
build-release-apk:
	$(HEAVY) fvm flutter build apk --release --dart-define=SKIP_PAYWALL=true $(ANDROID_STORE_ARGS)

build-release-ios: google-xcconfig
	$(HEAVY) fvm flutter build ios --release --dart-define=SKIP_PAYWALL=true

# --- macOS --------------------------------------------------------------------
# The Mac app: the same Dart code in a sandboxed macOS target, bundle id
# app.critalarm and team N358LNAWS2 like the iPhone. It runs every screen that
# needs no push and no ringer. Push, the ringer, purchases and widgets are not
# on the Mac yet. Pass extra flutter flags with ARGS, e.g.
# make run-macos ARGS=--dart-define=MOCK=true
#
# Sign in with Apple and keychain-access-groups need a macOS provisioning
# profile for app.critalarm. A Mac without one builds with SIGN=local: the
# Apple Development certificate, no profile, and the same entitlements minus
# those two (macos/Runner/DebugProfileLocal.entitlements and ReleaseLocal.entitlements). Native Apple and Google
# sign-in do not work in that build.
.PHONY: google-xcconfig-macos run-macos build-macos

# Both variables are read by the Runner target alone, so the plugin packages
# keep their own signing.
MACOS_SIGNING = $(if $(filter local,$(SIGN)),FLUTTER_XCODE_CRIT_SIGN_STYLE=Manual FLUTTER_XCODE_CRIT_ENTITLEMENTS_SUFFIX=Local,)

# Fill macos/Flutter/Google.xcconfig from .env, for Google Sign-In on macOS.
google-xcconfig-macos:
	./macos/gen-google-xcconfig.sh

# Debug run on this Mac.
run-macos: google-xcconfig-macos
	$(MACOS_SIGNING) fvm flutter run -d macos $(ARGS)

# Sandboxed release app at build/macos/Build/Products/Release/Crit Alarm.app.
# Check what it was signed with:
#   codesign -d --entitlements - "build/macos/Build/Products/Release/Crit Alarm.app"
build-macos: google-xcconfig-macos
	$(MACOS_SIGNING) $(HEAVY) fvm flutter build macos --release $(ARGS)

# --- Widgetbook ----------------------------------------------------------------
# The alarm screen widgets in isolation, across devices, text sizes, light and
# dark, and every shipped language. Its own app in widgetbook/, which depends
# on this one by path. See widgetbook/README.md.

# pub get and codegen for widgetbook/. The use case list is generated.
widgetbook-gen:
	cd widgetbook && fvm flutter pub get && fvm dart run build_runner build --delete-conflicting-outputs

# Run it in Chrome.
widgetbook: widgetbook-gen
	cd widgetbook && fvm flutter run -d chrome $(ARGS)

# Run it as a Mac app.
widgetbook-macos: widgetbook-gen
	cd widgetbook && fvm flutter run -d macos $(ARGS)

# Static web build at widgetbook/build/web.
widgetbook-build: widgetbook-gen
	cd widgetbook && fvm flutter build web $(ARGS)

widgetbook-analyze: widgetbook-gen
	cd widgetbook && fvm flutter analyze

# --- Store upload -------------------------------------------------------------
# One command from a clean main to a build sitting in App Store Connect.
# Auth is an App Store Connect API key, so there is no password and no two
# factor prompt. Run `./scripts/release-ios.sh --help` for the one time setup.
#
# Both release scripts build with --obfuscate, keep the build's symbol files
# under symbols/<version>/ and send them to Crashlytics before the store
# upload. --bump commits the new build number, and a finished upload tags it.
# scripts/release-lib.sh holds the shared steps.

release-ios:
	$(HEAVY) ./scripts/release-ios.sh --bump

# Build and validate against App Store Connect without uploading. Catches a
# duplicate build number or a bad entitlement in a minute instead of ten.
release-ios-dry:
	$(HEAVY) ./scripts/release-ios.sh --dry-run

# Push to Play internal testing. Live in minutes, no review, 100 testers.
# Pass a different track through the script for closed or open testing.
release-android:
	$(HEAVY) ./scripts/release-android.sh --bump

# Build and walk the whole Play upload without committing the edit. An
# uncommitted edit changes nothing, so this is safe to run any time.
release-android-dry:
	$(HEAVY) ./scripts/release-android.sh --dry-run

# Send the symbols of the builds under build/ to Crashlytics and nothing to a
# store. For a build that was handed out some other way, or after --skip-symbols.
release-symbols:
	./scripts/release-ios.sh --symbols-only
	./scripts/release-android.sh --symbols-only

# Both stores on one new build number. The iOS step runs the gates, then
# bumps and commits the build number in pubspec, so the Android step builds the
# same number. The two builds run one after the other, because Xcode and Gradle
# at the same time fight over the machine. The two uploads run side by side,
# and the target fails if either one does.
release-both:
	$(HEAVY) sh -c './scripts/release-ios.sh --build-only --bump && \
	  ./scripts/release-android.sh --build-only --skip-gates'
	./scripts/release-ios.sh --upload-only & ios=$$!; \
	./scripts/release-android.sh --upload-only & android=$$!; \
	wait $$ios; ios_status=$$?; \
	wait $$android; android_status=$$?; \
	[ $$ios_status -eq 0 ] && [ $$android_status -eq 0 ]

# --- Changelogs -------------------------------------------------------------
# cider writes both files. Rules: AGENTS.md, Changelogs.

# make log TYPE=fixed MSG="Android onboarding no longer says your phone needs iOS 26."
log:
	@sh tool/changelog.sh log "$(TYPE)" "$(MSG)"

# make devlog TYPE=changed MSG="AppKeyValueRow stacks label and value when they do not fit."
devlog:
	@sh tool/changelog.sh devlog "$(TYPE)" "$(MSG)"

# Move Unreleased under pubspec's version in both files. Run after the version bump.
changelog-release:
	@sh tool/changelog.sh release

# --- Worktrees ---------------------------------------------------------------
# One folder per branch under worktrees/. See worktrees/README.md for the flow.

# make worktree-new NAME=search-overlay [BRANCH=task/existing] [BASE=main]
worktree-new:
	@sh tool/worktree_new.sh "$(NAME)" "$(BRANCH)" "$(BASE)"

# Every worktree, its branch, and whether it still holds work.
worktree-list:
	@sh tool/worktree_status.sh

# Remove the worktrees that are clean and already merged into main.
worktree-clean:
	@sh tool/worktree_clean.sh
