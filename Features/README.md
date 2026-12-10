# Android 2.0.4 features in the iOS app (done in phase 2)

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
