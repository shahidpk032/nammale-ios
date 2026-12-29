import SwiftUI
import UIKit

/// On-device royal-purple & gold Event Pass Card renderer (1080px wide PNG) for WhatsApp sharing and saving to Photos.
enum EventPassCard304 {
    private static let purpleDark = UIColor(red: 30/255, green: 5/255, blue: 91/255, alpha: 1)      // #1E055B
    private static let purpleMid  = UIColor(red: 76/255, green: 18/255, blue: 153/255, alpha: 1)    // #4C1299
    private static let purpleLbl  = UIColor(red: 91/255, green: 63/255, blue: 166/255, alpha: 1)    // #5B3FA6
    private static let gold       = UIColor(red: 247/255, green: 202/255, blue: 85/255, alpha: 1)   // #F7CA55
    private static let pageBg     = UIColor(red: 240/255, green: 238/255, blue: 248/255, alpha: 1)  // #F0EEF8
    private static let stripBg    = UIColor(red: 248/255, green: 247/255, blue: 252/255, alpha: 1)  // #F8F7FC
    private static let boxFill    = UIColor(red: 250/255, green: 248/255, blue: 255/255, alpha: 1)  // #FAF8FF
    private static let boxBorder  = UIColor(red: 222/255, green: 213/255, blue: 245/255, alpha: 1)  // #DED5F5
    private static let inkDark    = UIColor(red: 28/255, green: 21/255, blue: 48/255, alpha: 1)      // #1C1530
    private static let mutedInk   = UIColor(red: 107/255, green: 99/255, blue: 132/255, alpha: 1)   // #6B6384
    private static let softLav    = UIColor(red: 216/255, green: 206/255, blue: 242/255, alpha: 1)  // #D8CEF2

    /// Loads the event's own uploaded poster (inline or hosted URL), or nil if the event has no poster.
    static func loadPoster(for p: Post) async -> UIImage? {
        if p.inlinePhoto, let data = await Graph.posts.photoBytes(p.id), let img = UIImage(data: data) {
            return img
        }
        let rawUrl = p.photoUrl.trimmed
        if rawUrl.hasPrefix("https://"), let url = URL(string: rawUrl) {
            if let data = await V301.photoData(from: url), let img = UIImage(data: data) {
                return img
            }
            if let (data, _) = try? await URLSession.shared.data(from: url), let img = UIImage(data: data) {
                return img
            }
        }
        return nil
    }

    static func formatDate(_ raw: String) -> String {
        let s = raw.trimmed
        guard s.count >= 10 else { return s }
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_GB")
        df.timeZone = TimeZone(identifier: "Asia/Dubai")
        df.dateFormat = "yyyy-MM-dd"
        guard let d = df.date(from: String(s.prefix(10))) else { return s }
        let out = DateFormatter()
        out.locale = Locale(identifier: "en_GB")
        out.timeZone = TimeZone(identifier: "Asia/Dubai")
        out.dateFormat = "EEE, d MMM yyyy"
        return out.string(from: d)
    }

    static func render(post p: Post, memberName: String, regNumber: Int, adults: Int, kids: Int, poster: UIImage?) -> UIImage {
        let canvasW: CGFloat = 1080
        let outerPad: CGFloat = 36
        let cardW = canvasW - outerPad * 2
        let cardR: CGFloat = 38
        let bodyPad: CGFloat = 52
        let contentW = cardW - bodyPad * 2

        let titleText = p.title.trimmed.isEmpty ? "Community Event" : p.title.trimmed
        let nameText = memberName.trimmed.isEmpty ? "Member" : memberName.trimmed
        let dateText = formatDate(p.xs("eventDate"))
        let venueText = p.venue304.trimmed
        let subParts = [p.area.trimmed, emirateName(p.emirate).trimmed].filter {
            !$0.isEmpty && !venueText.lowercased().contains($0.lowercased())
        }
        let venueSubText = subParts.joined(separator: ", ")
        let safeAdults = max(adults, 1)
        let safeKids = max(kids, 0)
        let totalGuests = safeAdults + safeKids

        // Fonts
        let titleFont = UIFont.systemFont(ofSize: 44, weight: .bold)
        let subFont = UIFont.systemFont(ofSize: 25, weight: .medium)
        let regLblFont = UIFont.systemFont(ofSize: 21, weight: .bold)
        let regNumFont = UIFont.systemFont(ofSize: 72, weight: .heavy)
        let secLblFont = UIFont.systemFont(ofSize: 20, weight: .bold)
        let valLgFont = UIFont.systemFont(ofSize: 38, weight: .bold)
        let valMdFont = UIFont.systemFont(ofSize: 34, weight: .bold)
        let valSubFont = UIFont.systemFont(ofSize: 25, weight: .regular)
        let boxLblFont = UIFont.systemFont(ofSize: 18, weight: .bold)
        let boxNumFont = UIFont.systemFont(ofSize: 42, weight: .heavy)
        let badgeFont = UIFont.systemFont(ofSize: 21, weight: .bold)
        let footGoldFont = UIFont.systemFont(ofSize: 25, weight: .bold)
        let footSubFont = UIFont.systemFont(ofSize: 21, weight: .medium)

        // Pre-measure variable-height sections
        let headerH: CGFloat = 148
        let goldLineH: CGFloat = 6

        var posterDrawSize = CGSize.zero
        var posterSectionH: CGFloat = 0
        if let poster = poster, poster.size.width > 0, poster.size.height > 0 {
            let maxW: CGFloat = 640
            let maxH: CGFloat = 520
            let ratio = min(maxW / poster.size.width, maxH / poster.size.height)
            posterDrawSize = CGSize(width: round(poster.size.width * ratio), height: round(poster.size.height * ratio))
            posterSectionH = posterDrawSize.height + 36 + 72 // 18px frame pad * 2 + 36px top/bottom strip pad
        }

        let titlePara = NSMutableParagraphStyle()
        titlePara.alignment = .center
        titlePara.lineSpacing = 4
        let titleAttr: [NSAttributedString.Key: Any] = [.font: titleFont, .foregroundColor: UIColor.white, .paragraphStyle: titlePara]
        let titleRect = (titleText as NSString).boundingRect(with: CGSize(width: contentW, height: 140), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: titleAttr, context: nil)
        let titleH = min(ceil(titleRect.height), 120)

        let bannerH: CGFloat = 44 + titleH + 10 + 34 + 28 + 148 + 44
        let tearH: CGFloat = 46

        let venuePara = NSMutableParagraphStyle()
        venuePara.lineSpacing = 4
        let venueAttr: [NSAttributedString.Key: Any] = [.font: valMdFont, .foregroundColor: inkDark, .paragraphStyle: venuePara]
        let venueH: CGFloat = venueText.isEmpty ? 0 : min(ceil((venueText as NSString).boundingRect(with: CGSize(width: contentW, height: 120), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: venueAttr, context: nil).height), 96)

        var detailsH: CGFloat = 24
        detailsH += 26 + 8 + 48 + 30 // MEMBER NAME
        detailsH += 26 + 14 + 114 + 34 // ATTENDEES
        if !dateText.isEmpty { detailsH += 26 + 8 + 44 + 30 }
        if !venueText.isEmpty {
            detailsH += 26 + 8 + venueH
            if !venueSubText.isEmpty { detailsH += 6 + 34 }
            detailsH += 34
        }
        detailsH += 16

        let footerH: CGFloat = 122
        let cardH = headerH + goldLineH + posterSectionH + (posterSectionH > 0 ? goldLineH : 0) + bannerH + goldLineH + tearH + detailsH + goldLineH + footerH
        let canvasH = cardH + outerPad * 2

        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1.0
        fmt.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: canvasW, height: canvasH), format: fmt)

        return renderer.image { ctx in
            let cg = ctx.cgContext

            // Page background
            pageBg.setFill()
            cg.fill(CGRect(x: 0, y: 0, width: canvasW, height: canvasH))

            let cardRect = CGRect(x: outerPad, y: outerPad, width: cardW, height: cardH)

            // Card drop shadow
            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 0, height: 12), blur: 32, color: UIColor(red: 30/255, green: 5/255, blue: 91/255, alpha: 0.14).cgColor)
            let cardPath = UIBezierPath(roundedRect: cardRect, cornerRadius: cardR)
            UIColor.white.setFill()
            cardPath.fill()
            cg.restoreGState()

            // Clip inside rounded card
            cg.saveGState()
            cardPath.addClip()

            var y = cardRect.minY

            // Helper: royal purple gradient fill
            func fillPurpleGradient(_ rect: CGRect) {
                cg.saveGState()
                cg.clip(to: rect)
                let colors = [purpleDark.cgColor, purpleMid.cgColor] as CFArray
                if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                    cg.drawLinearGradient(grad, start: CGPoint(x: rect.minX, y: rect.minY), end: CGPoint(x: rect.maxX, y: rect.maxY), options: [])
                } else {
                    purpleDark.setFill(); cg.fill(rect)
                }
                cg.restoreGState()
            }

            func drawGoldLine(at yPos: CGFloat) {
                gold.setFill()
                cg.fill(CGRect(x: cardRect.minX, y: yPos, width: cardW, height: goldLineH))
            }

            // 1. Top Header Bar
            let headerRect = CGRect(x: cardRect.minX, y: y, width: cardW, height: headerH)
            fillPurpleGradient(headerRect)

            if let logo = UIImage(named: "LogoWhite"), logo.size.height > 0 {
                let logoH: CGFloat = 82
                let logoW = min(logoH * (logo.size.width / logo.size.height), 420)
                logo.draw(in: CGRect(x: cardRect.minX + 44, y: y + (headerH - logoH) / 2, width: logoW, height: logoH))
            } else {
                let fallbackAttr: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 30, weight: .heavy), .foregroundColor: UIColor.white]
                ("NAMMALE\nTHEKKEPURAM" as NSString).draw(in: CGRect(x: cardRect.minX + 44, y: y + 34, width: 420, height: 84), withAttributes: fallbackAttr)
            }

            // OFFICIAL EVENT PASS pill badge
            let badgeText = "OFFICIAL EVENT PASS"
            let badgeAttr: [NSAttributedString.Key: Any] = [.font: badgeFont, .foregroundColor: gold, .kern: 1.2]
            let badgeSize = (badgeText as NSString).size(withAttributes: badgeAttr)
            let pillW = badgeSize.width + 44
            let pillH: CGFloat = 52
            let pillRect = CGRect(x: cardRect.maxX - 44 - pillW, y: y + (headerH - pillH) / 2, width: pillW, height: pillH)
            let pillPath = UIBezierPath(roundedRect: pillRect, cornerRadius: pillH / 2)
            UIColor.white.withAlphaComponent(0.06).setFill()
            pillPath.fill()
            gold.setStroke()
            pillPath.lineWidth = 3
            pillPath.stroke()
            (badgeText as NSString).draw(at: CGPoint(x: pillRect.minX + (pillW - badgeSize.width) / 2, y: pillRect.minY + (pillH - badgeSize.height) / 2), withAttributes: badgeAttr)

            y += headerH
            drawGoldLine(at: y)
            y += goldLineH

            // 2. Dynamic Event Poster Section (if present)
            if let poster = poster, posterSectionH > 0 {
                let stripRect = CGRect(x: cardRect.minX, y: y, width: cardW, height: posterSectionH)
                stripBg.setFill()
                cg.fill(stripRect)

                let frameW = posterDrawSize.width + 36
                let frameH = posterDrawSize.height + 36
                let frameRect = CGRect(x: cardRect.midX - frameW / 2, y: y + (posterSectionH - frameH) / 2, width: frameW, height: frameH)

                cg.saveGState()
                cg.setShadow(offset: CGSize(width: 0, height: 6), blur: 18, color: UIColor(red: 30/255, green: 5/255, blue: 91/255, alpha: 0.10).cgColor)
                let framePath = UIBezierPath(roundedRect: frameRect, cornerRadius: 28)
                UIColor.white.setFill()
                framePath.fill()
                cg.restoreGState()

                boxBorder.setStroke()
                let frameBorder = UIBezierPath(roundedRect: frameRect, cornerRadius: 28)
                frameBorder.lineWidth = 2
                frameBorder.stroke()

                let imgRect = frameRect.insetBy(dx: 18, dy: 18)
                cg.saveGState()
                UIBezierPath(roundedRect: imgRect, cornerRadius: 18).addClip()
                poster.draw(in: imgRect)
                cg.restoreGState()

                y += posterSectionH
                drawGoldLine(at: y)
                y += goldLineH
            }

            // 3. Royal Purple & Gold Event Banner
            let bannerRect = CGRect(x: cardRect.minX, y: y, width: cardW, height: bannerH)
            fillPurpleGradient(bannerRect)

            var by = y + 44
            (titleText as NSString).draw(in: CGRect(x: cardRect.minX + bodyPad, y: by, width: contentW, height: titleH + 8), withAttributes: titleAttr)
            by += titleH + 10

            let subPara = NSMutableParagraphStyle()
            subPara.alignment = .center
            let subAttr: [NSAttributedString.Key: Any] = [.font: subFont, .foregroundColor: softLav, .paragraphStyle: subPara]
            ("An initiative by FCB Dubai" as NSString).draw(in: CGRect(x: cardRect.minX + bodyPad, y: by, width: contentW, height: 34), withAttributes: subAttr)
            by += 34 + 28

            // White gold-bordered Registration Number pill
            let numBoxW: CGFloat = 520
            let numBoxH: CGFloat = 148
            let numBoxRect = CGRect(x: cardRect.midX - numBoxW / 2, y: by, width: numBoxW, height: numBoxH)
            let numBoxPath = UIBezierPath(roundedRect: numBoxRect, cornerRadius: 26)
            UIColor.white.setFill()
            numBoxPath.fill()
            gold.setStroke()
            numBoxPath.lineWidth = 4
            numBoxPath.stroke()

            let regLblPara = NSMutableParagraphStyle()
            regLblPara.alignment = .center
            let regLblAttr: [NSAttributedString.Key: Any] = [.font: regLblFont, .foregroundColor: purpleLbl, .kern: 1.6, .paragraphStyle: regLblPara]
            ("REGISTRATION NUMBER" as NSString).draw(in: CGRect(x: numBoxRect.minX + 12, y: numBoxRect.minY + 20, width: numBoxW - 24, height: 28), withAttributes: regLblAttr)

            let regNumPara = NSMutableParagraphStyle()
            regNumPara.alignment = .center
            let regNumAttr: [NSAttributedString.Key: Any] = [.font: regNumFont, .foregroundColor: purpleDark, .paragraphStyle: regNumPara]
            ("#\(regNumber)" as NSString).draw(in: CGRect(x: numBoxRect.minX + 12, y: numBoxRect.minY + 50, width: numBoxW - 24, height: 86), withAttributes: regNumAttr)

            y += bannerH
            drawGoldLine(at: y)
            y += goldLineH

            // 4. Ticket Tear-Off Divider
            let tearMidY = y + tearH / 2
            cg.saveGState()
            cg.setStrokeColor(UIColor(red: 217/255, green: 209/255, blue: 236/255, alpha: 1).cgColor)
            cg.setLineWidth(3.5)
            cg.setLineDash(phase: 0, lengths: [14, 12])
            cg.move(to: CGPoint(x: cardRect.minX + 42, y: tearMidY))
            cg.addLine(to: CGPoint(x: cardRect.maxX - 42, y: tearMidY))
            cg.strokePath()
            cg.restoreGState()

            // Side notches
            let notchR: CGFloat = 22
            pageBg.setFill()
            UIBezierPath(ovalIn: CGRect(x: cardRect.minX - notchR, y: tearMidY - notchR, width: notchR * 2, height: notchR * 2)).fill()
            UIBezierPath(ovalIn: CGRect(x: cardRect.maxX - notchR, y: tearMidY - notchR, width: notchR * 2, height: notchR * 2)).fill()

            y += tearH

            // 5. Details Body
            let leftX = cardRect.minX + bodyPad
            let secLblAttr: [NSAttributedString.Key: Any] = [.font: secLblFont, .foregroundColor: purpleLbl, .kern: 1.4]
            let valLgAttr: [NSAttributedString.Key: Any] = [.font: valLgFont, .foregroundColor: inkDark]
            let valSubAttr: [NSAttributedString.Key: Any] = [.font: valSubFont, .foregroundColor: mutedInk]

            var dy = y + 24

            // MEMBER NAME
            ("MEMBER NAME" as NSString).draw(at: CGPoint(x: leftX, y: dy), withAttributes: secLblAttr)
            dy += 26 + 8
            (nameText as NSString).draw(in: CGRect(x: leftX, y: dy, width: contentW, height: 48), withAttributes: valLgAttr)
            dy += 48 + 30

            // ATTENDEES (3 boxes)
            ("ATTENDEES" as NSString).draw(at: CGPoint(x: leftX, y: dy), withAttributes: secLblAttr)
            dy += 26 + 14
            let boxGap: CGFloat = 20
            let boxW = (contentW - boxGap * 2) / 3
            let boxH: CGFloat = 114
            let boxes: [(String, String, Bool)] = [
                ("ADULTS", "\(safeAdults)", false),
                ("KIDS", "\(safeKids)", false),
                ("TOTAL GUESTS", "\(totalGuests)", true),
            ]
            for (idx, item) in boxes.enumerated() {
                let bx = leftX + CGFloat(idx) * (boxW + boxGap)
                let br = CGRect(x: bx, y: dy, width: boxW, height: boxH)
                let bp = UIBezierPath(roundedRect: br, cornerRadius: 20)
                (item.2 ? purpleDark : boxFill).setFill()
                bp.fill()
                (item.2 ? gold : boxBorder).setStroke()
                bp.lineWidth = item.2 ? 3 : 2.5
                bp.stroke()

                let centerPara = NSMutableParagraphStyle()
                centerPara.alignment = .center
                let lAttr: [NSAttributedString.Key: Any] = [.font: boxLblFont, .foregroundColor: item.2 ? UIColor.white : purpleLbl, .kern: 0.9, .paragraphStyle: centerPara]
                let nAttr: [NSAttributedString.Key: Any] = [.font: boxNumFont, .foregroundColor: item.2 ? gold : purpleDark, .paragraphStyle: centerPara]
                (item.0 as NSString).draw(in: CGRect(x: br.minX + 6, y: br.minY + 18, width: boxW - 12, height: 24), withAttributes: lAttr)
                (item.1 as NSString).draw(in: CGRect(x: br.minX + 6, y: br.minY + 46, width: boxW - 12, height: 52), withAttributes: nAttr)
            }
            dy += boxH + 34

            // DATE
            if !dateText.isEmpty {
                ("DATE" as NSString).draw(at: CGPoint(x: leftX, y: dy), withAttributes: secLblAttr)
                dy += 26 + 8
                (dateText as NSString).draw(in: CGRect(x: leftX, y: dy, width: contentW, height: 44), withAttributes: valLgAttr)
                dy += 44 + 30
            }

            // LOCATION
            if !venueText.isEmpty {
                ("LOCATION" as NSString).draw(at: CGPoint(x: leftX, y: dy), withAttributes: secLblAttr)
                dy += 26 + 8
                (venueText as NSString).draw(in: CGRect(x: leftX, y: dy, width: contentW, height: venueH + 6), withAttributes: venueAttr)
                dy += venueH
                if !venueSubText.isEmpty {
                    dy += 6
                    (venueSubText as NSString).draw(in: CGRect(x: leftX, y: dy, width: contentW, height: 34), withAttributes: valSubAttr)
                }
            }

            // 6. Royal Purple & Gold Footer
            let footTopY = cardRect.maxY - footerH - goldLineH
            drawGoldLine(at: footTopY)
            let footRect = CGRect(x: cardRect.minX, y: footTopY + goldLineH, width: cardW, height: footerH)
            purpleDark.setFill()
            cg.fill(footRect)

            let footPara = NSMutableParagraphStyle()
            footPara.alignment = .center
            let fgAttr: [NSAttributedString.Key: Any] = [.font: footGoldFont, .foregroundColor: gold, .paragraphStyle: footPara]
            let fsAttr: [NSAttributedString.Key: Any] = [.font: footSubFont, .foregroundColor: softLav, .paragraphStyle: footPara]
            ("Show this pass card at the event entrance" as NSString).draw(in: CGRect(x: cardRect.minX + 32, y: footRect.minY + 26, width: cardW - 64, height: 34), withAttributes: fgAttr)
            ("NAMMALE THEKKEPURAM · FCB Dubai Committee" as NSString).draw(in: CGRect(x: cardRect.minX + 32, y: footRect.minY + 66, width: cardW - 64, height: 30), withAttributes: fsAttr)

            cg.restoreGState()
        }
    }

    private final class PhotoSaver304: NSObject {
        static var active: PhotoSaver304?
        @objc func done(_ image: UIImage, didFinishSavingWithError error: Error?, contextInfo: UnsafeRawPointer) {
            DispatchQueue.main.async {
                if error != nil {
                    Toast.show("Allow Photos access in iPhone Settings to save your pass card")
                } else {
                    Toast.show("Pass card saved to Photos")
                }
                PhotoSaver304.active = nil
            }
        }
    }

    @MainActor
    static func saveToPhotos(_ image: UIImage) {
        let saver = PhotoSaver304()
        PhotoSaver304.active = saver
        UIImageWriteToSavedPhotosAlbum(image, saver, #selector(PhotoSaver304.done(_:didFinishSavingWithError:contextInfo:)), nil)
    }

    @MainActor
    static func share(_ image: UIImage, regNumber: Int) {
        guard let png = image.pngData() else {
            ShareFile300.present([image])
            return
        }
        ShareFile300.share(name: "Event-Pass-\(regNumber).png", bytes: png)
    }
}

/// Live preview thumbnail + Share to WhatsApp & Save to Photos actions for a confirmed Event Pass Card.
struct EventPassCardPreview304: View {
    let post: Post
    let memberName: String
    let regNumber: Int
    let adults: Int
    let kids: Int

    @State private var cardImage: UIImage? = nil
    @State private var showFull = false

    var body: some View {
        VStack(alignment: .leading, spacing: fit(10)) {
            if let img = cardImage {
                Button { showFull = true } label: {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: fit(320))
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: fit(14)))
                        .overlay(RoundedRectangle(cornerRadius: fit(14)).stroke(Color.muted.opacity(0.25), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Preview your Event Pass Card")
            } else {
                HStack(spacing: fit(8)) {
                    ProgressView().scaleEffect(0.85)
                    Text("Preparing your pass card...").font(.nt(size: 13)).foregroundColor(.muted)
                }
                .frame(maxWidth: .infinity, minHeight: fit(56))
                .background(RoundedRectangle(cornerRadius: fit(12)).fill(Color.soft))
            }

            Button {
                let img = cardImage ?? EventPassCard304.render(post: post, memberName: memberName, regNumber: regNumber, adults: adults, kids: kids, poster: nil)
                EventPassCard304.share(img, regNumber: regNumber)
            } label: {
                HStack(spacing: fit(8)) {
                    Image(systemName: "square.and.arrow.up").font(.system(size: fit(15), weight: .semibold))
                    Text("Share Pass Card to WhatsApp").font(.nt(size: 15, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity, minHeight: fit(48))
                .background(Capsule().fill(Color(argb: 0xFF12703A)))
            }
            .buttonStyle(PressStyle320())

            Pill(text: "Save Pass to Photos", icon: "square.and.arrow.down", filled: false, expand: true) {
                let img = cardImage ?? EventPassCard304.render(post: post, memberName: memberName, regNumber: regNumber, adults: adults, kids: kids, poster: nil)
                EventPassCard304.saveToPhotos(img)
            }
        }
        .task(id: "\(post.id)_\(regNumber)_\(adults)_\(kids)_\(memberName)") {
            let poster = await EventPassCard304.loadPoster(for: post)
            let rendered = await Task.detached(priority: .userInitiated) {
                EventPassCard304.render(post: post, memberName: memberName, regNumber: regNumber, adults: adults, kids: kids, poster: poster)
            }.value
            cardImage = rendered
        }
        .sheet(isPresented: $showFull) {
            if let img = cardImage {
                NavigationStack {
                    ScrollView {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFit()
                            .padding(fit(16))
                    }
                    .background(Color.pageBg.ignoresSafeArea())
                    .navigationTitle("Event Pass #\(regNumber)")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("Close") { showFull = false }
                        }
                        ToolbarItem(placement: .topBarTrailing) {
                            Button {
                                EventPassCard304.share(img, regNumber: regNumber)
                            } label: {
                                Image(systemName: "square.and.arrow.up")
                            }
                        }
                    }
                }
            }
        }
    }
}
