# Prompt for Claude: NAMMALE THEKKEPURAM iPhone app (SwiftUI)

You are continuing the iPhone port of the Android app NAMMALE THEKKEPURAM 2.0.4 (`com.mythekkepuram.app`,
Firebase project `my-thekkepuram`). The source is in this zip. Read `BUILD_STEPS.md` and `Features/README.md` first.

## Hard rules
- The UI is locked: it must look and read exactly like Android. Home grid of 4 columns of round pastel emoji tiles in this
  order: Help, Blood Needed, Rooms for Rent, Jobs, Businesses, Our Businesses, Events, Demise News, Prayer Times,
  Classifieds, News, Emergency, Innovation, Ladies Only (lock unless woman or admin), School, Flights, Carpool. Bottom nav: Home, Prayer, Emergency, More.
  Same colours (Indigo #20025A, Violet #50139E, Lavender #F5F1FC, LavenderChip #EDE6FA), same wording, same order.
  Use the logo images in Assets (`LogoFull`, `LogoMark`); never retype the app name in another font.
  Do not change the UI unless Mohamed says so.
- Ad-free. English. iOS safe areas respected.
- Same Firebase backend and data model as Android. Do not change Firestore data, rules or indexes, and do not deploy.
- Never print or commit secrets. `GoogleService-Info.plist` and `Config/Local.xcconfig` stay out of git and zips.
- Nothing is submitted to Apple or published without Mohamed's go-ahead.
- No "test", "tester" or "beta" wording in the app or store text; promo text never says who built the app.

## Architecture
- SwiftUI, iOS 16+, Swift 5 mode, XcodeGen (`project.yml`), SPM: Firebase 12 (Auth, Firestore, Storage, AI, AppCheck), GoogleSignIn 9.
- `App/NammaleApp.swift`: entry, App Check, Firestore cache, notifications delegate, deep links.
- `Core/`: constants (categories `Cat`, emirates, business types, links) and pure helpers.
- `Data/`: `Models.swift`, `Repos.swift` (UserRepo, PostRepo, InviteRepo, RatesRepo, AdminRepo), `Session.swift`
  (gates: loading, signedOut, onboarding, pending, rejected, approved; `Graph`, `Access`, `LiveList`, `LiveDoc`), `Local.swift`.
- `Auth/AuthManager.swift`: Google sign-in only (since the Google-only change of 10 Dec 2026), sign out, delete account.
- `AI/AI.swift`: Gemini via Firebase AI Logic with daily caps (`aiUsage`) and a 30-day cache (`aiCache`), like Android.
- `Notify/Notify.swift`: local notifications, background refresh poller, prayer alerts.
- `UI/`: `AppRoot` (routes, nav, bottom bar, FAB), `Components`, `HomeAndPosts`, `AuthScreens`, `CreatePost`,
  `Sections` (rates, school, ladies, prayer, emergency, support), `More` (more, invite, feedback, Ask AI, Our Businesses,
  settings, notifications), `Admin` (10 admin screens), and the 2.0.4 screens `Flights`, `Carpool`, `Events`, `Location`.
- 2.0.4 data: `Data/FlightsData.swift`, `Data/EventsData.swift`, `Data/Loc.swift` (on-device location), `Data/Family.swift`,
  `Share/Intro.swift` (per-category WhatsApp intros, condolence). Map of features to files: `Features/README.md`.
- The Android Kotlin source is the source of truth for behaviour; match it screen by screen.

## Status
- Version 2.0.4 (Android 2.0.4 parity, including Flights, Carpool, event registration, current location, the condolence
  button, per-category WhatsApp intros, admin-only emergency alerts, Ladies Only for women and admins).
- Written without a Mac. Checked on Linux with Swift 6.1 (Swift 5 language mode): every file parses (`swiftc -parse`);
  Constants, Util, Local, Models, Family, Intro, FlightsData and EventsData type-check against stubs, and 22 runtime checks of the
  2.0.4 helpers pass (phone numbers, condolence and intro texts, Book URLs, fares, alerts, carpool categories).
  The SwiftUI and Firebase files have never been compiled: the first job is to build (Xcode, or Codemagic
  `ios-compile-check`) and fix compile errors without changing behaviour or UI.
- Rules of thumb found while checking: anything that reads `Graph.me`, `Graph.isAdmin`, `Graph.config` or `Toast` must run on
  the main actor (`@MainActor`), and two Swift files in the target must never share a file name.

## 2.0.4 Google sign-in only (10 Dec 2026)
Mohamed: "Now google signin working we can remove continue with email". Same change as Android versionCode 10.
- `UI/AuthScreens.swift` `WelcomeScreen`: only "Continue with Google". Removed the "Sign in with email" / "New here? Create
  account" buttons, the email + password / create-account / forgot-password form, the email-link "Finish your invite" card,
  `EmailMode` and the unused `ModeLink`. If Google sign-in fails, the error is shown in red; it no longer opens the email form.
- `Auth/AuthManager.swift`: removed `emailSignIn`, `emailSignUp`, `resetPassword`, `completeEmailLink` and
  `pendingEmailLink`. Kept `sendVerification`. Google-unavailable message: "Google sign-in isn't available right now,
  please use email" → "Google sign-in isn't available right now".
- `App/NammaleApp.swift`: an old Firebase email invite link (`DeepLink.emailSignIn`) only records the invite email
  (`pendingInviteEmail`, if not signed in), and doesn't sign in. Onboarding shows "Email (from your invite)".
- WhatsApp invite text (`Data/Repos.swift`): "Sign in with Google or email using \(email)." → "Sign in with Google using \(email)."
- App Store note: with email sign-in gone, Google is the only login. Apple's rule 4.8 may lead the reviewer to ask for
  Sign in with Apple (see BUILD_STEPS.md).
