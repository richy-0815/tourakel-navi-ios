import Foundation

public enum QueueTimeout {
    public struct Expired: Error {}

    public static func run<T: Sendable>(on queue: DispatchQueue, seconds: Double,
                                        _ work: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<T, Error>) in
            let once = Once()
            queue.async {
                let r = Result { try work() }
                if once.claim() { c.resume(with: r) }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + seconds) {
                if once.claim() { c.resume(throwing: Expired()) }
            }
        }
    }

    private final class Once: @unchecked Sendable {
        private let lock = NSLock()
        private var done = false
        func claim() -> Bool { lock.withLock { defer { done = true }; return !done } }
    }
}
