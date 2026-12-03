import CryptoKit
import DeviceCheck
import Foundation

protocol AppAttesting: Sendable {
    var isSupported: Bool { get async }
    func generateKey() async throws -> String
    func attestKey(_ id: String, hash: Data) async throws -> Data
    func assertion(_ id: String, hash: Data) async throws -> Data
}

struct SystemAppAttesting: AppAttesting {
    var isSupported: Bool { DCAppAttestService.shared.isSupported }
    func generateKey() async throws -> String { try await DCAppAttestService.shared.generateKey() }
    func attestKey(_ id: String, hash: Data) async throws -> Data {
        try await DCAppAttestService.shared.attestKey(id, clientDataHash: hash)
    }
    func assertion(_ id: String, hash: Data) async throws -> Data {
        try await DCAppAttestService.shared.generateAssertion(id, clientDataHash: hash)
    }
}

/// Only public registration data is cached; Apple's private key never leaves the device.
actor CloudDeviceIdentity {
    static let shared = CloudDeviceIdentity()
    private static let savedKey = "menulet.appAttest.production.keyID"
    private let service: any AppAttesting
    private let defaults: UserDefaults
    private let send: @Sendable (URLRequest) async throws -> (Data, URLResponse)
    private var enrolling: Task<String, Error>?
    private var pending: Registration?

    private struct Registration {
        let id: String
        var challenge: String?
        var proof: Data?
        var expires = Date.distantPast
    }

    init(service: any AppAttesting = SystemAppAttesting(), defaultsSuite: String? = nil,
         send: @escaping @Sendable (URLRequest) async throws -> (Data, URLResponse) = CloudHTTP.send) {
        self.service = service
        self.defaults = defaultsSuite.flatMap(UserDefaults.init(suiteName:)) ?? .standard
        self.send = send
    }

    func headers(body: Data, endpoint: URL) async throws -> [String: String] {
        guard await service.isSupported else { throw CloudVisionError.deviceUnsupported }
        let digest = SHA256.hash(data: body).map { String(format: "%02x", $0) }.joined()
        let hash = Data(SHA256.hash(data: Data(("POST\n/v1/recognize\n" + digest).utf8)))
        // A restored preference may refer to a key absent from this device. Repair it once;
        // never retry transient Apple failures automatically or resend a recognition request.
        for attempt in 0..<2 {
            let id = try await registeredKey(endpoint: endpoint)
            try Task.checkCancellation()
            do {
                let proof = try await service.assertion(id, hash: hash)
                try Task.checkCancellation()
                return ["X-App-Attest-Key-Id": id, "X-App-Attest-Assertion": proof.base64EncodedString()]
            } catch {
                let invalid = Self.isInvalidKey(error)
                if invalid { forgetRegistration() }
                record(error, stage: "assertion")
                if invalid && attempt == 0 { continue }
                throw Self.userError(error)
            }
        }
        throw CloudVisionError.authentication
    }

    func forgetRegistration() {
        defaults.removeObject(forKey: Self.savedKey)
        pending = nil
    }

    private func registeredKey(endpoint: URL) async throws -> String {
        if let existing = defaults.string(forKey: Self.savedKey) { return existing }
        if let enrolling { return try await enrolling.value }
        let task = Task { try await self.register(endpoint: endpoint) }
        enrolling = task
        defer { enrolling = nil }
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    private func register(endpoint: URL) async throws -> String {
        var stage = "key"
        do {
            // Keep one in-memory registration for explicit retries. The server challenge lasts
            // five minutes; use four to leave room for network transit and clock differences.
            if let value = pending, value.proof != nil && value.expires <= Date() { pending = nil }
            if pending == nil { pending = Registration(id: try await service.generateKey()) }
            try Task.checkCancellation()
            var registration = pending!
            if registration.challenge == nil || registration.expires <= Date() {
                stage = "challenge"
                let data = try await post("/v1/attest/challenge", body: ["keyID": registration.id], endpoint: endpoint)
                registration.challenge = try JSONDecoder().decode(Challenge.self, from: data).challenge
                registration.expires = Date().addingTimeInterval(240)
                pending = registration
            }
            if registration.proof == nil {
                stage = "attestation"
                registration.proof = try await service.attestKey(registration.id,
                    hash: Data(SHA256.hash(data: Data(registration.challenge!.utf8))))
                pending = registration
            }
            try Task.checkCancellation()
            stage = "registration"
            _ = try await post("/v1/attest/register", body: ["keyID": registration.id,
                "challenge": registration.challenge!, "attestation": registration.proof!.base64EncodedString()], endpoint: endpoint)
            defaults.set(registration.id, forKey: Self.savedKey)
            pending = nil
            try Task.checkCancellation()
            return registration.id
        } catch {
            if Self.isInvalidKey(error) { pending = nil }
            record(error, stage: stage)
            throw Self.userError(error)
        }
    }

    private struct Challenge: Decodable { let challenge: String }
    private func post(_ path: String, body: [String: String], endpoint: URL) async throws -> Data {
        guard var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false) else { throw CloudVisionError.authentication }
        components.path = path; components.query = nil
        guard let url = components.url else { throw CloudVisionError.authentication }
        var request = URLRequest(url: url); request.httpMethod = "POST"; request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        let (data, response) = try await send(request)
        guard let http = response as? HTTPURLResponse, data.count < 16_000 else { throw CloudVisionError.unavailable }
        guard http.statusCode == 200 else {
            let failure = try? JSONDecoder().decode(CloudServiceError.self, from: data)
            if let code = failure?.error, ["invalid_challenge", "invalid_attestation", "key_conflict"].contains(code) { pending = nil }
            ScanDiagnostics.record("device_registration_response status=\(http.statusCode)")
            throw CloudVisionError.serviceFailure(status: http.statusCode, code: failure?.error)
        }
        return data
    }

    private static func isInvalidKey(_ error: Error) -> Bool {
        let error = error as NSError
        return error.domain == DCError.errorDomain && error.code == DCError.invalidKey.rawValue
    }

    private static func userError(_ error: Error) -> Error {
        if error is CancellationError || error is URLError || error is CloudVisionError { return error }
        return CloudVisionError.authentication
    }

    private func record(_ error: Error, stage: String) {
        // Numeric codes only: framework descriptions can include request or device data.
        ScanDiagnostics.record("device_verification_failed stage=\(stage) code=\((error as NSError).code)")
    }
}
