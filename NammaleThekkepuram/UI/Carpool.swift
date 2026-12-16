import SwiftUI

// Port of ui/Carpool.kt (2.0.4): work / school carpool (home tile "Carpool"). Members offer a ride (from, to, time, seats)
// or ask "anyone going from X to Y at this time?". Contact is Call / WhatsApp with a tailored intro, like every post.
// Posts go through admin approval like all other posts.
struct CarpoolScreen: View {
    @EnvironmentObject var nav: Nav
    @StateObject private var vm = FeedModel(cats: [Cat.carpoolOffer.rawValue, Cat.carpoolRequest.rawValue])
    @State private var filter = "All"
    @State private var query = ""
    @State private var emirate = "All"   // 2.8.0

    var body: some View {
        Screen("Carpool", onBack: { nav.back() }) {
            NtCard {
                Heading("Going to work or school?")
                Note("Offer the free seats in your car, or ask if anyone is going your way. Share the fuel cost between you.")
                HStack(spacing: 10) {
                    Pill(text: "Offer a ride", filled: true, expand: true) { nav.go(.create(cat: Cat.carpoolOffer.rawValue, share: false, edit: nil)) }
                    Pill(text: "Find a ride", filled: false, expand: true) { nav.go(.create(cat: Cat.carpoolRequest.rawValue, share: false, edit: nil)) }
                }
            }
            Field("Search area, e.g. Al Nahda", $query)
            ChipRow(options: ["All", "Offers", "Requests"], selected: filter) { filter = $0 }
            V280EmirateChips(selected: $emirate)
            if let all = vm.posts {
                let q = query.trimmed
                let myEm = V280Emirate.code()
                let list = all.filter { p in
                    (emirate == "All" || emirateName(V280Emirate.norm(p.emirate)) == emirate) &&
                    (filter == "All" || (filter == "Offers") == (p.cat == .carpoolOffer)) &&
                    (q.isEmpty || [p.title, p.description, p.area, postFacts(p)].contains { $0.localizedCaseInsensitiveContains(q) })
                }.enumerated().sorted { a, b in   // 2.8.0 same emirate first, otherwise newest order kept
                    let sa = V280Emirate.same(a.element.emirate, myEm), sb = V280Emirate.same(b.element.emirate, myEm)
                    return sa != sb ? sa : a.offset < b.offset
                }.map { $0.element }
                if list.isEmpty { Empty("No carpool posts yet. Offer a ride or ask for one.") }
                ForEach(list) { p in
                    PostCard(p: p, onOpen: { nav.go(.post(p.id)) }, onCall: { Outbound.call(p.contactPhone) },
                             onWhatsApp: { Outbound.whatsApp(p.contactPhone, Outbound.introFor(p)) })
                }
            } else {
                ProgressView().tint(.violet)
            }
            Note("For safety, meet in public places and share your trip with family. Pick-up & drop for school children is under School.")
        }
        .fab(Route?.none)
    }
}
