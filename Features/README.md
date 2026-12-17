# Android 2.0.4 features in the iOS app (done in phase 2; 2.0.5 table below)

All the 2.0.4 features are ported (schema: `v2.0.4/OUTPUT/SCHEMA.md` in the Android project).

| 2.0.4 feature | iOS files |
|---|---|
| Flights tile ✈️ and screen (DXB, SHJ, AUH, RKT, DWC chips; CCJ, CNN, COK, IXE cards; Book links with marker 818436; price alerts in `users/{uid}/settings/flightAlerts`, checked about every 3 h) | `Data/FlightsData.swift`, `UI/Flights.swift`, `Notify/Notify.swift` (Poller), `Core/Constants.swift` (FLIGHT_ORIGINS, FLIGHT_DESTS, TP_MARKER) |
| Current location with manual override, on the device only | `Data/Loc.swift`, `UI/Location.swift` (Home chip chooser), Prayer screen in `UI/Sections.swift`, `PrayerAlerts.place()` |
| Demise relative's WhatsApp number with a country picker; Condolence button (dua + sender's name, no link) | `UI/CreatePost.swift` (CategoryFields), `Data/Family.swift`, `Share/Intro.swift` (condolence, contactFor), `UI/Components.swift` (waLabel), post detail in `UI/HomeAndPosts.swift` |
| Carpool tile 🚘, `carpool_offer` / `carpool_request` in every list, create form, facts, notification choice | `Core/Constants.swift` (Cat, NotifKeys), `UI/Carpool.swift`, `UI/CreatePost.swift`, `UI/Components.swift` (postFacts), `UI/HomeAndPosts.swift` (DetailFacts) |
| Per-category WhatsApp intro messages | `Share/Intro.swift` |
| Urgent / emergency alerts for admins only, with the admin button on Emergency | `UI/CreatePost.swift` (priority card, `urgent` route flag), `UI/Sections.swift` (EmergencyScreen), `UI/AppRoot.swift` (`create?urgent=1`) |
| Event registration and the admin attendee screen | `Data/EventsData.swift`, `UI/Events.swift`, post detail in `UI/HomeAndPosts.swift`, route `event/{id}/attendees` |
| Ladies Only open to women and admins | `Access.canSeeLadies()` in `Data/Session.swift`, home tile lock, `LadiesScreen` text |
| Account deletion also removes flight alerts and event registrations | `UserRepo.deleteAccount()` in `Data/Repos.swift` |

# Android 2.0.5 features in the iOS app

| 2.0.5 feature | iOS files |
|---|---|
| Approval model (instant general posts; important posts wait), moneyHelp chip | `Core/Tabs.swift` (Approval), `Data/Repos.swift`, `UI/CreatePost.swift` |
| 10-day post life, extend x2, admin show-until / no expiry | `Core/Tabs.swift` (Expiry), `Data/V205Data.swift`, `UI/V205Ui.swift` (ShowUntilSheet) |
| Views, Ameen, save, pin, resolve, offer help | `Data/V205Data.swift` (EngageRepo), `UI/V205Ui.swift` (PostDetail205) |
| Report sheet, auto-hide at 3 reports, admin Keep/Remove, flag reasons | `UI/V205Ui.swift`, `UI/Admin.swift`, `Data/Repos.swift` |
| Badges, members pill, online count | `Data/V205Data.swift` (Badge, CommunityRepo), `UI/V205Ui.swift` |
| Unread badges on tiles, "new since" divider | `Data/Local205.swift`, `UI/HomeAndPosts.swift` |
| Volunteer, UAE Govt Announcements, Walkers, Saved | `UI/Community205.swift`, `Data/V205Data.swift`, `Data/Steps.swift` |
| Bismillah welcome text + house rules | `Data/V205Data.swift` (WelcomeText), `UI/V205Ui.swift` (HouseRulesScreen) |
| Server push (FCM topics, tokens) | `Notify/Push.swift`, `App/NammaleApp.swift` |
| Quiet hours | `Data/Local205.swift`, `Notify/Notify.swift`, `UI/V205Ui.swift` (QuietHoursCard) |
| Flights one way / return with date ranges | `Data/FlightsData.swift` (FlightSearch), `UI/Flights.swift` |
| Condolence signed with first + last name; Demise group share with store links | `Share/Intro.swift`, `Share/Outbound.swift` |
| Sign in with Apple (iOS only) | `Auth/AppleSignIn.swift`, `UI/AuthScreens.swift` |
| Dissolve ("Thanos snap") animation on expired posts | `UI/Snap.swift` (SnapDissolve, SnapTracker, SnapItem), `Data/Local205.swift` (shown record), `UI/HomeAndPosts.swift` (Home feed + category lists). Ported in 2.8.5; Reduce Motion uses a simple fade |
