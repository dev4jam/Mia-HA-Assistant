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
  private enum Event: Sendable {
    case answer(AsyncBytes, HTTPURLResponse)
    case failure(any Error)
    /// The time of this try is over.
    case late(Int)
  }

  /// Sends a request and returns when the answer begins. A connection that has gone dead, for example overnight, says
  /// nothing at all, and sometimes a server does the same: after each limit the request goes out once more on a new
  /// connection, while the ones before may still answer. The first answer wins.
  func open(_ request: URLRequest, patience: [Duration]) async throws -> (AsyncBytes, HTTPURLResponse) {
    let (events, continuation) = AsyncStream.makeStream(of: Event.self)
    var tasks: [Task<Void, Never>] = []
    var index = 0
    var running = 0
    defer {
      for task in tasks { task.cancel() }

      continuation.finish()
    }

    func begin() {
      let (number, limit) = (index, patience[index])
      running += 1
      tasks.append(
        Task {
          do {
            let (bytes, response) = try await self.bytes(for: request)

            guard let http = response as? HTTPURLResponse else { throw BrainError.network }

            continuation.yield(.answer(bytes, http))
          } catch { continuation.yield(.failure(error)) }
        })
      tasks.append(
        Task {
          if (try? await Task.sleep(for: limit)) != nil { continuation.yield(.late(number)) }
        })
    }

    func beginAgain(_ reason: String) async {
      index += 1
      await Steps.mark("try \(index + 1)")
      Trace.note("http", "try \(index + 1) of \(patience.count): \(reason)")

      if index == patience.count - 1, let url = request.url { tasks.append(Task { await self.probe(url) }) }

      await startAfresh()
      begin()
    }

    guard !patience.isEmpty else { throw BrainError.network }

    begin()

    for await event in events {
      switch event {
      case .answer(let bytes, let http): return (bytes, http)
      case .failure(let error):
        running -= 1
        Trace.note("http", "try failed: \(error)")

        guard let error = error as? URLError, error.code != .cancelled else { throw error }

        if error.code == .networkConnectionLost, index < patience.count - 1 {
          await beginAgain("connection lost")
        } else if running == 0 {
          throw BrainError.network
        }
      case .late(let number) where number == index:
        guard index < patience.count - 1 else {
          Trace.note("http", "gave up: no answer to any of \(patience.count) tries")

          throw BrainError.network
        }

        await beginAgain("no answer in \(patience[index])")
      case .late: continue
      }
    }

    throw CancellationError()
  }

  /// The next request gets a new connection.
  func startAfresh() async { _ = try? await Deadline.run(.seconds(1)) { await self.flush() } }

  /// Opens a connection ahead of a request. A dead one is found out and thrown away. The answer does not matter.
  func warm(_ url: URL) async {
    let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)

    for _ in 0..<2 {
      if case .some(.some) = try? await Deadline.run(.seconds(2), { try await self.data(for: request) }) { return }

      guard !Task.isCancelled else { return }

      await startAfresh()
    }
  }

  // MARK: - Private

  /// Tells later whether the server could be reached at all while it left a request without an answer.
  private func probe(_ url: URL) async {
    guard let root = URL(string: "/", relativeTo: url)?.absoluteURL else { return }

    let request = URLRequest(url: root, cachePolicy: .reloadIgnoringLocalCacheData)
    _ = try? await Steps.measure("reach") {
      guard try await Deadline.run(.seconds(3), { try await self.data(for: request) }) != nil else {
        throw BrainError.network
      }
    }
  }
}
