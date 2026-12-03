import Foundation
import Catalog
import Testing
import Scan
import UIKit
@testable import Xiaojiudan

/// Explicit opt-in. The public fixture is passed by the local test runner, never bundled in the app.
struct ProductionVisionTests {
    private struct Fixture: Decodable {
        let name: String
        let image: String
        let minimum: Int
        let maximum: Int
        let brand: String?
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["MENULET_FIXTURE_FILE"] != nil))
    func representativePhotosUseThePhysicalDeviceNetwork() async throws {
        #if targetEnvironment(simulator)
        Issue.record("The network acceptance suite requires a physical device")
        #else
        #expect(ProcessInfo.processInfo.environment["XIAOJIUDAN_VISION_TOKEN"] == nil)
        let name = try #require(ProcessInfo.processInfo.environment["MENULET_FIXTURE_FILE"])
        let url = try #require(FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first).appendingPathComponent(name)
        defer { try? FileManager.default.removeItem(at: url) }
        let fixtures = try JSONDecoder().decode([Fixture].self, from: Data(contentsOf: url))
        for fixture in fixtures {
            let data = try #require(Data(base64Encoded: fixture.image))
            let image = try #require(UIImage(data: data)?.cgImage)
            let started = ContinuousClock.now
            let result = try await L10n.$override.withValue("zh-Hans") { try await CloudBottleScanner.recognize(image) }
            #expect((fixture.minimum...fixture.maximum).contains(result.bottles.count), "Unexpected bottle count: \(fixture.name)")
            if let brand = fixture.brand {
                #expect(result.bottles.contains { $0.brand.localizedCaseInsensitiveContains(brand) }, "Missing brand: \(fixture.name)")
            }
            if fixture.name == "monin-counter" {
                #expect(!result.bottles.contains { $0.brand.localizedCaseInsensitiveContains("Monin") && $0.category.localizedCaseInsensitiveContains("liqueur") })
            }
            let json = String(decoding: try JSONEncoder().encode(result), as: UTF8.self)
            print("MENULET_FIXTURE \(fixture.name) duration=\(started.duration(to: .now)) result=\(json)")
        }
        #endif
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["MENULET_ANY_PHOTO_TEST"] == "1"))
    @MainActor func suppliedPhotoCompletesThroughScanTask() async throws {
        let encoded = try #require(ProcessInfo.processInfo.environment["MENULET_TEST_IMAGE"])
        let data = try #require(Data(base64Encoded: encoded))
        let image = try #require(UIImage(data: data)?.cgImage)
        let started = ContinuousClock.now
        let task = ScanTask<CloudRecognition>()
        let result: Result<CloudRecognition, Error> = await withCheckedContinuation { continuation in
            task.start(timeout: .seconds(60), operation: { try await CloudBottleScanner.recognize(image) }) {
                continuation.resume(returning: $0)
            }
        }
        let recognition = try result.get()
        #expect(!recognition.bottles.isEmpty)
        #expect(recognition.model?.isEmpty == false)
        print("MENULET_DEVICE_CLOUD duration=\(started.duration(to: .now)) bottles=\(recognition.bottles.count) model=\(recognition.model ?? "")")
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["MENULET_LIVE_DEVICE_TEST"] == "1"))
    func freshRegistrationUsesProductionAppAttest() async throws {
        #if targetEnvironment(simulator)
        Issue.record("Fresh production attestation requires a physical device")
        #else
        let suite = "Menulet.RegistrationAcceptance." + UUID().uuidString
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let identity = CloudDeviceIdentity(defaultsSuite: suite)
        let endpoint = try #require(CloudBottleScanner.endpoint)
        let first = try await identity.headers(body: Data("registration acceptance".utf8), endpoint: endpoint)
        let second = try await identity.headers(body: Data("second assertion".utf8), endpoint: endpoint)
        #expect(first["X-App-Attest-Key-Id"] == second["X-App-Attest-Key-Id"])
        #expect(first["X-App-Attest-Assertion"] != second["X-App-Attest-Assertion"])
        print("MENULET_FRESH_REGISTRATION_VERIFIED production=true assertions=2")
        #endif
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["MENULET_LIVE_DEVICE_TEST"] == "1"))
    func physicalDeviceAttestationAndRecognition() async throws {
        #if targetEnvironment(simulator)
        Issue.record("这个验收必须在真机上运行，不允许测试令牌绕过 App Attest。")
        #else
        #expect(ProcessInfo.processInfo.environment["XIAOJIUDAN_VISION_TOKEN"] == nil)
        let encoded = try #require(ProcessInfo.processInfo.environment["MENULET_TEST_IMAGE"])
        let data = try #require(Data(base64Encoded: encoded))
        let image = try #require(UIImage(data: data)?.cgImage)
        for language in ["zh-Hans", "ja"] {
            let result = try await L10n.$override.withValue(language) { try await CloudBottleScanner.recognize(image) }
            #expect(result.model?.isEmpty == false)
            let bottle = try #require(result.bottles.first { $0.brand.localizedCaseInsensitiveContains("Cointreau") })
            let display = try #require(bottle.displayName)
            #expect(display.contains(language == "ja" ? "コアントロー" : "君度"))
            #expect(bottle.suggestedIngredient(in: .shared) == "triple_sec")
            print("MENULET_REAL_DEVICE_VERIFIED locale=\(language) model=\(result.model ?? "") display=\(display) bottles=\(result.bottles.count)")
        }
        #endif
    }
}
