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

nonisolated extension URLSession {
  /// Sends a request and returns when the answer begins. A connection that has gone dead, for example overnight, says
  /// nothing at all: after the first limit the request goes out again on a new one.
  func open(_ request: URLRequest, patience: [Duration]) async throws -> (AsyncBytes, HTTPURLResponse) {
    for (index, limit) in patience.enumerated() {
      do {
        if let (bytes, response) = try await Deadline.run(limit, { try await self.bytes(for: request) }) {
          guard let http = response as? HTTPURLResponse else { throw BrainError.network }

          return (bytes, http)
        }
      } catch let error as URLError where error.code != .cancelled {
        guard error.code == .networkConnectionLost, index < patience.count - 1 else { throw BrainError.network }
      }

      await startAfresh()
    }

    throw BrainError.network
  }

  /// The next request gets a new connection.
  func startAfresh() async { _ = try? await Deadline.run(.seconds(1)) { await self.flush() } }
}
