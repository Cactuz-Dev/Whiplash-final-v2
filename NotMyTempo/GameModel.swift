import SwiftUI
import AVFoundation

enum Phase { case idle, playing, stopped, won }

final class GameModel: ObservableObject {
    @Published var phase: Phase = .idle
    @Published var doubleTime = false
    @Published var bpm: Double = 0
    @Published var message = "Tap the drum to start.\nMatch the tempo."
    @Published var subtitle = ""
    @Published var streak = 0
    @Published var beat = 0
    @Published var best: Int = UserDefaults.standard.integer(forKey: "best")
    @Published var musicName: String?

    // Allowed error as a fraction of the target tempo (0.10 = 10%).
    // Controlled by the slider and remembered between launches.
    @Published var tolerance: Double = {
        let saved = UserDefaults.standard.double(forKey: "tolerance")
        return saved == 0 ? 0.10 : saved
    }() {
        didSet { UserDefaults.standard.set(tolerance, forKey: "tolerance") }
    }

    let needed = 28            // 4 bars of 7/4 taps in a row to win

    var targetBPM: Double { doubleTime ? 215.0 : 107.5 }

    private var taps: [TimeInterval] = []
    private var endedAt: TimeInterval = 0
    private var player: AVPlayer?
    private var voicePlayer: AVAudioPlayer?
    private var endObserver: NSObjectProtocol?
    private var customURL: URL?
    private let synth = AVSpeechSynthesizer()
    private let impact = UIImpactFeedbackGenerator(style: .heavy)

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
        impact.prepare()
    }

    // MARK: Touch handling

    func handleTouch() {
        if phase == .stopped || phase == .won {
            if ProcessInfo.processInfo.systemUptime - endedAt > 1.0 { reset() }
            return
        }
        tap()
    }

    private func tap() {
        guard phase == .idle || phase == .playing else { return }
        let now = ProcessInfo.processInfo.systemUptime

        impact.impactOccurred()

        if phase == .idle {
            phase = .playing
            subtitle = ""
            startMusic()
        }
        if let last = taps.last, now - last > 2.0 {
            taps.removeAll()
            streak = 0
            beat = 0
        }
        taps.append(now)
        beat += 1
        if taps.count > 6 { taps.removeFirst() }

        guard taps.count >= 5 else {
            message = "Keep going…"
            return
        }

        let intervals = zip(taps.dropFirst(), taps).map { $0 - $1 }
        let mean = intervals.reduce(0, +) / Double(intervals.count)
        bpm = 60.0 / mean

        let error = abs(bpm - targetBPM) / targetBPM
        if error > tolerance {
            fail(rushing: bpm > targetBPM)
        } else {
            streak += 1
            if streak > best {
                best = streak
                UserDefaults.standard.set(best, forKey: "best")
            }
            message = "Locked in."
            if streak >= needed { win() }
        }
    }

    private func fail(rushing: Bool) {
        phase = .stopped
        endedAt = ProcessInfo.processInfo.systemUptime
        player?.pause()
        message = "Not quite my tempo."
        subtitle = rushing ? "You're rushing." : "You're dragging."
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        speak("Not quite my tempo.")
    }

    private func win() {
        phase = .won
        endedAt = ProcessInfo.processInfo.systemUptime
        player?.pause()
        message = "Good job."
        subtitle = "\(streak) beats on tempo."
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        speak("Good job.")
    }

    func reset() {
        synth.stopSpeaking(at: .immediate)
        voicePlayer?.stop()
        player?.pause()
        player?.seek(to: .zero)
        taps.removeAll()
        streak = 0
        beat = 0
        bpm = 0
        phase = .idle
        subtitle = ""
        message = "Tap the drum to start.\nMatch the tempo."
    }

    // MARK: Audio

    private func startMusic() {
        if player == nil { loadPlayer() }
        player?.seek(to: .zero)
        player?.play()
    }

    private func loadPlayer() {
        var url = customURL
        if url == nil {
            for ext in ["mp3", "m4a", "wav", "aac", "mp4"] {
                if let u = Bundle.main.url(forResource: "whiplash", withExtension: ext) {
                    url = u
                    break
                }
            }
        }
        guard let url else { return }

        let item = AVPlayerItem(url: url)
        let p = AVPlayer(playerItem: item)
        player = p

        if let o = endObserver { NotificationCenter.default.removeObserver(o) }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak p] _ in
            p?.seek(to: .zero)
            p?.play()
        }

        if musicName == nil { musicName = url.lastPathComponent }
    }

    func importMusic(from picked: URL) {
        let didStart = picked.startAccessingSecurityScopedResource()
        defer { if didStart { picked.stopAccessingSecurityScopedResource() } }

        let dest = FileManager.default.temporaryDirectory
            .appendingPathComponent(picked.lastPathComponent)
        try? FileManager.default.removeItem(at: dest)

        do {
            try FileManager.default.copyItem(at: picked, to: dest)
        } catch {
            subtitle = "Couldn't open that file."
            return
        }

        let asset = AVURLAsset(url: dest)
        Task { @MainActor in
            let ok = (try? await asset.load(.isPlayable)) ?? false
            if ok {
                self.customURL = dest
                self.player = nil
                self.musicName = picked.lastPathComponent
                self.subtitle = ""
                self.loadPlayer()
            } else {
                self.subtitle = "Couldn't play that file."
            }
        }
    }

    // MARK: Voice lines

    private func speak(_ text: String) {
        let clip = text == "Good job." ? "good_job" : "not_quite_my_tempo"
        for ext in ["mp3", "m4a", "wav", "aac"] {
            if let url = Bundle.main.url(forResource: clip, withExtension: ext),
               let p = try? AVAudioPlayer(contentsOf: url) {
                voicePlayer = p
                p.play()
                return
            }
        }
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "en-US")
        u.rate = 0.45
        u.pitchMultiplier = 0.8
        synth.speak(u)
    }
}
