import SwiftUI

/// On-device persistence for the 7 pinned Home category routes (zero network reads).
enum HomeTilesPrefs296 {
    private static let key = "v296_home_tiles_routes"

    static func load() -> [String]? {
        guard let raw = UserDefaults.standard.string(forKey: key), !raw.isEmpty else { return nil }
        let list = raw.split(separator: "|").map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return list.isEmpty ? nil : list
    }

    static func save(_ routes: [String]) {
        UserDefaults.standard.set(routes.joined(separator: "|"), forKey: key)
    }

    static func reset() {
        UserDefaults.standard.removeObject(forKey: key)
    }

    static func isCustomized(_ current: [String]) -> Bool {
        current != HomeTilesLogic296.defaultHomeRoutes
    }
}

func moreTile296() -> Tile {
    Tile(label: "More", emoji: "⊞", tint: .lav, route: HomeTilesLogic296.moreRoute)
}

/// 2.9.6: "More" categories sheet showing the remaining 9 categories in the exact same
/// circular tile grid style as Home, with each tile's unread badge and Swap-to-Pin support.
struct MoreCategoriesSheet296: View {
    let homeTilesList: [Tile]
    let moreTilesList: [Tile]
    let tileCount: (Tile) -> Int
    let isCustomized: Bool
    let onOpenTile: (Tile) -> Void
    let onSwap: (String, Int) -> Void
    let onResetDefault: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var pinMode = false
    @State private var pendingPin: Tile? = nil

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(
                        pinMode
                        ? "Tap any category below to place it on Home (it will replace one of your 7 Home tiles)."
                        : "Tap a category to open it, or press & hold any tile to place it on Home."
                    )
                    .font(.system(size: 12)).foregroundColor(.muted)
                    .padding(.horizontal, 16)

                    let rows = stride(from: 0, to: moreTilesList.count, by: 4).map {
                        Array(moreTilesList[$0..<min($0 + 4, moreTilesList.count)])
                    }
                    VStack(spacing: 10) {
                        ForEach(rows.indices, id: \.self) { rIdx in
                            HStack(alignment: .top, spacing: 0) {
                                ForEach(rows[rIdx]) { t in
                                    moreTileCell(t)
                                }
                                ForEach(0..<(4 - rows[rIdx].count), id: \.self) { _ in
                                    Spacer().frame(maxWidth: .infinity)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 12)

                    if isCustomized {
                        HStack {
                            Spacer()
                            Button("Reset Home tiles to default") {
                                onResetDefault()
                                pinMode = false
                            }
                            .font(.system(size: 12, weight: .medium)).foregroundColor(.muted)
                            .padding(.trailing, 16)
                        }
                    }
                }
                .padding(.vertical, 12)
            }
            .background(Color.lavender.ignoresSafeArea())
            .navigationTitle("More categories")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(pinMode ? "Done" : "Pin to Home") { pinMode.toggle() }
                        .font(.system(size: 14, weight: .semibold)).foregroundColor(.indigo)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Close") { dismiss() }
                        .font(.system(size: 14, weight: .semibold)).foregroundColor(.indigo)
                }
            }
            .confirmationDialog(
                pendingPin.map { "Place \($0.label) on Home — replace which tile?" } ?? "",
                isPresented: Binding(get: { pendingPin != nil }, set: { if !$0 { pendingPin = nil } }),
                titleVisibility: .visible
            ) {
                if let incoming = pendingPin {
                    ForEach(Array(homeTilesList.enumerated()), id: \.offset) { idx, cur in
                        Button("Replace \(cur.label)") {
                            onSwap(incoming.route, idx)
                            pendingPin = nil
                            pinMode = false
                        }
                    }
                    Button("Cancel", role: .cancel) { pendingPin = nil }
                }
            }
        }
    }

    private func moreTileCell(_ t: Tile) -> some View {
        let count = tileCount(t)
        return VStack(spacing: 0) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: tileSymbol(t.route))
                    .font(.system(size: 22, weight: .semibold)).foregroundColor(.indigo)
                    .frame(width: 54, height: 54).background(Circle().fill(t.tint.color))
                if pinMode {
                    Image(systemName: "pin.fill").font(.system(size: 10)).foregroundColor(.white)
                        .frame(width: 20, height: 20).background(Circle().fill(Color.indigo))
                } else if t.locked {
                    Image(systemName: "lock.fill").font(.system(size: 10)).foregroundColor(.white)
                        .frame(width: 20, height: 20).background(Circle().fill(Color.indigo))
                } else if count > 0 {
                    UnreadBadge(n: count).offset(x: 4, y: -2)
                }
            }
            Text(t.label).font(.system(size: 12)).foregroundColor(.ink)
                .multilineTextAlignment(.center).lineLimit(2)
                .padding(.top, 4).padding(.horizontal, 2)
        }
        .padding(.vertical, 6).frame(maxWidth: .infinity).contentShape(Rectangle())
        .onTapGesture {
            if pinMode { pendingPin = t } else { onOpenTile(t) }
        }
        .onLongPressGesture(minimumDuration: 0.45) {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            pendingPin = t
        }
    }
}

/// Formats "yyyy-MM-dd" (e.g. "2027-03-09") into "9 Mar 2027"; falls back to raw or "Community".
func formatEventDate296(_ raw: String, fallback: String = "Community") -> String {
    let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if s.isEmpty { return fallback }
    let parts = s.split(separator: "-")
    if parts.count == 3, let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]), m >= 1, m <= 12 {
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        return "\(d) \(months[m - 1]) \(y)"
    }
    return s
}

/// 2.9.6: Upcoming Events 2-card featured strip placed directly below the 2 rows of Home tiles
/// and above Latest posts. Reads from already-cached posts (zero extra reads). Hidden when 0 pinned.
struct UpcomingEventsStrip296: View {
    let posts: [Post]?
    let onOpen: (Post) -> Void
    var onSeeAll: (() -> Void)? = nil

    var body: some View {
        let pinned = UpcomingEventsLogic296.selectPinned(posts: posts)
        if !pinned.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center) {
                    Text("Upcoming Events")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.ink)
                    Spacer()
                    if let onSeeAll = onSeeAll {
                        Button("See all", action: onSeeAll)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.violet)
                            .padding(.vertical, 2)
                    }
                }
                if pinned.count == 1, let ev = pinned.first {
                    primaryEventCard(ev, fullWidth: true)
                } else {
                    HStack(alignment: .top, spacing: 10) {
                        if let first = pinned.first {
                            primaryEventCard(first, fullWidth: false)
                        }
                        if pinned.count > 1 {
                            secondaryEventCard(pinned[1])
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func primaryEventCard(_ ev: Post, fullWidth: Bool) -> some View {
        let dateRaw = (ev.x["eventDate"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let pillLabel = formatEventDate296(dateRaw)
        let venueRaw = (ev.x["venue"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let venue = venueRaw.isEmpty ? emirateName(ev.emirate) : venueRaw

        return Button { onOpen(ev) } label: {
            VStack(alignment: .leading, spacing: 8) {
                Text(pillLabel)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.white.opacity(0.20)))

                Text(ev.title)
                    .font(.system(size: fullWidth ? 16 : 15, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                Spacer(minLength: 4)

                if fullWidth {
                    HStack(alignment: .center, spacing: 8) {
                        if !venue.isEmpty {
                            Text(venue)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.white.opacity(0.85))
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        Text("Register now →")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(Color(argb: 0xFF20025A))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Color(argb: 0xFFFDD95E)))
                    }
                } else {
                    Text(venue.isEmpty ? "Register now" : "\(venue) · Register now")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white.opacity(0.85))
                        .lineLimit(1)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 134, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(argb: 0xFF20025A), Color(argb: 0xFF5E17EB)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .shadow(color: Color(argb: 0xFF20025A).opacity(0.16), radius: 8, y: 3)
        }
        .buttonStyle(.plain)
    }

    private func secondaryEventCard(_ ev: Post) -> some View {
        let dateRaw = (ev.x["eventDate"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let pillLabel = formatEventDate296(dateRaw)
        let venueRaw = (ev.x["venue"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let venue = venueRaw.isEmpty ? emirateName(ev.emirate) : venueRaw

        return Button { onOpen(ev) } label: {
            VStack(alignment: .leading, spacing: 8) {
                Text(pillLabel)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color(argb: 0xFF20025A)))

                Text(ev.title)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(Color(argb: 0xFF20025A))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                Spacer(minLength: 4)

                Text(venue.isEmpty ? "Save the date" : "\(venue) · Save the date")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Color(argb: 0xFF5B4B7A))
                    .lineLimit(1)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 134, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(argb: 0xFFEDE6FA), Color(argb: 0xFFE0F4FE)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color(argb: 0xFFD5C8F5), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
