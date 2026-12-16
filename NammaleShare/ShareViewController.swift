import UIKit
import UniformTypeIdentifiers
import ImageIO

// 2.8.2 build 24: the iPhone share extension ("NAMMALE THEKKEPURAM" in the share sheet).
// Takes what a member shares from WhatsApp or any app (text or a link, a photo or poster, a voice note or audio file),
// keeps it with ShareStore and hands it to the app, which opens New Post with the AI draft (same as Android).
// Like Android, only the first photo and the first audio of a share are used.
// Minimal sheet in the app's own colours (indigo, violet, muted, lavender chip) and system font. No new style.

final class ShareViewController: UIViewController {
    private static let indigo = UIColor(red: 0x20 / 255.0, green: 0x02 / 255.0, blue: 0x5A / 255.0, alpha: 1)
    private static let violet = UIColor(red: 0x50 / 255.0, green: 0x13 / 255.0, blue: 0x9E / 255.0, alpha: 1)
    private static let muted = UIColor(red: 0x6B / 255.0, green: 0x64 / 255.0, blue: 0x80 / 255.0, alpha: 1)
    private static let lavenderChip = UIColor(red: 0xED / 255.0, green: 0xE6 / 255.0, blue: 0xFA / 255.0, alpha: 1)

    private let card = UIView()
    private let titleLabel = UILabel()
    private let bodyLabel = UILabel()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let doneButton = UIButton(type: .system)
    private var started = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.25)
        card.backgroundColor = .white
        card.layer.cornerRadius = 20
        card.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(card)

        titleLabel.text = "NAMMALE THEKKEPURAM"
        titleLabel.font = .systemFont(ofSize: 17, weight: .bold)
        titleLabel.textColor = Self.indigo
        titleLabel.textAlignment = .center
        bodyLabel.text = "Getting your post ready…"
        bodyLabel.font = .systemFont(ofSize: 14)
        bodyLabel.textColor = Self.muted
        bodyLabel.numberOfLines = 0
        bodyLabel.textAlignment = .center
        spinner.color = Self.violet
        spinner.startAnimating()
        doneButton.setTitle("Done", for: .normal)
        doneButton.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
        doneButton.setTitleColor(Self.indigo, for: .normal)
        doneButton.backgroundColor = Self.lavenderChip
        doneButton.layer.cornerRadius = 20
        doneButton.isHidden = true
        doneButton.addTarget(self, action: #selector(finish), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [titleLabel, spinner, bodyLabel, doneButton])
        stack.axis = .vertical
        stack.spacing = 14
        stack.alignment = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            card.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            card.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 28),
            card.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -28),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 22),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -20),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20),
            doneButton.heightAnchor.constraint(equalToConstant: 40),
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if started { return }
        started = true
        Task { @MainActor in
            let payload = await self.collect()
            if payload.isEmpty {
                self.show("Only text, photos and voice notes can be shared to NAMMALE THEKKEPURAM.")
                return
            }
            guard ShareStore.save(payload) else {
                self.show("Could not keep this share. Please try again.")
                return
            }
            if self.openApp() {
                try? await Task.sleep(nanoseconds: 400_000_000)
                self.finish()
            } else {
                self.show("Saved. Open NAMMALE THEKKEPURAM to check the AI draft and post it.")
            }
        }
    }

    private func show(_ message: String) {
        spinner.stopAnimating()
        spinner.isHidden = true
        bodyLabel.text = message
        doneButton.isHidden = false
    }

    @objc private func finish() {
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }

    /// Opens the app at mythekkepuram://share through the responder chain (extensions have no UIApplication.shared).
    /// If this does not work on a given iOS version, the app still finds the share the next time it is opened.
    private func openApp() -> Bool {
        let sel = sel_registerName("openURL:options:completionHandler:")
        var r: UIResponder? = self
        while let cur = r {
            if let app = cur as? UIApplication, app.responds(to: sel) {
                typealias OpenFn = @convention(c) (AnyObject, Selector, NSURL, NSDictionary, AnyObject?) -> Void
                let f = unsafeBitCast(app.method(for: sel), to: OpenFn.self)
                f(app, sel, ShareStore.openURL as NSURL, NSDictionary(), nil)
                return true
            }
            r = cur.next
        }
        return false
    }

    // ---------- reading what was shared ----------
    private func collect() async -> SharedPayload {
        var texts: [String] = []
        var image: Data?
        var audio: Data?
        var mime = ""
        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        for item in items {
            if let t = item.attributedContentText?.string { texts.append(t) }
            for p in item.attachments ?? [] {
                if let audioId = Self.audioTypeId(p) {
                    if audio == nil, let r = await loadAudio(p, audioId) { audio = r.0; mime = r.1 }
                    continue
                }
                if p.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                    if image == nil { image = await loadImage(p) }
                    continue
                }
                if p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                    guard let u = await loadURL(p, UTType.fileURL.identifier), u.isFileURL else { continue }
                    let ext = u.pathExtension
                    if let m = ShareStore.audioMime(forExtension: ext) {
                        if audio == nil, let d = Self.readFile(u, max: ShareStore.maxAudioBytes) { audio = d; mime = m }
                    } else if ShareStore.isImageExtension(ext) {
                        if image == nil { image = Self.smallJpeg(url: u) }
                    } else if ShareStore.isTextExtension(ext), let d = Self.readFile(u, max: 200_000) {
                        texts.append(String(decoding: d, as: UTF8.self))
                    }
                    continue
                }
                if p.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                    if let u = await loadURL(p, UTType.url.identifier), !u.isFileURL { texts.append(u.absoluteString) }
                    continue
                }
                if p.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) || p.hasItemConformingToTypeIdentifier(UTType.text.identifier) {
                    if let s = await loadText(p) { texts.append(s) }
                }
            }
        }
        return SharedPayload(text: ShareStore.joinText(texts), image: image, audio: audio, audioMime: mime,
                             at: Date().timeIntervalSince1970)
    }

    /// An audio type identifier on the attachment (public.audio and its kinds, or Opus / Ogg declared by the sender).
    private static func audioTypeId(_ p: NSItemProvider) -> String? {
        for id in p.registeredTypeIdentifiers {
            if let t = UTType(id), t.conforms(to: .audio) { return id }
            let s = id.lowercased()
            if s.contains("opus") || s.contains("ogg") { return id }
        }
        return nil
    }

    private func loadAudio(_ p: NSItemProvider, _ typeId: String) async -> (Data, String)? {
        await withCheckedContinuation { (c: CheckedContinuation<(Data, String)?, Never>) in
            _ = p.loadFileRepresentation(forTypeIdentifier: typeId) { url, _ in
                guard let url = url, let d = Self.readFile(url, max: ShareStore.maxAudioBytes) else { c.resume(returning: nil); return }
                let m = ShareStore.audioMime(forExtension: url.pathExtension) ?? ShareStore.audioMime(forTypeIdentifier: typeId)
                c.resume(returning: (d, m))
            }
        }
    }

    private func loadImage(_ p: NSItemProvider) async -> Data? {
        let fromFile: Data? = await withCheckedContinuation { c in
            _ = p.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { url, _ in
                c.resume(returning: url.flatMap { Self.smallJpeg(url: $0) })
            }
        }
        if let d = fromFile { return d }
        // some apps share an in-memory image or raw data instead of a file
        return await withCheckedContinuation { c in
            p.loadItem(forTypeIdentifier: UTType.image.identifier, options: nil) { item, _ in
                var out: Data?
                if let u = item as? URL { out = Self.smallJpeg(url: u) }
                else if let d = item as? Data { out = Self.smallJpeg(data: d) }
                else if let img = item as? UIImage, let d = img.jpegData(compressionQuality: 0.9) { out = Self.smallJpeg(data: d) }
                c.resume(returning: out)
            }
        }
    }

    private func loadURL(_ p: NSItemProvider, _ typeId: String) async -> URL? {
        await withCheckedContinuation { c in
            p.loadItem(forTypeIdentifier: typeId, options: nil) { item, _ in
                if let u = item as? URL { c.resume(returning: u) }
                else if let d = item as? Data { c.resume(returning: URL(dataRepresentation: d, relativeTo: nil)) }
                else if let s = item as? String { c.resume(returning: URL(string: s)) }
                else { c.resume(returning: nil) }
            }
        }
    }

    private func loadText(_ p: NSItemProvider) async -> String? {
        let id = p.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) ? UTType.plainText.identifier : UTType.text.identifier
        return await withCheckedContinuation { c in
            p.loadItem(forTypeIdentifier: id, options: nil) { item, _ in
                if let s = item as? String { c.resume(returning: s) }
                else if let a = item as? NSAttributedString { c.resume(returning: a.string) }
                else if let d = item as? Data { c.resume(returning: String(data: d, encoding: .utf8)) }
                else if let u = item as? URL, u.isFileURL, let d = Self.readFile(u, max: 200_000) { c.resume(returning: String(decoding: d, as: UTF8.self)) }
                else { c.resume(returning: nil) }
            }
        }
    }

    private static func readFile(_ url: URL, max: Int) -> Data? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        if let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size > max { return nil }
        guard let d = try? Data(contentsOf: url), d.count <= max, !d.isEmpty else { return nil }
        return d
    }

    // Photo made small without loading the full picture (share extensions have little memory):
    // longest side 1280 like the app's Images.compress; the app compresses it again to its 300 KB post photo limit.
    private static func smallJpeg(url: URL) -> Data? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return smallJpeg(src)
    }

    private static func smallJpeg(data: Data) -> Data? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return smallJpeg(src)
    }

    private static func smallJpeg(_ src: CGImageSource) -> Data? {
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1280,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        let img = UIImage(cgImage: cg)
        var q: CGFloat = 0.85
        while q > 0.2 {
            if let d = img.jpegData(compressionQuality: q), d.count <= 700 * 1024 { return d }
            q -= 0.1
        }
        return img.jpegData(compressionQuality: 0.2)
    }
}
