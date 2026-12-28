import Foundation
import Synchronization

/// All requests of the app go through here. On 28.12.2026 the session of the system stopped opening connections, to any
/// address, while the rest of the phone had a network, and stayed so for five hours. So one that says nothing is replaced
/// by a new one.
nonisolated final class WebSession: Sendable {
  private struct State {
    var session: URLSession
    var number = 1
    var start = ContinuousClock.now
    var lastAnswer: ContinuousClock.Instant?
    /// Sessions in a row that have not answered once.
    var silent = 0
  }

  private enum Event: Sendable {
    case answer(URLSession.AsyncBytes, HTTPURLResponse)
    case failure(any Error)
    /// The time of this try is over.
    case late(Int)
  }

  private let make: @Sendable () -> URLSession
  private let state: Mutex<State>

  /// A request may just be starting on a session that was replaced, and starting on a closed one crashes the app.
  private static let farewell = Duration.seconds(60)

  init(_ make: @escaping @Sendable () -> URLSession) {
    self.make = make
    state = Mutex(State(session: make()))
  }

  // MARK: - Interface

  func data(from url: URL) async throws -> (Data, URLResponse) { try await data(for: URLRequest(url: url)) }

  func data(for request: URLRequest) async throws -> (Data, URLResponse) { try await load(request, current) }

  /// `nil` when the time is up.
  func data(for request: URLRequest, within limit: Duration) async throws -> (Data, URLResponse)? {
    let session = current
    let answer = try await Deadline.run(limit) { try await self.load(request, session) }

    if answer == nil { replace(session, request, "no answer in \(limit)") }

    return answer
  }

  /// Sends a request and returns when the answer begins. A connection that has gone dead, for example overnight, says
  /// nothing at all, and sometimes a server does the same: after each limit the request goes out once more on a new
  /// connection, while the ones before may still answer. The first answer wins.
  func open(_ request: URLRequest, patience: [Duration]) async throws -> (
    URLSession.AsyncBytes, HTTPURLResponse
  ) {
    let (events, continuation) = AsyncStream.makeStream(of: Event.self)
    var tasks: [Task<Void, Never>] = []
    var index = 0
    var running = 0
    var session = current
    defer {
      for task in tasks { task.cancel() }

      continuation.finish()
    }

    func begin() {
      let (number, limit) = (index, patience[index])
      running += 1
      session = current
      let used = session
      tasks.append(
        Task {
          do {
            let (bytes, response) = try await used.bytes(for: request)
            self.noteAnswer()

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

      replace(session, request, reason)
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
          replace(session, request, "no answer to the last try")

          throw BrainError.network
        }

        await beginAgain("no answer in \(patience[index])")
      case .late: continue
      }
    }

    throw CancellationError()
  }

  /// Opens a connection ahead of a request. A dead one is found out and thrown away. The answer does not matter.
  func warm(_ url: URL) async {
    let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)

    for _ in 0..<2 {
      if case .some(.some) = try? await data(for: request, within: .seconds(2)) { return }

      guard !Task.isCancelled else { return }
    }
  }

  // MARK: - Private

  private var current: URLSession { state.withLock { $0.session } }

  private func load(_ request: URLRequest, _ session: URLSession) async throws -> (Data, URLResponse) {
    do {
      let answer = try await session.data(for: request)
      noteAnswer()

      return answer
    } catch let error as URLError where error.code == .timedOut {
      replace(session, request, "timed out")

      throw error
    }
  }

  private func noteAnswer() {
    let silent = state.withLock { state in
      defer { state.silent = 0 }
      state.lastAnswer = .now

      return state.silent
    }

    if silent > 0 { Trace.note("web", "answers again, sessions replaced since the last answer: \(silent)") }
  }

  /// The next request gets a new session. The old one may still finish what it has begun. When several requests fail on
  /// one session it is replaced only once.
  private func replace(_ old: URLSession, _ request: URLRequest, _ reason: String) {
    let before: State? = state.withLock { state in
      guard state.session === old else { return nil }

      defer {
        state = State(
          session: make(), number: state.number + 1, lastAnswer: state.lastAnswer, silent: state.silent + 1)
      }

      return state
    }

    guard let before else { return }

    let host = request.url?.host() ?? "?"
    let age = { (instant: ContinuousClock.Instant) in "\(Int(instant.duration(to: .now) / .seconds(1))) s" }
    Trace.note(
      "web",
      "session \(before.number) replaced after \(age(before.start)): \(host) \(reason), last answer "
        + "\(before.lastAnswer.map { "\(age($0)) ago" } ?? "never"), \(RunLog.openFiles()) files open")

    // A second silent session in a row: is it the phone, or only the sessions of this app?
    if before.silent == 1 { Trace.tryPlainConnection(host) }

    Task.detached {
      let running = await Self.running(old)
      Trace.note("web", "session \(before.number) had \(running) requests running")
      try? await Task.sleep(for: Self.farewell)
      old.finishTasksAndInvalidate()
    }
  }

  private static func running(_ session: URLSession) async -> String {
    let count = try? await Deadline.run(.seconds(2)) { await session.allTasks.count }

    return count.flatMap(\.self).map(String.init) ?? "an unknown number of"
  }

  /// Tells later whether the server could be reached at all while it left a request without an answer.
  private func probe(_ url: URL) async {
    guard let root = URL(string: "/", relativeTo: url)?.absoluteURL else { return }

    let request = URLRequest(url: root, cachePolicy: .reloadIgnoringLocalCacheData)
    _ = try? await Steps.measure("reach") {
      guard try await self.data(for: request, within: .seconds(3)) != nil else {
        throw BrainError.network
      }
    }
  }
}
