import Foundation

/// A scan's UI deadline must also work when an OS or network operation ignores cancellation.
/// Only the current run can deliver a result; dismissing or retrying invalidates late completions.
@MainActor
public final class ScanTask<Value: Sendable> {
    public enum Failure: Error { case timedOut }
    private var operation: Task<Void, Never>?
    private var deadline: Task<Void, Never>?
    private var run: UUID?

    public init() {}

    public func start(timeout: Duration, operation work: @escaping @Sendable () async throws -> Value,
                      completion: @escaping @MainActor (Result<Value, Error>) -> Void) {
        cancel()
        let id = UUID()
        run = id
        operation = Task { [weak self] in
            let result: Result<Value, Error>
            do { result = .success(try await work()) }
            catch { result = .failure(error) }
            guard let self, self.run == id else { return }
            self.cancel()
            completion(result)
        }
        deadline = Task { [weak self] in
            do { try await Task.sleep(for: timeout) }
            catch { return }
            guard let self, self.run == id else { return }
            self.cancel()
            completion(.failure(Failure.timedOut))
        }
    }

    public func cancel() {
        run = nil
        operation?.cancel()
        deadline?.cancel()
        operation = nil
        deadline = nil
    }
}
