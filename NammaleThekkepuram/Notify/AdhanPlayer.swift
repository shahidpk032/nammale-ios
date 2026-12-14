import Foundation
import AVFoundation

/// 2.4.0 (4): plays the Adhan inside the app (AVAudioPlayer, .playback session) so it is heard even with the silent switch on.
/// Used by "Test Adhan" and by prayer alerts that arrive while the app is open (iOS does not play a notification sound reliably then).
/// In the background the notification itself still plays adhan_short.caf. Same file name everywhere.
@MainActor
final class AdhanPlayer: NSObject, AVAudioPlayerDelegate {
    static let shared = AdhanPlayer()
    static let fileName = "adhan_short"      // adhan_short.caf in the app bundle (also the UNNotificationSound name)
    private var player: AVAudioPlayer?

    func play() {
        // the mp3 (same clip as Android) decodes everywhere; the caf is the notification sound and the fallback
        guard let url = Bundle.main.url(forResource: Self.fileName, withExtension: "mp3") ?? Bundle.main.url(forResource: Self.fileName, withExtension: "caf") else { return }
        do {
            let s = AVAudioSession.sharedInstance()
            try s.setCategory(.playback, mode: .default, options: [.duckOthers])
            try s.setActive(true)
            player?.stop()
            let p = try AVAudioPlayer(contentsOf: url)
            p.delegate = self
            p.volume = 1.0
            p.prepareToPlay()
            p.play()
            player = p
        } catch { player = nil }
    }
    func stop() { player?.stop(); player = nil; try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            AdhanPlayer.shared.player = nil
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}
