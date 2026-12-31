import SwiftUI
import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins

/// 3.0.7 On-device royal-purple & gold Event Pass Card renderer (1080px wide PNG)
/// Matches approved fcb-pass-card-preview-v2.png identically on iPhone and Android.
enum EventPassCard304 {
    private static let purpleDark = UIColor(red: 32/255, green: 2/255, blue: 90/255, alpha: 1)      // #20025A
    private static let purpleMid  = UIColor(red: 80/255, green: 19/255, blue: 158/255, alpha: 1)    // #50139E
    private static let purpleLbl  = UIColor(red: 91/255, green: 63/255, blue: 166/255, alpha: 1)    // #5B3FA6
    private static let gold       = UIColor(red: 247/255, green: 202/255, blue: 85/255, alpha: 1)   // #F7CA55
    private static let pageBg     = UIColor(red: 240/255, green: 238/255, blue: 248/255, alpha: 1)  // #F0EEF8
    private static let stripBg    = UIColor(red: 248/255, green: 247/255, blue: 252/255, alpha: 1)  // #F8F7FC
    private static let boxFill    = UIColor(red: 250/255, green: 248/255, blue: 255/255, alpha: 1)  // #FAF8FF
    private static let boxBorder  = UIColor(red: 222/255, green: 213/255, blue: 245/255, alpha: 1)  // #DED5F5
    private static let inkDark    = UIColor(red: 28/255, green: 21/255, blue: 48/255, alpha: 1)     // #1C1530
    private static let mutedInk   = UIColor(red: 107/255, green: 99/255, blue: 132/255, alpha: 1)   // #6B6384
    private static let softLav    = UIColor(red: 216/255, green: 206/255, blue: 242/255, alpha: 1)  // #D8CEF2
    private static let dashColor  = UIColor(red: 217/255, green: 209/255, blue: 236/255, alpha: 1)  // #D9D1EC

    static func loadPoster(for p: Post) async -> UIImage? {
        if p.inlinePhoto, let data = await Graph.posts.photoBytes(p.id), let img = UIImage(data: data) {
            return img
        }
        let raw = p.photoUrl.trimmed
        if raw.hasPrefix("https://"), let url = URL(string: raw),
           let (data, _) = try? await URLSession.shared.data(from: url),
           let img = UIImage(data: data) {
            return img
        }
        return nil
    }

    static func loadOrganizerLogo(for p: Post) async -> UIImage? {
        if p.organizedByFcb {
            return UIImage(named: "FcbDubaiLogo")
        }
        let raw = p.organizerLogoUrl.trimmed
        if raw.hasPrefix("https://"), let url = URL(string: raw),
           let (data, _) = try? await URLSession.shared.data(from: url),
           let img = UIImage(data: data) {
            return img
        }
        return nil
    }

    static func formatDate(_ raw: String) -> String {
        let s = raw.trimmed
        guard s.count >= 10 else { return s }
        let inFmt = DateFormatter()
        inFmt.locale = Locale(identifier: "en_GB")
        inFmt.timeZone = TimeZone(identifier: "Asia/Dubai")
        inFmt.dateFormat = "yyyy-MM-dd"
        guard let d = inFmt.date(from: String(s.prefix(10))) else { return s }
        let outFmt = DateFormatter()
        outFmt.locale = Locale(identifier: "en_GB")
        outFmt.timeZone = TimeZone(identifier: "Asia/Dubai")
        outFmt.dateFormat = "EEE, d MMM yyyy"
        return outFmt.string(from: d)
    }

    private static func makeQrImage(_ payload: String, size: CGFloat) -> UIImage? {
        let ctx = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(payload.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let colorFilter = CIFilter.falseColor()
        colorFilter.inputImage = output
        colorFilter.color0 = CIColor(color: purpleDark)
        colorFilter.color1 = CIColor(color: .white)
        let colored = colorFilter.outputImage ?? output
        let scale = max(1, size / max(1, colored.extent.width))
        let scaled = colored.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let cg = ctx.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }

    static func render(
        post p: Post,
        memberName: String,
        regNumber: Int,
        adults: Int,
        kids: Int,
        poster: UIImage?,
        orgLogo: UIImage? = nil,
        tharavadu: String? = nil
    ) -> UIImage {
        let canvasW: CGFloat = 1080
        let outerPad: CGFloat = 36
        let cardW = canvasW - outerPad * 2
        let cardR: CGFloat = 38
        let bodyPad: CGFloat = 52
        let contentW = cardW - bodyPad * 2

        let titleText = p.title.trimmed.isEmpty ? "Community Event" : p.title.trimmed
        let nameText = memberName.trimmed.isEmpty ? "Member" : memberName.trimmed
        let selectedTharavadu: String
        if let explicitTharavadu = tharavadu {
            selectedTharavadu = explicitTharavadu
        } else {
            selectedTharavadu = Graph.me.houseName
        }
        let tharavaduText = selectedTharavadu.trimmed
        let dateText = p.eventDisplayDate(formatDate(p.xs("eventDate")))
        let dateNoteText = p.eventDateNote()
        let venueText = p.xs("venue").trimmed.isEmpty ? emirateName(p.emirate).trimmed : p.xs("venue").trimmed
        let venueSubText = [p.area.trimmed, emirateName(p.emirate).trimmed]
            .filter { !$0.isEmpty && !venueText.lowercased().contains($0.lowercased()) }
            .joined(separator: ", ")
        let orgSubText: String = {
            if p.organizedByFcb { return "An initiative by FCB Dubai" }
            if !p.organizerName.isEmpty { return "Organized by " + p.organizerName }
            return ""
        }()

        let safeAdults = max(1, adults)
        let safeKids = max(0, kids)
        let totalGuests = safeAdults + safeKids

        let centerPara = NSMutableParagraphStyle(); centerPara.alignment = .center; centerPara.lineSpacing = 4
        let leftPara = NSMutableParagraphStyle(); leftPara.alignment = .left; leftPara.lineSpacing = 4

        let brandAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 36, weight: .heavy), .foregroundColor: UIColor.white, .kern: 1.0]
        let titleAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 46, weight: .bold), .foregroundColor: UIColor.white, .paragraphStyle: centerPara]
        let subAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 25, weight: .regular), .foregroundColor: softLav, .paragraphStyle: centerPara]
        let badgeAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 21, weight: .bold), .foregroundColor: gold, .kern: 1.4, .paragraphStyle: centerPara]
        let regLblAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 21, weight: .bold), .foregroundColor: purpleLbl, .kern: 1.6, .paragraphStyle: centerPara]
        let regNumAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 76, weight: .heavy), .foregroundColor: purpleDark, .paragraphStyle: centerPara]
        let secLblAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 20, weight: .bold), .foregroundColor: purpleLbl, .kern: 1.3]
        let valLgAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 38, weight: .bold), .foregroundColor: inkDark, .paragraphStyle: leftPara]
        let valMdAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 33, weight: .bold), .foregroundColor: inkDark, .paragraphStyle: leftPara]
        let valSubAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 24, weight: .regular), .foregroundColor: mutedInk, .paragraphStyle: leftPara]
        let footGoldAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 25, weight: .bold), .foregroundColor: gold, .paragraphStyle: centerPara]
        let footSubAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 21, weight: .regular), .foregroundColor: softLav, .paragraphStyle: centerPara]

        func measure(_ text: String, _ attrs: [NSAttributedString.Key: Any], width: CGFloat, maxH: CGFloat = 200) -> CGFloat {
            let r = (text as NSString).boundingRect(with: CGSize(width: width, height: maxH), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attrs, context: nil)
            return ceil(r.height)
        }

        let headerH: CGFloat = 214
        let goldLineH: CGFloat = 6

        var posterDrawW: CGFloat = 0
        var posterDrawH: CGFloat = 0
        var posterSectionH: CGFloat = 0
        if let poster = poster, poster.size.width > 0, poster.size.height > 0 {
            let scale = min((cardW - 220) / poster.size.width, 380 / poster.size.height)
            posterDrawW = poster.size.width * scale
            posterDrawH = poster.size.height * scale
            posterSectionH = posterDrawH + 68
        }

        let titleH = min(measure(titleText, titleAttrs, width: contentW, maxH: 190), 180)
        let bannerH: CGFloat = 42 + titleH + (orgSubText.isEmpty ? 18 : 42) + 150 + 44
        let tearH: CGFloat = 46

        let qrSize: CGFloat = 184
        let leftColW = max(320, contentW - qrSize - 32)
        let nameH = measure(nameText, valLgAttrs, width: leftColW, maxH: 110)
        let thH = tharavaduText.isEmpty ? 0 : measure(tharavaduText, valMdAttrs, width: leftColW, maxH: 96)
        let memberBlockH = max(qrSize + 18, 28 + nameH + (thH > 0 ? 24 + 28 + thH : 0))

        let dateColW = floor(contentW * 0.44)
        let locColW = floor(contentW * 0.52)
        let dateH = measure(dateText.isEmpty ? "TBA" : dateText, valMdAttrs, width: dateColW, maxH: 96)
        let dateNoteH = dateNoteText.isEmpty ? 0 : measure(dateNoteText, valSubAttrs, width: dateColW, maxH: 80)
        let venueH = measure(venueText.isEmpty ? "UAE" : venueText, valMdAttrs, width: locColW, maxH: 96)
        let venueSubH = venueSubText.isEmpty ? 0 : measure(venueSubText, valSubAttrs, width: locColW, maxH: 80)
        let bottomRowH = max(30 + dateH + (dateNoteH > 0 ? 8 + dateNoteH : 0), 30 + venueH + (venueSubH > 0 ? 8 + venueSubH : 0))

        let guestsBlockH: CGFloat = 34 + 28 + 14 + 118
        let memberSectionH: CGFloat = 20 + memberBlockH + guestsBlockH
        let detailsSectionH: CGFloat = 36 + bottomRowH + 40
        let bodyH: CGFloat = memberSectionH + detailsSectionH
        let footerH: CGFloat = 122

        let posterBlockH: CGFloat = posterSectionH > 0 ? posterSectionH + goldLineH : 0
        let topH: CGFloat = headerH + goldLineH + posterBlockH
        let middleH: CGFloat = bannerH + goldLineH + tearH
        let lowerH: CGFloat = bodyH + goldLineH + footerH
        let topAndMiddleH: CGFloat = topH + middleH
        let cardH: CGFloat = topAndMiddleH + lowerH
        let canvasH = ceil(cardH + outerPad * 2)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: canvasW, height: canvasH), format: format)

        return renderer.image { ctx in
            let cg = ctx.cgContext
            pageBg.setFill()
            cg.fill(CGRect(x: 0, y: 0, width: canvasW, height: canvasH))

            let cardRect = CGRect(x: outerPad, y: outerPad, width: cardW, height: cardH)
            let cardPath = UIBezierPath(roundedRect: cardRect, cornerRadius: cardR)
            UIColor.white.setFill()
            cardPath.fill()

            cg.saveGState()
            cardPath.addClip()

            func drawPurpleGrad(top: CGFloat, height: CGFloat) {
                let colors = [purpleDark.cgColor, purpleMid.cgColor] as CFArray
                if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                    cg.saveGState()
                    cg.clip(to: CGRect(x: cardRect.minX, y: top, width: cardRect.width, height: height))
                    cg.drawLinearGradient(grad, start: CGPoint(x: cardRect.minX, y: top), end: CGPoint(x: cardRect.maxX, y: top + height), options: [])
                    cg.restoreGState()
                }
            }
            func drawGoldLine(top: CGFloat) {
                gold.setFill()
                cg.fill(CGRect(x: cardRect.minX, y: top, width: cardRect.width, height: goldLineH))
            }

            var y = cardRect.minY
            let leftX = cardRect.minX + bodyPad

            // 1. Royal Purple Header
            drawPurpleGrad(top: y, height: headerH)
            ("NAMMALE" as NSString).draw(at: CGPoint(x: leftX, y: y + 28), withAttributes: brandAttrs)
            ("THEKKEPURAM" as NSString).draw(at: CGPoint(x: leftX, y: y + 70), withAttributes: brandAttrs)

            let pillRect = CGRect(x: leftX, y: y + 132, width: 356, height: 52)
            let pillPath = UIBezierPath(roundedRect: pillRect, cornerRadius: 26)
            gold.withAlphaComponent(0.15).setFill(); pillPath.fill()
            gold.setStroke(); pillPath.lineWidth = 3; pillPath.stroke()
            ("OFFICIAL EVENT PASS" as NSString).draw(in: CGRect(x: pillRect.minX, y: pillRect.minY + 13, width: pillRect.width, height: 28), withAttributes: badgeAttrs)

            let effectiveOrgLogo = orgLogo ?? (p.organizedByFcb ? UIImage(named: "FcbDubaiLogo") : nil)
            if let logo = effectiveOrgLogo, logo.size.width > 0, logo.size.height > 0 {
                let sc = min(210 / logo.size.width, 112 / logo.size.height)
                let lw = logo.size.width * sc
                let lh = logo.size.height * sc
                logo.draw(in: CGRect(x: cardRect.maxX - bodyPad - lw, y: y + (headerH - lh) / 2, width: lw, height: lh))
            }

            y += headerH
            drawGoldLine(top: y)
            y += goldLineH

            // 2. Centered Poster
            if let poster = poster, posterSectionH > 0 {
                stripBg.setFill()
                cg.fill(CGRect(x: cardRect.minX, y: y, width: cardRect.width, height: posterSectionH))
                let px = cardRect.minX + (cardW - posterDrawW) / 2
                let py = y + (posterSectionH - posterDrawH) / 2
                let pRect = CGRect(x: px, y: py, width: posterDrawW, height: posterDrawH)
                let framePath = UIBezierPath(roundedRect: pRect.insetBy(dx: -10, dy: -10), cornerRadius: 28)
                UIColor.white.setFill(); framePath.fill()
                boxBorder.setStroke(); framePath.lineWidth = 2.5; framePath.stroke()
                cg.saveGState()
                UIBezierPath(roundedRect: pRect, cornerRadius: 22).addClip()
                poster.draw(in: pRect)
                cg.restoreGState()
                y += posterSectionH
                drawGoldLine(top: y)
                y += goldLineH
            }

            // 3. Purple Title + Registration Number Band
            drawPurpleGrad(top: y, height: bannerH)
            var by = y + 42
            (titleText as NSString).draw(in: CGRect(x: leftX, y: by, width: contentW, height: titleH + 8), withAttributes: titleAttrs)
            by += titleH
            if !orgSubText.isEmpty {
                by += 10
                (orgSubText as NSString).draw(in: CGRect(x: leftX, y: by, width: contentW, height: 32), withAttributes: subAttrs)
                by += 32
            } else {
                by += 18
            }

            let numBoxW = min(680, cardW - 140)
            let numBoxRect = CGRect(x: cardRect.midX - numBoxW / 2, y: by, width: numBoxW, height: 148)
            let numPath = UIBezierPath(roundedRect: numBoxRect, cornerRadius: 26)
            UIColor.white.setFill(); numPath.fill()
            gold.setStroke(); numPath.lineWidth = 4; numPath.stroke()
            ("REGISTRATION NUMBER" as NSString).draw(in: CGRect(x: numBoxRect.minX, y: numBoxRect.minY + 18, width: numBoxRect.width, height: 28), withAttributes: regLblAttrs)
            ("#\(regNumber)" as NSString).draw(in: CGRect(x: numBoxRect.minX, y: numBoxRect.minY + 48, width: numBoxRect.width, height: 92), withAttributes: regNumAttrs)

            y += bannerH
            drawGoldLine(top: y)
            y += goldLineH

            // 4. Ticket Perforation Tear-Off Divider
            let tearMidY = y + tearH / 2
            cg.saveGState()
            dashColor.setStroke()
            cg.setLineWidth(3.5)
            cg.setLineDash(phase: 0, lengths: [14, 12])
            cg.move(to: CGPoint(x: cardRect.minX + 42, y: tearMidY))
            cg.addLine(to: CGPoint(x: cardRect.maxX - 42, y: tearMidY))
            cg.strokePath()
            cg.restoreGState()
            pageBg.setFill()
            UIBezierPath(ovalIn: CGRect(x: cardRect.minX - 22, y: tearMidY - 22, width: 44, height: 44)).fill()
            UIBezierPath(ovalIn: CGRect(x: cardRect.maxX - 22, y: tearMidY - 22, width: 44, height: 44)).fill()

            y += tearH

            // 5. Details Body
            var dy = y + 20
            var leftY = dy
            ("MEMBER NAME" as NSString).draw(at: CGPoint(x: leftX, y: leftY), withAttributes: secLblAttrs)
            leftY += 28
            (nameText as NSString).draw(in: CGRect(x: leftX, y: leftY, width: leftColW, height: nameH + 6), withAttributes: valLgAttrs)
            leftY += nameH + 24

            if !tharavaduText.isEmpty {
                ("THARAVADU" as NSString).draw(at: CGPoint(x: leftX, y: leftY), withAttributes: secLblAttrs)
                leftY += 28
                (tharavaduText as NSString).draw(in: CGRect(x: leftX, y: leftY, width: leftColW, height: thH + 6), withAttributes: valMdAttrs)
            }

            let qrPayload = "NT-PASS|\(p.id)|#\(regNumber)|\(nameText)|\(totalGuests)"
            if let qrImg = makeQrImage(qrPayload, size: qrSize) {
                let qrLeft = cardRect.maxX - bodyPad - qrSize
                let qrBox = UIBezierPath(roundedRect: CGRect(x: qrLeft - 10, y: dy - 6, width: qrSize + 20, height: qrSize + 20), cornerRadius: 20)
                UIColor.white.setFill(); qrBox.fill()
                boxBorder.setStroke(); qrBox.lineWidth = 2.5; qrBox.stroke()
                qrImg.draw(in: CGRect(x: qrLeft, y: dy + 4, width: qrSize, height: qrSize))
            }

            dy += memberBlockH + 34

            // ATTENDEES (3 boxes)
            ("ATTENDEES" as NSString).draw(at: CGPoint(x: leftX, y: dy), withAttributes: secLblAttrs)
            dy += 28 + 14
            let boxGap: CGFloat = 20
            let boxW = (contentW - boxGap * 2) / 3
            let boxH: CGFloat = 118
            let boxes: [(String, String, Bool)] = [
                ("ADULTS", "\(safeAdults)", false),
                ("KIDS", "\(safeKids)", false),
                ("TOTAL GUESTS", "\(totalGuests)", true),
            ]
            for (idx, item) in boxes.enumerated() {
                let br = CGRect(x: leftX + CGFloat(idx) * (boxW + boxGap), y: dy, width: boxW, height: boxH)
                let bp = UIBezierPath(roundedRect: br, cornerRadius: 22)
                (item.2 ? purpleDark : boxFill).setFill(); bp.fill()
                (item.2 ? gold : boxBorder).setStroke(); bp.lineWidth = 2.5; bp.stroke()
                let lblA: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 18, weight: .bold), .foregroundColor: item.2 ? UIColor.white : purpleLbl, .kern: 0.9, .paragraphStyle: centerPara]
                let numA: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 44, weight: .heavy), .foregroundColor: item.2 ? gold : purpleDark, .paragraphStyle: centerPara]
                (item.0 as NSString).draw(in: CGRect(x: br.minX, y: br.minY + 18, width: br.width, height: 24), withAttributes: lblA)
                (item.1 as NSString).draw(in: CGRect(x: br.minX, y: br.minY + 50, width: br.width, height: 54), withAttributes: numA)
            }
            dy += boxH + 36

            // DATE & LOCATION (2 columns)
            let rightColX = leftX + dateColW + 32
            ("DATE" as NSString).draw(at: CGPoint(x: leftX, y: dy), withAttributes: secLblAttrs)
            ("LOCATION" as NSString).draw(at: CGPoint(x: rightColX, y: dy), withAttributes: secLblAttrs)
            let rowValY = dy + 30
            ((dateText.isEmpty ? "TBA" : dateText) as NSString).draw(in: CGRect(x: leftX, y: rowValY, width: dateColW, height: dateH + 6), withAttributes: valMdAttrs)
            if !dateNoteText.isEmpty {
                (dateNoteText as NSString).draw(in: CGRect(x: leftX, y: rowValY + dateH + 8, width: dateColW, height: dateNoteH + 6), withAttributes: valSubAttrs)
            }
            ((venueText.isEmpty ? "UAE" : venueText) as NSString).draw(in: CGRect(x: rightColX, y: rowValY, width: locColW, height: venueH + 6), withAttributes: valMdAttrs)
            if !venueSubText.isEmpty {
                (venueSubText as NSString).draw(in: CGRect(x: rightColX, y: rowValY + venueH + 8, width: locColW, height: venueSubH + 6), withAttributes: valSubAttrs)
            }

            y += bodyH
            drawGoldLine(top: y)
            y += goldLineH

            // 6. Deep Purple Footer
            drawPurpleGrad(top: y, height: footerH)
            ("Show this pass card at the event entrance" as NSString).draw(in: CGRect(x: leftX, y: y + 26, width: contentW, height: 32), withAttributes: footGoldAttrs)
            let footSub = p.organizedByFcb ? "NAMMALE THEKKEPURAM · FCB Dubai Committee" : "NAMMALE THEKKEPURAM"
            (footSub as NSString).draw(in: CGRect(x: leftX, y: y + 66, width: contentW, height: 28), withAttributes: footSubAttrs)

            cg.restoreGState()
        }
    }

    static func saveToPhotos(_ image: UIImage) {
        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
    }

    static func share(_ image: UIImage, regNumber: Int) {
        let items: [Any] = [image, "My event pass — Registration #\(regNumber)\nNAMMALE THEKKEPURAM"]
        let av = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let root = scene.windows.first?.rootViewController {
            var top = root
            while let p = top.presentedViewController { top = p }
            av.popoverPresentationController?.sourceView = top.view
            top.present(av, animated: true)
        }
    }
}

struct EventPassCardPreview304: View {
    let post: Post
    let memberName: String
    let regNumber: Int
    let adults: Int
    let kids: Int
    @State private var cardImg: UIImage? = nil
    @State private var showFull = false
    @State private var savedNote = false

    var body: some View {
        VStack(spacing: fit(12)) {
            if let img = cardImg {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: fit(360))
                    .clipShape(RoundedRectangle(cornerRadius: fit(14)))
                    .overlay(RoundedRectangle(cornerRadius: fit(14)).stroke(Color(red: 222/255, green: 213/255, blue: 245/255), lineWidth: 1))
                    .onTapGesture { showFull = true }
            } else {
                HStack(spacing: fit(8)) {
                    ProgressView()
                    Text("Preparing your pass card…").font(.nt(size: 14)).foregroundColor(.muted)
                }
                .frame(maxWidth: .infinity)
                .padding(fit(16))
            }

            Button {
                let img = cardImg ?? EventPassCard304.render(post: post, memberName: memberName, regNumber: regNumber, adults: adults, kids: kids, poster: nil)
                EventPassCard304.share(img, regNumber: regNumber)
            } label: {
                HStack(spacing: fit(8)) {
                    Image(systemName: "square.and.arrow.up")
                    Text("Share Pass Card to WhatsApp").font(.nt(size: 16, weight: .semibold))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, fit(13))
                .background(Color(red: 18/255, green: 112/255, blue: 58/255))
                .clipShape(Capsule())
            }.buttonStyle(.plain)

            Pill(text: savedNote ? "Saved to Photos ✓" : "Save Pass to Photos", icon: "arrow.down.circle", filled: false, expand: true) {
                let img = cardImg ?? EventPassCard304.render(post: post, memberName: memberName, regNumber: regNumber, adults: adults, kids: kids, poster: nil)
                EventPassCard304.saveToPhotos(img)
                savedNote = true
            }
        }
        .task(id: "\(post.id)_\(regNumber)_\(adults)_\(kids)") {
            async let pImg = EventPassCard304.loadPoster(for: post)
            async let oImg = EventPassCard304.loadOrganizerLogo(for: post)
            let (poster, orgLogo) = await (pImg, oImg)
            cardImg = EventPassCard304.render(post: post, memberName: memberName, regNumber: regNumber, adults: adults, kids: kids, poster: poster, orgLogo: orgLogo)
        }
        .sheet(isPresented: $showFull) {
            NavigationStack {
                ScrollView {
                    if let img = cardImg {
                        Image(uiImage: img).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 16)).padding()
                    }
                }
                .navigationTitle("Event Pass #\(regNumber)")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) { Button("Close") { showFull = false } }
                }
            }
        }
    }
}
