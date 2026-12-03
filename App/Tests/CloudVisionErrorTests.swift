import Catalog
import Foundation
import Testing
@testable import Xiaojiudan

struct CloudVisionErrorTests {
    @Test func uploadRecoveryDoesNotRepeatCompleteOrAmbiguousRequests() {
        let lost = URLError(.networkConnectionLost)
        #expect(CloudHTTP.retryableUpload(error: lost, sent: 410_194, expected: 497_485, receivedResponse: false))
        #expect(!CloudHTTP.retryableUpload(error: lost, sent: 497_485, expected: 497_485, receivedResponse: false))
        #expect(!CloudHTTP.retryableUpload(error: lost, sent: -1, expected: 497_485, receivedResponse: false))
        #expect(!CloudHTTP.retryableUpload(error: lost, sent: 1, expected: 10, receivedResponse: true))
        #expect(!CloudHTTP.retryableUpload(error: URLError(.timedOut), sent: 1, expected: 10, receivedResponse: false))
    }

    @Test func uploadRecoveryStopsAfterOneRetryAndUnwrapsTheNetworkError() async {
        var attempts = 0
        do {
            _ = try await CloudHTTP.withOneUploadRetry {
                attempts += 1
                throw CloudHTTP.IncompleteUpload(underlying: URLError(.networkConnectionLost))
            }
            Issue.record("Expected the second interrupted upload to fail")
        } catch { #expect((error as? URLError)?.code == .networkConnectionLost) }
        #expect(attempts == 2)
    }

    @Test func errorsGiveActionableMessagesInEveryLanguage() {
        let sources = ["这台设备不支持照片识别，请手动添加材料。", "无法连接识别服务，请检查网络后重试。", "正在准备照片", "正在连接识别服务"]
        for language in L10n.languages where language.id != "zh-Hans" {
            for source in sources {
                #expect(L10n.translations(for: language.id)[source]?.isEmpty == false)
            }
        }
        L10n.$override.withValue("en") {
            #expect(CloudVisionError.message(for: URLError(.notConnectedToInternet)).contains("connection"))
            #expect(CloudVisionError.message(for: URLError(.timedOut)).contains("timed out"))
            #expect(CloudVisionError.deviceUnsupported.errorDescription?.contains("manually") == true)
        }
    }

    @Test func serviceErrorsPreserveTheirMeaning() {
        #expect(CloudVisionError.serviceFailure(status: 429, code: "device_limit") == .dailyLimit)
        #expect(CloudVisionError.serviceFailure(status: 429, code: "service_budget") == .serviceLimit)
        #expect(CloudVisionError.serviceFailure(status: 503, code: "provider_credit_unavailable") == .serviceLimit)
        #expect(CloudVisionError.serviceFailure(status: 401, code: "unknown_device") == .authentication)
        #expect(CloudVisionError.serviceFailure(status: 503, code: nil) == .unavailable)
        #expect(CloudVisionError.serviceFailure(status: 504, code: "model_timeout") == .timedOut)
    }
}
