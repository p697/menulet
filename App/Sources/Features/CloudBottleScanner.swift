import Catalog
import Foundation
import OSLog
import Scan
import Screens
import UIKit

/// The public service authenticates this app with App Attest. Provider keys stay in Cloudflare Secrets.
enum CloudBottleScanner {
    enum Stage: Sendable { case preparing, verifying, recognizing }
    static var endpoint: URL? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "VisionServiceURL") as? String,
              let url = URL(string: raw), url.scheme == "https" else { return nil }
        return url
    }
    private static let logger = Logger(subsystem: "com.ziweiliu.xiaojiudan", category: "CloudRecognition")

    static func recognize(_ image: CGImage, progress: @Sendable (Stage) async -> Void = { _ in }) async throws -> CloudRecognition {
        #if DEBUG
        // A simulator cannot attest, so a UI test brings the service's answer along.
        if ProcessInfo.processInfo.arguments.contains("-ui-testing"), let raw = ProcessInfo.processInfo.environment["MENULET_UI_SCAN_RESULT"] {
            await progress(.recognizing)
            try await Task.sleep(for: .seconds(1))
            return try JSONDecoder().decode(CloudRecognition.self, from: Data(raw.utf8))
        }
        #endif
        guard let endpoint else { throw URLError(.unsupportedURL) }
        try Task.checkCancellation()
        let started = ContinuousClock.now
        logger.info("recognition_stage stage=encoding")
        ScanDiagnostics.record("cloud_encoding")
        await progress(.preparing)
        let data = await Task.detached(priority: .userInitiated) {
            let source = UIImage(cgImage: image)
            let scale = min(1, 1600 / max(source.size.width, source.size.height))
            let size = CGSize(width: source.size.width * scale, height: source.size.height * scale)
            let format = UIGraphicsImageRendererFormat(); format.scale = 1
            return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.82) { _ in
                source.draw(in: CGRect(origin: .zero, size: size))
            }
        }.value
        try Task.checkCancellation()
        guard data.count <= 3_300_000 else { throw URLError(.dataLengthExceedsMaximum) }
        var request = URLRequest(url: endpoint); request.httpMethod = "POST"; request.timeoutInterval = 40
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body = try JSONEncoder().encode(["image": data.base64EncodedString(), "locale": L10n.language])
        request.httpBody = body
        let (responseBody, response) = try await CloudHTTP.withOneUploadRetry {
            logger.info("recognition_stage stage=device_verification")
            ScanDiagnostics.record("cloud_verification")
            await progress(.verifying)
            let headers = try await CloudDeviceIdentity.shared.headers(body: body, endpoint: endpoint)
            for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }
            try Task.checkCancellation()
            let elapsed = started.duration(to: .now).components
            let remaining = 60 - Double(elapsed.seconds) - Double(elapsed.attoseconds) / 1e18
            guard remaining > 0 else { throw URLError(.timedOut) }
            request.timeoutInterval = min(40, remaining)
            await progress(.recognizing)
            logger.info("recognition_stage stage=request bytes=\(body.count)")
            ScanDiagnostics.record("cloud_request")
            return try await CloudHTTP.sendPhoto(request)
        }
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse, responseBody.count < 200_000 else { throw CloudVisionError.unavailable }
        logger.info("recognition_response status=\(http.statusCode) elapsed=\(String(describing: started.duration(to: .now)), privacy: .public) ray=\(http.value(forHTTPHeaderField: "CF-Ray") ?? "none", privacy: .public)")
        ScanDiagnostics.record("cloud_response status=\(http.statusCode)")
        if http.statusCode != 200 {
            let error = try? JSONDecoder().decode(CloudServiceError.self, from: responseBody)
            logger.error("recognition_rejected code=\(error?.error ?? "unknown", privacy: .public) requestID=\(error?.requestID ?? "none", privacy: .public)")
            if error?.error == "unknown_device" { await CloudDeviceIdentity.shared.forgetRegistration() }
            throw CloudVisionError.serviceFailure(status: http.statusCode, code: error?.error)
        }
        let result = try JSONDecoder().decode(CloudRecognition.self, from: responseBody)
        guard result.bottles.count <= 30 else { throw URLError(.cannotParseResponse) }
        return result
    }
}

extension ScanCandidate {
    /// A bottle the cloud read: named as its label says, in the reader's language where the service gave one, filed under
    /// the catalog's kind when one fits. Unsure readings, and bottles of no known kind, wait for the user to tick them.
    init(observation: BottleObservation, index: Int, ingredient: Ingredient?, alreadyOwned: (IngredientID, String?) -> Bool) {
        let original = [observation.brand, observation.product].filter { !$0.isEmpty }.joined(separator: " · ")
        let name = observation.displayName.flatMap { $0.isEmpty ? nil : $0 } ?? original
        let brand = name.isEmpty ? nil : name
        self.init(id: "cloud-\(index)", ingredient: ingredient, brand: brand, evidence: observation.labelText,
                  alreadyOwned: ingredient.map { alreadyOwned($0.id, brand) } ?? false, needsReview: observation.needsReview)
    }
}
