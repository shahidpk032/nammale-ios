import SwiftUI

struct ChartPoint307: Identifiable {
    let id = UUID()
    let t: Int64
    let v: Double
    var label: String = ""
}

private let cPurpleDark = Color(red: 32/255, green: 2/255, blue: 90/255)
private let cPurpleMid  = Color(red: 80/255, green: 19/255, blue: 158/255)
private let cGold       = Color(red: 212/255, green: 160/255, blue: 23/255)
private let cGoldBright = Color(red: 247/255, green: 202/255, blue: 85/255)
private let cGreen      = Color(red: 21/255, green: 128/255, blue: 61/255)
private let cGreenBg    = Color(red: 220/255, green: 252/255, blue: 231/255)
private let cRed        = Color(red: 194/255, green: 65/255, blue: 12/255)
private let cRedBg      = Color(red: 254/255, green: 226/255, blue: 226/255)
private let cPeachBg    = Color(red: 255/255, green: 237/255, blue: 213/255)

private func fmtShortChartDate307(_ ms: Int64) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_GB")
    f.timeZone = TimeZone(identifier: "Asia/Dubai")
    f.dateFormat = "d MMM"
    return f.string(from: Date(timeIntervalSince1970: Double(ms) / 1000.0))
}

private func fmtFullChartDate307(_ ms: Int64) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_GB")
    f.timeZone = TimeZone(identifier: "Asia/Dubai")
    f.dateFormat = "d MMM, h:mm a"
    return f.string(from: Date(timeIntervalSince1970: Double(ms) / 1000.0))
}

struct PremiumHistoryChart307: View {
    let points: [ChartPoint307]
    var unit: String = "AED"
    var title: String = "Price History"
    var showRangePills: Bool = true
    var showRecentRows: Bool = true
    var decimals: Int = 2

    @State private var range: String = "30D"
    @State private var selectedIdx: Int = -1

    private func fmtVal(_ x: Double) -> String {
        String(format: "%." + String(decimals) + "f", x)
    }

    private var filtered: [ChartPoint307] {
        let sorted = points.sorted { $0.t < $1.t }
        guard showRangePills, range != "All", let last = sorted.last else { return sorted }
        let days: Int64 = range == "7D" ? 7 : 30
        let cutoff = last.t - days * 86_400_000
        let sub = sorted.filter { $0.t >= cutoff }
        return sub.count >= 2 ? sub : sorted
    }

    var body: some View {
        let pts = filtered
        if pts.count < 2 {
            NtCard {
                Heading(title)
                Note("The chart appears after two or more updates.")
            }
        } else {
            let safeIdx = (selectedIdx >= 0 && selectedIdx < pts.count) ? selectedIdx : (pts.count - 1)
            let activePt = pts[safeIdx]
            let highIdx = pts.indices.max(by: { pts[$0].v < pts[$1].v }) ?? 0
            let lowIdx = pts.indices.min(by: { pts[$0].v < pts[$1].v }) ?? 0
            let highPt = pts[highIdx]
            let lowPt = pts[lowIdx]
            let latestPt = pts[pts.count - 1]
            let rangePrefix = (!showRangePills || range == "All") ? "ALL" : range

            NtCard {
                VStack(alignment: .leading, spacing: fit(12)) {
                    // Header + Range Pills
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(title).font(.nt(size: 18, weight: .bold)).foregroundColor(cPurpleDark)
                            Text("Tap or drag on chart to inspect").font(.nt(size: 12)).foregroundColor(.muted)
                        }
                        Spacer()
                        if showRangePills {
                            HStack(spacing: 2) {
                                ForEach(["7D", "30D", "All"], id: \.self) { r in
                                    let on = r == range
                                    Button {
                                        range = r
                                        selectedIdx = -1
                                    } label: {
                                        Text(r)
                                            .font(.nt(size: 12, weight: .bold))
                                            .foregroundColor(on ? .white : Color(red: 91/255, green: 77/255, blue: 130/255))
                                            .padding(.horizontal, 10).padding(.vertical, 5)
                                            .background(on ? cPurpleDark : Color.clear)
                                            .clipShape(Capsule())
                                    }.buttonStyle(.plain)
                                }
                            }
                            .padding(3)
                            .background(Color(red: 243/255, green: 239/255, blue: 251/255))
                            .clipShape(Capsule())
                        }
                    }

                    // 3 Summary Stat Cards (HIGH / LOW / LATEST)
                    HStack(spacing: fit(8)) {
                        statCard(label: "\(rangePrefix) HIGH", value: fmtVal(highPt.v), valueColor: cGreen, dark: false)
                        statCard(label: "\(rangePrefix) LOW", value: fmtVal(lowPt.v), valueColor: cRed, dark: false)
                        statCard(label: "LATEST", value: fmtVal(latestPt.v), valueColor: cGoldBright, dark: true)
                    }

                    // Chart Box
                    VStack(spacing: fit(8)) {
                        // Floating Tooltip Pill
                        HStack {
                            Spacer()
                            HStack(spacing: 6) {
                                Circle().fill(cGoldBright).frame(width: 8, height: 8)
                                let lblDate = activePt.label.isEmpty ? fmtFullChartDate307(activePt.t) : activePt.label
                                Text(fmtVal(activePt.v) + " " + unit + (lblDate.isEmpty ? "" : " · " + lblDate))
                                    .font(.nt(size: 12, weight: .bold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(LinearGradient(colors: [cPurpleDark, cPurpleMid], startPoint: .leading, endPoint: .trailing))
                            .clipShape(Capsule())
                        }

                        // High / Low Badges
                        HStack {
                            Text("High: " + fmtVal(highPt.v))
                                .font(.nt(size: 11, weight: .bold)).foregroundColor(cGreen)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(cGreenBg).clipShape(Capsule())
                            Spacer()
                            Text("Low: " + fmtVal(lowPt.v))
                                .font(.nt(size: 11, weight: .bold)).foregroundColor(cRed)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(cPeachBg).clipShape(Capsule())
                        }

                        // Curve + Y-axis
                        let minV = lowPt.v
                        let maxV = highPt.v
                        let padSpan = max(0.01, (maxV - minV) * 0.14)
                        let yMin = minV - padSpan
                        let yMax = maxV + padSpan
                        let ySpan = max(0.0001, yMax - yMin)

                        HStack(spacing: 6) {
                            VStack(alignment: .trailing) {
                                Text(fmtVal(maxV)).font(.nt(size: 10)).foregroundColor(.muted)
                                Spacer()
                                Text(fmtVal((maxV + minV) / 2)).font(.nt(size: 10)).foregroundColor(.muted)
                                Spacer()
                                Text(fmtVal(minV)).font(.nt(size: 10)).foregroundColor(.muted)
                            }
                            .frame(width: 44, height: fit(150))

                            GeometryReader { g in
                                let w = g.size.width
                                let h = g.size.height
                                let topPad: CGFloat = 10
                                let botPad: CGFloat = 10
                                let usableH = max(10, h - topPad - botPad)
                                let coords: [CGPoint] = pts.enumerated().map { i, pt in
                                    let x = pts.count <= 1 ? w / 2 : w * CGFloat(i) / CGFloat(pts.count - 1)
                                    let frac = CGFloat(min(1, max(0, (pt.v - yMin) / ySpan)))
                                    let y = topPad + usableH * (1 - frac)
                                    return CGPoint(x: x, y: y)
                                }

                                ZStack {
                                    // Dashed gridlines
                                    ForEach(0..<4, id: \.self) { gIdx in
                                        let gy = topPad + usableH * CGFloat(gIdx) / 3.0
                                        Path { p in
                                            p.move(to: CGPoint(x: 0, y: gy))
                                            p.addLine(to: CGPoint(x: w, y: gy))
                                        }
                                        .stroke(Color(red: 233/255, green: 227/255, blue: 245/255), style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
                                    }

                                    // Smooth Cubic Bezier Area Fill
                                    smoothPath(coords, closeToY: h)
                                        .fill(LinearGradient(colors: [cPurpleMid.opacity(0.24), cGold.opacity(0.10), .clear], startPoint: .top, endPoint: .bottom))

                                    // Smooth Cubic Bezier Gradient Stroke
                                    smoothPath(coords, closeToY: nil)
                                        .stroke(
                                            LinearGradient(colors: [cPurpleMid, Color(red: 123/255, green: 44/255, blue: 191/255), cGold], startPoint: .leading, endPoint: .trailing),
                                            style: StrokeStyle(lineWidth: 3.2, lineCap: .round, lineJoin: .round)
                                        )

                                    // High marker
                                    Circle().fill(.white).frame(width: 12, height: 12).position(coords[highIdx])
                                    Circle().fill(cGreen).frame(width: 8, height: 8).position(coords[highIdx])

                                    // Low marker
                                    Circle().fill(.white).frame(width: 12, height: 12).position(coords[lowIdx])
                                    Circle().fill(cRed).frame(width: 8, height: 8).position(coords[lowIdx])

                                    // Active inspected marker + guide line
                                    let ap = coords[safeIdx]
                                    Path { p in
                                        p.move(to: CGPoint(x: ap.x, y: topPad))
                                        p.addLine(to: CGPoint(x: ap.x, y: h - botPad))
                                    }
                                    .stroke(cPurpleMid.opacity(0.35), style: StrokeStyle(lineWidth: 1.2, dash: [4, 4]))
                                    Circle().fill(cGoldBright.opacity(0.42)).frame(width: 22, height: 22).position(ap)
                                    Circle().fill(.white).frame(width: 12, height: 12).position(ap)
                                    Circle().fill(cPurpleDark).frame(width: 8, height: 8).position(ap)
                                }
                                .contentShape(Rectangle())
                                .gesture(
                                    DragGesture(minimumDistance: 0)
                                        .onChanged { val in
                                            let frac = min(1, max(0, val.location.x / max(1, w)))
                                            selectedIdx = Int((frac * CGFloat(pts.count - 1)).rounded())
                                        }
                                )
                            }
                            .frame(height: fit(150))
                        }

                        // X-axis date labels
                        HStack {
                            let firstL = pts.first!.label.isEmpty ? fmtShortChartDate307(pts.first!.t) : pts.first!.label
                            let midPt = pts[pts.count / 2]
                            let midL = midPt.label.isEmpty ? fmtShortChartDate307(midPt.t) : midPt.label
                            let lastL = pts.last!.label.isEmpty ? fmtShortChartDate307(pts.last!.t) : pts.last!.label
                            Text(firstL).font(.nt(size: 11)).foregroundColor(.muted)
                            Spacer()
                            Text(midL).font(.nt(size: 11)).foregroundColor(.muted)
                            Spacer()
                            Text(lastL).font(.nt(size: 11)).foregroundColor(.muted)
                        }
                        .padding(.leading, 50)
                    }
                    .padding(fit(12))
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(red: 234/255, green: 228/255, blue: 246/255), lineWidth: 1))

                    // Recent updates with colour-coded change badges
                    if showRecentRows {
                        Text("RECENT UPDATES")
                            .font(.nt(size: 11, weight: .bold))
                            .foregroundColor(.muted)
                            .tracking(0.6)
                        let startIdx = max(0, pts.count - 5)
                        ForEach((startIdx..<pts.count).reversed(), id: \.self) { idx in
                            let pt = pts[idx]
                            let prev = idx > 0 ? pts[idx - 1].v : pt.v
                            let delta = pt.v - prev
                            let up = delta >= 0
                            let flat = abs(delta) < 0.0001
                            HStack {
                                Text(pt.label.isEmpty ? fmtFullChartDate307(pt.t) : pt.label)
                                    .font(.nt(size: 13))
                                    .foregroundColor(Color(red: 74/255, green: 66/255, blue: 96/255))
                                Spacer()
                                Text(fmtVal(pt.v))
                                    .font(.nt(size: 14, weight: .bold))
                                    .foregroundColor(cPurpleDark)
                                Text(flat ? "0.00" : ((up ? "▲ " : "▼ ") + fmtVal(abs(delta))))
                                    .font(.nt(size: 11, weight: .bold))
                                    .foregroundColor(flat ? .muted : (up ? cGreen : cRed))
                                    .padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(flat ? Color(red: 243/255, green: 239/255, blue: 251/255) : (up ? cGreenBg : cRedBg))
                                    .clipShape(Capsule())
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func statCard(label: String, value: String, valueColor: Color, dark: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.nt(size: 10, weight: .bold))
                .foregroundColor(dark ? .white.opacity(0.82) : .muted)
                .lineLimit(1)
            Text(value)
                .font(.nt(size: 16, weight: .heavy))
                .foregroundColor(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10).padding(.vertical, 10)
        .background(
            Group {
                if dark {
                    LinearGradient(colors: [cPurpleDark, cPurpleMid], startPoint: .leading, endPoint: .trailing)
                } else {
                    Color(red: 250/255, green: 248/255, blue: 255/255)
                }
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(dark ? Color.clear : Color(red: 230/255, green: 222/255, blue: 247/255), lineWidth: 1)
        )
    }

    private func smoothPath(_ coords: [CGPoint], closeToY: CGFloat?) -> Path {
        Path { p in
            guard let first = coords.first else { return }
            p.move(to: first)
            for i in 1..<coords.count {
                let prev = coords[i - 1]
                let cur = coords[i]
                let cx = (prev.x + cur.x) / 2
                p.addCurve(to: cur, control1: CGPoint(x: cx, y: prev.y), control2: CGPoint(x: cx, y: cur.y))
            }
            if let cy = closeToY, let last = coords.last {
                p.addLine(to: CGPoint(x: last.x, y: cy))
                p.addLine(to: CGPoint(x: first.x, y: cy))
                p.closeSubpath()
            }
        }
    }
}
