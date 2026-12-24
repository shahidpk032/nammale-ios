# NAMMALE THEKKEPURAM for iPhone: build steps (version 2.0.5)

Port of the Android app `com.mythekkepuram.app` 2.0.5. Bundle ID `com.mythekkepuram.app`, Team J35LR8WZ6W,
App Store Connect app "Nammale Thekkepuram" (id 6845664119). Firebase project `my-thekkepuram`, iOS app
1:901312465997:ios:905aae66c7a05780a32004. Ad-free. English.

**Current version: 3.0.0, build 44** (`project.yml`). See `../GROK_DEPLOY_GUIDE.md` for the order of work. In GitHub Actions run mode `check`
first (it is the first real compile of the 3.0.0 code), then `release` with build number 44. The 2.0.5 notes below are still correct for signing and setup.

> Nothing is submitted for App Store review and no external testers are added without Mohamed's go-ahead.

## Build 2 (2.0.5): Block this member
Build 2 adds member blocking (post menu: "Block this member" next to "Report this post"; More > Blocked members to unblock) and the
optional Demise News fields (name only is required). Run the TestFlight workflow with `mode=release build_number=2`, then set export
compliance and attach build 2 to App Store version 2.0.5. Rules for `users/{uid}/settings/blocked` are already deployed.

## 0. Not in the zip or the repo (on purpose)
- `NammaleThekkepuram/Resources/GoogleService-Info.plist` (Firebase console > Project settings > iOS app).
- `Config/Local.xcconfig` (Team ID + `REVERSED_CLIENT_ID` from the plist; template in `Config/`).
- Any `.p8` / `.p12` / `.mobileprovision`, and the generated `.xcodeproj`.

## Route A: GitHub Actions (how 2.0.5 is built)
Private repo `https://github.com/shahidpk032/nammale-ios`, workflow `.github/workflows/testflight.yml` (macOS runner).
Encrypted secrets: `ASC_KEY_P8_B64`, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `APPLE_TEAM_ID`, `GOOGLE_PLIST_B64`,
`DIST_CERT_P12_B64`, `DIST_CERT_P12_PASSWORD`, `PROFILE_B64`.
1. GitHub > Actions > "iOS build" > Run workflow.
   - `check`: compile only, unsigned (no upload).
   - `release` + build number: XcodeGen, archive (Release is signed manually with "Apple Distribution" and the profile
     "Nammale AppStore"), export with destination `upload` and the App Store Connect API key = upload to TestFlight.
2. Bump `build_number` for every new upload of the same version (2.0.5 (1), (2), ...). Change `MARKETING_VERSION` in
   `project.yml` for a new version.
3. Free private-repo plan: about 2,000 Actions minutes/month, macOS counts 10x (about 200 macOS minutes). SPM and build
   products are cached; duplicate runs are cancelled. Batch fixes before re-running.
4. Signing assets were made with the App Store Connect API: certificate "Apple Distribution: Mohamed Shahid"
   (expires Dec 2027) and profile "Nammale AppStore" (IOS_APP_STORE). After adding a capability to the App ID,
   regenerate the profile (API or developer portal) and update the `PROFILE_B64` secret.

## Route B: with a Mac (Xcode 16 or newer)
1. `brew install xcodegen && xcodegen generate` in the folder with `project.yml`.
2. Add `GoogleService-Info.plist` and `Config/Local.xcconfig` (see 0). Open in Xcode; SPM downloads Firebase and GoogleSignIn.
3. Debug builds sign automatically with team J35LR8WZ6W. Release expects the distribution certificate and the
   "Nammale AppStore" profile (or switch Release to Automatic in `project.yml`).
4. App Check debug builds print a debug token: add it in Firebase console > App Check > iOS app > Manage debug tokens.

## Apple / Firebase setup (status)
- App ID `com.mythekkepuram.app`: Push Notifications, HealthKit, Associated Domains, Sign in with Apple (done via API).
  Manual: tick **App Attest** on the App ID (developer.apple.com > Identifiers), then re-enable the App Attest entitlement
  in `App/NammaleThekkepuram.entitlements` and regenerate the profile.
- Firebase Auth: Apple provider enabled (client ID = bundle ID). Google enabled.
- Push: APNs auth key AV69ALKWL2 (team-scoped, sandbox + production). Upload it in Firebase console > Project settings >
  Cloud Messaging > Apple app configuration > APNs authentication key (Key ID AV69ALKWL2, Team J35LR8WZ6W).
- Optional worker change (needs Mohamed's go-ahead, not deployed): add to every FCM message
  `apns: {headers: {"apns-push-type": "background", "apns-priority": "5"}, payload: {aps: {"content-available": 1}}}` so
  data-only pushes wake the iPhone app. Until then iOS also polls on open and in background refresh (no duplicates:
  notification ids are post ids).
- Associated domains: Hosting needs `/.well-known/apple-app-site-association` (deploy only with the go-ahead):
  `{"applinks":{"details":[{"appIDs":["J35LR8WZ6W.com.mythekkepuram.app"],"components":[{"/":"/p/*"},{"/":"/invite*"}]}]}}`

## TestFlight and App Store
- Uploads go to TestFlight; export compliance: `ITSAppUsesNonExemptEncryption = NO` in Info.plist (also set on the build).
- Internal group "Nammale Team" with mohdshahidspk@icloud.com.
- Store metadata filled through the API (description, keywords, promo text, support/marketing/privacy URLs, subtitle,
  category Social Networking, version 2.0.5). Still manual in App Store Connect: App Privacy questionnaire, age rating,
  screenshots (6.9" and 6.5" iPhone), review contact and a demo sign-in for Apple's reviewer (approval-gated app).
- App Privacy answers: Contact info (name, email, phone), User content (posts, photos), Location (precise, only for a post
  map pin), Health & fitness (step count, only if the member joins the Walkers leaderboard), Identifiers (user ID).
  All linked to the user, app functionality only, no tracking, no ads. Account deletion: Settings > Delete account.

## Differences from Android (iOS limits)
- Screenshots can't be blocked; private admin screens hide while the screen is recorded or mirrored.
- Background checks run when iOS allows; server push is used once the APNs key is in Firebase.
- Steps come from Apple Health (or the motion sensor); nothing is written to Health.
- No share extension yet. Voice-to-post records WAV. No notification channels (iPhone Settings instead).

## App Store readiness (10 Dec 2026)
- Store screenshots: GitHub Actions workflow "Store screenshots" builds the app for an iOS Simulator with the build flag
  `SCREENSHOTS` (file `Core/ScreenshotMode.swift`, compiled out of every TestFlight/App Store build). It shows a made-up demo member and
  sample posts, no Firebase data. Screenshots (1320x2868, iPhone 16 Pro Max simulator) are in the workflow artifact and in the App Store Connect
  6.9" slot (`APP_IPHONE_67`). The prayer screen is left out because the simulator shows a system notification prompt there.
- Review notes (ASC > App Review Information): see `OUTPUT/review_notes.txt`. Contact phone is required by Apple and still has to be typed in.
- Not done through the API: App Privacy questionnaire, content rights answer, review contact phone, "Add for Review". Nothing is submitted.
