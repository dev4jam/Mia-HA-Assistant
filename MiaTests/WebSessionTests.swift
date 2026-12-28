import Foundation
import Synchronization
import Testing

@testable import Mia

/// The first session of the system is jammed: it never opens a connection, whatever the address.
struct WebSessionTests {
  private let jammed = StubProtocol.Server { _, _ in .init(hangs: true) }
  private let working = StubProtocol.Server { _, _ in .init(body: "fine") }
  private let url = URL(string: "https://example.com/")

  /// The session of the app and the number of sessions made for it.
  private func web(jammedSessions: Int = 1) -> (WebSession, @Sendable () -> Int) {
    let made = Made()
    let web = WebSession { [jammed, working] in
      StubProtocol.urlSession(for: made.next() <= jammedSessions ? jammed : working)
    }

    return (web, { made.count })
  }

  private nonisolated final class Made: Sendable {
    private let number = Mutex(0)

    var count: Int { number.withLock { $0 } }

    func next() -> Int {
      number.withLock {
        $0 += 1

        return $0
      }
    }
  }

  @Test func theNextRequestAfterSilenceWorks() async throws {
    let (web, made) = web()
    let request = URLRequest(url: try #require(url))

    #expect(try await web.data(for: request, within: .milliseconds(50)) == nil)
    #expect(try await web.data(for: request).0 == Data("fine".utf8))
    #expect(made() == 2)
  }

  /// This is how it was on 28.12.2026: the time of the request was over before the one of the app.
  @Test func aRequestThatTimesOutReplacesTheSession() async throws {
    let (web, made) = web()
    let request = URLRequest(url: try #require(url), timeoutInterval: 0.2)

    await #expect(throws: URLError.self) { _ = try await web.data(for: request) }
    #expect(try await web.data(for: request).0 == Data("fine".utf8))
    #expect(made() == 2)
  }

  @Test func theTriggerRepairsTheConnectionBeforeTheQuestion() async throws {
    let (web, made) = web()
    await web.warm(try #require(url))

    #expect(working.requests.count == 1)
    #expect(made() == 2)
  }

  @Test func aSecondTryOfOneQuestionGetsThrough() async throws {
    let (web, _) = web(jammedSessions: 2)
    let (bytes, response) = try await web.open(
      URLRequest(url: try #require(url)), patience: [.milliseconds(50), .milliseconds(50), .seconds(5)])
    var text = Data()

    for try await byte in bytes { text.append(byte) }

    #expect(response.statusCode == 200)
    #expect(text == Data("fine".utf8))
    #expect(jammed.requests.count == 2)
  }

  @Test func severalSilentRequestsReplaceTheSessionOnce() async throws {
    let (web, made) = web()
    let request = URLRequest(url: try #require(url))

    await withTaskGroup { group in
      for _ in 0..<4 {
        group.addTask { _ = try? await web.data(for: request, within: .milliseconds(200)) }
      }
    }

    #expect(made() == 2)
  }

  @Test func anErrorOrAnAnswerKeepsTheSession() async throws {
    let offline = StubProtocol.Server { _, count in
      count == 1 ? .init(error: URLError(.notConnectedToInternet)) : .init(status: 500)
    }
    let made = Made()
    let web = WebSession {
      _ = made.next()

      return StubProtocol.urlSession(for: offline)
    }
    let request = URLRequest(url: try #require(url))

    await #expect(throws: URLError.self) { _ = try await web.data(for: request) }
    _ = try await web.data(for: request)
    #expect(made.count == 1)
  }

  @Test func givingUpAQuestionKeepsTheSession() async throws {
    let (web, made) = web()
    let request = URLRequest(url: try #require(url))
    let task = Task { try await web.data(for: request, within: .seconds(5)) }
    try await Task.sleep(for: .milliseconds(50))
    task.cancel()

    await #expect(throws: (any Error).self) { _ = try await task.value }
    #expect(made() == 1)
  }

  /// An answer that is still being read must not break off when another request replaces the session.
  @Test func whatHasBegunIsFinished() async throws {
    let server = StubProtocol.Server { request, _ in
      request.url.hasSuffix("slow") ? .init(body: "late", delay: 0.4) : .init(hangs: true)
    }
    let web = StubProtocol.session(for: server)
    let slow = URLRequest(url: try #require(URL(string: "https://example.com/slow")))
    let dead = URLRequest(url: try #require(URL(string: "https://example.org/dead")))
    let answer = Task { try await web.data(for: slow).0 }
    _ = try await web.data(for: dead, within: .milliseconds(100))

    #expect(try await answer.value == Data("late".utf8))
  }
}
