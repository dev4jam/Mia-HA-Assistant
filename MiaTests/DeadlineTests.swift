import Foundation
import Testing

@testable import Mia

struct DeadlineTests {
  @Test func givesTheResultInTime() async throws {
    #expect(try await Deadline.run(.seconds(5)) { 7 } == 7)
  }

  @Test func givesUpWhenTheTimeIsOver() async throws {
    let start = ContinuousClock.now
    // Does not listen to being cancelled.
    let result = try await Deadline.run(.milliseconds(50)) { await Self.deaf() }

    #expect(result == nil)
    #expect(start.duration(to: .now) < .seconds(1))
  }

  @Test func passesErrorsOn() async {
    await #expect(throws: BrainError.refused) { _ = try await Deadline.run(.seconds(5)) { throw BrainError.refused } }
  }

  @Test func endsAtOnceWhenCancelled() async {
    let start = ContinuousClock.now
    let task = Task { try await Deadline.run(.seconds(5)) { await Self.deaf() } }
    task.cancel()

    await #expect(throws: CancellationError.self) { _ = try await task.value }
    #expect(start.duration(to: .now) < .seconds(1))
  }

  @Test func noAbilityKeepsAnAnswerWaiting() async {
    struct Slow: MiaTool {
      let name = "slow"
      let summary = ""
      let parameters: JSONValue = [:]
      func risk(of input: JSONValue) -> ToolRisk { .read }
      func run(_ input: JSONValue) async throws -> String { await DeadlineTests.deaf() }
    }

    let runner = ToolRunner(limit: .milliseconds(50))
    runner.use { [ToolGroup(name: "a", summary: "", tools: [Slow()])] }
    let result = await runner.run(ToolCall(id: "1", group: "a", name: "slow", arguments: "{}"))

    #expect(result.output.hasPrefix("Error: no answer in time"))
  }

  @Test(arguments: [(false, 1), (true, 2)])
  func warmsAConnectionAndReplacesADeadOne(isDead: Bool, requests: Int) async throws {
    let server = StubProtocol.Server { _, count in .init(status: 421, hangs: isDead && count == 1) }
    let url = try #require(URL(string: "https://example.com/"))
    await StubProtocol.session(for: server).warm(url)

    #expect(server.requests.count == requests)
  }

  private nonisolated static func deaf() async -> String {
    await withCheckedContinuation { continuation in
      DispatchQueue.global().asyncAfter(deadline: .now() + 2) { continuation.resume(returning: "late") }
    }
  }
}
