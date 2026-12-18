# Crit Alarm Widgetbook

The alarm screen widgets in isolation. Pick a use case on the left, then
change the device, the text size, light or dark, and the language on the
right. Every alarm use case reads the same made-up incident from the knobs
panel, so the ringing screen, the acknowledged screen and the message views
show one alarm.

## Run it

From the repo root:

| What | Command |
|---|---|
| In Chrome | `make widgetbook` |
| As a Mac app | `make widgetbook-macos` |
| Static web build in `widgetbook/build/web` | `make widgetbook-build` |
| Analyze this package | `make widgetbook-analyze` |
| Pick up a new use case | `make widgetbook-gen` |

`lib/main.directories.g.dart` is generated and git-ignored. Every target above
runs `make widgetbook-gen` first.

## Contact sheets

`tool/capture_widgetbook.dart` draws a use case off the device, for every alarm
look, light and dark, at text 1, 1.3 and 2, on each device, and saves one PNG
contact sheet per device in `build/widgetbook_shots`. Run `make widgetbook-gen`
once, then from `widgetbook/`:

```
fvm flutter test tool/capture_widgetbook.dart
```

Pick the use case with `--dart-define=USE_CASE=<path>`, the `path=` in a
Widgetbook URL. `--dart-define=PLAN=bottom-bars` draws both bottom bars and
adds a setup test, a long message and the longest languages.
`--dart-define=PLAN=presets` draws one cell per report preset named in
`PRESETS`, for putting a layout beside its web prototype. The other
defines are listed at the top of the file. A cell with a layout error gets a
red frame and fails the run.

## Known issue: the web build

`make widgetbook` and `make widgetbook-build` fail today with:

```
foldable_ext/lib/src/division_emulator.dart:266:23:
Error: The type 'DisplayFeatureState' is not exhaustively matched by the switch cases since it doesn't match 'DisplayFeatureState.postureFlipped'.
```

The web `dart:ui` has a fourth fold state, `postureFlipped`, that the native
one does not, and the pinned `foldable_ext` switch lists three. The app's own
web build fails with the same error. The fix belongs in `foldable_ext`, followed
by a new pinned ref in the app's `pubspec.yaml`. Until then, to try the web
build, point `foldable_ext` at a patched copy in a git-ignored
`widgetbook/pubspec_overrides.yaml`. `make widgetbook-macos` is not affected.

## What is in it

| Folder in the side panel | Use cases | Source |
|---|---|---|
| Alarm / today | Ringing, Acknowledged | `lib/use_cases/alarm_screens.dart` |
| Alarm / messages | Topic screen row, Message card | `lib/use_cases/message_views.dart` |
| Alarm / next | Bottom bar A and B, thirteen ported layouts, Layout slot | `lib/use_cases/next_alarm_layouts.dart` |

Addons: viewport (iPhone, iPad, Android, Mac, a phone on its side, a flip
phone's cover screen), text scale 1 to 3, light and dark theme, every
shipped language, inspector. The Ringing use case has a knob for the bottom
bar.

## The new layouts and the bottom bars

`Alarm / next` holds, drawn on the real alarm canvas with the real fixture:

- Bottom bar A: Split row, soft edge, on today's ringing screen
- Bottom bar B: Icon, I'm up, icon, on today's ringing screen
- Big mouth, High water, Height chart, Comic page, Build your own,
  Sandwich board, All arms, Sunny side up, Unplugged, Fuse, Unzip, Comet,
  Spin cycle: ported layouts from
  `lib/features/incidents/presentation/alarm_layouts/`
- Layout slot: a placeholder, one per layout not yet ported

Each ported layout has a "Report (proposed field)" knob. The contract has no
report yet, so its presets (`lib/fixtures/alarm_report_fixture.dart`) fill
the fields a layout shows beyond the title, topic, message and ring time.
The "knobs" preset uses only the incident knobs. Unzip also has a "Coat
open" knob, so a still can show the coat open as dragging Crit down does.

The two bars are the arms of an A/B test, and both go on every alarm screen.
Remote Config picks one per user. The steps to swap the layout placeholder
for a ported widget are at the top of `lib/use_cases/next_alarm_layouts.dart`.

## How it differs from the app

- It runs none of the app's composition root. `lib/fakes.dart` registers the
  few services the screens read while they build. The buttons call nothing.
- The app's fonts are declared again in `pubspec.yaml`, because a path
  dependency registers its fonts under a package prefix the app never asks
  for. A font added to the app's `pubspec.yaml` needs a line here too.
- Translations load from `packages/critalarm/assets/translations`. The
  language addon calls easy_localization's `setLocale`, since `.tr()` reads
  one global language.
- The Widgetbook generator's telemetry builder is off in `build.yaml`.

## Rules

The app's `AGENTS.md` applies here. Use cases may hold made-up text without
`LocaleKeys`, since nothing here ships. No test files: the app tests no
widgets, and this package is for looking at them.
