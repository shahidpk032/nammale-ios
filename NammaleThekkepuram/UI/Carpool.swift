import SwiftUI

// Port of ui/Carpool.kt (2.0.4): work / school carpool (home tile "Carpool"). Members offer a ride (from, to, time, seats)
// or ask "anyone going from X to Y at this time?". Contact is Call / WhatsApp with a tailored intro, like every post.
// Posts go through admin approval like all other posts.
struct CarpoolScreen: View {
    @EnvironmentObject var nav: Nav
    @StateObject private var vm = FeedModel(cats: [Cat.carpoolOffer.rawValue, Cat.carpoolRequest.rawValue])
    @State private var filter = "All"
    @State private var query = ""
    @State private var searchOpen = false
    @State private var emirate = "All"   // 2.8.0

    var body: some View {
        Screen("Carpool", onBack: { nav.back() }, subtitle: sectionSubtitle("carpool"), showGlobalSearch: false, actions: {
            HeaderSearchLensButton308(isOpen: $searchOpen, query: $query)
        }) {
            NtCard {
                Heading("Going to work or school?")
                Note("Offer the free seats in your car, or ask if anyone is going your way. Share the fuel cost between you.")
                HStack(spacing: fit(10)) {
                    Pill(text: "Offer a ride", filled: true, expand: true) { nav.go(.create(cat: Cat.carpoolOffer.rawValue, share: false, edit: nil)) }
                    Pill(text: "Find a ride", filled: false, expand: true) { nav.go(.create(cat: Cat.carpoolRequest.rawValue, share: false, edit: nil)) }
                }
            }
            ExpandableSearchBar308(placeholder: "Search area, e.g. Al Nahda", text: $query, isOpen: $searchOpen)
            ChipRow(options: ["All", "Offers", "Requests"], selected: filter) { filter = $0 }
            V280EmirateChips(selected: $emirate)
            if let all = vm.posts {
                let q = query.trimmed
                let list = all.filter { p in
                    (emirate == "All" || emirateName(V280Emirate.norm(p.emirate)) == emirate) &&
                    (filter == "All" || (filter == "Offers") == (p.cat == .carpoolOffer)) &&
                    (q.isEmpty || [p.title, p.description, p.area, postFacts(p)].contains { $0.localizedCaseInsensitiveContains(q) })
                }.sorted { $0.createdAt > $1.createdAt }   // 19 Dec 2026 (Mohamed): newest first (was same emirate first)
                if list.isEmpty { Empty("No carpool posts yet. Offer a ride or ask for one.") }
                PagedList(list, resetKey: "\(emirate)|\(filter)|\(q)") { p in
                    PostCard(p: p, onOpen: { nav.go(.post(p.id)) }, onCall: { Outbound.call(p.contactPhone) },
                             onWhatsApp: { Outbound.whatsApp(p.contactPhone, Outbound.introFor(p)) })
                }
            } else {
                ProgressView().tint(.accentText)
            }
            Note("For safety, meet in public places and share your trip with family. Pick-up & drop for school children is under School.")
        }
        .fab(Route?.none)
    }
}
