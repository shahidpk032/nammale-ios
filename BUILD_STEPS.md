# NAMMALE THEKKEPURAM for iPhone: build steps

Version 2.0.4 (port of the Android app `com.mythekkepuram.app` 2.0.4, including Flights, Carpool, event registration,
current location, the Demise condolence button and admin-only emergency alerts). Bundle ID `com.mythekkepuram.app`.
Firebase project `my-thekkepuram`; the iOS app is already registered in Firebase.
Ad-free. English. Same Firestore data and rules as Android: nothing in Firebase has to change for the app to run.

> Nothing is uploaded or submitted to Apple until Mohamed gives the go-ahead.

## 0. What is NOT in the zip (on purpose)
- `NammaleThekkepuram/Resources/GoogleService-Info.plist`: download it from the Firebase console
  (Project settings > Your apps > iOS app `com.mythekkepuram.app` > GoogleService-Info.plist).
- `Config/Local.xcconfig`: your Team ID and Google sign-in URL scheme (step A3).
- The generated `.xcodeproj`: made by XcodeGen in step A2.

## Route A: with a Mac (Xcode 16 or newer)
1. Unzip, open Terminal in the `NammaleThekkepuram` folder (the one with `project.yml`).
2. `brew install xcodegen && xcodegen generate` (creates `NammaleThekkepuram.xcodeproj`).
3. Put `GoogleService-Info.plist` in `NammaleThekkepuram/Resources/`. Copy `Config/Local.xcconfig.template`
   to `Config/Local.xcconfig` and fill in:
   - `NT_DEVELOPMENT_TEAM` = the 10-character Team ID (developer.apple.com > Membership). Can stay empty for the simulator.
   - `GOOGLE_REVERSED_CLIENT_ID` = the `REVERSED_CLIENT_ID` value inside `GoogleService-Info.plist`.
4. Open the project in Xcode. The first open downloads Firebase and GoogleSignIn (Swift Package Manager, a few minutes).
5. Simulator: pick any iPhone simulator, press Run. Works without a paid Apple account.
   For App Check in debug builds, copy the "App Check debug token" printed in the Xcode console into
   Firebase console > App Check > Apps > iOS > Manage debug tokens (needed for Ask AI / AI drafts).
6. Your own iPhone: Xcode > Settings > Accounts > add the Apple ID; target > Signing & Capabilities > Team.
   A free Apple ID can run the app on your phone for 7 days, but Associated Domains and App Attest
   need the paid Developer Program (remove those two entitlements temporarily if Xcode complains).

## Route B: no Mac (Codemagic cloud build)
1. Put this folder in a **private** git repository (GitHub, GitLab or Bitbucket) and connect it at codemagic.io
   (free tier: 500 Mac build minutes a month). `codemagic.yaml` is already in the folder.
2. Codemagic > the app > Environment variables: make a group `nammale_firebase` with
   `GOOGLE_SERVICE_INFO_PLIST_B64` = output of `base64 -i GoogleService-Info.plist` (tick **Secret**).
3. Run workflow **ios-compile-check**: generates the project and compiles for the simulator. No Apple account needed.
   This is the first real compile of the Swift code; send any errors back to Claude with CLAUDE_PROMPT.md.
4. After paying for the Apple Developer Program: App Store Connect > Users and Access > Integrations > create an
   API key (App Manager), add it in Codemagic (Team settings > Integrations > Developer Portal) named `NammaleASC`,
   set `APPLE_TEAM_ID` in `codemagic.yaml`, and run **ios-release** to get a signed `.ipa`.
   Upload to TestFlight is commented out until the go-ahead.

## After paying the Apple Developer Program (USD 99/year, individual)
1. Send the Team ID. It goes in `Config/Local.xcconfig` (or `APPLE_TEAM_ID` on Codemagic). It is not a secret, but it stays out of the zip.
2. developer.apple.com > Identifiers: register `com.mythekkepuram.app` with Associated Domains, App Attest and Push Notifications.
3. Firebase console > Project settings > iOS app: add the Team ID. App Check > iOS app > register **App Attest**.
4. App Store Connect: create the app (name NAMMALE THEKKEPURAM, bundle `com.mythekkepuram.app`, SKU `nammale-ios`).
   Add the `ironaxis2026` account as a team member (AAB-37).
5. Google sign-in: already works through the Firebase iOS client; nothing to add in Google Cloud.
6. Email-link sign-in and invite links: Firebase Auth > Settings > Authorized domains already holds
   `my-thekkepuram.web.app`. To make links open the iPhone app, Hosting needs
   `/.well-known/apple-app-site-association` (needs the go-ahead, it is a Hosting deploy):
   ```json
   {"applinks":{"details":[{"appIDs":["TEAMID.com.mythekkepuram.app"],
     "components":[{"/":"/p/*"},{"/":"/invite*"},{"/":"/__/auth/*"}]}]}}
   ```
   Until then, links open in Safari; members sign in with Google (2.0.4 removed email sign-in).
7. Push notifications (FCM) need an APNs key uploaded to Firebase > Cloud Messaging. Phase 1 uses local notifications
   (see "Differences" below), so this is optional.

## TestFlight / App Store (only with the go-ahead)
- Xcode: Product > Archive > Distribute App > App Store Connect > Upload. Or Codemagic `ios-release` with publishing turned on.
- App Privacy answers: Contact info (name, email, phone), User content (posts, photos, event replies), Location
  (precise, only when the member attaches a map pin to a post; the Home / prayer-time location stays on the phone and is
  not collected), Identifiers (user ID). All linked to the user, used for app functionality,
  no tracking, no ads. Account deletion is in Settings > Delete account.
- Sign in with Apple: App Store rule 4.8 asks for it when Google sign-in is offered. Since 2.0.4 email + password sign-in is removed, so Google is the only
  sign-in option. Apple may ask for Sign in with Apple (or another login that limits data collection) in review.

## 2.0.4 backend dependencies (nothing is deployed from the iOS side)
The iOS app reads and writes exactly the 2.0.4 schema. These must be live in Firebase (they ship with Android 2.0.4):
- `firestore.rules` 2.0.4 (event registrations and log, `flights/*` read for approved members, admin-only `priority == "urgent"`,
  Ladies posting for admins). With the 2.0.3 rules, event replies and the Flights screen show errors / "Fare not available yet".
- `firestore.indexes.json` 2.0.4 (collection group `registrations`, field `uid`) for account deletion.
- The Cloudflare worker `nammale-live-rates` writing `flights/{FROM}_{TO}`.

## Differences from Android (iOS limits)
- Screenshots cannot be blocked on iPhone. Private admin screens are hidden while the screen is recorded or mirrored.
- Background checks for new posts run when iOS allows (usually a few times a day) and every time the app opens;
  Android checks every 15 minutes. Prayer-time alerts are exact (scheduled 7 days ahead).
- Share into the app from other apps needs a Share Extension and an App Group (paid account): planned for later.
- Voice-to-post records WAV (16 kHz mono) instead of AAC; Gemini accepts both.
- Notification channels do not exist on iPhone; members turn notifications off in the iPhone Settings app.
- Flight price alerts are checked when iOS runs the background refresh and when the app opens (Android: every 3 hours).
- The flight price-alert dialog and the Home location chooser use iPhone-style sheets / action lists with the same wording.
- Ladies Only for male admins: the app shows the section, but the Firestore rules decide what is readable.
