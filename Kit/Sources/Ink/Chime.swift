import AudioToolbox
import Foundation

/// Two light taps of a bar spoon on a glass, for a timer running out. It plays as a system sound: the ring/silent
/// switch silences it, it mixes with whatever music is on, and the app's audio session is left alone.
/// `scripts/timer-chime.py` writes the sound.
public enum Chime {
    private static let sound: SystemSoundID? = {
        guard let url = Bundle.module.url(forResource: "timer-done", withExtension: "wav", subdirectory: "Sounds") else { return nil }
        var id: SystemSoundID = 0
        return AudioServicesCreateSystemSoundID(url as CFURL, &id) == kAudioServicesNoError ? id : nil
    }()

    public static func play() {
        if let sound { AudioServicesPlaySystemSound(sound) }
    }
}
