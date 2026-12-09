# Sending a Crit Alarm in-app message

Crit Alarm draws every Firebase In-App Messaging campaign with its own widgets, through the `fiam_custom_display` package from pub.dev. You create, test and publish campaigns in the Firebase console, in the project Crit Alarm (`crit-alarm`).

## How the app draws campaigns

Firebase's own layouts never show. The app draws every campaign using Crit's design system, so campaigns read the same in light and dark themes and ignore all background, text, and button colours from the console.

Each console layout draws like this:

- Card or Modal draws a dialog card with the campaign image on top, filling the card width, or Crit's face with no image.
- Top banner draws a dark card at the top of the screen.
- Image only draws the image with a close cross.

Title, body text, and button text show as typed in the console. Only one message shows at a time. A second campaign that arrives while one is open reports a display error to Firebase and does not show. A campaign the app cannot draw reports a display error and closes.

## When campaigns can show

A campaign is fetched and shown only when all of these hold:

- The build is a Google Play or App Store release build that may send analytics. Debug, profile, internal "desk"/lab builds, other stores, and the web build never fetch or show campaigns.
- The user has analytics switched on in Crit's privacy settings. When analytics is off, Firebase does not fetch campaigns.
- No alarm is ringing, and none of these screens are on top: onboarding (so never on a first launch), the paywall, the alarm and test-ring screens, the lock screen, and the loudness screen. While one of those is active, the app holds the campaign until later.

## Custom data

Add these key/value pairs in the console under Additional options > Custom data.

| Key | Values | Effect |
| --- | --- | --- |
| `layout` | `sheet` | Draws a Card or Modal campaign as a bottom sheet instead of a dialog. |
| `layout` | `survey` | Draws a Card or Modal campaign as a one-question survey, with the campaign title as the question. |
| `layout` | `whats_new` | Draws a What's new card; pair with `version`. |
| `version` | Version string, such as `1.2.0` | Shows the version above the title when `layout` is `whats_new`. |
| `options` | Comma-separated answer IDs, such as `ci,servers,scripts,other` | Sets the answer IDs for a survey. |
| `option_<id>` | Label text, such as `option_ci: CI` | Sets the words shown for an answer ID, or uses the ID itself if missing. |
| `thanks` | Reply text | Shows this reply after the user answers a survey. |
| `question_id` | Question name | Names the question in analytics. Each answer logs `iam_survey_answered` with `question_id` and `option` when the user has analytics on. |
| `art` | `languages`, `cloud`, `watching`, `december`, `terminal`, `document` | Draws a picture built into the app instead of the image URL. Unknown names fall back to the image URL or Crit's face. A new art name needs an app release before campaigns can use it. |
| `headline`, `cue` | Text | Words drawn into the `december` picture. |

## Worked examples

Survey custom data:

```text
layout: survey
question_id: alert_source
options: ci,servers,scripts,other
option_ci: CI
option_servers: Servers
option_scripts: Scripts
option_other: Something else
thanks: Got it, thanks.
```

What's new card custom data:

```text
layout: whats_new
version: 1.2.0
art: cloud
```

## Creating and publishing a campaign

Crit has an Android app and an iOS app. Each campaign targets one app, so make one campaign per platform or duplicate it.

1. Open the Firebase console and select project Crit Alarm (`crit-alarm`).
2. Go to Engage > Messaging > New campaign > In-App Messaging.
3. Under Style and content, pick a layout: Card, Modal, Image only, or Top banner.
4. Enter the title, body, image URL, button text, and button action (a URL or deep link), leaving colours at their defaults.
5. Under Target, pick the Android app or the iOS app.
6. Under Scheduling, set the start and end, trigger event (such as `on_foreground`, `app_launch`, or a custom analytics event), and frequency limit per device.
7. Optional: under Conversion events, pick the events that count as a conversion.
8. Under Additional options > Custom data, add any custom data key/value pairs from the table above.
9. Review the campaign.
10. Click Publish. Only you publish campaigns. Agents never do.

## Testing on a phone

Debug builds never fetch campaigns, so test on a store release build or a release install.

1. Switch analytics on in Crit's privacy settings on the phone.
2. Under Target in the console, pick the matching app (pick the iOS app to test on iPhone, or "Test on device" stays greyed out).
3. Under Style and content, click Test on device.
4. Enter the phone's Firebase installation ID (FID) and send the test. The app does not show the FID. An agent can read it from the phone's log.
5. Bring the app to the foreground (close it from the app switcher and open it again, or send it to the background and back) to trigger a fetch and `on_foreground`.
6. Close the test message and check the layout, text, that the image fills the card, and that custom data took effect.

iOS fetches campaigns about once every 24 hours because the SDK stores the last fetch time. A test sent right after a fetch may wait up to a day, except right after a new install (the first few fetches are allowed) or for a device in test mode. The FID can change on a fresh install, so check for a new ID if a test never arrives.
