import Catalog
import Foundation

enum CloudVisionError: Error, LocalizedError, Equatable {
    case deviceUnsupported, authentication, dailyLimit, serviceLimit, unavailable, timedOut

    var errorDescription: String? {
        switch self {
        case .deviceUnsupported: L10n.tr("这台设备不支持照片识别，请手动添加材料。")
        case .authentication: L10n.tr("设备验证未完成，请稍后重试。")
        case .dailyLimit: L10n.tr("今天的识别次数已用完，请明天再试。")
        case .serviceLimit, .unavailable: L10n.tr("识别服务暂时不可用，请稍后重试。")
        case .timedOut: L10n.tr("识别超时，请检查网络后重试。")
        }
    }

    static func message(for error: Error) -> String {
        if let error = error as? Self { return error.errorDescription! }
        if let error = error as? URLError {
            switch error.code {
            case .timedOut: return L10n.tr("识别超时，请检查网络后重试。")
            case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
                return L10n.tr("无法连接识别服务，请检查网络后重试。")
            default: break
            }
        }
        return unavailable.errorDescription!
    }

    static func serviceFailure(status: Int, code: String?) -> Self {
        switch code {
        case "device_limit": return .dailyLimit
        case "model_timeout": return .timedOut
        case "service_budget", "cloud_disabled", "rate_limit", "provider_credit_unavailable": return .serviceLimit
        case "unknown_device", "invalid_assertion", "invalid_attestation", "invalid_challenge", "key_conflict": return .authentication
        default: return status == 401 || status == 403 ? .authentication : .unavailable
        }
    }
}

struct CloudServiceError: Decodable {
    let error: String
    let requestID: String?
}

enum CloudHTTP {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.httpMaximumConnectionsPerHost = 2
        return URLSession(configuration: config)
    }()

    static func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        return try await session.data(for: request)
    }

    struct IncompleteUpload: Error { let underlying: URLError }

    static func retryableUpload(error: URLError, sent: Int64, expected: Int, receivedResponse: Bool) -> Bool {
        error.code == .networkConnectionLost && !receivedResponse && expected > 0 && sent >= 0 && sent < expected
    }

    static func withOneUploadRetry(_ operation: () async throws -> (Data, URLResponse)) async throws -> (Data, URLResponse) {
        do { return try await operation() }
        catch is IncompleteUpload {
            try Task.checkCancellation()
            ScanDiagnostics.record("cloud_upload_retry attempt=1")
            do { return try await operation() }
            catch let failure as IncompleteUpload { throw failure.underlying }
        }
    }

    static func sendPhoto(_ request: URLRequest) async throws -> (Data, URLResponse) {
        let state = UploadTask()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let task = session.dataTask(with: request) { data, response, error in
                    let sent = state.finish()
                    if let error {
                        if let network = error as? URLError,
                           retryableUpload(error: network, sent: sent, expected: request.httpBody?.count ?? 0, receivedResponse: response != nil) {
                            continuation.resume(throwing: IncompleteUpload(underlying: network))
                        } else { continuation.resume(throwing: error) }
                    } else if let data, let response { continuation.resume(returning: (data, response)) }
                    else { continuation.resume(throwing: URLError(.badServerResponse)) }
                }
                state.install(task)
                task.resume()
            }
        } onCancel: { state.cancel() }
    }

    /// All mutable state is protected by the lock, including cancellation before task creation.
    private final class UploadTask: @unchecked Sendable {
        private let lock = NSLock()
        private var task: URLSessionDataTask?
        private var cancelled = false
        func install(_ task: URLSessionDataTask) {
            let cancel = lock.withLock { self.task = task; return cancelled }
            if cancel { task.cancel() }
        }
        func finish() -> Int64 {
            lock.withLock { defer { task = nil }; return task?.countOfBytesSent ?? -1 }
        }
        func cancel() {
            let task = lock.withLock { cancelled = true; return self.task }
            task?.cancel()
        }
    }
}
