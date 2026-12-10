import Foundation
#if canImport(HealthKit)
import HealthKit
#endif
#if canImport(CoreMotion)
import CoreMotion
#endif

/// Walkers step count (port of util/HealthSteps.kt + util/Steps.kt).
/// iPhone: Apple Health (the phone's own pedometer, read-only, step count only) first; if Health is not available or the
/// member declines, Core Motion's pedometer (Motion & Fitness, last 7 days kept by iOS). No location, no background tracking.
@MainActor
final class Steps: ObservableObject {
    static let shared = Steps()
    @Published private(set) var today: Int = 0
    /// "Apple Health" or "iPhone motion sensor"
    @Published private(set) var source: String = ""
    @Published private(set) var granted: Bool = UserDefaults.standard.bool(forKey: "nt_steps_granted")

    #if canImport(HealthKit)
    private let store = HKHealthStore()
    #endif
    #if canImport(CoreMotion)
    private let pedometer = CMPedometer()
    #endif

    private var useHealth: Bool {
        get { UserDefaults.standard.bool(forKey: "nt_steps_health") }
        set { UserDefaults.standard.set(newValue, forKey: "nt_steps_health") }
    }
    private func setGranted(_ v: Bool) { granted = v; UserDefaults.standard.set(v, forKey: "nt_steps_granted") }

    var healthAvailable: Bool {
        #if canImport(HealthKit)
        return HKHealthStore.isHealthDataAvailable()
        #else
        return false
        #endif
    }
    var motionAvailable: Bool {
        #if canImport(CoreMotion)
        return CMPedometer.isStepCountingAvailable()
        #else
        return false
        #endif
    }

    /// Asks once: Apple Health (steps, read-only) first, else Motion & Fitness.
    func requestAccess() async {
        #if canImport(HealthKit)
        if healthAvailable, let type = HKObjectType.quantityType(forIdentifier: .stepCount) {
            let ok: Bool = await withCheckedContinuation { c in
                store.requestAuthorization(toShare: nil, read: [type]) { ok, _ in c.resume(returning: ok) }
            }
            // iOS never says whether read access was granted; if Health returns no steps at all we fall back below.
            if ok { useHealth = true; setGranted(true); await refresh(); if !source.isEmpty { return } }
        }
        #endif
        useHealth = false
        #if canImport(CoreMotion)
        if motionAvailable {
            // the first query shows the Motion & Fitness prompt
            let days = await motionDays()
            if days != nil { setGranted(true); await refresh(); return }
        }
        #endif
        setGranted(false)
    }

    /// Reads the last 7 local days into Local205.stepDays and uploads to the leaderboard when opted in (at most every 30 min).
    func refresh() async {
        guard granted else { return }
        var days: [String: Int]? = nil
        if useHealth { days = await healthDays(); if days != nil { source = "Apple Health" } }
        if days == nil || days!.values.reduce(0, +) == 0 {
            if let m = await motionDays(), !m.isEmpty { days = m; source = "iPhone motion sensor" }
        }
        guard let got = days else { return }
        var all = Graph.local205.stepDays()
        for (k, v) in got { all[k] = max(v, 0) }
        Graph.local205.saveStepDays(all)
        today = all[WalkersRepo.dayKey()] ?? 0
        let l5 = Graph.local205
        if l5.leaderboardOptIn && nowMs() - l5.lastStepUploadMs > 30 * 60_000 {
            l5.lastStepUploadMs = nowMs()
            try? await Graph.walkers.upload(all, goal: l5.stepGoal)
        }
    }

    private func dayStarts() -> [Date] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        return (0..<7).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: today) }
    }

    private func healthDays() async -> [String: Int]? {
        #if canImport(HealthKit)
        guard healthAvailable, let type = HKQuantityType.quantityType(forIdentifier: .stepCount),
              let start = dayStarts().first else { return nil }
        return await withCheckedContinuation { c in
            let q = HKStatisticsCollectionQuery(quantityType: type, quantitySamplePredicate:
                    HKQuery.predicateForSamples(withStart: start, end: Date(), options: .strictStartDate),
                                                options: .cumulativeSum, anchorDate: start, intervalComponents: DateComponents(day: 1))
            q.initialResultsHandler = { _, res, err in
                guard err == nil, let res = res else { c.resume(returning: nil); return }
                var out: [String: Int] = [:]
                res.enumerateStatistics(from: start, to: Date()) { s, _ in
                    let v = s.sumQuantity()?.doubleValue(for: .count()) ?? 0
                    out[WalkersRepo.dayKey(Int64(s.startDate.timeIntervalSince1970 * 1000))] = Int(v)
                }
                c.resume(returning: out)
            }
            store.execute(q)
        }
        #else
        return nil
        #endif
    }

    private func motionDays() async -> [String: Int]? {
        #if canImport(CoreMotion)
        guard motionAvailable else { return nil }
        let status = CMPedometer.authorizationStatus()
        if status == .denied || status == .restricted { return nil }
        var out: [String: Int] = [:]
        let cal = Calendar.current
        for start in dayStarts() {
            let end = min(cal.date(byAdding: .day, value: 1, to: start)!, Date())
            let n: Int? = await withCheckedContinuation { c in
                pedometer.queryPedometerData(from: start, to: end) { d, err in
                    c.resume(returning: err == nil ? d?.numberOfSteps.intValue ?? 0 : nil)
                }
            }
            guard let v = n else { return out.isEmpty ? nil : out }
            out[WalkersRepo.dayKey(Int64(start.timeIntervalSince1970 * 1000))] = v
        }
        return out
        #else
        return nil
        #endif
    }
}
