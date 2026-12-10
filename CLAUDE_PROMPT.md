# Prompt for Claude: NAMMALE THEKKEPURAM iPhone app (SwiftUI), version 2.0.5 (build 2: + Block this member)

You are continuing the iPhone app of NAMMALE THEKKEPURAM 2.0.5 (`com.mythekkepuram.app`, Firebase project `my-thekkepuram`,
App Store Connect app id 6845664119, Team J35LR8WZ6W). It is a port of the Android app 2.0.5 (versionName 2.0.5).
Read `BUILD_STEPS.md` and `Features/README.md` first. The Android Kotlin source is the source of truth for behaviour.

## Build 2 addition: Block this member (done; keep it working)
App Store guideline 1.2. In the post detail, a muted "Block this member" button sits next to "Report this post" (same style;
`ConfirmSpec` dialog). List stored at `users/{uid}/settings/blocked` `{ uids, names, updatedAt }` (owner-only; Firestore rules
allow only those keys, `uids` a list of at most 200). `EngageRepo.block/unblock` (Data/V205Data.swift); the list is mirrored in
`Local205.blockedNames()` and `V205State.blocked`. `PostRepo` `tidy()` hides blocked members' posts, `LiveList` re-maps its last
snapshot on `.ntBlockedChanged`, Saved and `Notifier.showPost` skip them. More > Blocked members (`BlockedScreen`) lists them
with an "Unblock" Pill. Blocking also writes a `reports` doc (`postTitle` "Member blocked: <name>", extra field `blockedUid`) so
admins see it. This is NOT the admin field `users/{uid}.blocked`. No new visual styles. The Android app 2.0.6 has the same feature.

## Hard rules
- The UI is LOCKED: it must look and read exactly like Android. New elements copy existing styles; no new visual style.
  Colours: Indigo #20025A, Violet #50139E, Lavender #F5F1FC, LavenderChip #EDE6FA. Logo images in Assets (`LogoFull`, `LogoMark`).
- Ad-free. English. Respect the iOS safe areas (nav bar, banners, system insets).
- Same Firebase backend and data model as Android. Do not change Firestore data, rules or indexes, and do not deploy anything (the one exception, already deployed: the `settings/blocked` shape rule below).
- Never print or commit secrets: no `.p8`, `.p12`, provisioning profile, `GoogleService-Info.plist` or `Config/Local.xcconfig`
  in git, zips or logs. CI gets them only from encrypted GitHub Actions secrets.
- Nothing is submitted for App Store review, and no external testers are added, without Mohamed's go-ahead.
- No "test", "tester" or "beta" wording in the app or store text; store text never says who built the app.
- Android is not changed for iOS-only items (Sign in with Apple).

## Architecture
- SwiftUI, iOS 16+, Swift 5 mode, XcodeGen (`project.yml`). SPM: Firebase 12 (Auth, Firestore, Storage, AI, AppCheck,
  Messaging), GoogleSignIn 9.
- `App/NammaleApp.swift`: entry, App Check, Firestore cache, APNs/FCM hooks, notification taps, deep links.
- `Core/`: `Constants.swift` (categories, links, notification keys), `Tabs.swift` (2.0.5 tabs/FCM topics, `Approval`,
  `Expiry`), `Util.swift`.
- `Data/`: `Models.swift`, `Repos.swift` (users, posts with the 2.0.5 approval model, invites, rates, admin),
  `Session.swift` (gates and `Graph`), `Local.swift`, `Local205.swift` (unread, quiet hours, saved, steps),
  `V205Data.swift` (engagement, community/presence, badges, welcome text, Volunteer, Walkers, Govt),
  `Steps.swift` (HealthKit, then CoreMotion), `FlightsData.swift` (cached fares + 2.0.5 date-range search through the worker).
- `Auth/`: `AuthManager.swift` (Google), `AppleSignIn.swift` (Sign in with Apple via Firebase `apple.com` with a nonce,
  token revocation on account deletion).
- `Notify/`: `Notify.swift` (local notifications, poller, prayer alerts, quiet hours), `Push.swift` (FCM topics `tab_{key}`,
  `all`, `u_{uid}`, token in `fcmTokens/{uid}`; mirrors Android FcmService).
- `UI/`: `AppRoot`, `Components`, `HomeAndPosts`, `AuthScreens`, `CreatePost`, `Sections`, `More`, `Admin`, `Flights`,
  `Carpool`, `Events`, `Location`, `V205Ui` (badges, chips, report sheet, house rules, quiet hours), `Community205`
  (Volunteer, UAE Govt Announcements, Walkers, Saved).

## Status (10 Dec 2026)
- 2.0.5 feature parity: approval model (general posts live at once; Demise, Blood, urgent, important and money/charity Help
  wait for FCB Dubai), 10-day post life with 2 extensions, views/Ameen/saved/pin/resolve, 3-report auto-hide, admin
  flagged-post review and "next post needs approval", Volunteer, UAE Govt Announcements, Walkers (steps, opt-in leaderboard,
  walking groups), Flights one way/return with date ranges, Bismillah welcome text from `config/welcome` (in-app fallback),
  house rules, unread badges, members pill, quiet hours, server push (FCM via APNs) with on-device polling kept as a safety net,
  condolence share signed with first + last name and Demise group share with store links.
- iOS only: Sign in with Apple below the Google button (Apple's standard black button, same height and pill shape).
  New Apple members get the same onboarding/approval/welcome flow; hidden relay emails show as "Email (hidden by Apple)",
  and the existing Full name field asks for the name when Apple doesn't share it.
- Built by GitHub Actions (private repo `shahidpk032/nammale-ios`, workflow `iOS build`, mode `release`), signed with the
  App Store distribution certificate and the "Nammale AppStore" profile, uploaded to TestFlight.
- Not done: the dissolve animation on expired posts. App Attest entitlement is commented out until "App Attest" is ticked
  on the App ID in the developer portal (the API can't), then re-add it and regenerate the profile.
- Linux checks: `swiftc -parse` on every file; `linuxcheck/` type-checks the pure files against stubs.
- Rules of thumb: anything reading `Graph.me`, `Graph.isAdmin` or `Graph.config` must be `@MainActor`; Swift file names
  must be unique; `ForEach` over tuples uses indices; write `moneyHelp` as a Bool.
