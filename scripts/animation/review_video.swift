import AVFoundation
import Foundation
import ImageIO

// Usage: swift scripts/animation/review_video.swift <video> <output-directory> <seconds ...>
// AVFoundation honors the simulator recording's media timeline. FFmpeg timestamp sampling of
// the original simctl file can skip/reorder frames and must not be used as evidence of a hitch.
let arguments = Array(CommandLine.arguments.dropFirst())
guard arguments.count >= 3 else {
    fatalError("Expected video, output directory, then sample times")
}
let source = URL(fileURLWithPath: arguments[0])
let output = URL(fileURLWithPath: arguments[1])
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
let generator = AVAssetImageGenerator(asset: AVURLAsset(url: source))
generator.appliesPreferredTrackTransform = true
generator.maximumSize = CGSize(width: 900, height: 1800)
generator.requestedTimeToleranceBefore = .zero
generator.requestedTimeToleranceAfter = .zero
for (index, value) in arguments.dropFirst(2).enumerated() {
    guard let seconds = Double(value), seconds.isFinite, seconds >= 0 else {
        fatalError("Invalid time: \(value)")
    }
    let result = try await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600))
    let url = output.appendingPathComponent(String(format: "%03d-%.2f.png", index, seconds))
    let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, result.image, nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("Could not write \(url.path)") }
    print(String(format: "%.3f → %.3f", seconds, result.actualTime.seconds), url.path)
}
