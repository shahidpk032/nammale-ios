import SwiftUI
import UserNotifications

/// 3.0.1: optional Sunnah fasting reminder. Off unless the member turns it on.
enum SunnahFast301 {
    static let key = "nt301_sunnah_fast_reminder"
    static let sundayId = "nt301_sunnah_sun"
    static let wednesdayId = "nt301_sunnah_wed"
    static let whitePrefix = "nt301_sunnah_white_"

    static var on: Bool {
        get { UserDefaults.standard.object(forKey: key) as? Bool ?? false }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    static func sync() async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let old = pending.map(\.identifier).filter { $0 == sundayId || $0 == wednesdayId || $0.hasPrefix(whitePrefix) }
        center.removePendingNotificationRequests(withIdentifiers: old)
        guard on else { return }

        await addWeekly(id: sundayId, weekday: 1, title: "Sunnah fast tomorrow", body: "Tomorrow is Monday. If you wish, you can intend the Sunnah fast tonight.")
        await addWeekly(id: wednesdayId, weekday: 4, title: "Sunnah fast tomorrow", body: "Tomorrow is Thursday. If you wish, you can intend the Sunnah fast tonight.")

        var dubai = Calendar(identifier: .gregorian)
        dubai.timeZone = TimeZone(identifier: "Asia/Dubai") ?? TimeZone(secondsFromGMT: 4 * 3600)!
        var hijri = Calendar(identifier: .islamicUmmAlQura)
        hijri.timeZone = dubai.timeZone
        let start = dubai.startOfDay(for: Date())
        for offset in 0..<100 {
            guard let day = dubai.date(byAdding: .day, value: offset, to: start),
                  let tomorrow = dubai.date(byAdding: .day, value: 1, to: day) else { continue }
            let h = hijri.component(.day, from: tomorrow)
            guard (13...15).contains(h) else { continue }
            let weekday = dubai.component(.weekday, from: day)
            if weekday == 1 || weekday == 4 { continue }
            var comps = dubai.dateComponents([.year, .month, .day], from: day)
            comps.hour = 20
            comps.minute = 0
            comps.timeZone = dubai.timeZone
            guard let fire = dubai.date(from: comps), fire > Date().addingTimeInterval(60) else { continue }
            let c = UNMutableNotificationContent()
            c.title = "White Day fast tomorrow"
            c.body = "Tomorrow is one of the White Days (13, 14 or 15). If you wish, you can intend the fast tonight."
            c.sound = .default
            c.userInfo = ["route": "prayer"]
            let trig = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            let id = whitePrefix + String(Int(fire.timeIntervalSince1970))
            try? await center.add(UNNotificationRequest(identifier: id, content: c, trigger: trig))
        }
    }

    private static func addWeekly(id: String, weekday: Int, title: String, body: String) async {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        c.sound = .default
        c.userInfo = ["route": "prayer"]
        var comps = DateComponents()
        comps.weekday = weekday
        comps.hour = 20
        comps.minute = 0
        comps.timeZone = TimeZone(identifier: "Asia/Dubai")
        let trig = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: c, trigger: trig))
    }
}

struct SunnahFastReminderCard301: View {
    @State private var on = SunnahFast301.on
    var body: some View {
        NtCard {
            SwitchRow(label: "Sunnah fasting reminder", checked: on, sub: "Off unless you turn it on. Evening reminder at 8:00 pm before Monday, Thursday, and the White Days.") { v in
                on = v
                SunnahFast301.on = v
                Task {
                    if v { _ = await Notifier.requestPermission() }
                    await SunnahFast301.sync()
                }
            }
        }
    }
}
