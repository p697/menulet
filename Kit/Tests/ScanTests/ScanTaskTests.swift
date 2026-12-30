import Foundation
import Testing
@testable import Scan

/// The gate deliberately ignores cancellation, like an OS callback that never comes back in time.
private actor ScanGate {
    var continuation: CheckedContinuation<Int, Never>?
    func wait() async -> Int { await withCheckedContinuation { continuation = $0 } }
    func resume(_ value: Int) { continuation?.resume(returning: value); continuation = nil }
    var waiting: Bool { continuation != nil }
}

@MainActor
struct ScanTaskTests {
    /// Waits for what is expected, however slow the machine; a fixed pause fails on a busy one.
    private func wait(until happened: () -> Bool) async throws {
        let limit = ContinuousClock.now + .seconds(30)
        while !happened(), .now < limit { try await Task.sleep(for: .milliseconds(5)) }
    }

    @Test func timeoutDoesNotWaitForUncooperativeOperation() async throws {
        let task = ScanTask<Int>(), gate = ScanGate()
        var replies: [Result<Int, Error>] = []
        task.start(timeout: .milliseconds(50), operation: { await gate.wait() }) { replies.append($0) }
        while !(await gate.waiting) { await Task.yield() }
        try await wait(until: { !replies.isEmpty })
        #expect(replies.count == 1)
        if case .failure(let error) = replies.first { #expect(error is ScanTask<Int>.Failure) }
        else { Issue.record("Expected timeout") }
        await gate.resume(1)
        try await Task.sleep(for: .milliseconds(30))
        #expect(replies.count == 1)
    }

    @Test func retryIgnoresOldResultAndCancelsOldDeadline() async throws {
        let task = ScanTask<Int>(), gate = ScanGate()
        var replies: [Int] = []
        task.start(timeout: .milliseconds(50), operation: { await gate.wait() }) { if case .success(let v) = $0 { replies.append(v) } }
        while !(await gate.waiting) { await Task.yield() }
        task.start(timeout: .seconds(1), operation: { 2 }) { if case .success(let v) = $0 { replies.append(v) } }
        await gate.resume(1)
        try await wait(until: { !replies.isEmpty })
        // Past the first run's deadline, which must not answer either.
        try await Task.sleep(for: .milliseconds(150))
        #expect(replies == [2])
    }

    @Test func closingSuppressesCompletionAndTimeout() async throws {
        let task = ScanTask<Int>(), gate = ScanGate()
        var completed = false
        task.start(timeout: .seconds(60), operation: { await gate.wait() }) { _ in completed = true }
        while !(await gate.waiting) { await Task.yield() }
        task.cancel()
        await gate.resume(1)
        try await Task.sleep(for: .milliseconds(150))
        #expect(!completed)
    }

    @Test func errorEndsTheRunOnce() async throws {
        let task = ScanTask<Int>()
        var count = 0
        task.start(timeout: .milliseconds(50), operation: { throw URLError(.notConnectedToInternet) }) {
            if case .failure(let error) = $0 { #expect((error as? URLError)?.code == .notConnectedToInternet) }
            else { Issue.record("Expected network error") }
            count += 1
        }
        try await wait(until: { count > 0 })
        // Past the deadline, which must not answer a second time.
        try await Task.sleep(for: .milliseconds(150))
        #expect(count == 1)
    }
}
