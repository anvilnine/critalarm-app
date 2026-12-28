# Changelog
User-facing changes to the Crit Alarm app. Versions match `version:` in `pubspec.yaml`. Entries are added with cider (`make log`), one line each. Rules: `AGENTS.md`, Changelogs. Changes only developers notice go in `dev-notes/CHANGELOG.md`.

## Unreleased
### Changed
- When a Google Play restore finds no purchase, you can see which accounts to check.

## 1.2.0+22 - 2026-12-25
### Changed
- On tablets and unfolded phones, an alarm in History opens the same topic page as on a phone, with the alarm on top.

### Fixed
- On tablets and unfolded phones, the test ring, Messages and Tokens pages no longer show the page behind them.
- Going back from a card in Personalize or on a topic closes in one smooth move.
- Setup, Topics and the bottom edge of the screen fit unfolded phones and small tablets.
- On iPhone, the Pro page no longer shows a buy button while the App Store is not selling Pro.

## 1.2.0+21 - 2026-12-25
### Added
- The sound page has two random choices: any sound, or only the sounds you liked with the new heart on each sound. Random from your liked sounds needs Pro.
- Cloud Yearly shows its free trial, and what it costs afterwards, when your store account can take it.
- Account and plan has a Run your own server row that opens the self-host guide.

### Changed
- Setup, your first alarm, Home, Settings and the guides say the same things in fewer words.
- When the app offers Cloud, it opens the plans at once, with Remind me later under the button.

### Fixed
- The emergency alarm sounds loop with no gap of silence, when an alarm rings and when you play one on the sound page. On Android the sound page loops every sound the way the alarm rings it.
- Keep Cloud on a plan that is ending now opens your store's subscription page so you can switch renewal back on, instead of saying Cloud is already on.
- On short, wide phones the switch that lets a topic ring is in view when you make a topic, instead of behind the button.
- The upgrade sheet on a folded iPhone Duo no longer runs under the side strip.

## 1.2.0+20 - 2026-12-23
### Added
- Will it wake me now says when the app runs in a work profile, and that alarms still ring there.

### Changed
- The ringing alarm has new buttons: I'm up is larger, and Silence and Read message sit beside it or under it in one row, so the message has more room above them.
- Home refreshes faster when you follow several topics.

### Fixed
- When you connect to a self-hosted server with an admin token, the app checks it against your server instead of failing on your phone.

## 1.1.1+19 - 2026-11-26
### Fixed
- When all messages in a topic are older than the free plan window, the app now blurs them and shows a button to see them on Cloud instead of saying there are no messages yet.

## 1.1.0+18 - 2026-11-18
### Added
- Tap Crit's face on Topics, a topic, History and empty screens and he reacts: a boop, a giggle, a wink and more. Tap fast and he gets dizzy.
- A Ways to sign in page under Account and plan lists every way you sign in, lets you add Apple or Google (a second Google account too) and remove any but the last.

### Changed
- Endless climb is the default alarm sound and the first one in the sound list.
- A sound preview in the sound list plays on a loop until you tap it again, pick another sound or leave the list.
- The new topic form lifts up into place while the screen before it sinks back, instead of opening on top of it.
- The yellow pill on the tab bar now slides to the tab you pick, and the current tab's name is bolder.
- The colour cards on a topic and on Personalize now sit at a clear, even lean, each one turned the other way from the card above it.
- Settings is easier to scan. Your plan and account sit in a card on top, and the rest is grouped under clear titles: Alarms, App, Server and data, Help. The ring switches and Priorities moved to Ringing, Feature Guides to Help and feedback, and Sign out and Delete account to Account and plan.
- Signing in with another account on a phone that is on someone's account now offers to leave it and sign in, instead of an error with no way out. Its topics stop sounding on this phone and stay on that account.

### Fixed
- After reinstalling on iPhone, you are signed in again on your own with no prompt when your session is still good. When it is not, the account card says which account the phone is on, with one button to finish signing in.

### Removed
- Pulsing klaxon, Tone ladder and Pager beep are gone. Anything set to one of them now rings Endless climb.

## 1.1.0+17 - 2026-11-11
### Added
- Crit Alarm now speaks 15 languages: English, Czech, German, Spanish, French, Italian, Dutch, Polish, Brazilian Portuguese, Turkish, Ukrainian, Japanese, Korean, Simplified Chinese and Traditional Chinese. Pick a language in Settings under Language, or keep System default to follow your phone. The alarm screen, notifications and widgets switch too.
- All translations were made with AI. The Language screen and About have a link to tell us about a mistake.
- A topic that rings can also flash the camera light and vibrate hard. Turn either on from the topic page. On iPhone the flash runs while the alarm screen is open.

### Changed
- Dates and times follow the format of the language you use.
- When the server refuses something, the app explains it in its own words in your language.
- Topics, History and a topic's messages open with the alarms and messages already on your phone, then update from the server.
- A connect link only connects to a server you host yourself.
- Tablets, foldables and the web app on a wide screen get layouts of their own. A wide window keeps every screen in a centred frame, a half-open foldable keeps everything you read or tap off the fold, and a small cover screen gets a compact tab bar.
- The ringing alarm fits every screen size, and I'm up is always on screen without scrolling, at large text too. On a wide screen the face sits beside the message and the answers sit right under it.
- On a tablet on its side, a wide window or a foldable held open like a book, Topics, History and Settings show the list on one side and the topic, alarm or page you pick on the other, opening on the first one.
- On a tablet or a wide window, setup, New topic and the plans page keep their words and button in one centred column. On a half-open foldable the face sits on one side of the fold and the form or offer on the other.
- On iPhone Duo, the tabs sit in the strip down the side of the screen, open or closed, flat or half folded, and the page uses the rest of the screen.
- Times on the alarm screen follow your phone's 12 or 24 hour clock.
- On an iPad, an Android tablet, the Mac and the web app, the app names that device instead of saying phone, in every language.
- On an iPad, the app says a critical alert comes through silent mode as a notification, since the iPad does not show the full-screen alarm. The Mac and the web app keep saying your phone rings.
- The tab bar sits lower, just above the home indicator, the way iPhone apps place theirs. Lists reach further down the screen.
- The Crit face and its card no longer overlap on Topics, a topic and History. On a phone the tab name shows only in the tab bar, and the screen moves up into the space the title left. History shows its filter button once there are enough alarms to filter. The cards on a topic and on Personalize sit a little off square, like cards in a wallet. Settings keeps a gap above its first card.

### Fixed
- After you restore an iPhone from a backup or move to a new one, the account screen shows you signed out, so you can sign in again.
- Connecting to your own server checks the admin token first. A token the server does not accept is no longer saved, and the server you were connected to stays connected.
- Editing your server in Settings checks the server and the admin token before it saves. If the check fails, the sheet says why and the server you were connected to stays connected.
- Your Crit Alarm Cloud device credential is sent to Crit Alarm Cloud only. On another relay the phone registers as a new device.
- Signing in as a different account on the same phone no longer shows the alarm history of the account before it. Signing back in to the first account brings its history back.
- Settings and the Storage page show the choice you saved. Before, they always read Keep all and a new pick did not show, even though old alarms were deleted on the schedule you picked.
- In light mode, the setup screen you see after turning down a permission is now easy to read, with dark text on yellow and an Open Settings button that stands out.
- An alarm that rings during setup now shows its full screen background.
- Tapping an alarm notification while the alarm screen is open no longer restarts it.
- On iPhone Duo, screens, sheets, dialogs and the tab bar keep clear of the strip down the side of the screen.
- Signing out now stops with an error if the store cannot be logged out, so a purchase never moves to your next account.
- If Crit Alarm cannot read your plan for a moment, Pro and Cloud features stay as they were the last time it could, for as long as the app keeps running. After a restart they wait until the plan can be read again, and nothing asks you to buy in the meantime.
- When something goes wrong on your phone, the error no longer blames the server. Only a real server error does.
- On iPhone, an alarm that keeps ringing on its own now uses its topic's ring timers and Critical switch.
- On Android, after you tap I'm up, the phone still rings again when the desk timer runs out, also with no connection.
- On Android with no connection, the alarm screen has I'm up. It is sent when your server answers.
- The setup test only says it works when the alarm reached your phone and could be heard. A muted ring or a push that never arrived now says so.
- On Android, an alarm that rings on its own stops at the end of its ring time, also with no connection.
- Acknowledging the setup test also stops the test alarm of this phone.
- Started and Acknowledged on the alarm screen show your own time zone.
- The readiness line says battery optimization is on, which is what it checks, instead of battery saver.
- When a phone check could not run, the card shows the count as 2/? with an empty mark for that check, instead of a full score.

### Security
- On Android, once an alarm is answered or left on a locked phone, Crit Alarm asks for your unlock before it shows anything else. Reading the message from the ringing screen asks for it too.

## 1.0.0+15 - 2026-10-16
### Added
- Setup asks what you want to be woken for and fills in your first topic to match.
- After your first test alarm, setup shows what Hosted adds, or the Pro pack if you use Crit Alarm for your home, before it moves on to hooking up your tool. Close it at any time, and nothing rings falsely.
- Settings shows whether you have Pro, and has a See Pro button if you do not.
- Wake-up challenges are on the Pro page, and a locked challenge opens a page about challenges.

### Changed
- The app keeps your topic list on the phone. After you open it, Home's setup card is right from the first frame, and a topic already knows whether Critical delivery is on before the server answers.
- Every locked feature now opens the same full-screen plans page, for Hosted and for Pro. The small Pro sheet is gone.
- After you buy Hosted or Pro, the app plays a short thank-you before it takes you back.
- The Android back button during a Feature Guide now asks whether to leave it, with a switch to stop guides showing by themselves
- The paid plan is now called Cloud everywhere in the app.
- The server Crit Alarm runs is now called our server, so Cloud only ever means the paid plan.
- Search results look like the screen they come from: topics as face cards, past alarms as History rows, settings as Settings rows, and documentation on its own sheet with an arrow that shows it opens in your browser.

### Fixed
- With crash reporting on, errors inside the app are now reported, not only crashes of the phone's own code.
- Setup no longer says the test message rings this phone when the topic has Critical delivery off. It says the message lands on the phone.
- At the largest text sizes on a small phone, the alarm's message card stays above I'm up and Silence and scrolls when the message is long.
- An alarm sent without tags no longer shows a stray slash after the time.
- The walkthrough offer on Home scrolls at large text sizes on small phones, so Show me around and Not now are always on screen.
- A long topic name no longer gets cut off in the name field during setup at a large text size.
- The keyboard no longer opens over a Feature Guide on Search and on the new topic screen
- On small phones the plans sheet no longer drops what Cloud or Pro includes. The list scrolls above the button instead.
- Buying Pro when the payment still needs approval, such as Ask to Buy, now says the payment is pending and checks again, instead of saying the purchase failed.
- Search section titles sit above their results again, with the best section still nearest the search bar.

## 1.0.0+13 - 2026-10-10
### Added
- On Android phones that put background apps to sleep, setup offers to let Crit Alarm run in the background so pages are not late. You can skip it, and it stays in Settings under Health.
- The first topic you create shows what Critical delivery does before you choose, and offers a chip for the tool that will send to it.
- The connect step says what the push relay can see, taken from the server's own answer
- Setup ends with a ready curl line for your new topic and waits for your first message.
- Home shows a short setup checklist until your first message arrives.
- The Finish setting up list can be closed for good.
- VoiceOver and TalkBack start on I'm up and read the topic and ring time. On iPhone, a two-finger double tap acknowledges the alarm.
- You can stop the welcome animation. It also holds still when reduced motion is on.
- Setup works at the largest text sizes. The face shrinks first, and a step scrolls when it has to.
- After your first real alarm, Home shows what Free keeps and what Hosted adds. Close the card and it stays closed.
- On your own server, Settings says so: no limits, no charge.
- Settings opens with a Will it wake me? screen that lists what could stop an alarm, with a fix beside each. After your phone updates, Home offers a test alarm once.
- Settings has a Priorities page that says what priorities 1 to 5 do on this phone, with a button to hear the alarm sound in the app.
- Opening a connect link shows the server and asks before it connects.
- On Samsung, Xiaomi, Redmi, Poco, Oppo, Realme, OnePlus, Huawei and Honor phones, Will it wake me? has a Sleep settings row with short steps that stop the phone putting Crit Alarm to sleep.
- Home tells you when this phone missed an alarm, with what the phone recorded about it, and Will it wake me? lists it.
- Pro, a paid pack separate from Hosted: a weekly delivery check. Switch it on in Will it wake me? and the relay checks once a week that a push still reaches this phone. Home says so if two checks in a row are missed.
- Will it wake me? has a sheet where Pro can be bought once it is on sale, with Restore.
- Will it wake me? counts the weekly delivery check while it is switched on. Two missed checks or a refused push token show as Take a look, with one button to act on it.
- A missed alarm on Will it wake me? names the topic and time, offers a test, and can be closed there. Closing it clears it from Home.
- A permission you were never asked for can be allowed from Will it wake me? without opening system settings.
- On a phone that uses your own server, the Pro row and the Pro sheet say before you pay that the weekly check covers the push relay to the phone, and says nothing about your server.
- Setup shows where you are with three bars, and Back takes you one step back until your first topic is made
- Setup now shows your first topic landing on the Topics screen, then points at it once when setup ends.
- A new token is named in a sheet first, and its value and curl line are shown once when it is made.
- A topic's tokens have their own page with a New token button.
- Will it wake me shows the last eight weeks of tests and weekly checks as dots.

### Changed
- The paid plan is called Hosted everywhere in the app, including the paywall, Settings, history, notices and reminders.
- Setup no longer waits on the connection. Continue with Crit Alarm Cloud moves on at once and the connection finishes while you answer the permission steps
- The setup test alarm now comes from your server, so it tests the whole path.
- Setup says less on every screen and shows a different Crit face for each moment.
- Your first topic in setup is one screen: pick a tool, name it, decide on ringing through silent mode, create. The address and token show on the next steps, where you use them.
- Setup problems are a short title and one line, and the test of this phone only is a plain button.
- Hook up your tool shows your tool's own fields first when it has a form, in one tidy list.
- The Finish setting up list on Home is lighter and shorter, and the widgets card leads with Hosted when widgets need it.
- Ring me for real counts down 5 seconds before it sends, so there is time to lock the phone. Cancel stops it.
- The face on the acknowledged screen has its dark outline and features back.
- The Hosted sheet lists what the plan adds and what Free keeps.
- The permissions screen is called Permissions. It was called Health.
- Home says an alarm was missed in one place, the notice, with a button for what to do: Ring a test, or See the alarm. The big face no longer says All clear above it.
- Will it wake me? no longer asks for a look when an alarm rang and nobody answered.
- The sleep settings steps for Oppo, Realme and OnePlus are three steps, with the Realme and older OxygenOS routes as notes under them.
- The connect sheet keeps the server name whole at large text, shows the full address whenever the name alone does not say it all, says Replaces Crit Alarm Cloud when it does, and reads Close when the server refuses.
- A connect link refuses a server that reports a different address, path or scheme than the one shown, and a server address with invisible characters, a query or a fragment.
- Screen readers read the full server address in the connect sheet.
- Will it wake me? is a plain list now. What needs fixing sits in one card at the top, and each line says what the blocked setting costs you.
- Home no longer says All clear while a notice about missed alarms, missed checks or a phone update is showing.
- Home cards close with a plain x and share one look.
- The keyboard stays up while you scroll search results and goes away when you drag the list down.
- The welcome screen shows what the app does: a phone that rings until you tap I'm up, which alerts ring and which stay quiet, and one command from your own tools ringing your phone. Tap I'm up in the picture to stop it yourself.
- Pick a server draws the two ways an alert reaches your phone, through Crit Alarm Cloud or through your own server, and lights the one you pick.
- The welcome screen is now three pages. Swipe between them or tap Next, and the last page starts setup. The curl that rings a phone is the third page, so the separate screen for it is gone.
- The Topics screen has a new look: one card answers whether your alarms will wake you, and your topics sit below it in one list.
- History opens on a week at a glance: a small face over a card with your alarms per day and the longest one you answered, and each alarm shows a tick when answered or a red mark when nobody answered
- Settings opens with a dark card that shows how many of your phone's checks pass, names the one that needs a fix, and has a Fix this button. Rows show what they are set to, and the plan sits on its own card.
- Critical delivery moved to the top of a topic, onto a dark card next to Crit. It still starts off, and the card says On or Off in big letters.
- On Android, Crit Alarm is in no phone backup and no phone to phone transfer. A new or reset phone starts with setup, with nothing carried over from the old one.
- Locked options on a topic's page and the weekly check show what they are first, and the plan page opens only when you try to use one
- Personalize is a stack of colour cards, and Look, Sound, Wake-up challenge, Widgets and App icon each open into their own page.
- The Look page shows your alarm looks as a deck of phones, you can swipe to try any, and you pay only when you choose to use one.
- The sound picker has a new look with the wave of the sound that rings, and the sounds are listed on a white page.
- Wake-up challenges are a shelf of tiles you can try, and you pay only when you choose to keep one.
- The Widgets page shows the three home screen widgets, and how to add one is open to everyone.
- On Personalize, the Wake-up challenge card says default until you pick a challenge, then shows a small picture of it.
- The weekly delivery check row shows a See Hosted button in place of a switch when Hosted is not held. Only that button opens the paywall.
- Add your photo on the Look page is now a try open to everyone: pick, crop and colour a photo to see it as your alarm. It stays in memory for that visit and nothing is saved until you press Use this look.
- Personalize pages use fewer words: the Look, Wake-up challenge and Widgets pages lose lines the pictures already say, and a few labels are shorter.
- A topic's look and wake-up challenge can be changed on the same pages Personalize uses.
- The first welcome page is a big Welcome to Crit Alarm that shakes its last word and shouts.
- Will it wake me answers Yes, Maybe or No, shows where an alarm would stop, and lists what to fix.
- A topic's look, sound, wake-up challenge and tokens are four colour cards that open their own pages.
- The welcome now has three pages: the word page, the curl that rings your phone, and the home screen widgets. The background shapes move with your swipe.
- A topic's messages page shows how many messages there are with the last seven days as bars, and lists them by day. A message that rang has a red mark and says how long it rang and how it ended.

### Fixed
- Crit Alarm now connects by itself once the phone is back online, as the offline card on the connect step always said
- The welcome screen is ready to tap the moment it opens, with its words and Get started button in place while the animation plays.
- The reminders sheet no longer opens right after setup, and the walkthrough offer comes first.
- The Connected note in setup no longer sits on top of the permission step dots.
- Hook up your tool no longer says it is waiting for a message when no token could be made.
- The Finish setting up list no longer finishes behind an alarm screen: its last tick and the celebration wait until you are looking at Home.
- A first message sent from a topic page before going back to Home now ticks the list, and so does one on a fourth or later topic.
- The acknowledged screen no longer breaks its title in the middle of a word, draws its hint over the details, or turns dark and muddy after At my desk.
- The Android app no longer closes the moment you open it.
- The critical topics count card on the new topic screen wraps cleanly at large text sizes, and no longer shows before you own a critical topic.
- The message on a ringing alarm no longer sits behind the buttons on a small phone or at a large text size. The face shrinks to make room, and the message scrolls clear of the buttons when it is long.
- Setup steps at large text sizes no longer print their buttons and the app name over the text behind them.
- A list scrolled under the Topics, Settings or New topic title blurs more as it goes under, so it no longer runs sharp through the title.
- At large text sizes, Home and Will it wake me? keep the first action in view and the title no longer draws over the list.
- The Android back button closes search instead of leaving the app.
- The Topics card says when your last alarm rang instead of no alarm yet. Topic messages show newest first. Settings shows Crit Alarm Cloud in full.
- A long topic name and message title now show in full, dates read the same on every screen, Settings rows line up and stay clear of the title when scrolled, faces keep their dark outline on orange and red, and Delete topic and the Critical delivery switch are easier to see.
- The sound picker shows an own sound as locked when Pro is not held, with the mark on the sound that rings
- The App icon screen no longer hits a layout error on the first visit with reduce motion on
- An iPhone set up from a backup of another iPhone registers as a new device. It used to keep talking to the server as the old phone.
- Personalize: a one word value no longer breaks in the middle at the largest text size, and the cards are no longer cut while a page opens or closes.
- The Look page keeps its action in view at large text and on a phone on its side, where the phones now stay upright.
- The App icon page fits small and short screens: the icon shrinks so its name, badge and button stay in view, and on a phone on its side the name sits beside the icons.

### Removed
- The QR button on the own-server form, until QR connect exists. Paste stays.
- Setup no longer shows a Stop animation button on the welcome screen or a close button on the first topic step.

### Security
- Your own alarm photo and your own alarm sounds are kept out of iCloud and computer backups. After a restore, pick the photo and add the sounds again.

## 1.0.0+12 - 2026-10-03
### Added
- Android onboarding asks for the full-screen alarm permission, so pages can ring over the lock screen from the first run.
- A sheet offers the Topics guide the first time Topics opens after onboarding. "Not now" turns off every Feature Guide and says where to find them again.
- Settings › Feature Guides lists every guide, what it covers and how many steps it has, with a button to play them all.
- The App icon screen is a full-screen showcase. Pro icons show a lock and a Go Pro button for Free users.
- Home shows a one-time notice on Android when battery optimization could delay pages, once you have a critical topic.
- Pro users can manage their subscription from the plan card in Settings.
- 14 new built-in alarm sounds: sirens, a klaxon, SOS in Morse on a beeper and on a ship horn, beepers, a red alert and an alarm bell.
- 5 new built-in alarm sounds: musical loops whose pitch or beat seems to climb, fall or speed up forever.
- Sound packs: download 23 more alarm sounds (clocks, bells, buzzers, klaxons) from the App Store or Google Play when you want them. On iPhone this needs iOS 26 or later.

### Changed
- "Back up your topics" waits until you own a topic and a day has passed since your first one. The backup reminder waits the same day.
- History offers only the windows your plan keeps: Free shows 24 hours and 7 days, Pro goes back 90 days.
- Default sound is a direct row in Settings, and Settings pages no longer show the tab bar.
- The dark theme keeps cards, switches and the tab bar visible against the background.
- The built-in alarm sounds are louder, and none has a quiet stretch you could sleep through.

### Fixed
- Android onboarding no longer says your phone needs iOS 26.
- Create topic: the Next button no longer covers the Critical delivery card while you type.
- Pro no longer shows the Free limit of critical topics after you subscribe.
- Create topic no longer shows the Topics list behind it.
- On iPhones that cannot ring through silent mode, the guides and the test alarm no longer say they can.
- Tapping the test alarm during setup no longer shows a Page Not Found screen.
- Connecting to a server no longer shows a false offline notice when your connection is working.
- On Android the alarm sound loops with no gap between its end and its start.
