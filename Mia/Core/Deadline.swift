import Foundation

/// Waits only so long. The network of a phone sometimes neither answers nor fails, and Mia must not hang with it.
nonisolated enum Deadline {
  /// `nil` when the time is up. Returns at once when the waiting task is cancelled, even if the work does not listen.
  static func run<Value: Sendable>(
    _ limit: Duration, _ work: @escaping @Sendable () async throws -> Value
  ) async throws -> Value? {
    let (stream, continuation) = AsyncThrowingStream.makeStream(of: Value?.self)
    let working = Task {
      do {
        continuation.yield(try await work())
        continuation.finish()
      } catch {
        continuation.finish(throwing: error)
      }
    }
    let clock = Task {
      try await Task.sleep(for: limit)
      continuation.yield(nil)
      continuation.finish()
    }
    defer {
      working.cancel()
      clock.cancel()
    }

    for try await value in stream { return value }

    throw CancellationError()
  }
}
