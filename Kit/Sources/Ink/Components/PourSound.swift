import AVFAudio
import Foundation

/// The sound of filling a glass: a recorded pour whose pitch climbs with the level, as it does in the kitchen.
@MainActor final class PourSound {
    private let session = MixingAudioSession()
    private let output = Output()
    private var generation = 0

    func start(at level: Double) {
        generation += 1
        let turn = generation
        session.request()
        Task {
            guard await session.waitForAudio(), turn == generation else { return }
            await output.pour(level)
        }
    }

    func fill(_ level: Double) { Task { await output.fill(level) } }

    /// Ice against glass, a dash, a slice of fruit, and the bell at the end.
    func answer(_ cue: PourGlass.Cue) {
        let name: String, volume: Double, rate: Double
        switch cue {
        case .ice(let strength, let size): name = "ice-\(Int.random(in: 1...5))"; volume = strength; rate = size > 0.1 ? 0.62 : 1.18 - size * 4
        case .drop: name = "drop"; volume = 0.45; rate = 1
        case .chime: name = "finish"; volume = 0.55; rate = 1
        case .bottle, .thud, .land: return
        }
        session.request()
        let turn = generation
        Task {
            guard await session.waitForAudio() else { return }
            await output.strike(name, volume: Float(volume), rate: Float(rate * .random(in: 0.94...1.06)))
            // Unless a pour goes on, or begins meanwhile, this was the last sound for now.
            await output.fade(onlyIfSilent: true)
            guard turn == generation, await output.rest() else { return }
            session.release()
        }
    }

    func stop() {
        generation += 1
        let turn = generation
        Task {
            await output.fade()
            guard turn == generation, await output.rest() else { return }
            session.release()
        }
    }

    private actor Output {
        private let engine = AVAudioEngine()
        private let voice = AVAudioPlayerNode()
        private let pitch = AVAudioUnitVarispeed()
        /// A handful of cubes can knock at once.
        private let cubes = (0..<4).map { _ in (AVAudioPlayerNode(), AVAudioUnitVarispeed()) }, bells = (0..<2).map { _ in (AVAudioPlayerNode(), AVAudioUnitVarispeed()) }
        private var next = 0
        private var loop: AVAudioPCMBuffer?, takes: [String: AVAudioPCMBuffer] = [:]
        private var ready = false, sounding = false
        /// Nothing may stop the engine before this: the last drop of a pour, or the bell of a finished one.
        private var quiet = ContinuousClock.now

        private func prepare() {
            guard !ready else { return }
            ready = true
            loop = Self.read("pour-2").flatMap(Self.seamless)
            engine.attach(voice); engine.attach(pitch)
            engine.connect(voice, to: pitch, format: loop?.format)
            engine.connect(pitch, to: engine.mainMixerNode, format: loop?.format)
            for name in ["ice-1", "ice-2", "ice-3", "ice-4", "ice-5", "drop", "finish"] { takes[name] = Self.read(name) }
            for (group, format) in [(cubes, takes["ice-1"]?.format), (bells, takes["finish"]?.format)] {
                for (player, speed) in group {
                    engine.attach(player); engine.attach(speed)
                    engine.connect(player, to: speed, format: format)
                    engine.connect(speed, to: engine.mainMixerNode, format: format)
                }
            }
        }

        func pour(_ level: Double) {
            prepare()
            guard let loop, start() else { return }
            sounding = true
            fill(level)
            voice.stop()
            voice.volume = 0.7
            voice.scheduleBuffer(loop, at: nil, options: .loops)
            voice.play()
        }

        func fill(_ level: Double) { pitch.rate = Float(0.82 + 0.62 * level * level) }

        func strike(_ name: String, volume: Float, rate: Float) {
            prepare()
            guard let take = takes[name], start() else { return }
            let group = name.hasPrefix("ice") ? cubes : bells
            next += 1
            let (player, speed) = group[next % group.count]
            player.stop()
            speed.rate = rate
            player.volume = volume
            player.scheduleBuffer(take, at: nil)
            player.play()
            quiet = max(quiet, .now + .seconds(Double(take.frameLength) / take.format.sampleRate / Double(rate) + 0.1))
        }

        /// Waits until the last sound has died away; a pour is let down first.
        func fade(onlyIfSilent: Bool = false) async {
            if sounding {
                guard !onlyIfSilent else { return }
                sounding = false
                quiet = max(quiet, .now + .milliseconds(1_200))
                for step in 1...6 {
                    guard !sounding else { return }
                    voice.volume = 0.7 * (1 - Float(step) / 6)
                    try? await Task.sleep(for: .milliseconds(14))
                }
                guard !sounding else { return }
                voice.stop()
            }
            while quiet > .now, !sounding { try? await Task.sleep(until: quiet) }
        }

        /// False while something is still to be heard.
        func rest() -> Bool {
            guard !sounding, quiet <= .now else { return false }
            guard engine.isRunning else { return true }
            for (player, _) in cubes + bells { player.stop() }
            engine.stop()
            return true
        }

        private func start() -> Bool {
            if !engine.isRunning { try? engine.start() }
            return engine.isRunning
        }

        private static func read(_ asset: String) -> AVAudioPCMBuffer? {
            guard let url = MixingSoundPlayer.resourceURL(asset), let file = try? AVAudioFile(forReading: url),
                  let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
                  (try? file.read(into: buffer)) != nil else { return nil }
            return buffer
        }

        /// The steady middle of the recording, its end folded over its start.
        private static func seamless(_ whole: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
            let count = Int(whole.frameLength), from = count / 5, length = count / 2, overlap = length / 5
            guard overlap > 0, let source = whole.floatChannelData,
                  let part = AVAudioPCMBuffer(pcmFormat: whole.format, frameCapacity: AVAudioFrameCount(length)),
                  let target = part.floatChannelData else { return nil }
            part.frameLength = AVAudioFrameCount(length)
            for channel in 0..<Int(whole.format.channelCount) {
                for i in 0..<length {
                    let t = Float(i) / Float(overlap)
                    let dry = source[channel][from + i]
                    target[channel][i] = i < overlap ? dry * t.squareRoot() + source[channel][from + length + i] * (1 - t).squareRoot() : dry
                }
            }
            return part
        }
    }
}
