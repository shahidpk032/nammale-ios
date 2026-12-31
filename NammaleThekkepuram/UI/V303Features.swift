import SwiftUI
import Combine

private let purpleDeep303 = Color(argb: 0xFF20025A)
private let purpleGloss303 = Color(argb: 0xFF50139E)
private let mintOnline303 = Color(argb: 0xFF5CE1A8)
private let goldAccent303 = Color(argb: 0xFFFFD54F)

private func gstNowLabel303() -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = TimeZone(identifier: "Asia/Dubai")
    f.dateFormat = "dd MMM · hh:mm:ss a"
    return f.string(from: Date()) + " GST"
}

@MainActor private func openDirections303(_ offer: MemberOffer303) {
    let urlStr: String
    if offer.mapUrl.hasPrefix("http://") || offer.mapUrl.hasPrefix("https://") {
        urlStr = offer.mapUrl
    } else if let lat = offer.lat, let lng = offer.lng {
        urlStr = "https://maps.apple.com/?daddr=\(lat),\(lng)"
    } else {
        let q = [offer.businessName, offer.emirate, "UAE"]
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            .joined(separator: ", ")
            .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        urlStr = "https://maps.apple.com/?q=\(q)"
    }
    Outbound.openUrl(urlStr)
}

// =====================================================================================
// 1. Online Members Sheet (tappable Home online pill)
// =====================================================================================
struct OnlineMembersSheet303: View {
    @Environment(\.dismiss) private var dismiss
    @State private var loading = true
    @State private var data: OnlineList303? = nil
    @State private var query = ""
    @State private var visibleCount = 60

    private func reload() {
        Task {
            loading = true
            let result = await V303Api.online()
            data = result
            if let result = result { OnlineCache295.syncFromSheet(result.count) }
            loading = false
        }
    }

    private var filtered: [OnlineMember303] {
        let all = data?.members ?? []
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return all }
        return all.filter { m in
            m.name.lowercased().contains(q) ||
                m.houseName.lowercased().contains(q) ||
                m.city.lowercased().contains(q) ||
                m.emirate.lowercased().contains(q) ||
                emirateName(m.emirate).lowercased().contains(q)
        }
    }

    var body: some View {
        let matches = filtered
        let shown = Array(matches.prefix(visibleCount))
        NavigationStack {
            VStack(spacing: 0) {
                if let d = data, !d.members.isEmpty {
                    HStack(spacing: fit(8)) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: fit(14), weight: .medium))
                            .foregroundColor(.muted)
                        TextField("Search name, Tharavad, or city", text: $query)
                            .font(.nt(size: 14))
                            .textInputAutocapitalization(.never)
                            .disableAutocorrection(true)
                            .onChange(of: query) { _ in visibleCount = 60 }
                        if !query.isEmpty {
                            Button { query = ""; visibleCount = 60 } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: fit(15)))
                                    .foregroundColor(.muted)
                            }
                        }
                    }
                    .padding(.horizontal, fit(12))
                    .padding(.vertical, fit(10))
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.soft))
                    .padding(.horizontal, fit(16))
                    .padding(.top, fit(10))
                    .padding(.bottom, fit(6))
                }
                Group {
                    if loading && data == nil {
                        VStack { Spacer(); ProgressView(); Spacer() }
                    } else if let d = data, !d.members.isEmpty {
                        if matches.isEmpty {
                            VStack(spacing: fit(8)) {
                                Spacer()
                                Text("No matching online members.")
                                    .font(.nt(size: 14))
                                    .foregroundColor(.muted)
                                Spacer()
                            }
                        } else {
                            List {
                                ForEach(shown) { m in
                                    HStack(spacing: fit(12)) {
                                        ZStack {
                                            Circle().fill(purpleGloss303.opacity(0.14)).frame(width: fit(38), height: fit(38))
                                            Text(Pay.initials(m.name).ifBlank("M"))
                                                .font(.head(13))
                                                .foregroundColor(purpleDeep303)
                                        }
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(m.name)
                                                .font(.nt(size: 14.5, weight: .semibold))
                                                .foregroundColor(.headingInk)
                                                .lineLimit(1)
                                            let loc = m.city.isBlank ? emirateName(m.emirate) : m.city
                                            let sub = [m.houseName, loc].filter { !$0.isBlank }.joined(separator: " · ")
                                            if !sub.isBlank {
                                                Text(sub).font(.nt(size: 12)).foregroundColor(.muted).lineLimit(1)
                                            }
                                        }
                                        Spacer()
                                        Circle().fill(mintOnline303).frame(width: fit(8), height: fit(8))
                                    }
                                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                                }
                                if matches.count > shown.count {
                                    SecondaryButton("Load more (\(matches.count - shown.count) left)") {
                                        visibleCount += 60
                                    }
                                    .listRowSeparator(.hidden)
                                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 16, trailing: 16))
                                }
                            }
                            .listStyle(.plain)
                            .scrollIndicators(.hidden)   // 3.0.3: no visible scroll bars
                            .refreshable {
                                let result = await V303Api.online()
                                data = result
                                if let result = result { OnlineCache295.syncFromSheet(result.count) }
                            }
                        }
                    } else {
                        VStack(spacing: fit(8)) {
                            Spacer()
                            Text("You are currently online.")
                                .font(.nt(size: 14))
                                .foregroundColor(.muted)
                            Spacer()
                        }
                    }
                }
            }
            .navigationTitle(data.map { "\($0.count) online now" } ?? "Online now")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { reload() } label: { Image(systemName: "arrow.clockwise") }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .task { reload() }
        }
    }
}

// =====================================================================================
// 2. Credit-Card Style Member Card (horizontal, white logo, glossy purple, live GST)
// =====================================================================================
private struct GstLiveClock303: View {
    let font: Font
    let color: Color
    @State private var text = gstNowLabel303()
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    var body: some View {
        Text(text).font(font).foregroundColor(color).lineLimit(1)
            .onReceive(timer) { _ in text = gstNowLabel303() }
    }
}

struct MemberCardCreditView303: View {
    @EnvironmentObject var session: Session
    var onOpenFull: (() -> Void)? = nil

    @State private var card: MemberCardInfo? = nil
    @State private var flipped = false
    @State private var enlargeQr = false
    // 3.0.3: live clock isolated in GstLiveClock303 so the card and QR never re-render every second

    private var payload: String {
        guard let me = session.state.user else { return "" }
        if let code = card?.code, !code.isBlank { return Pay.qrPayload(me.uid, code) }
        return Pay.qrPayload(me.uid, String(me.uid.prefix(8)).uppercased())
    }

    var body: some View {
        let me = session.state.user
        VStack(spacing: fit(8)) {
            ZStack {
                BrandGloss()

                if !flipped {
                    VStack(spacing: fit(12)) {
                        HStack {
                            Image("LogoWhite")
                                .resizable()
                                .scaledToFit()
                                .frame(height: fit(28))
                            Spacer(minLength: 8)
                            HStack(spacing: fit(4)) {
                                Circle().fill(mintOnline303).frame(width: fit(6), height: fit(6))
                                GstLiveClock303(font: .nt(size: 10, weight: .semibold), color: .white)
                            }
                            .padding(.horizontal, fit(9))
                            .padding(.vertical, fit(4))
                            .background(Capsule().fill(Color.white.opacity(0.16)))
                        }

                        HStack(alignment: .center, spacing: fit(12)) {
                            VStack(alignment: .leading, spacing: fit(3)) {
                                HStack(spacing: fit(5)) {
                                    Text((me?.fullName ?? "").ifBlank("Member"))
                                        .font(.head(18))
                                        .foregroundColor(.white)
                                        .fixedSize(horizontal: false, vertical: true)   // 3.2.0: a long name wraps, it is never cut
                                    Image(systemName: "checkmark.seal.fill")
                                        .font(.system(size: fit(14)))
                                        .foregroundColor(goldAccent303)
                                }
                                if let house = me?.houseName, !house.isBlank {
                                    Text(house)
                                        .font(.nt(size: 13, weight: .medium))
                                        .foregroundColor(.white.opacity(0.88))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                let loc = [me?.area ?? "", emirateName(me?.emirate ?? "")]
                                    .filter { !$0.isBlank }
                                    .reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
                                    .joined(separator: ", ")
                                if !loc.isBlank {
                                    Text(loc)
                                        .font(.nt(size: 11.5))
                                        .foregroundColor(.white.opacity(0.72))
                                        .lineLimit(1)
                                }
                                let idLabel = (card?.memberNo.isBlank == false ? card!.memberNo : String((me?.uid ?? "").prefix(8)).uppercased()).ifBlank("—")
                                Text("ID: " + idLabel)
                                    .font(.nt(size: 11.5, weight: .bold))
                                    .foregroundColor(goldAccent303)
                                    .padding(.top, fit(3))
                            }
                            Spacer(minLength: 4)
                            if !payload.isBlank {
                                Button { enlargeQr = true } label: {
                                    QrImage(payload: payload, size: 66)
                                        .padding(fit(5))
                                        .background(RoundedRectangle(cornerRadius: fit(12)).fill(Color.white))
                                }
                                .buttonStyle(PressStyle320())
                            }
                        }

                        HStack(spacing: fit(8)) {
                            Button { enlargeQr = true } label: {
                                Text("Enlarge QR")
                                    .font(.nt(size: 12, weight: .semibold))
                                    .foregroundColor(.white)
                                    .lineLimit(1).minimumScaleFactor(0.7)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, fit(7))
                                    .background(Capsule().fill(Color.white.opacity(0.16)))
                            }
                            .buttonStyle(PressStyle320())
                            Button { withAnimation(.easeInOut(duration: 0.25)) { flipped = true } } label: {
                                Text("Flip for Emergency")
                                    .font(.nt(size: 12, weight: .semibold))
                                    .foregroundColor(.white)
                                    .lineLimit(1).minimumScaleFactor(0.7)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, fit(7))
                                    .background(Capsule().fill(Color.white.opacity(0.16)))
                            }
                            .buttonStyle(PressStyle320())
                        }
                    }
                    .padding(fit(16))
                } else {
                    VStack(alignment: .leading, spacing: fit(10)) {
                        HStack {
                            Text("EMERGENCY INFO")
                                .font(.nt(size: 12, weight: .bold))
                                .foregroundColor(goldAccent303)
                            Spacer()
                            GstLiveClock303(font: .nt(size: 10), color: .white.opacity(0.8))
                        }
                        HStack(alignment: .top, spacing: fit(14)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Blood Group").font(.nt(size: 11)).foregroundColor(.white.opacity(0.7))
                                Text((me?.bloodGroup ?? "").ifBlank("Not set")).font(.head(17)).foregroundColor(.white)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Emergency Contact").font(.nt(size: 11)).foregroundColor(.white.opacity(0.7))
                                Text((me?.emergencyContactName ?? "").ifBlank("Not set")).font(.nt(size: 14, weight: .semibold)).foregroundColor(.white).lineLimit(1)
                                if let ep = me?.emergencyContactPhone, !ep.isBlank {
                                    Text(ep).font(.nt(size: 13, weight: .medium)).foregroundColor(goldAccent303)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Button { withAnimation(.easeInOut(duration: 0.25)) { flipped = false } } label: {
                            Text("Back to Member Card")
                                .font(.nt(size: 12, weight: .semibold))
                                .foregroundColor(.white)
                                .lineLimit(1).minimumScaleFactor(0.7)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, fit(7))
                                .background(Capsule().fill(Color.white.opacity(0.18)))
                        }
                        .buttonStyle(PressStyle320())
                    }
                    .padding(fit(16))
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: Corner.card))
            .onTapGesture { onOpenFull?() }
        }
        .task(id: me?.uid) {
            if me != nil { card = await V240Api.card() }
        }

        .sheet(isPresented: $enlargeQr) {
            VStack(spacing: fit(12)) {
                Text((me?.fullName ?? "").ifBlank("Member Card"))
                    .font(.head(18))
                    .foregroundColor(purpleDeep303)
                Text("ID: " + (card?.memberNo.isBlank == false ? card!.memberNo : String((me?.uid ?? "").prefix(8)).uppercased()))
                    .font(.nt(size: 13))
                    .foregroundColor(.muted)
                if !payload.isBlank {
                    QrImage(payload: payload, size: 230)
                        .padding(fit(12))
                        .background(RoundedRectangle(cornerRadius: fit(16)).fill(Color.white))
                }
                GstLiveClock303(font: .nt(size: 12, weight: .semibold), color: purpleGloss303)
                Pill(text: "Close", filled: true) { enlargeQr = false }
                    .padding(.top, fit(6))
            }
            .padding(fit(24))
            .presentationDetents([.medium])
        }
    }
}

// =====================================================================================
// 3. Exclusive Member Offers + "+ Post an Offer" + Admin Approval ("Are you sure?")
// =====================================================================================
struct ExclusiveOffersSection303: View {
    var refreshTrigger: Int = 0
    @State private var bundle: OffersBundle303? = nil
    @State private var loading = true
    @State private var selectedCat = "All"
    @State private var showPostSheet = false
    @State private var confirmSpec: ConfirmSpec? = nil

    private func load() {
        Task {
            loading = true
            bundle = await V303Api.offers()
            loading = false
        }
    }

    var body: some View {
        let cats = ["All"] + (bundle?.categories ?? [])
        let filtered: [MemberOffer303] = {
            let all = bundle?.offers ?? []
            if selectedCat == "All" { return all }
            return all.filter { $0.category.caseInsensitiveCompare(selectedCat) == .orderedSame }
        }()

        VStack(alignment: .leading, spacing: fit(10)) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Exclusive Member Offers")
                        .font(.head(16.5))
                        .foregroundColor(.headingInk)
                    Text("Show your Member Card to claim")
                        .font(.nt(size: 12))
                        .foregroundColor(.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)   // 3.0.3: flexible text column beside the Post an Offer pill
                Spacer(minLength: 8)
                Button { showPostSheet = true } label: {
                    HStack(spacing: fit(4)) {
                        Image(systemName: "plus")
                            .font(.system(size: fit(12), weight: .bold))
                        Text("Post an Offer")
                            .font(.nt(size: 12.5, weight: .semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, fit(12))
                    .padding(.vertical, fit(7))
                    .background(Capsule().fill(purpleGloss303))
                }
                .buttonStyle(PressStyle320())
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: fit(7)) {
                    ForEach(cats, id: \.self) { c in
                        let active = selectedCat.caseInsensitiveCompare(c) == .orderedSame
                        Button { selectedCat = c } label: {
                            Text(c)
                                .font(.nt(size: 12, weight: active ? .semibold : .medium))
                                .foregroundColor(active ? .white : .headingInk)
                                .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, fit(12))
                                .padding(.vertical, fit(6))
                                .background(Capsule().fill(active ? purpleGloss303 : Color.soft))
                        }
                        .buttonStyle(PressStyle320())
                    }
                }
            }

            // Admin pending offers
            if bundle?.isAdmin == true, let pending = bundle?.pendingOffers, !pending.isEmpty {
                NtCard {
                    VStack(alignment: .leading, spacing: fit(8)) {
                        Text("Pending Offer Approvals (\(pending.count))")
                            .font(.nt(size: 13.5, weight: .bold))
                            .foregroundColor(purpleGloss303)
                        ForEach(pending, id: \.id) { o in
                            VStack(alignment: .leading, spacing: fit(4)) {
                                Text("\(o.businessName) · \(o.category)").font(.nt(size: 13.5, weight: .bold)).foregroundColor(.headingInk)
                                Text(o.title + (o.discount.isBlank ? "" : " (\(o.discount))")).font(.nt(size: 13)).foregroundColor(.headingInk)
                                if !o.description.isBlank { Text(o.description).font(.nt(size: 12)).foregroundColor(.muted) }
                                Text("Submitted by \(o.submittedByName)").font(.nt(size: 11)).foregroundColor(.muted)
                                HStack(spacing: fit(8)) {
                                    Pill(text: "Approve", filled: true, expand: true) {
                                        confirmSpec = ConfirmSpec(
                                            title: "Approve this offer?",
                                            text: "Are you sure you want to publish \"\(o.title)\" by \(o.businessName) for all members?",
                                            confirm: "Approve"
                                        ) {
                                            Task {
                                                let ok = await V303Api.moderateOffer(offerId: o.id, action: "approve")
                                                Toast.show(ok ? "Offer approved." : "Could not approve offer.")
                                                load()
                                            }
                                        }
                                    }
                                    Pill(text: "Reject", filled: false, expand: true) {
                                        confirmSpec = ConfirmSpec(
                                            title: "Reject this offer?",
                                            text: "Are you sure you want to reject \"\(o.title)\" by \(o.businessName)?",
                                            confirm: "Reject"
                                        ) {
                                            Task {
                                                let ok = await V303Api.moderateOffer(offerId: o.id, action: "reject")
                                                Toast.show(ok ? "Offer rejected." : "Could not reject offer.")
                                                load()
                                            }
                                        }
                                    }
                                }
                                .padding(.top, fit(4))
                            }
                            .padding(fit(10))
                            .background(RoundedRectangle(cornerRadius: fit(12)).fill(Color.soft))
                        }
                    }
                }
            }

            if loading && bundle == nil {
                HStack { Spacer(); ProgressView(); Spacer() }.padding(.vertical, fit(16))
            } else if filtered.isEmpty {
                NtCard {
                    VStack(spacing: fit(5)) {
                        Text("No offers in this category yet.")
                            .font(.nt(size: 14, weight: .semibold))
                            .foregroundColor(.headingInk)
                        Text("Own a business? Tap + Post an Offer to share a member discount.")
                            .font(.nt(size: 12.5))
                            .foregroundColor(.muted)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                }
            } else {
                PagedList(filtered, resetKey: selectedCat) { offer in
                    NtCard {
                        VStack(alignment: .leading, spacing: fit(6)) {
                            HStack {
                                Text(offer.category)
                                    .font(.nt(size: 11, weight: .semibold))
                                    .foregroundColor(purpleGloss303)
                                Spacer()
                                if !offer.discount.isBlank {
                                    Text(offer.discount)
                                        .font(.nt(size: 11.5, weight: .bold))
                                        .foregroundColor(purpleDeep303)
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                        .padding(.horizontal, fit(9))
                                        .padding(.vertical, fit(3))
                                        .background(Capsule().fill(purpleGloss303.opacity(0.12)))
                                }
                            }
                            Text(offer.businessName).font(.head(15.5)).foregroundColor(.headingInk)
                            Text(offer.title).font(.nt(size: 14, weight: .semibold)).foregroundColor(.headingInk)
                            if !offer.description.isBlank {
                                Text(offer.description).font(.nt(size: 12.5)).foregroundColor(.muted)
                            }
                            let meta = [
                                offer.emirate.isBlank ? nil : offer.emirate,
                                offer.validUntil.isBlank ? nil : "Valid until \(offer.validUntil)",
                            ].compactMap { $0 }.joined(separator: " · ")
                            if !meta.isBlank {
                                Text(meta).font(.nt(size: 11.5)).foregroundColor(.muted)
                            }
                            HStack(spacing: fit(8)) {
                                Pill(text: "Directions", filled: true, expand: true) {
                                    openDirections303(offer)
                                }
                                if !offer.whatsapp.isBlank || !offer.phone.isBlank {
                                    Pill(text: "WhatsApp", filled: false, expand: true) {
                                        let num = (offer.whatsapp.isBlank ? offer.phone : offer.whatsapp).filter { $0.isNumber }
                                        Outbound.openUrl("https://wa.me/\(num)")
                                    }
                                }
                                if bundle?.isAdmin == true {
                                    Pill(text: "Delete", filled: false) {
                                        confirmSpec = ConfirmSpec(
                                            title: "Delete this offer?",
                                            text: "Are you sure you want to remove \"\(offer.title)\" by \(offer.businessName)? This cannot be undone.",
                                            confirm: "Delete"
                                        ) {
                                            Task {
                                                let ok = await V303Api.moderateOffer(offerId: offer.id, action: "delete")
                                                Toast.show(ok ? "Offer deleted." : "Could not delete offer.")
                                                load()
                                            }
                                        }
                                    }
                                }
                            }
                            .padding(.top, fit(4))
                        }
                    }
                }
            }
        }
        .task(id: refreshTrigger) { load() }
        .sheet(isPresented: $showPostSheet) {
            PostOfferSheet303(existingCategories: bundle?.categories ?? []) {
                showPostSheet = false
                load()
            }
        }
        .confirm($confirmSpec)
    }
}

struct PostOfferSheet303: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var session: Session
    let existingCategories: [String]
    let onSubmitted: () -> Void

    @State private var businessName = ""
    @State private var title = ""
    @State private var discount = ""
    @State private var selectedCategory = ""
    @State private var customCategory = ""
    @State private var customAdded: [String] = []
    @State private var description = ""
    @State private var validUntil = ""
    @State private var mapUrl = ""
    @State private var phone = ""
    @State private var emirate = "Dubai"
    @State private var busy = false
    @State private var err = ""

    private var allCategories: [String] {
        var seen = Set<String>()
        var out: [String] = []
        for c in existingCategories + customAdded {
            let k = c.lowercased()
            if !seen.contains(k) { seen.insert(k); out.append(c) }
        }
        return out
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Offer Details") {
                    TextField("Business Name *", text: $businessName)
                    TextField("Offer Headline * (e.g. 15% off dine-in)", text: $title)
                    TextField("Discount Badge (e.g. 15% OFF)", text: $discount)
                    TextField("Details / Terms", text: $description, axis: .vertical).lineLimit(2...4)
                    TextField("Valid Until (e.g. 31 Mar 2027)", text: $validUntil)
                }
                Section("Category *") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: fit(6)) {
                            ForEach(allCategories, id: \.self) { c in
                                let active = selectedCategory.caseInsensitiveCompare(c) == .orderedSame
                                Button { selectedCategory = c } label: {
                                    Text(c)
                                        .font(.nt(size: 12, weight: active ? .semibold : .medium))
                                        .foregroundColor(active ? .white : .headingInk)
                                        .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                                        .padding(.horizontal, fit(11))
                                        .padding(.vertical, fit(6))
                                        .background(Capsule().fill(active ? purpleGloss303 : Color.soft))
                                }
                                .buttonStyle(PressStyle320())
                            }
                        }
                    }
                    HStack {
                        TextField("Add custom category", text: $customCategory)
                        Button("Add") {
                            let c = customCategory.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !c.isEmpty {
                                customAdded.append(c)
                                selectedCategory = c
                                customCategory = ""
                            }
                        }
                        .disabled(customCategory.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                Section("Location & Contact") {
                    TextField("Location Map Pin / Google Maps Link", text: $mapUrl)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                    TextField("WhatsApp / Contact Phone", text: $phone)
                        .keyboardType(.phonePad)
                    TextField("Emirate / Area", text: $emirate)
                }
                if !err.isBlank {
                    Section { Text(err).foregroundColor(.red).font(.nt(size: 13)) }
                }
                Section {
                    Button {
                        submit()
                    } label: {
                        HStack {
                            Spacer()
                            Text(busy ? "Sending..." : "Submit for Admin Approval")
                                .font(.nt(size: 15, weight: .semibold))
                            Spacer()
                        }
                    }
                    .disabled(busy)
                }
            }
            .scrollIndicators(.hidden)   // 3.0.3: no visible scroll bars
            .navigationTitle("Post an Offer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(busy)
                }
            }
            .onAppear {
                if let me = session.state.user {
                    if businessName.isBlank { businessName = me.businessName }
                    if mapUrl.isBlank { mapUrl = me.businessMapUrl }
                    if phone.isBlank { phone = me.phone }
                    if !me.emirate.isBlank { emirate = emirateName(me.emirate) }
                }
                if selectedCategory.isBlank { selectedCategory = existingCategories.first ?? "Dining & Cafes" }
            }
        }
    }

    private func submit() {
        guard !busy else { return }
        if businessName.isBlank || title.isBlank || selectedCategory.isBlank {
            err = "Please enter business name, offer headline, and category."
            return
        }
        busy = true
        err = ""
        Task {
            let coords = GoogleMapsLinkParser.parseCoords(mapUrl)
            let (ok, msg) = await V303Api.submitOffer(
                businessName: businessName,
                title: title,
                discount: discount,
                category: selectedCategory,
                description: description,
                validUntil: validUntil,
                mapUrl: mapUrl,
                lat: coords?.0,
                lng: coords?.1,
                phone: phone,
                whatsapp: phone,
                emirate: emirate
            )
            busy = false
            if ok {
                Toast.show(msg)
                onSubmitted()
                dismiss()
            } else {
                err = msg
            }
        }
    }
}

// =====================================================================================
// 4. Daily 60-Second Challenge Quiz (Home Card + Screen + Leaderboards)
// =====================================================================================
struct DailyQuizHomeCard303: View {
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: fit(10)) {
                ZStack {
                    Circle().fill(Color.white.opacity(0.16)).frame(width: fit(36), height: fit(36))
                    Image(systemName: "trophy")
                        .font(.system(size: fit(17)))
                        .foregroundColor(goldAccent303)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Daily 60-Second Challenge")
                        .font(.head(14))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text("5 daily questions · Heritage, Islamic & UAE")
                        .font(.nt(size: 11.5))
                        .foregroundColor(.white.opacity(0.84))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text("Play")
                    .font(.nt(size: 12, weight: .bold))
                    .foregroundColor(purpleDeep303)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: true)
                    .padding(.horizontal, fit(14))
                    .padding(.vertical, fit(6))
                    .background(Capsule().fill(goldAccent303))
                    .layoutPriority(2)
            }
            .padding(.horizontal, fit(12))
            .padding(.vertical, fit(10))
            .background(
                BrandGloss(light: goldAccent303)
            )
        }
        .buttonStyle(PressStyle320())
    }
}

struct DailyQuizScreen303: View {
    @EnvironmentObject var nav: Nav
    @State private var tab = 0
    @State private var loading = true
    @State private var today: QuizToday303? = nil
    @State private var lb: QuizLeaderboard303? = nil

    @State private var started = false
    @State private var qIndex = 0
    @State private var answers: [Int] = []
    @State private var remainingSec = 60
    @State private var startedAtMs: Int64 = 0
    @State private var submitting = false
    @State private var submitRes: QuizSubmitResult303? = nil

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private func loadAll() async {
        loading = true
        async let t = V303Api.quizToday()
        async let l = V303Api.quizLeaderboard()
        today = await t
        lb = await l
        loading = false
    }

    private func finishQuiz(_ finalAnswers: [Int]) {
        guard let t = today, !submitting, submitRes == nil else { return }
        submitting = true
        started = false
        let elapsed = min(60_000, max(1_000, nowMs() - startedAtMs))
        var padded = finalAnswers
        while padded.count < t.questions.count { padded.append(-1) }
        Task {
            submitRes = await V303Api.quizSubmit(dateKey: t.dateKey, answers: padded, elapsedMs: elapsed)
            submitting = false
            lb = await V303Api.quizLeaderboard()
            today = await V303Api.quizToday()
        }
    }

    var body: some View {
        Screen("60-Second Challenge", onBack: { nav.back() }) {
            HStack(spacing: fit(6)) {
                ForEach(Array(["Today's Quiz", "Top Members", "Tharavadu"].enumerated()), id: \.offset) { idx, label in
                    let active = tab == idx
                    Button { tab = idx } label: {
                        Text(label)
                            .font(.nt(size: 12.5, weight: .semibold))
                            .foregroundColor(active ? .white : .headingInk)
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, fit(8))
                            .background(Capsule().fill(active ? purpleGloss303 : Color.soft))
                    }
                    .buttonStyle(PressStyle320())
                }
            }

            if loading && today == nil {
                HStack { Spacer(); ProgressView(); Spacer() }.padding(.vertical, fit(40))
            } else if tab == 0 {
                if let t = today {
                    if submitRes != nil || t.myAttempt != nil {
                        let sc = submitRes?.score ?? t.myAttempt?.score ?? 0
                        let cor = submitRes?.correct ?? t.myAttempt?.correct ?? 0
                        let tot = submitRes?.total ?? t.myAttempt?.total ?? 5
                        let sec = Int((submitRes?.elapsedMs ?? t.myAttempt?.elapsedMs ?? 0) / 1000)
                        VStack(spacing: fit(6)) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: fit(34)))
                                .foregroundColor(mintOnline303)
                            Text("Today's Challenge Complete!").font(.head(18)).foregroundColor(.white)
                            Text("\(sc) pts").font(.head(32)).foregroundColor(goldAccent303)
                            Text("\(cor) / \(tot) correct · \(sec)s").font(.nt(size: 13.5)).foregroundColor(.white.opacity(0.88))
                            Text("Come back tomorrow for 5 new questions!").font(.nt(size: 12)).foregroundColor(.white.opacity(0.72))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(fit(18))
                        .background(
                            BrandGloss()
                        )

                        ForEach(Array(t.questions.enumerated()), id: \.element.id) { idx, q in
                            let cIdx = (submitRes?.correctAnswers.indices.contains(idx) == true ? submitRes?.correctAnswers[idx] : nil) ?? q.correctIndex
                            NtCard {
                                VStack(alignment: .leading, spacing: fit(4)) {
                                    Text("\(idx + 1). \(q.topic)").font(.nt(size: 11, weight: .semibold)).foregroundColor(purpleGloss303)
                                    Text(q.q).font(.nt(size: 14, weight: .semibold)).foregroundColor(.headingInk)
                                    if let cIdx, q.opts.indices.contains(cIdx) {
                                        Text("Answer: \(q.opts[cIdx])").font(.nt(size: 13, weight: .bold)).foregroundColor(Color(argb: 0xFF1B8A5A))
                                    }
                                }
                            }
                        }
                    } else if !started {
                        NtCard {
                            VStack(alignment: .leading, spacing: fit(10)) {
                                Text("5 Shared Daily Questions").font(.head(17)).foregroundColor(.headingInk)
                                Text("• Kozhikode & Thekkepuram heritage, Islamic knowledge, UAE facts, and Sports.").font(.nt(size: 13)).foregroundColor(.muted)
                                Text("• 60 seconds total — scored on accuracy and speed.").font(.nt(size: 13)).foregroundColor(.muted)
                                Text("• One official attempt per day counts toward the weekly Individual and Tharavadu leaderboards.").font(.nt(size: 13)).foregroundColor(.muted)
                                Pill(text: "Start 60-Second Challenge", filled: true, expand: true) {
                                    answers = []
                                    qIndex = 0
                                    remainingSec = t.timeLimitSec
                                    startedAtMs = nowMs()
                                    started = true
                                }
                            }
                        }
                    } else if t.questions.indices.contains(qIndex) {
                        let q = t.questions[qIndex]
                        HStack {
                            Text("Question \(qIndex + 1) of \(t.questions.count)")
                                .font(.nt(size: 13.5, weight: .bold))
                                .foregroundColor(purpleGloss303)
                            Spacer()
                            HStack(spacing: fit(4)) {
                                Image(systemName: "clock").font(.system(size: fit(11)))
                                Text("\(remainingSec)s").font(.nt(size: 12.5, weight: .bold)).lineLimit(1).fixedSize(horizontal: true, vertical: false)
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, fit(10))
                            .padding(.vertical, fit(4))
                            .background(Capsule().fill(remainingSec <= 10 ? Color(argb: 0xFFC62828) : purpleDeep303))
                        }
                        NtCard {
                            VStack(alignment: .leading, spacing: fit(10)) {
                                Text(q.topic).font(.nt(size: 11.5, weight: .semibold)).foregroundColor(purpleGloss303)
                                Text(q.q).font(.head(16.5)).foregroundColor(.headingInk)
                                ForEach(Array(q.opts.enumerated()), id: \.offset) { optIdx, optText in
                                    Button {
                                        let nextAns = answers + [optIdx]
                                        answers = nextAns
                                        if qIndex + 1 < t.questions.count {
                                            qIndex += 1
                                        } else {
                                            finishQuiz(nextAns)
                                        }
                                    } label: {
                                        Text(optText)
                                            .font(.nt(size: 14.5, weight: .medium))
                                            .foregroundColor(.headingInk)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .padding(.horizontal, fit(14))
                                            .padding(.vertical, fit(13))
                                            .background(RoundedRectangle(cornerRadius: fit(14)).fill(Color.soft))
                                    }
                                    .buttonStyle(PressStyle320())
                                }
                            }
                        }
                    }
                } else {
                    NtCard { Text("Could not load today's quiz. Pull down to try again.").foregroundColor(.muted) }
                }
            } else if tab == 1 {
                let rows = lb?.individual ?? []
                if rows.isEmpty {
                    NtCard { Text("No scores yet this week. Be the first to play!").foregroundColor(.muted) }
                } else {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { idx, r in
                        NtCard {
                            HStack(spacing: fit(10)) {
                                Text("#\(idx + 1)")
                                    .font(.head(15))
                                    .foregroundColor(idx < 3 ? purpleGloss303 : .muted)
                                    .frame(width: fit(32), alignment: .leading)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(r.name).font(.nt(size: 14.5, weight: .semibold)).foregroundColor(.headingInk)
                                    if !r.houseName.isBlank { Text(r.houseName).font(.nt(size: 12)).foregroundColor(.muted) }
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 1) {
                                    Text("\(r.score) pts").font(.nt(size: 14.5, weight: .bold)).foregroundColor(purpleDeep303)
                                    Text("\(r.correct) correct · \(r.daysPlayed)d").font(.nt(size: 11)).foregroundColor(.muted)
                                }
                            }
                        }
                    }
                }
            } else {
                let rows = lb?.tharavadu ?? []
                if rows.isEmpty {
                    NtCard { Text("No Tharavadu scores yet this week. Play to put your Tharavadu on top!").foregroundColor(.muted) }
                } else {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { idx, r in
                        NtCard {
                            HStack(spacing: fit(10)) {
                                Text("#\(idx + 1)")
                                    .font(.head(15))
                                    .foregroundColor(idx < 3 ? purpleGloss303 : .muted)
                                    .frame(width: fit(32), alignment: .leading)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(r.houseName).font(.nt(size: 15, weight: .bold)).foregroundColor(.headingInk)
                                    Text("\(r.membersCount) member(s) · avg \(r.avgScore) pts").font(.nt(size: 12)).foregroundColor(.muted)
                                }
                                Spacer()
                                Text("\(r.totalScore) pts").font(.nt(size: 15, weight: .bold)).foregroundColor(purpleDeep303)
                            }
                        }
                    }
                }
            }
        }
        .refreshable { await loadAll() }
        .task { await loadAll() }
        .onReceive(timer) { _ in
            guard started else { return }
            if remainingSec > 1 {
                remainingSec -= 1
            } else {
                remainingSec = 0
                finishQuiz(answers)
            }
        }
    }
}
