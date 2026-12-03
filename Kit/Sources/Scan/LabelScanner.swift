import Catalog
import CoreGraphics
import Foundation
import ImageIO
import Vision

/// Reads bottle labels on device with Vision and matches what it reads against the catalog.
public struct LabelScanner: Sendable {
    public init() {}

    /// Text lines recognised in `image`, roughly top to bottom, each with where it sits.
    ///
    /// `orientation` is how the stored pixels must be turned to show the photo upright, as a camera records it
    /// (`UIImage.imageOrientation`), so camera pixels can be passed as stored. Text that is still sideways or tilted,
    /// such as a bottle lying down, is read as well.
    public func recognizeText(in image: CGImage, orientation: CGImagePropertyOrientation = .up) async throws -> [LabelLine] {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        let selected = L10n.locale.language
        let preferred = request.supportedRecognitionLanguages.filter { candidate in
            if L10n.isChinese { return L10n.resolve([candidate.minimalIdentifier]) == L10n.language }
            return candidate.languageCode == selected.languageCode
        }
        let defaults = [Locale.Language(identifier: "zh-Hans"), Locale.Language(identifier: "en-US")]
        request.recognitionLanguages = preferred + defaults.filter { !preferred.contains($0) }
        request.automaticallyDetectsLanguage = true
        // Brand names are not dictionary words: keep them as read rather than "corrected".
        request.usesLanguageCorrection = false
        // Positions come back relative to the upright photo; measure them in its pixels so angles stay true.
        let quarterTurned: Set<CGImagePropertyOrientation> = [.left, .right, .leftMirrored, .rightMirrored]
        let size = quarterTurned.contains(orientation)
            ? CGSize(width: image.height, height: image.width)
            : CGSize(width: image.width, height: image.height)
        return try await request.perform(on: image, orientation: orientation).compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string else { return nil }
            return LabelLine(text, bottomLeft: observation.bottomLeft.toImageCoordinates(size),
                             bottomRight: observation.bottomRight.toImageCoordinates(size),
                             topLeft: observation.topLeft.toImageCoordinates(size))
        }
    }

    /// Recognises the text in `image` and matches it against `catalog`.
    ///
    /// Indexing the catalog takes about ten milliseconds, little next to recognition, and always reflects the catalog
    /// as passed. To scan many photos against one catalog, keep a `LabelMatcher` and match `recognizeText(in:)` with it.
    public func scan(_ image: CGImage, orientation: CGImagePropertyOrientation = .up, catalog: Catalog) async throws -> [LabelMatch] {
        LabelMatcher(catalog: catalog).match(try await recognizeText(in: image, orientation: orientation))
    }
}
