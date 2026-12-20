import WebKit
import SwiftUI
import UIKit

/// Gentle Sulaimani & Kozhikode Halwa rain overlay (triggered silently by 7 taps on the Home logo).
struct SulaimaniHalwaOverlay: View {
    let onDismiss: () -> Void
    @State private var fall = false
    private let items = ["☕", "🍬", "☕", "🍬", "☕", "🍬", "☕", "🍬"]

    var body: some View {
        ZStack {
            Color(argb: 0x6620025A).ignoresSafeArea().onTapGesture(perform: onDismiss)
            GeometryReader { g in
                ForEach(0..<items.count, id: \.self) { i in
                    let x = g.size.width * (0.12 + Double(i % 4) * 0.24 + (i >= 4 ? 0.06 : 0))
                    Text(items[i]).font(.system(size: 26))
                        .position(x: x, y: fall ? g.size.height + 30 : -40 - CGFloat(i * 28))
                        .animation(.linear(duration: 2.5).delay(Double(i) * 0.08), value: fall)
                }
            }.allowsHitTesting(false)
            NtCard {
                VStack(spacing: 6) {
                    Text("☕  🍬").font(.system(size: 24))
                    Text("Kozhikode to UAE — Nammale Thekkepuram!")
                        .font(.system(size: 16, weight: .bold)).foregroundColor(.indigo)
                        .multilineTextAlignment(.center)
                }.frame(maxWidth: .infinity)
            }.padding(.horizontal, 24)
        }
        .onAppear {
            fall = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { onDismiss() }
        }
    }
}

/// Tiny plane flying DXB -> CCJ banner (triggered silently by long-pressing the AED -> INR rate chip).
struct DxbToCcjPlaneBanner: View {
    let onDismiss: () -> Void
    @State private var flown = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("DXB").font(.system(size: 12, weight: .bold)).foregroundColor(.white)
                GeometryReader { g in
                    Text("✈️").font(.system(size: 15))
                        .offset(x: flown ? max(0, g.size.width - 24) : 0)
                        .animation(.linear(duration: 2.1), value: flown)
                }.frame(height: 18)
                Text("CCJ · 2,670 km").font(.system(size: 12, weight: .bold)).foregroundColor(.white)
            }
            Text("Next trip home soon, InshaAllah.").font(.system(size: 12)).foregroundColor(.white.opacity(0.92))
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(LinearGradient(colors: [.indigo, .violet], startPoint: .leading, endPoint: .trailing))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 12)
        .onTapGesture(perform: onDismiss)
        .onAppear {
            flown = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.4) { onDismiss() }
        }
    }
}

/// Malabar dinner wheel modal (triggered silently by shaking the phone on Home).
struct MalabarDinnerSheet: View {
    let onDismiss: () -> Void
    @State private var idx: Int = Int.random(in: 0..<SurprisesLogic290.malabarDishes.count)

    var body: some View {
        let dish = SurprisesLogic290.malabarDishes[idx]
        VStack(spacing: 14) {
            Text("What to eat tonight?").font(.system(size: 19, weight: .bold)).foregroundColor(.indigo)
            VStack(spacing: 6) {
                Text(dish.emoji).font(.system(size: 38))
                Text(dish.name).font(.system(size: 17, weight: .bold)).foregroundColor(.indigo).multilineTextAlignment(.center)
                Text(dish.note).font(.system(size: 12)).foregroundColor(.muted).multilineTextAlignment(.center)
            }
            .padding(16).frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color(argb: 0xFFF5F1FC)))
            HStack(spacing: 10) {
                Pill(text: "Spin again", filled: true, expand: true) {
                    var next = Int.random(in: 0..<SurprisesLogic290.malabarDishes.count)
                    if next == idx { next = (idx + 1) % SurprisesLogic290.malabarDishes.count }
                    idx = next
                }
                Pill(text: "Close", filled: false, expand: true, onClick: onDismiss)
            }
        }
        .padding(20)
        .presentationDetents([.height(290)])
    }
}

/// Subtle Kozhikode / Kuttichira heritage memory card (shown when searching "Thekkepuram" or "Kuttichira").
struct HeritageMemoryCard: View {
    let query: String
    @State private var seed = Int(Date().timeIntervalSince1970)
    var body: some View {
        NtCard {
            HStack(spacing: 6) {
                TagChip("Heritage", bg: Color(argb: 0xFFFDD95E).opacity(0.45))
                Text("Old Kuttichira & Thekkepuram").font(.system(size: 14, weight: .bold)).foregroundColor(.indigo)
            }
            Text(SurprisesLogic290.heritageFact(for: query, seed: seed))
                .font(.system(size: 13)).foregroundColor(.ink)
        }
    }
}

/// Gentle plain-language adaptive tip card (no toggles, no technical wording).
struct AdaptiveTipCard: View {
    let tip: AdaptiveTip290
    var body: some View {
        NtCard {
            TagChip(tip.tag, bg: .lavenderChip)
            Text(tip.title).font(.system(size: 15, weight: .bold)).foregroundColor(.indigo)
            Text(tip.body).font(.system(size: 13)).foregroundColor(.ink)
        }
    }
}

// MARK: - Device Shake Notification Helper (Home only)
extension UIDevice {
    static let deviceDidShakeNotification = Notification.Name("nammaleDeviceDidShake290")
}

extension UIWindow {
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        super.motionEnded(motion, with: event)
        if motion == .motionShake {
            NotificationCenter.default.post(name: UIDevice.deviceDidShakeNotification, object: nil)
        }
    }
}

struct DeviceShakeModifier: ViewModifier {
    let action: () -> Void
    func body(content: Content) -> some View {
        content.onReceive(NotificationCenter.default.publisher(for: UIDevice.deviceDidShakeNotification)) { _ in action() }
    }
}

extension View {
    func onDeviceShake(perform action: @escaping () -> Void) -> some View {
        self.modifier(DeviceShakeModifier(action: action))
    }
}


// =====================================================================================
// 2.9.4: Where to Live UAE (Rooms & Rides entry card + in-app WKWebView, 0 Firebase reads)
// =====================================================================================
struct Where2LiveEntryCard: View {
    let onClick: () -> Void
    var body: some View {
        NtCard(onClick: onClick) {
            HStack(spacing: 14) {
                ZStack {
                    Circle().fill(Color(argb: 0xFF7FDCFD)).frame(width: 48, height: 48)
                    Image(systemName: "mappin.and.ellipse")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(Color(argb: 0xFF20025A))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Where to Live UAE").font(.system(size: 15, weight: .bold)).foregroundColor(.indigo)
                    Text("Find affordable UAE areas by salary & rent").font(.system(size: 12)).foregroundColor(.muted).lineLimit(2)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundColor(.muted)
            }
        }
    }
}

struct Where2LiveScreen: View {
    @EnvironmentObject var nav: Nav
    @State private var loading = true
    @State private var webRef: WKWebView? = nil

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Button(action: {
                    if let w = webRef, w.canGoBack { w.goBack() } else { nav.back() }
                }) {
                    Image(systemName: "arrow.left").font(.system(size: 20, weight: .medium)).foregroundColor(.indigo).frame(width: 48, height: 48)
                }.accessibilityLabel("Back")
                Text("Where to Live UAE").font(.system(size: 19, weight: .bold)).foregroundColor(.indigo).lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 8)
            .background(Color(argb: 0xFFF7F4FC))
            if loading { ProgressView().progressViewStyle(.linear).tint(.indigo) }
            Where2LiveWebView(loading: $loading, webRef: $webRef)
        }
        .background(Color.white)
        .fab(Route?.none)
    }
}

private struct Where2LiveWebView: UIViewRepresentable {
    @Binding var loading: Bool
    @Binding var webRef: WKWebView?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let wv = WKWebView()
        wv.navigationDelegate = context.coordinator
        wv.allowsBackForwardNavigationGestures = true
        if let u = URL(string: "https://where2liveuae.com") { wv.load(URLRequest(url: u)) }
        DispatchQueue.main.async { self.webRef = wv }
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    class Coordinator: NSObject, WKNavigationDelegate {
        let parent: Where2LiveWebView
        init(_ parent: Where2LiveWebView) { self.parent = parent }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            DispatchQueue.main.async { self.parent.loading = false }
            let js = "(function(){try{var els=document.querySelectorAll('div,section,aside,header');for(var i=0;i<els.length;i++){var t=(els[i].innerText||'').trim();if(t.indexOf('Install Where2Live UAE app')!==-1&&t.length<120){els[i].style.display='none';}}}catch(e){}})();"
            webView.evaluateJavaScript(js, completionHandler: nil)
        }
    }
}

// =====================================================================================
// 2.9.4: Member Picks Recommend row (uses existing reactions.like — 0 extra reads)
// =====================================================================================
struct MemberPickRecommendRow: View {
    let p: Post
    @State private var mine: Bool
    @State private var count: Int

    init(p: Post) {
        self.p = p
        _mine = State(initialValue: Reactions.mine(p.id) == "like")
        _count = State(initialValue: p.reactions["like"] ?? 0)
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(count == 1 ? "👍 Recommended by 1 member" : (count > 1 ? "👍 Recommended by \(count) members" : "👍 Be the first to recommend"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.indigo)
                .lineLimit(1)
            Spacer(minLength: 4)
            Button(action: {
                let next = !mine
                mine = next
                count = max(0, count + (next ? 1 : -1))
                Task { try? await Reactions.set(p, next ? "like" : nil) }
            }) {
                Text(mine ? "✓ Recommended" : "👍 Recommend")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(mine ? .white : .indigo)
                    .lineLimit(1)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(mine ? Color.indigo : Color.lavenderChip))
            }.buttonStyle(.plain)
        }
    }
}


// =====================================================================================
// 2.9.4: Demise News Janazah Details block + Add/Update sheet (poster or admin)
// =====================================================================================
struct JanazahDetailsBlock: View {
    let p: Post
    let canEdit: Bool
    @State private var showSheet = false
    @State private var editTime = ""
    @State private var editMasjid = ""
    @State private var editLoc = ""
    @State private var saving = false

    private var time: String { p.xs("janazahTime").ifBlank(p.xs("prayerTime")).trimmed }
    private var masjid: String { p.xs("janazahMasjid").ifBlank(p.xs("masjid")).trimmed }
    private var loc: String { p.xs("janazahLocation").trimmed }
    private var hasDetails: Bool { !time.isBlank || !masjid.isBlank || !loc.isBlank }

    var body: some View {
        if p.cat == .demise && (hasDetails || canEdit) {
            VStack(alignment: .leading, spacing: 6) {
                Text("🕌 Janazah Prayer").font(.system(size: 14, weight: .bold)).foregroundColor(.indigo)
                if !time.isBlank { Text("Time: \(time)").font(.system(size: 13, weight: .medium)).foregroundColor(.ink) }
                if !masjid.isBlank { Text("Masjid: \(masjid)").font(.system(size: 13)).foregroundColor(.ink) }
                if !loc.isBlank {
                    Pill(text: "Open Masjid Location", icon: "mappin.and.ellipse", filled: false, expand: true) {
                        if (loc.lowercased().hasPrefix("http://") || loc.lowercased().hasPrefix("https://")), let u = URL(string: loc) {
                            UIApplication.shared.open(u)
                        } else {
                            let q = [masjid, loc].filter { !$0.isBlank }.joined(separator: ", ")
                            if let u = URL(string: "https://maps.apple.com/?q=" + Links.enc(q)) { UIApplication.shared.open(u) }
                        }
                    }
                } else if !hasDetails {
                    Text("Janazah prayer details will be updated here once confirmed.").font(.system(size: 12)).foregroundColor(.muted)
                }
                if canEdit {
                    Pill(text: hasDetails ? "Update Janazah Details" : "Add Janazah Details", filled: true, expand: true) {
                        editTime = time; editMasjid = masjid; editLoc = loc; showSheet = true
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.lavenderChip))
            .sheet(isPresented: $showSheet) {
                NavigationView {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            Field("Janazah prayer time (e.g. Monday 9:30 AM)", $editTime)
                            Field("Masjid name", $editMasjid)
                            Field("Masjid location or Maps link", $editLoc)
                            Note("Saving will notify members with the updated Janazah details.")
                            PrimaryButton(saving ? "Saving…" : "Save & Notify", enabled: !saving, busy: saving) {
                                saving = true
                                Task {
                                    do {
                                        try await Graph.posts.updateJanazah(p, time: editTime, masjid: editMasjid, location: editLoc)
                                        saving = false
                                        showSheet = false
                                        Toast.show("Janazah details saved and members notified")
                                    } catch {
                                        saving = false
                                        Toast.show("Could not save Janazah details. Please try again.")
                                    }
                                }
                            }
                        }.padding(16)
                    }
                    .navigationTitle(hasDetails ? "Update Janazah Details" : "Add Janazah Details")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { if !saving { showSheet = false } }
                        }
                    }
                }
            }
        }
    }
}
