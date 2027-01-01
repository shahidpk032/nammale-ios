import SwiftUI
import UIKit
import FirebaseFirestore
import FirebaseAuth

// 2.3.1 (13 Dec 2026): #65 Make Admin, #66 live links, #67 Seen-by on impression, #68 AdMob on all internal pages (AdPages in V230b),
// #70 #71 #72 Member Match, #74 Ramadan card. Same locked components (NtCard, Heading, Note, TagChip, SwitchRow, Pill, Field, PrimaryButton).

// #66 live links (https://, http://, www.) in post text
struct LinkText: View {
    let text: String
    var size: CGFloat = 15
    var color: Color = Color.bodyInk
    var body: some View { Text(LinkText.attributed(text, color: color)).font(.nt(size: size)).tint(.accentText) }
    static func attributed(_ s: String, color: Color) -> AttributedString {
        var a = AttributedString(s)
        a.foregroundColor = color
        guard let det = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return a }
        let ns = s as NSString
        for m in det.matches(in: s, options: [], range: NSRange(location: 0, length: ns.length)) {
            guard let url = m.url, let r = Range(m.range, in: s), let ar = Range(r, in: a) else { continue }
            let raw = ns.substring(with: m.range).lowercased()
            if !(raw.hasPrefix("http://") || raw.hasPrefix("https://") || raw.hasPrefix("www.")) { continue }
            a[ar].link = url
            a[ar].foregroundColor = UIColor(Color.accentText)
            a[ar].underlineStyle = .single
        }
        return a
    }
}

// #67 "Seen by" when a member pauses ~1.2 s on a post card in the feed (once per member, never own posts)
struct SeenOnPause: ViewModifier {
    let p: Post
    @State private var visible = false
    func body(content: Content) -> some View {
        content
            .background(GeometryReader { g in
                Color.clear
                    .onAppear { update(g.frame(in: .global)) }
                    .onChange(of: g.frame(in: .global).minY) { _ in update(g.frame(in: .global)) }
            })
            .task(id: visible) {
                guard visible, p.status == "approved", p.posterUid != Graph.uid, !Graph.local205.viewed(p.id) else { return }
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                // 3.0.8: Views are recorded ONLY when a member opens and reads a post (never on passive feed scroll)
            }
    }
    private func update(_ f: CGRect) {
        let h = UIScreen.main.bounds.height
        let v = f.height > 0 && f.minY < h * 0.92 && f.maxY > h * 0.08
        if v != visible { visible = v }
    }
}

// #65 Make Admin toggle on the member (admin Members screen). The Worker sends "Congratulations! You are now an admin."
struct MakeAdminRow: View {
    let email: String
    @State private var admins: [String]? = nil
    var body: some View {
        let e = email.trimmed.lowercased()
        let me = (Auth.auth().currentUser?.email ?? "").lowercased()
        Group {
            if !e.isEmpty {
                SwitchRow(label: "Make Admin", checked: admins?.contains(e) == true, enabled: admins != nil && e != me,
                          sub: "The member gets: Congratulations! You are now an admin.") { v in
                    Task {
                        if v { try? await Graph.admin.addAdmin(e) } else { try? await Graph.admin.removeAdmin(e) }
                        var a = admins ?? []
                        if v { if !a.contains(e) { a.append(e) } } else { a.removeAll { $0 == e } }
                        admins = a
                    }
                }
            }
        }
        .task(id: email) {
            let d = try? await Graph.db.document("config/app").getDocument()
            admins = ((d?.data()?["admins"] as? [Any]) ?? []).map { "\($0)".lowercased() }
        }
    }
}

// #70 School Match, #71 General Member Match, #72 Grade Match (opt-in only; users/{uid}/settings/match; matching in the Worker /v231/match)
let MATCH_INTERESTS = ["Football", "Cricket", "Walking", "Cooking", "Reading", "Business", "Tech", "Islamic studies", "Travel", "Photography", "Volunteering", "Music"]

struct MemberMatchScreen: View {
    @EnvironmentObject var nav: Nav
    @State private var optIn = false
    @State private var school = ""
    @State private var grade = ""
    @State private var interests: Set<String> = []
    @State private var loaded = false
    @State private var busy = false
    @State private var tab = "School"
    @State private var results: [[String: Any]]? = nil

    private var ref: DocumentReference? {
        guard let uid = Graph.uid else { return nil }
        return Graph.db.collection("users").document(uid).collection("settings").document("match")
    }
    var body: some View {
        Screen("Member Match", onBack: { nav.back() }) {
            NtCard {
                Heading("My match details")
                Note("Only members who turn this on can find each other. They see your first name, emirate and what you have in common.")
                SwitchRow(label: "Show me in Member Match", checked: optIn) { optIn = $0 }
                Field("School I studied in", $school)
                Field("Grade / batch year (e.g. Class 10, 2008)", $grade)
                Text("Interests").font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 6)], alignment: .leading, spacing: 6) {
                    ForEach(MATCH_INTERESTS, id: \.self) { t in
                        let on = interests.contains(t)
                        Button { if on { interests.remove(t) } else { interests.insert(t) } } label: {
                            TagChip(on ? "✓ " + t : t, bg: on ? .brandText : .lavenderChip, fg: on ? .white : .brandText)
                        }.buttonStyle(.plain)
                    }
                }
                PrimaryButton("Save", enabled: loaded && ref != nil) {
                    Task {
                        let data: [String: Any] = ["optIn": optIn, "school": String(school.trimmed.prefix(80)), "grade": String(grade.trimmed.prefix(30)),
                                                   "interests": Array(interests), "updatedAt": FieldValue.serverTimestamp()]
                        if (try? await ref?.setData(data, merge: true)) != nil { Toast.show("Saved") }
                    }
                }
            }
            NtCard {
                Heading("Find matches")
                HStack(spacing: fit(8)) {
                    ForEach(["School", "Grade", "Interests"], id: \.self) { t in
                        Pill(text: t, filled: tab == t, expand: true) { tab = t; results = nil }
                    }
                }
                PrimaryButton("Show matches", enabled: optIn && !busy, busy: busy) {
                    Task {
                        busy = true
                        let kind = tab == "School" ? "school" : (tab == "Grade" ? "grade" : "general")
                        let o = await V221Api.get("/v231/match?kind=" + kind)
                        results = (o?["matches"] as? [[String: Any]]) ?? []
                        busy = false
                    }
                }
                if !optIn { Note("Turn on \"Show me in Member Match\" and save to see matches.") }
                if let list = results {
                    if list.isEmpty { Note("No matches yet. As more members add their details, they will show here.") }
                    ForEach(0..<list.count, id: \.self) { i in
                        let m = list[i]
                        VStack(alignment: .leading, spacing: 2) {
                            Text(m["name"] as? String ?? "").font(.nt(size: 15, weight: .bold)).foregroundColor(.brandText)
                            Text([m["common"] as? String ?? "", m["emirate"] as? String ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.nt(size: 13)).foregroundColor(.muted)
                            let wa = Phone.digits(m["phone"] as? String ?? "")   // 2.8.2: normalised, trunk 0 removed
                            if !wa.isEmpty, let u = URL(string: "https://wa.me/" + wa) {
                                Link("Say salaam on WhatsApp", destination: u).font(.nt(size: 13, weight: .semibold)).foregroundColor(.accentText)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .task {
            if let s = try? await ref?.getDocument(), let d = s.data() {
                optIn = d["optIn"] as? Bool ?? false; school = d["school"] as? String ?? ""; grade = d["grade"] as? String ?? ""
                interests = Set((d["interests"] as? [String]) ?? [])
            }
            loaded = true
        }
    }
}

// #74 Ramadan card (Prayer tab): Sehri ends (Fajr) / Iftar (Maghrib); crescent confirmation from config/ramadan (Worker)
struct RamadanCard: View {
    let fajr: Double
    let maghrib: Double
    @State private var cfg: [String: Any]? = nil
    private static func hm(_ h: Double) -> String {
        var m = Int((h * 60).rounded()); m = ((m % 1440) + 1440) % 1440
        let hh = m / 60, mm = m % 60
        return String(format: "%d:%02d %@", hh % 12 == 0 ? 12 : hh % 12, mm, hh < 12 ? "AM" : "PM")
    }
    private var hijri: (Int, Int) {
        var c = Calendar(identifier: .islamicUmmAlQura); c.timeZone = TimeZone(identifier: "Asia/Dubai") ?? .current
        let d = c.dateComponents([.month, .day], from: Date())
        return (d.month ?? 0, d.day ?? 0)
    }
    var body: some View {
        let h = hijri
        let active = (cfg?["active"] as? Bool) == true || h.0 == 9
        let soon = !active && h.0 == 8 && h.1 >= 20
        Group {
            if active || soon {
                NtCard {
                    HStack {
                        Heading(active ? "Ramadan Mubarak" : "Ramadan is coming")
                        Spacer()
                        if (cfg?["confirmed"] as? Bool) == true { TagChip("Moon sighted") }
                    }
                    if active {
                        HStack(spacing: fit(10)) {
                            box("Sehri ends", RamadanCard.hm(fajr))
                            box("Iftar", RamadanCard.hm(maghrib))
                        }
                        Note("Sehri and Iftar reminders: keep the Fajr and Maghrib prayer alerts on below.")
                    } else {
                        Note("We will notify you as soon as the crescent moon sighting is officially confirmed in the UAE.")
                    }
                    if let head = cfg?["headline"] as? String, !head.isEmpty { Note(head + " — " + (cfg?["source"] as? String ?? "")) }
                }
            }
        }
        .task { cfg = try? await Graph.db.document("config/ramadan").getDocument().data() }
    }
    private func box(_ t: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(t).font(.nt(size: 12)).foregroundColor(.muted)
            Text(v).font(.nt(size: 18, weight: .bold)).foregroundColor(.brandText)
        }.padding(fit(12)).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: fit(14)).fill(Color.lavenderChip))
    }
}
