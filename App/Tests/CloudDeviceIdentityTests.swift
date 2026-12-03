import CryptoKit
import DeviceCheck
import Foundation
import Testing
@testable import Xiaojiudan

struct CloudDeviceIdentityTests {
    private let endpoint = URL(string: "https://api.menulet.app/v1/recognize")!
    private let body = Data("fixture".utf8)

    @Test func registeredKeyIsReusedAndAssertionCoversTheRequest() async throws {
        let service = AttestFixture(), gateway = GatewayFixture()
        let identity = CloudDeviceIdentity(service: service, defaultsSuite: UUID().uuidString, send: gateway.send)
        let first = try await identity.headers(body: body, endpoint: endpoint)
        let second = try await identity.headers(body: body, endpoint: endpoint)
        #expect(first["X-App-Attest-Key-Id"] == second["X-App-Attest-Key-Id"])
        #expect(await service.keys == 1)
        #expect(await gateway.paths == ["/v1/attest/challenge", "/v1/attest/register"])
        let digest = SHA256.hash(data: body).map { String(format: "%02x", $0) }.joined()
        #expect(await service.assertionHash == Data(SHA256.hash(data: Data("POST\n/v1/recognize\n\(digest)".utf8))))
    }

    @Test func transientAppleFailureReusesKeyAndChallengeOnExplicitRetry() async throws {
        let service = AttestFixture(attestationFailures: 1), gateway = GatewayFixture()
        let identity = CloudDeviceIdentity(service: service, defaultsSuite: UUID().uuidString, send: gateway.send)
        await #expect(throws: CloudVisionError.self) { try await identity.headers(body: body, endpoint: endpoint) }
        #expect(await service.attestations == 1, "No automatic retry against Apple")
        _ = try await identity.headers(body: body, endpoint: endpoint)
        #expect(await service.keys == 1)
        #expect(await service.attestationHashes.count == 2)
        #expect(await Set(service.attestationHashes).count == 1)
        #expect(await gateway.paths.filter { $0.hasSuffix("challenge") }.count == 1)
    }

    @Test func failedRegistrationUploadReusesProofAndPreservesNetworkError() async throws {
        let service = AttestFixture(), gateway = GatewayFixture(registrationFailures: 1)
        let identity = CloudDeviceIdentity(service: service, defaultsSuite: UUID().uuidString, send: gateway.send)
        await #expect(throws: URLError.self) { try await identity.headers(body: body, endpoint: endpoint) }
        _ = try await identity.headers(body: body, endpoint: endpoint)
        #expect(await service.keys == 1)
        #expect(await service.attestations == 1, "An already-attested key must not be attested again")
        #expect(await gateway.registrationBodies.count == 2)
        #expect(await Set(gateway.registrationBodies).count == 1)
    }

    @Test func restoredInvalidKeyIsReplacedOnce() async throws {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("restored-key", forKey: "menulet.appAttest.production.keyID")
        let service = AttestFixture(assertionFailures: 1), gateway = GatewayFixture()
        let identity = CloudDeviceIdentity(service: service, defaultsSuite: suite, send: gateway.send)
        let headers = try await identity.headers(body: body, endpoint: endpoint)
        #expect(headers["X-App-Attest-Key-Id"] == "key-1")
        #expect(await service.assertions == 2)
        #expect(await service.keys == 1)
    }

    @Test func repeatedInvalidKeysStopAfterOneRepair() async throws {
        let service = AttestFixture(assertionFailures: 9), gateway = GatewayFixture()
        let identity = CloudDeviceIdentity(service: service, defaultsSuite: UUID().uuidString, send: gateway.send)
        await #expect(throws: CloudVisionError.self) { try await identity.headers(body: body, endpoint: endpoint) }
        #expect(await service.assertions == 2)
        #expect(await service.keys == 2)
    }

    @Test func unsupportedDeviceNeverStartsRegistration() async throws {
        let service = AttestFixture(supported: false), gateway = GatewayFixture()
        let identity = CloudDeviceIdentity(service: service, defaultsSuite: UUID().uuidString, send: gateway.send)
        await #expect(throws: CloudVisionError.deviceUnsupported) { try await identity.headers(body: body, endpoint: endpoint) }
        #expect(await service.keys == 0)
        #expect(await gateway.paths.isEmpty)
    }

    @Test func concurrentCallsShareEnrollment() async throws {
        let service = AttestFixture(), gateway = GatewayFixture()
        let identity = CloudDeviceIdentity(service: service, defaultsSuite: UUID().uuidString, send: gateway.send)
        async let a = identity.headers(body: body, endpoint: endpoint)
        async let b = identity.headers(body: body, endpoint: endpoint)
        _ = try await (a, b)
        #expect(await service.keys == 1)
        #expect(await gateway.paths.count == 2)
    }

    @Test func cancellationDoesNotBecomeAuthenticationFailure() async throws {
        let service = AttestFixture(), gateway = GatewayFixture(cancel: true)
        let identity = CloudDeviceIdentity(service: service, defaultsSuite: UUID().uuidString, send: gateway.send)
        await #expect(throws: CancellationError.self) { try await identity.headers(body: body, endpoint: endpoint) }
    }

    @Test func rejectedAttestationDiscardsPendingProof() async throws {
        let service = AttestFixture(), gateway = GatewayFixture(rejectRegistration: true)
        let identity = CloudDeviceIdentity(service: service, defaultsSuite: UUID().uuidString, send: gateway.send)
        for _ in 0..<2 {
            await #expect(throws: CloudVisionError.authentication) { try await identity.headers(body: body, endpoint: endpoint) }
        }
        #expect(await service.keys == 2)
    }
}

private actor AttestFixture: AppAttesting {
    let isSupported: Bool
    var keys = 0, attestations = 0, assertions = 0
    var attestationHashes: [Data] = []
    var assertionHash: Data?
    var attestationFailures: Int
    var assertionFailures: Int
    init(supported: Bool = true, attestationFailures: Int = 0, assertionFailures: Int = 0) {
        isSupported = supported; self.attestationFailures = attestationFailures; self.assertionFailures = assertionFailures
    }
    func generateKey() async throws -> String { keys += 1; return "key-\(keys)" }
    func attestKey(_ id: String, hash: Data) async throws -> Data {
        attestations += 1; attestationHashes.append(hash)
        if attestationFailures > 0 { attestationFailures -= 1; throw DCError(.serverUnavailable) }
        return Data("proof".utf8)
    }
    func assertion(_ id: String, hash: Data) async throws -> Data {
        assertions += 1; assertionHash = hash
        if assertionFailures > 0 { assertionFailures -= 1; throw DCError(.invalidKey) }
        return Data("assertion".utf8)
    }
}

private actor GatewayFixture {
    var paths: [String] = []
    var registrationBodies: [Data] = []
    var registrationFailures: Int
    let cancel: Bool, rejectRegistration: Bool
    init(registrationFailures: Int = 0, cancel: Bool = false, rejectRegistration: Bool = false) {
        self.registrationFailures = registrationFailures; self.cancel = cancel; self.rejectRegistration = rejectRegistration
    }
    func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        let url = request.url!
        paths.append(url.path)
        if cancel { throw CancellationError() }
        var status = 200
        var data = Data(#"{"challenge":"challenge"}"#.utf8)
        if url.path.hasSuffix("register") {
            // Canonical encoding avoids dictionary serialization order affecting the assertion.
            let object = try JSONSerialization.jsonObject(with: request.httpBody!)
            registrationBodies.append(try JSONSerialization.data(withJSONObject: object, options: .sortedKeys))
            if registrationFailures > 0 { registrationFailures -= 1; throw URLError(.notConnectedToInternet) }
            if rejectRegistration { status = 401; data = Data(#"{"error":"invalid_attestation"}"#.utf8) }
            else { data = Data(#"{"registered":true}"#.utf8) }
        }
        return (data, HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }
}
