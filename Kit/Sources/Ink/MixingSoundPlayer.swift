import AVFAudio
import Foundation

/// Timeline-driven playback: seeking selects only sounds active at the new time,
/// never replays skipped contacts, and stopping releases every audible voice.
@MainActor public final class MixingSoundPlayer {
    public static let preferenceKey = "mixingSoundEnabled"
    private static weak var owner: MixingSoundPlayer?
    private var score: MixingSoundScore?
    private var voices: [Int: AVAudioPlayer] = [:]
    private var lastTime: Double?

    public init() {}

    public func prepare(_ board: MixingStoryboard) async {
        guard score == nil else { return }
        let task = Task.detached(priority: .userInitiated) { MixingSoundScore(board) }
        let result = await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
        guard !Task.isCancelled else { return }
        score = result
    }

    public static func resourceURL(_ asset: String) -> URL? {
        Bundle.module.url(forResource: asset, withExtension: "m4a", subdirectory: "Sounds/Mixing")
    }

    public func update(time: Double, playing: Bool) {
        guard playing, let score, time.isFinite else { stop(); return }
        let active = score.active(at: time)
        if let lastTime, time < lastTime || time - lastTime > 0.2 { stopVoices() }
        lastTime = time
        let ids = Set(active.map(\.id))
        for id in Array(voices.keys) where !ids.contains(id) { voices.removeValue(forKey: id)?.stop() }
        guard !active.isEmpty else { return }
        if Self.owner !== self {
            Self.owner?.stop()
            #if os(iOS)
            do {
                let session = AVAudioSession.sharedInstance()
                // Respect the silent switch and let the listener's own music continue.
                try session.setCategory(.ambient, mode: .default)
                try session.setActive(true)
            } catch { return }
            #endif
            Self.owner = self
        }
        for cue in active {
            // Retimed or very short pours can end before the recording's baked-in
            // fade. Never amplify it; soften that boundary to avoid a cut-off click.
            let volume = Float(min(1, (time - cue.start) / 0.025) * min(1, (cue.end - time) / 0.055))
            if let voice = voices[cue.id] {
                voice.volume = volume
                let expected = (time - cue.start) * Double(voice.rate)
                if abs(voice.currentTime - expected) > 0.12 { voice.currentTime = expected }
            } else if let url = Self.resourceURL(cue.asset), let voice = try? AVAudioPlayer(contentsOf: url) {
                voice.enableRate = true
                voice.volume = volume
                voice.rate = Float(min(2, max(0.5, voice.duration / cue.duration)))
                voice.currentTime = (time - cue.start) * Double(voice.rate)
                voice.prepareToPlay()
                if voice.play() { voices[cue.id] = voice }
            }
        }
    }

    private func stopVoices() {
        for voice in voices.values { voice.stop() }
        voices.removeAll()
    }

    public func stop() {
        stopVoices()
        lastTime = nil
        if Self.owner === self {
            Self.owner = nil
            #if os(iOS)
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            #endif
        }
    }
}
