import SwiftUI
import UIKit
import ImageIO

// 2.8.0 (16 Dec 2026, owner requests 8:50 and 8:51): flyers shown like books (cover thumbnail, page-curl viewer)
// and listed by emirate and location. Same card, chip, colour and font styles as the rest of the app.

enum V280Flyers {
    /// Short chip labels -> emirate codes ("All" = nil)
    static let chips: [(String, String?)] = [("All", nil), ("Dubai", "DXB"), ("Sharjah", "SHJ"), ("Ajman", "AJM"), ("Abu Dhabi", "AUH"),
                                              ("RAK", "RAK"), ("UAQ", "UAQ"), ("Fujairah", "FUJ")]

    /// The flyer's emirate from its title / branch text ("Muwaileh Commercial-Sharjah" -> SHJ), else from the D4D region in its link.
    static func emirate(_ f: SmOffer) -> String? {
        if let e = V280Quiet.guessEmirate(f.title + " " + f.item) { return e }
        let u = f.url.lowercased()
        if u.contains("/uae/dubai/") { return "DXB" }
        if u.contains("/uae/abu-dhabi") || u.contains("/uae/al-ain") { return "AUH" }
        if u.contains("/uae/sharjah-ajman/") { return "SHJ" }
        if u.contains("/uae/ras-al-khaimah") { return "RAK" }
        if u.contains("/uae/fujairah") { return "FUJ" }
        return nil
    }

    /// Where the member is: the device fix when allowed, else the member's emirate centre.
    static func myPoint() -> (Double, Double) {
        if Loc.isAuto, let a = Loc.autoPlace() { return (a.lat, a.lng) }
        let e = EMIRATES.first { $0.code == V280Emirate.code() } ?? EMIRATES[1]
        return (e.lat, e.lng)
    }

    /// Filter by the chosen emirate (nil = all) and put the nearest emirates first; flyers with no emirate go last (All only).
    static func arrange(_ flyers: [SmOffer], emirate: String?) -> [SmOffer] {
        let (la, ln) = myPoint()
        func km(_ f: SmOffer) -> Double {
            guard let c = V280Flyers.emirate(f), let e = EMIRATES.first(where: { $0.code == c }) else { return 99_999 }
            return Geo.km(la, ln, e.lat, e.lng)
        }
        return flyers.enumerated()
            .filter { emirate == nil || V280Flyers.emirate($0.element) == emirate }
            .map { ($0.element, km($0.element), $0.offset) }
            .sorted { $0.1 != $1.1 ? $0.1 < $1.1 : $0.2 < $1.2 }
            .map { $0.0 }
    }

    /// A flyer whose end date has passed (worker validTo, ms). Flyers with no end date use 7 days from first seen.
    static func expired(_ f: SmOffer) -> Bool {
        if f.validTo > 0 { return Double(nowMs()) > f.validTo }
        let k = "v280_flseen_" + f.url
        let first = UserDefaults.standard.double(forKey: k)
        if first == 0 { UserDefaults.standard.set(Double(nowMs()), forKey: k); return false }
        return Double(nowMs()) - first > 7 * 86_400_000
    }

    /// Remembers the cached files of a flyer (cover, page list, pages) so they can be removed once it ends.
    static func remember(_ f: SmOffer, extra: [String] = []) {
        var m = UserDefaults.standard.dictionary(forKey: "v280_flcache") as? [String: [String: Any]] ?? [:]
        var e = m[f.url] ?? [:]
        let urls = Set(((e["urls"] as? [String]) ?? []) + [f.image, f.url] + extra).filter { !$0.isEmpty }
        e["urls"] = Array(urls); e["end"] = f.validTo > 0 ? f.validTo : Double(nowMs()) + 7 * 86_400_000
        m[f.url] = e
        UserDefaults.standard.set(m, forKey: "v280_flcache")
    }

    /// Once a day (app open / back to the app): drop cached images and pages of flyers that have ended.
    static func purgeExpired() {
        let day = WalkersRepo.dayKey()
        let d = UserDefaults.standard
        if d.string(forKey: "v280_flpurge") == day { return }
        d.set(day, forKey: "v280_flpurge")
        var m = d.dictionary(forKey: "v280_flcache") as? [String: [String: Any]] ?? [:]
        let now = Double(nowMs())
        for (k, e) in m where ((e["end"] as? Double) ?? 0) < now {
            for s in (e["urls"] as? [String]) ?? [] { if let u = URL(string: s) { URLCache.shared.removeCachedResponse(for: URLRequest(url: u)) } }
            m.removeValue(forKey: k)
            cache.removeValue(forKey: k)
        }
        d.set(m, forKey: "v280_flcache")
    }

    // ---- flyer pages (read from the flyer's public page; cached for this session) ----
    private static var cache: [String: [String]] = [:]
    static func pages(_ f: SmOffer) async -> [String] {
        if let c = cache[f.url] { return c }
        guard let u = URL(string: f.url), f.url.hasPrefix("https://") else { return f.image.isBlank ? [] : [f.image] }
        var req = URLRequest(url: u); req.timeoutInterval = 15; req.cachePolicy = .returnCacheDataElseLoad   // 2.8.0 data
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148", forHTTPHeaderField: "User-Agent")
        var out: [String] = []
        if let (data, resp) = try? await URLSession.shared.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200,
           let html = String(data: data, encoding: .utf8) {
            let ns = NSRange(html.startIndex..., in: html)
            let pats = ["<img[^>]*src=\"([^\"]+)\"[^>]*alt=\"Page \\d+\"", "<img[^>]*alt=\"Page \\d+\"[^>]*src=\"([^\"]+)\"",
                        "<img[^>]*data-src=\"([^\"]+)\"[^>]*alt=\"Page \\d+\"",
                        "<img[^>]*(?:data-src|src)=\"(https://[^\"]*/catalogs?/[^\"]+\\.(?:jpe?g|webp|png))\""]
            for p in pats {
                guard let rx = try? NSRegularExpression(pattern: p, options: [.caseInsensitive]) else { continue }
                for m in rx.matches(in: html, range: ns) {
                    if let r = Range(m.range(at: 1), in: html) {
                        let s = String(html[r]).replacingOccurrences(of: "&amp;", with: "&")
                        if !out.contains(s) { out.append(s) }
                    }
                }
                if !out.isEmpty { break }
            }
        }
        if out.isEmpty && !f.image.isBlank { out = [f.image] }
        if out.count > 1 { cache[f.url] = out }
        remember(f, extra: out)
        return out
    }
}

/// Emirate chips above the flyers (same ChoiceChip style as the category pages).
struct V280FlyerEmirateChips: View {
    @Binding var selected: String?
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: fit(8)) {
                ForEach(V280Flyers.chips, id: \.0) { c in ChoiceChip(text: c.0, on: c.1 == selected) { selected = c.1 } }
            }
        }
    }
}

/// Flyer card: the cover like a book (portrait, page edges, soft shadow) beside the store chip, title, pages and dates.
struct V280FlyerBookCard: View {
    let f: SmOffer
    @State private var open = false
    var body: some View {
        NtCard(onClick: { open = true }) {
            HStack(alignment: .top, spacing: fit(14)) {
                if let u = URL(string: f.image), !f.image.isBlank {
                    ZStack(alignment: .topLeading) {
                        // page edges behind the cover
                        RoundedRectangle(cornerRadius: fit(3)).fill(Color.white).overlay(RoundedRectangle(cornerRadius: fit(3)).stroke(Color.line, lineWidth: 1))
                            .frame(width: fit(92), height: fit(128)).offset(x: 6, y: 4)
                        RoundedRectangle(cornerRadius: fit(3)).fill(Color.white).overlay(RoundedRectangle(cornerRadius: fit(3)).stroke(Color.line, lineWidth: 1))
                            .frame(width: fit(92), height: fit(128)).offset(x: 3, y: 2)
                        AsyncImage(url: u) { img in img.resizable().scaledToFill() } placeholder: { Color.lavenderChip }
                            .frame(width: fit(92), height: fit(128)).clipped()
                            .clipShape(RoundedRectangle(cornerRadius: fit(3)))
                            .overlay(alignment: .leading) {   // spine shading
                                LinearGradient(colors: [Color.black.opacity(0.22), .clear], startPoint: .leading, endPoint: .trailing).frame(width: fit(8))
                            }
                    }
                    .frame(width: fit(100), height: fit(134), alignment: .topLeading)
                    .shadow(color: .black.opacity(0.18), radius: 4, x: 2, y: 3)
                }
                VStack(alignment: .leading, spacing: fit(6)) {
                    HStack(spacing: fit(6)) {
                        TagChip(f.store, bg: Tint.sky.color.opacity(0.45))
                        if let e = V280Flyers.emirate(f) { TagChip(V280Flyers.chips.first { $0.1 == e }?.0 ?? emirateName(e)) }
                    }
                    Text(f.title.ifBlank("Weekly flyer")).font(.nt(size: 16, weight: .bold)).foregroundColor(.ink).lineLimit(3)
                    if f.pages > 0 { Text(f.pages == 1 ? "1 page" : "\(f.pages) pages").font(.nt(size: 13)).foregroundColor(.accentText) }
                    if !f.until.isBlank { Text(f.until).font(.nt(size: 12)).foregroundColor(.muted) }
                    Text("Tap to read the flyer").font(.nt(size: 12)).foregroundColor(.accentText)
                }
                Spacer(minLength: 0)
            }
        }
        .fullScreenCover(isPresented: $open) { FlyerBookViewer(f: f) }
    }
}

/// Full-screen flyer reader: pages turn with a page curl, pinch to zoom, page counter and close button.
struct FlyerBookViewer: View {
    let f: SmOffer
    @Environment(\.dismiss) private var dismiss
    @State private var pages: [String] = []
    @State private var loading = true
    @State private var index = 0

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            if loading {
                ProgressView().tint(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if pages.isEmpty {
                VStack(spacing: fit(14)) {
                    Text("The flyer pages could not be loaded.").font(.nt(size: 15)).foregroundColor(.white)
                    if !f.url.isBlank { Pill(text: "Open the flyer", icon: "safari", filled: false) { Outbound.openUrl(f.url) } }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                FlyerPageCurl(urls: pages, index: $index).ignoresSafeArea(edges: .bottom).padding(.top, fit(56))
            }
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: fit(16), weight: .bold)).foregroundColor(.brandText)
                        .frame(width: fit(40), height: fit(40)).background(Circle().fill(Color.white))
                }.accessibilityLabel("Close")
                Spacer()
                Text(f.store).font(.nt(size: 15, weight: .semibold)).foregroundColor(.white).lineLimit(1)
                Spacer()
                Text(pages.isEmpty ? " " : "\(index + 1) / \(pages.count)").font(.nt(size: 14, weight: .semibold)).foregroundColor(.brandText)
                    .padding(.horizontal, fit(12)).padding(.vertical, fit(8)).background(Capsule().fill(Color.white))
            }.padding(.horizontal, fit(16)).padding(.top, fit(8))
        }
        .task { if V280Flyers.expired(f) { dismiss(); return }; pages = await V280Flyers.pages(f); loading = false }
    }
}

private struct FlyerPageCurl: UIViewControllerRepresentable {
    let urls: [String]
    @Binding var index: Int

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIPageViewController {
        let pvc = UIPageViewController(transitionStyle: .pageCurl, navigationOrientation: .horizontal,
                                       options: [.spineLocation: NSNumber(value: UIPageViewController.SpineLocation.min.rawValue)])
        pvc.isDoubleSided = false
        pvc.dataSource = context.coordinator
        pvc.delegate = context.coordinator
        pvc.view.backgroundColor = .black
        pvc.setViewControllers([context.coordinator.page(index)], direction: .forward, animated: false)
        return pvc
    }
    func updateUIViewController(_ pvc: UIPageViewController, context: Context) { context.coordinator.parent = self }

    final class Coordinator: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
        var parent: FlyerPageCurl
        init(_ p: FlyerPageCurl) { parent = p }
        func page(_ i: Int) -> FlyerZoomPage { FlyerZoomPage(url: parent.urls[i], index: i) }
        func pageViewController(_ pvc: UIPageViewController, viewControllerBefore vc: UIViewController) -> UIViewController? {
            guard let p = vc as? FlyerZoomPage, p.index > 0 else { return nil }
            return page(p.index - 1)
        }
        func pageViewController(_ pvc: UIPageViewController, viewControllerAfter vc: UIViewController) -> UIViewController? {
            guard let p = vc as? FlyerZoomPage, p.index + 1 < parent.urls.count else { return nil }
            return page(p.index + 1)
        }
        func pageViewController(_ pvc: UIPageViewController, didFinishAnimating finished: Bool,
                                previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
            if completed, let p = pvc.viewControllers?.first as? FlyerZoomPage { parent.index = p.index }
        }
    }
}

/// One flyer page: white paper, the page image fitted, pinch (or double tap) to zoom.
final class FlyerZoomPage: UIViewController, UIScrollViewDelegate {
    let url: String
    let index: Int
    private let scroll = UIScrollView()
    private let imageView = UIImageView()
    private let spinner = UIActivityIndicatorView(style: .medium)

    init(url: String, index: Int) { self.url = url; self.index = index; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        scroll.frame = view.bounds
        scroll.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scroll.minimumZoomScale = 1; scroll.maximumZoomScale = 4
        scroll.delegate = self
        scroll.showsHorizontalScrollIndicator = false; scroll.showsVerticalScrollIndicator = false
        scroll.bouncesZoom = true
        view.addSubview(scroll)
        imageView.frame = scroll.bounds
        imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        imageView.contentMode = .scaleAspectFit
        scroll.addSubview(imageView)
        spinner.center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        spinner.autoresizingMask = [.flexibleLeftMargin, .flexibleRightMargin, .flexibleTopMargin, .flexibleBottomMargin]
        spinner.startAnimating()
        view.addSubview(spinner)
        let dbl = UITapGestureRecognizer(target: self, action: #selector(doubleTap(_:)))
        dbl.numberOfTapsRequired = 2
        scroll.addGestureRecognizer(dbl)
        load()
    }

    private func load() {
        guard let u = URL(string: url) else { spinner.stopAnimating(); return }
        if let c = FlyerZoomPage.images.object(forKey: url as NSString) { imageView.image = c; spinner.stopAnimating(); return }
        // 2.8.0 data: flyer pages never change, so a cached page is never downloaded again; only the page being turned to loads
        var req = URLRequest(url: u); req.cachePolicy = .returnCacheDataElseLoad
        URLSession.shared.dataTask(with: req) { [weak self] data, _, _ in
            // 2.8.0 battery: decoded off the main thread and downsampled (no full-size bitmaps in memory)
            let img = data.flatMap { FlyerZoomPage.downsample($0, maxPixel: 2400) }
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.spinner.stopAnimating()
                if let img = img { FlyerZoomPage.images.setObject(img, forKey: self.url as NSString); self.imageView.image = img }
            }
        }.resume()
    }
    private static let images: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.countLimit = 24; return c }()
    static func downsample(_ data: Data, maxPixel: Int) -> UIImage? {
        let opts = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let src = CGImageSourceCreateWithData(data as CFData, opts) else { return UIImage(data: data) }
        let o = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceShouldCacheImmediately: true,
                 kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: maxPixel] as CFDictionary
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, o) else { return UIImage(data: data) }
        return UIImage(cgImage: cg)
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    @objc private func doubleTap(_ g: UITapGestureRecognizer) {
        if scroll.zoomScale > 1 { scroll.setZoomScale(1, animated: true); return }
        let p = g.location(in: imageView)
        let w = scroll.bounds.width / 2.5, h = scroll.bounds.height / 2.5
        scroll.zoom(to: CGRect(x: p.x - w / 2, y: p.y - h / 2, width: w, height: h), animated: true)
    }
}
