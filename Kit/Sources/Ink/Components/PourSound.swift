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
    func chime() { Task { await output.chime() } }

    func stop() {
        generation += 1
        let turn = generation
        Task {
            await output.fade()
            guard turn == generation else { return }
            await output.rest()
            session.release()
        }
    }

    private actor Output {
        private let engine = AVAudioEngine()
        private let voice = AVAudioPlayerNode(), bell = AVAudioPlayerNode()
        private let pitch = AVAudioUnitVarispeed()
        private var loop: AVAudioPCMBuffer?, ending: AVAudioPCMBuffer?
        private var ready = false, sounding = false
        /// Nothing may stop the engine before this: the last drop of a pour, or the bell of a finished one.
        private var quiet = ContinuousClock.now

        private func prepare() {
            guard !ready else { return }
            ready = true
            loop = Self.read("pour-2").flatMap(Self.seamless)
            ending = Self.read("finish")
            engine.attach(voice); engine.attach(pitch); engine.attach(bell)
            engine.connect(voice, to: pitch, format: loop?.format)
            engine.connect(pitch, to: engine.mainMixerNode, format: loop?.format)
            engine.connect(bell, to: engine.mainMixerNode, format: ending?.format)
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

        func chime() {
            prepare()
            guard let ending, start() else { return }
            bell.volume = 0.55
            bell.scheduleBuffer(ending, at: nil)
            bell.play()
            quiet = max(quiet, .now + .seconds(Double(ending.frameLength) / ending.format.sampleRate + 0.1))
        }

        func fade() async {
            if sounding {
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

        func rest() {
            guard !sounding, quiet <= .now, engine.isRunning else { return }
            bell.stop()
            engine.stop()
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
