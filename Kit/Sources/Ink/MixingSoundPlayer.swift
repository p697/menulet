import AVFAudio
import Foundation

/// A film and the interactive counter can overlap during a transition.
/// Only one audio route is ever changing. A late completion rechecks the
/// current demand, so a dismissed player cannot silence a new one.
@MainActor final class MixingAudioSession {
    @MainActor final class Route {
        private var users = 0
        private(set) var active = false
        private(set) var transition: Task<Void, Never>?
        private let apply: @Sendable (Bool) async -> Bool

        init(apply: @escaping @Sendable (Bool) async -> Bool) { self.apply = apply }

        func update(by delta: Int) {
            users += delta
            let enable = users > 0
            guard transition == nil, active != enable else { return }
            transition = Task {
                let ok = await apply(enable)
                active = enable && ok
                transition = nil
                // Do not retry a denied activation on every display tick.
                if (users > 0) != enable { update(by: 0) }
            }
        }
    }

    private static let shared = Route { enable in
        #if os(iOS)
        // The iOS 26 session switch may block for the system audio route.
        return await Task.detached(priority: .userInitiated) {
            let audio = AVAudioSession.sharedInstance()
            do {
                // Respect silent mode and the listener's own music.
                if enable { try audio.setCategory(.ambient, mode: .default) }
                try audio.setActive(enable, options: enable ? [] : .notifyOthersOnDeactivation)
                return true
            } catch { return false }
        }.value
        #else
        return true
        #endif
    }

    private let route: Route
    private var requested = false
    init() { route = Self.shared }
    init(route: Route) { self.route = route }
    isolated deinit { release() }

    var ready: Bool { requested && route.active && route.transition == nil }

    func request() {
        guard !requested else { return }
        requested = true
        route.update(by: 1)
    }

    func waitForAudio() async -> Bool {
        while requested, !Task.isCancelled, let transition = route.transition { await transition.value }
        return !Task.isCancelled && ready
    }

    func release() {
        guard requested else { return }
        requested = false
        route.update(by: -1)
    }
}

/// Timeline-driven playback: seeking selects only sounds active at the new time,
/// never replays skipped contacts, and stopping releases every audible voice.
@MainActor public final class MixingSoundPlayer {
    public static let preferenceKey = "mixingSoundEnabled"
    private static weak var owner: MixingSoundPlayer?
    private let session = MixingAudioSession()
    private var score: MixingSoundScore?
    private let output = SoundOutput()
    private var pending: SoundOutput.Frame?
    private var rendering = false
    private var effect: SoundOutput.Effect?
    private var sequence = 0

    public init() {}

    public func prepare(_ board: MixingStoryboard) async {
        guard score == nil else { return }
        let task = Task.detached(priority: .userInitiated) { MixingSoundScore(board) }
        let result = await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
        guard !Task.isCancelled else { return }
        score = result
    }

    public nonisolated static func resourceURL(_ asset: String) -> URL? {
        Bundle.module.url(forResource: asset, withExtension: "m4a", subdirectory: "Sounds/Mixing")
            ?? Bundle.module.url(forResource: asset, withExtension: "m4a", subdirectory: "Sounds/Coast")
    }

    private func takeOver() {
        guard Self.owner !== self else { return }
        session.request()
        Self.owner?.stop()
        Self.owner = self
    }

    public func update(time: Double, playing: Bool) {
        guard playing, let score, time.isFinite else { stop(); return }
        takeOver()
        if session.ready { submit(.score(score, time)) }
    }

    public func prepareEffects() async -> Bool {
        guard !Task.isCancelled else { return false }
        takeOver()
        return await session.waitForAudio() && Self.owner === self
    }

    public var hasEffect: Bool { effect != nil }

    public func playEffect(_ asset: String, volume: Float, loop: Bool, playing: Bool) {
        guard Self.owner === self else { return }
        sequence &+= 1
        let cue = SoundOutput.Effect(number: sequence, asset: asset, volume: volume, loop: loop, playing: playing)
        effect = cue
        submit(.effect(cue))
    }

    public func setLoopPlaying(_ playing: Bool) {
        guard var cue = effect, cue.loop, cue.playing != playing else { return }
        cue.playing = playing
        effect = cue
        submit(.effect(cue))
    }

    public func stop() {
        guard Self.owner === self else { return }
        Self.owner = nil
        effect = nil
        submit(.silence)
    }

    /// Slow route changes and file reads must not build up a queue of
    /// obsolete frames. Only the latest requested pose can be waiting.
    private func submit(_ frame: SoundOutput.Frame) {
        pending = frame
        guard !rendering else { return }
        rendering = true
        Task {
            while let next = pending {
                pending = nil
                await output.render(next)
            }
            rendering = false
            if Self.owner !== self { session.release() }
        }
    }
}

/// AVAudioPlayer may synchronously activate the platform session even
/// when a route is already live. Keep the entire voice lifecycle off UI.
private actor SoundOutput {
    struct Effect: Sendable {
        let number: Int
        let asset: String
        let volume: Float
        let loop: Bool
        var playing: Bool
    }

    enum Frame: Sendable {
        case score(MixingSoundScore, Double), effect(Effect), silence
    }

    private var voices: [Int: AVAudioPlayer] = [:]
    private var lastTime: Double?
    private var effects: [String: AVAudioPlayer] = [:]
    private var active: (number: Int, voice: AVAudioPlayer)?

    func render(_ frame: Frame) async {
        switch frame {
        case .score(let score, let time):
            active?.voice.stop()
            active = nil
            follow(score, time: time)
        case .effect(let cue):
            if lastTime != nil { stopVoices(); lastTime = nil }
            play(cue)
        case .silence:
            stopVoices()
            lastTime = nil
            guard let voice = active?.voice else { return }
            active = nil
            if voice.isPlaying {
                voice.setVolume(0, fadeDuration: 0.065)
                try? await Task.sleep(for: .milliseconds(74))
            }
            voice.stop()
        }
    }

    private func play(_ cue: Effect) {
        if active?.number != cue.number {
            active?.voice.stop()
            active = nil
            if effects[cue.asset] == nil, let url = MixingSoundPlayer.resourceURL(cue.asset) {
                effects[cue.asset] = try? AVAudioPlayer(contentsOf: url)
            }
            guard let voice = effects[cue.asset] else { return }
            voice.currentTime = 0
            voice.numberOfLoops = cue.loop ? -1 : 0
            voice.volume = cue.volume
            active = (cue.number, voice)
        }
        if cue.playing { active?.voice.play() } else { active?.voice.pause() }
    }

    private func follow(_ score: MixingSoundScore, time: Double) {
        let active = score.active(at: time)
        if let lastTime, time < lastTime || time - lastTime > 0.2 { stopVoices() }
        lastTime = time
        let ids = Set(active.map(\.id))
        for id in Array(voices.keys) where !ids.contains(id) { voices.removeValue(forKey: id)?.stop() }
        guard !active.isEmpty else { return }
        for cue in active {
            // Retimed or very short pours can end before the recording's baked-in
            // fade. Never amplify it; soften that boundary to avoid a cut-off click.
            let volume = Float(min(1, (time - cue.start) / 0.025) * min(1, (cue.end - time) / 0.055))
            if let voice = voices[cue.id] {
                voice.volume = volume
                let expected = (time - cue.start) * Double(voice.rate)
                if abs(voice.currentTime - expected) > 0.12 { voice.currentTime = expected }
            } else if let url = MixingSoundPlayer.resourceURL(cue.asset), let voice = try? AVAudioPlayer(contentsOf: url) {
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
}
