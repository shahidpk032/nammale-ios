import SwiftUI
import CoreMotion
import CoreLocation
import AVFoundation

// =====================================================================================
// 2.4.2 #89 Phone sensor tools (More > Tools). Offline, on the phone only. Same NtCard + round emoji
// 2-column cards as Funtime, Heading, Note, PrimaryButton, SecondaryButton, ChipRow, KeyValue.
// A tool is hidden when the iPhone lacks its sensor (no light meter on iPhone: iOS has no public light sensor).
// The bottom AdMob banner shows on these internal pages (AdPages default).
// =====================================================================================
enum Tools {
    struct Tool: Identifiable { let id: String, emoji: String, title: String, sub: String }
    static let all: [Tool] = [
        Tool(id: "level", emoji: "📏", title: "Spirit level", sub: "Surface and edge"),
        Tool(id: "qibla", emoji: "🕋", title: "Qibla", sub: "Direction to Makkah"),
        Tool(id: "compass", emoji: "🧭", title: "Compass", sub: "Heading in degrees"),
        Tool(id: "angle", emoji: "📐", title: "Angle meter", sub: "Slope in ° and %"),
        Tool(id: "sound", emoji: "🔊", title: "Sound meter", sub: "Noise level in dB"),
        Tool(id: "torch", emoji: "🔦", title: "Torch", sub: "Light and SOS"),
        Tool(id: "steps", emoji: "👟", title: "Steps today", sub: "Phone step counter"),
        Tool(id: "magnifier", emoji: "🔍", title: "Magnifier", sub: "Zoom with the camera"),
        Tool(id: "pressure", emoji: "⛰️", title: "Altitude", sub: "Barometer and height"),
    ]
    static func available(_ id: String) -> Bool {
        switch id {
        case "level", "angle": return CMMotionManager().isDeviceMotionAvailable
        case "qibla", "compass": return CLLocationManager.headingAvailable()
        case "sound", "steps": return true
        case "torch": return AVCaptureDevice.default(for: .video)?.hasTorch == true
        case "magnifier": return AVCaptureDevice.default(for: .video) != nil
        case "pressure": return CMAltimeter.isRelativeAltitudeAvailable()
        default: return false
        }
    }
    static func rad(_ d: Double) -> Double { d * .pi / 180 }
    static func deg(_ r: Double) -> Double { r * 180 / .pi }
    /// Qibla bearing (degrees from true north), great circle to the Kaaba.
    static func qiblaBearing(_ lat: Double, _ lng: Double) -> Double {
        let kLat = rad(21.4225), kLng = rad(39.8262), p = rad(lat), d = kLng - rad(lng)
        let b = deg(atan2(sin(d), cos(p) * tan(kLat) - sin(p) * cos(d)))
        return (b + 360).truncatingRemainder(dividingBy: 360)
    }
    static func kmToKaaba(_ lat: Double, _ lng: Double) -> Double {
        let dLat = rad(21.4225 - lat), dLng = rad(39.8262 - lng)
        let a = pow(sin(dLat / 2), 2) + cos(rad(lat)) * cos(rad(21.4225)) * pow(sin(dLng / 2), 2)
        return 2 * 6371.0 * asin(sqrt(a))
    }
    static func f(_ v: Double, _ digits: Int = 0) -> String { String(format: "%.\(digits)f", v) }
    static func grouped(_ v: Double) -> String {
        let n = NumberFormatter(); n.numberStyle = .decimal; n.maximumFractionDigits = 0
        return n.string(from: NSNumber(value: v)) ?? f(v)
    }
}

/// Gravity in Android's convention (x right, y up, z out of the screen; +1 g on z when lying face up).
final class GravityMeter: ObservableObject {
    @Published var g: (Double, Double, Double) = (0, 0, 1)
    private let mm = CMMotionManager()
    func start() {
        guard mm.isDeviceMotionAvailable, !mm.isDeviceMotionActive else { return }
        mm.deviceMotionUpdateInterval = 1.0 / 30
        mm.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let m = m else { return }
            self?.g = (-m.gravity.x, -m.gravity.y, -m.gravity.z)
        }
    }
    func stop() { mm.stopDeviceMotionUpdates() }
}

final class HeadingMeter: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var heading: Double? = nil
    @Published var isTrue = false
    private let lm = CLLocationManager()
    func start() {
        lm.delegate = self
        lm.headingFilter = 1
        lm.startUpdatingHeading()
    }
    func stop() { lm.stopUpdatingHeading() }
    func locationManager(_ manager: CLLocationManager, didUpdateHeading h: CLHeading) {
        let t = h.trueHeading >= 0
        let raw = t ? h.trueHeading : h.magneticHeading
        DispatchQueue.main.async {
            self.isTrue = t
            if let s = self.heading {
                let d = (raw - s + 540).truncatingRemainder(dividingBy: 360) - 180
                self.heading = (s + d * 0.3 + 360).truncatingRemainder(dividingBy: 360)
            } else { self.heading = raw }
        }
    }
    func locationManagerShouldDisplayHeadingCalibration(_ manager: CLLocationManager) -> Bool { true }
}

private struct ToolCircle: View {
    let emoji: String, tint: Tint
    var size: CGFloat = 54
    var body: some View { Text(emoji).font(.nt(size: size * 0.44)).frame(width: size, height: size).background(Circle().fill(tint.color)) }
}

private struct BigValue: View {
    let value: String, label: String
    var body: some View {
        NtCard {
            VStack(spacing: 2) {
                Text(value).font(.nt(size: 40, weight: .bold)).foregroundColor(.brandText).lineLimit(1).minimumScaleFactor(0.5)
                Text(label).font(.nt(size: 13)).foregroundColor(.muted).multilineTextAlignment(.center)
            }.frame(maxWidth: .infinity)
        }
    }
}

struct ToolsScreen: View {
    @EnvironmentObject var nav: Nav
    private let list = Tools.all.filter { Tools.available($0.id) }
    var body: some View {
        Screen("Tools", onBack: { nav.back() }) {
            Heading("Phone tools")
            let rows = stride(from: 0, to: list.count, by: 2).map { Array(list[$0..<min($0 + 2, list.count)]) }
            ForEach(Array(rows.enumerated()), id: \.offset) { r, row in
                HStack(spacing: Compact.gap) {
                    ForEach(Array(row.enumerated()), id: \.element.id) { k, t in
                        let tint: Tint = [.pink, .sky, .yellow][(r * 2 + k) % 3]
                        NtCard(onClick: { nav.go(.tool(t.id)) }) {
                            VStack(spacing: 2) {
                                ToolCircle(emoji: t.emoji, tint: tint)
                                Text(t.title).font(.nt(size: 15, weight: .semibold)).foregroundColor(.brandText).padding(.top, fit(6))
                                Text(t.sub).font(.nt(size: 12)).foregroundColor(.muted)
                            }.frame(maxWidth: .infinity)
                        }
                    }
                    if row.count == 1 { Color.clear.frame(maxWidth: .infinity) }
                }
            }
            Note("These tools use your iPhone's own sensors and work offline. Readings are a guide, not a certified measurement.")
        }
    }
}

struct ToolScreen: View {
    @EnvironmentObject var nav: Nav
    let id: String
    var body: some View {
        let t = Tools.all.first { $0.id == id }
        Screen(t?.title ?? "Tools", onBack: { nav.back() }) {
            switch id {
            case "level": LevelTool()
            case "qibla": CompassTool(qibla: true)
            case "compass": CompassTool(qibla: false)
            case "angle": AngleTool()
            case "sound": SoundTool()
            case "torch": TorchTool()
            case "steps": StepsTool()
            case "magnifier": MagnifierTool()
            case "pressure": PressureTool()
            default: Empty("This tool is not available on this iPhone.")
            }
        }
    }
}

private struct LevelTool: View {
    @StateObject private var m = GravityMeter()
    @State private var mode = "Surface"
    var body: some View {
        let g = m.g; let x = g.0, y = g.1, z = g.2
        VStack(alignment: .leading, spacing: Compact.gap) {
            ChipRow(options: ["Surface", "Edge"], selected: mode) { mode = $0 }
            if mode == "Surface" {
                let ax = Tools.deg(atan2(x, z)), ay = Tools.deg(atan2(y, z))
                let level = abs(ax) < 1 && abs(ay) < 1
                NtCard {
                    Canvas { ctx, size in
                        let cx = size.width / 2, cy = size.height / 2, rr = min(cx, cy) - 8
                        ctx.fill(Path(ellipseIn: CGRect(x: cx - rr, y: cy - rr, width: rr * 2, height: rr * 2)), with: .color(.lavenderChip))
                        ctx.stroke(Path(ellipseIn: CGRect(x: cx - rr * 0.25, y: cy - rr * 0.25, width: rr * 0.5, height: rr * 0.5)), with: .color(.line), lineWidth: 2)
                        var p = Path(); p.move(to: CGPoint(x: cx - rr, y: cy)); p.addLine(to: CGPoint(x: cx + rr, y: cy))
                        p.move(to: CGPoint(x: cx, y: cy - rr)); p.addLine(to: CGPoint(x: cx, y: cy + rr))
                        ctx.stroke(p, with: .color(.line), lineWidth: 1)
                        let bx = CGFloat(max(-1, min(1, -ax / 20))) * (rr - 14), by = CGFloat(max(-1, min(1, ay / 20))) * (rr - 14)
                        ctx.fill(Path(ellipseIn: CGRect(x: cx + bx - 12, y: cy + by - 12, width: 24, height: 24)), with: .color(level ? .onlineGreen : .accentText))
                    }.frame(height: fit(260))
                }
                BigValue(value: level ? "Level ✓" : Tools.f(abs(ax), 1) + "° · " + Tools.f(abs(ay), 1) + "°", label: "Left-right · front-back tilt")
            } else {
                let a = Tools.deg(atan2(x, y))
                let off = abs(a) > 45 ? (a > 0 ? a - 90 : a + 90) : a
                let level = abs(off) < 0.5
                NtCard {
                    Canvas { ctx, size in
                        let w = size.width, cy = size.height / 2
                        ctx.fill(Path(roundedRect: CGRect(x: 0, y: cy - 14, width: w, height: 28), cornerRadius: 14), with: .color(.lavenderChip))
                        var p = Path(); p.move(to: CGPoint(x: w / 2 - 20, y: cy - 14)); p.addLine(to: CGPoint(x: w / 2 - 20, y: cy + 14))
                        p.move(to: CGPoint(x: w / 2 + 20, y: cy - 14)); p.addLine(to: CGPoint(x: w / 2 + 20, y: cy + 14))
                        ctx.stroke(p, with: .color(.line), lineWidth: 2)
                        let bx = w / 2 + CGFloat(max(-1, min(1, off / 15))) * (w / 2 - 16)
                        ctx.fill(Path(ellipseIn: CGRect(x: bx - 11, y: cy - 11, width: 22, height: 22)), with: .color(level ? .onlineGreen : .accentText))
                    }.frame(height: fit(90))
                }
                BigValue(value: level ? "Level ✓" : Tools.f(abs(off), 1) + "°", label: "Hold the iPhone's long edge on the surface")
            }
        }
        .onAppear { m.start() }.onDisappear { m.stop() }
    }
}

private struct AngleTool: View {
    @StateObject private var m = GravityMeter()
    var body: some View {
        let g = m.g; let x = g.0, y = g.1, z = g.2
        let d = 90 - Tools.deg(atan2(abs(z), sqrt(x * x + y * y)))
        VStack(alignment: .leading, spacing: Compact.gap) {
            BigValue(value: Tools.f(d, 1) + "°", label: "Angle from level")
            BigValue(value: d >= 89.5 ? "—" : Tools.f(tan(Tools.rad(d)) * 100) + "%", label: "Slope (rise over run)")
            Note("Lay the iPhone flat on the slope, screen up. 0° is flat; 90° is vertical.")
        }
        .onAppear { m.start() }.onDisappear { m.stop() }
    }
}

private struct CompassTool: View {
    let qibla: Bool
    @StateObject private var h = HeadingMeter()
    var body: some View {
        let here = Loc.current()
        let auto = Loc.autoPlace()
        let lat = auto?.lat ?? here.lat, lng = auto?.lng ?? here.lng
        let target = qibla ? Tools.qiblaBearing(lat, lng) : 0
        let hd = h.heading
        VStack(alignment: .leading, spacing: Compact.gap) {
            NtCard {
                Canvas { ctx, size in
                    let cx = size.width / 2, cy = size.height / 2, rr = min(cx, cy) - 8
                    ctx.fill(Path(ellipseIn: CGRect(x: cx - rr, y: cy - rr, width: rr * 2, height: rr * 2)), with: .color(.lavenderChip))
                    let rot = -(hd ?? 0)
                    for i in 0..<72 {
                        let a = Tools.rad(Double(i) * 5 + rot)
                        let l: CGFloat = i % 18 == 0 ? 22 : (i % 6 == 0 ? 14 : 7)
                        var p = Path()
                        p.move(to: CGPoint(x: cx + (rr - l) * CGFloat(sin(a)), y: cy - (rr - l) * CGFloat(cos(a))))
                        p.addLine(to: CGPoint(x: cx + rr * CGFloat(sin(a)), y: cy - rr * CGFloat(cos(a))))
                        ctx.stroke(p, with: .color(i == 0 ? .urgentRed : .brandText), lineWidth: i % 18 == 0 ? 3 : 1.5)
                    }
                    if qibla {
                        let a = Tools.rad(target + rot)
                        let e = CGPoint(x: cx + (rr - 30) * CGFloat(sin(a)), y: cy - (rr - 30) * CGFloat(cos(a)))
                        var p = Path(); p.move(to: CGPoint(x: cx, y: cy)); p.addLine(to: e)
                        ctx.stroke(p, with: .color(.onlineGreen), lineWidth: 6)
                        ctx.fill(Path(ellipseIn: CGRect(x: e.x - 9, y: e.y - 9, width: 18, height: 18)), with: .color(.onlineGreen))
                    }
                    var top = Path(); top.move(to: CGPoint(x: cx, y: cy - rr + 4)); top.addLine(to: CGPoint(x: cx, y: cy - rr + 40))
                    ctx.stroke(top, with: .color(.violet), lineWidth: 5)
                    ctx.fill(Path(ellipseIn: CGRect(x: cx - 5, y: cy - 5, width: 10, height: 10)), with: .color(.indigo))
                }.frame(height: fit(280))
            }
            if let t = hd {
                if qibla {
                    let diff = (target - t + 540).truncatingRemainder(dividingBy: 360) - 180
                    BigValue(value: abs(diff) < 3 ? "Facing Qibla ✓" : Tools.f(abs(diff)) + "° " + (diff > 0 ? "turn right" : "turn left"),
                             label: "Qibla is " + Tools.f(target) + "° from true north")
                    KeyValue("Distance to Makkah", Tools.grouped(Tools.kmToKaaba(lat, lng)) + " km")
                    KeyValue("Location", here.name)
                } else {
                    let dirs = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
                    BigValue(value: Tools.f(t) + "° " + dirs[Int((t + 22.5) / 45) % 8], label: h.isTrue ? "Heading from true north" : "Magnetic heading")
                }
            } else { Note("Waiting for the compass…") }
            Note("Keep the iPhone flat, away from metal and magnets. If it looks wrong, move it in a figure-8 to calibrate.")
        }
        .onAppear { h.start() }.onDisappear { h.stop() }
    }
}

final class SoundMeter: ObservableObject {
    @Published var db: Double? = nil
    @Published var peak: Double = 0
    @Published var denied = false
    private var rec: AVAudioRecorder?
    private var timer: Timer?
    func start() {
        AVAudioSession.sharedInstance().requestRecordPermission { ok in
            DispatchQueue.main.async { if ok { self.begin() } else { self.denied = true } }
        }
    }
    private func begin() {
        do {
            let s = AVAudioSession.sharedInstance()
            try s.setCategory(.playAndRecord, mode: .measurement, options: [.mixWithOthers, .defaultToSpeaker])
            try s.setActive(true)
            let url = URL(fileURLWithPath: "/dev/null")
            let r = try AVAudioRecorder(url: url, settings: [AVFormatIDKey: Int(kAudioFormatAppleLossless), AVSampleRateKey: 44100.0, AVNumberOfChannelsKey: 1])
            r.isMeteringEnabled = true; r.record(); rec = r
            timer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self = self, let r = self.rec else { return }
                    r.updateMeters()
                    let v = max(0, min(120, Double(r.averagePower(forChannel: 0)) + 100))
                    self.db = v; if v > self.peak { self.peak = v }
                }
            }
        } catch { denied = true }
    }
    func stop() {
        timer?.invalidate(); timer = nil; rec?.stop(); rec = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

private struct SoundTool: View {
    @StateObject private var m = SoundMeter()
    var body: some View {
        VStack(alignment: .leading, spacing: Compact.gap) {
            if m.denied {
                Note("The sound meter needs the microphone. Allow it in Settings > NAMMALE THEKKEPURAM. Nothing is recorded or saved.")
            } else {
                let v = m.db
                BigValue(value: v == nil ? "…" : Tools.f(v!) + " dB",
                         label: v == nil ? "Listening" : (v! < 40 ? "Quiet" : (v! < 60 ? "Normal conversation" : (v! < 80 ? "Loud" : "Very loud"))))
                KeyValue("Peak", Tools.f(m.peak) + " dB")
                Note("Approximate level from the iPhone microphone. Nothing is recorded.")
            }
        }
        .onAppear { m.start() }.onDisappear { m.stop() }
    }
}

final class TorchCtl: ObservableObject {
    @Published var on = false
    @Published var sos = false
    private var task: Task<Void, Never>?
    private func set(_ v: Bool) {
        guard let d = AVCaptureDevice.default(for: .video), d.hasTorch else { return }
        do { try d.lockForConfiguration(); d.torchMode = v ? .on : .off; d.unlockForConfiguration() } catch {}
    }
    func toggle() { stopSos(); on.toggle(); set(on) }
    func toggleSos() {
        if sos { stopSos(); return }
        on = false; sos = true
        task = Task { @MainActor in
            let dot: UInt64 = 200_000_000, dash: UInt64 = 600_000_000
            let pattern = [dot, dot, dot, dash, dash, dash, dot, dot, dot]
            while !Task.isCancelled {
                for p in pattern {
                    if Task.isCancelled { break }
                    set(true); try? await Task.sleep(nanoseconds: p); set(false); try? await Task.sleep(nanoseconds: dot)
                }
                try? await Task.sleep(nanoseconds: 1_400_000_000)
            }
            set(false)
        }
    }
    private func stopSos() { task?.cancel(); task = nil; sos = false; set(false) }
    func off() { stopSos(); on = false; set(false) }
}

private struct TorchTool: View {
    @StateObject private var t = TorchCtl()
    var body: some View {
        VStack(alignment: .leading, spacing: Compact.gap) {
            BigValue(value: t.sos ? "SOS" : (t.on ? "On" : "Off"), label: t.sos ? "Flashing · · · – – – · · ·" : "Torch")
            PrimaryButton(t.on ? "Turn off" : "Turn on") { t.toggle() }
            SecondaryButton(t.sos ? "Stop SOS" : "SOS signal") { t.toggleSos() }
            Note("The torch turns off when you leave this page.")
        }
        .onDisappear { t.off() }
    }
}

private struct StepsTool: View {
    @EnvironmentObject var nav: Nav
    @ObservedObject private var s = Steps.shared
    var body: some View {
        VStack(alignment: .leading, spacing: Compact.gap) {
            BigValue(value: Tools.grouped(Double(s.today)), label: "Steps today")
            if !s.granted { Note("Allow step counting in Walkers so the iPhone can count your steps.") }
            SecondaryButton("Open Walkers") { nav.go(.walkers) }
            Note("Counted by the iPhone, the same count as Walkers.")
        }
        .task { await s.refresh() }
    }
}

final class MagnifierCam: ObservableObject {
    let session = AVCaptureSession()
    @Published var denied = false
    private var device: AVCaptureDevice?
    func start() {
        AVCaptureDevice.requestAccess(for: .video) { ok in
            guard ok else { DispatchQueue.main.async { self.denied = true }; return }
            DispatchQueue.global(qos: .userInitiated).async {
                if self.session.inputs.isEmpty, let d = AVCaptureDevice.default(for: .video), let i = try? AVCaptureDeviceInput(device: d), self.session.canAddInput(i) {
                    self.session.addInput(i); self.device = d
                }
                if !self.session.isRunning { self.session.startRunning() }
            }
        }
    }
    func stop() {
        light(false)
        DispatchQueue.global(qos: .userInitiated).async { if self.session.isRunning { self.session.stopRunning() } }
    }
    /// z = 0...1 of the available zoom (up to 10x).
    func zoom(_ z: Double) {
        guard let d = device else { return }
        let maxZ = min(d.activeFormat.videoMaxZoomFactor, 10)
        do { try d.lockForConfiguration(); d.videoZoomFactor = 1 + CGFloat(z) * (maxZ - 1); d.unlockForConfiguration() } catch {}
    }
    func light(_ v: Bool) {
        guard let d = device, d.hasTorch else { return }
        do { try d.lockForConfiguration(); d.torchMode = v ? .on : .off; d.unlockForConfiguration() } catch {}
    }
}

private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    final class PV: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var pl: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
    func makeUIView(context: Context) -> PV { let v = PV(); v.pl.session = session; v.pl.videoGravity = .resizeAspectFill; return v }
    func updateUIView(_ uiView: PV, context: Context) {}
}

private struct MagnifierTool: View {
    @StateObject private var cam = MagnifierCam()
    @State private var zoom = 0.5
    @State private var light = false
    var body: some View {
        VStack(alignment: .leading, spacing: Compact.gap) {
            if cam.denied {
                Note("The magnifier shows the camera picture enlarged. Allow the camera in Settings > NAMMALE THEKKEPURAM. Nothing is photographed or saved.")
            } else {
                NtCard {
                    CameraPreview(session: cam.session).frame(height: fit(380)).clipShape(RoundedRectangle(cornerRadius: fit(14)))
                }
                Text("Zoom").font(.nt(size: 15, weight: .semibold)).foregroundColor(.brandText)
                Slider(value: $zoom, in: 0...1).tint(Color.violet).onChange(of: zoom) { cam.zoom($0) }
                SecondaryButton(light ? "Light off" : "Light on") { light.toggle(); cam.light(light) }
            }
        }
        .onAppear { cam.start(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { cam.zoom(zoom) } }
        .onDisappear { cam.stop() }
    }
}

final class Baro: ObservableObject {
    @Published var kPa: Double? = nil
    private let alt = CMAltimeter()
    func start() {
        guard CMAltimeter.isRelativeAltitudeAvailable() else { return }
        alt.startRelativeAltitudeUpdates(to: .main) { [weak self] d, _ in if let d = d { self?.kPa = d.pressure.doubleValue } }
    }
    func stop() { alt.stopRelativeAltitudeUpdates() }
}

private struct PressureTool: View {
    @StateObject private var b = Baro()
    var body: some View {
        let hPa = b.kPa.map { $0 * 10 }
        VStack(alignment: .leading, spacing: Compact.gap) {
            BigValue(value: hPa == nil ? "…" : Tools.f(44330 * (1 - pow(hPa! / 1013.25, 1 / 5.255))) + " m", label: "Approximate altitude above sea level")
            KeyValue("Air pressure", hPa == nil ? "…" : Tools.f(hPa!, 1) + " hPa")
            Note("Altitude is estimated from air pressure and changes with the weather.")
        }
        .onAppear { b.start() }.onDisappear { b.stop() }
    }
}
