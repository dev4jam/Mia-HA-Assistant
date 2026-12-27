import Foundation
import Testing

@testable import Mia

struct TaskFileTests {
  private static let sample = """
    # План дня

    ## Пул задач на будущее
    - [ ] Дом: повесить полку

    ## Завтра (28.12.2026)


    ## Сегодня (27.12.2026)

    - [ ] Дом: купить лампу
    - [x] Работа: отчёт


    ## Сделано ранее
    - [x] Дом: помыть окна
    - [x] Работа: письмо
    """

  private let calendar = Calendar.current

  private func day(_ text: String) throws -> Date { try #require(AlertText.date(text)) }

  @Test func readsOpenTasksAndCategories() {
    let file = TaskFile(Self.sample)

    #expect(file.isUsable)
    #expect(file.open(.today) == ["Дом: купить лампу"])
    #expect(file.open(.tomorrow).isEmpty)
    #expect(file.open(.later) == ["Дом: повесить полку"])
    #expect(file.categories == ["Дом", "Работа"])
    #expect(file.text == Self.sample)
    #expect(!TaskFile("# Notes\n- [ ] x").isUsable)
  }

  @Test func addsForTodayAfterTheLastEntry() throws {
    var file = TaskFile(Self.sample)
    let now = try day("2026-12-27T20:00")

    #expect(file.add("Дом: полить цветы", on: now, now: now) == "Сегодня (27.12.2026)")
    #expect(file.text.contains("- [x] Работа: отчёт\n- [ ] Дом: полить цветы\n\n\n## Сделано"))
  }

  @Test func addsUnderAnEmptyHeading() throws {
    var file = TaskFile(Self.sample)
    let now = try day("2026-12-27")

    #expect(file.add("a", on: try day("2026-12-28"), now: now) == "Завтра (28.12.2026)")
    #expect(file.add("b", on: try day("2026-12-28"), now: now) != nil)
    #expect(file.text.contains("## Завтра (28.12.2026)\n\n- [ ] a\n- [ ] b\n\n\n## Сегодня"))
  }

  /// After midnight and before the morning, "tomorrow" in the file is already today.
  @Test func theDatesInTheHeadingsComeFirst() throws {
    var file = TaskFile(Self.sample)
    let now = try day("2026-12-28T01:00")

    #expect(file.add("a", on: now, now: now) == "Завтра (28.12.2026)")
    #expect(file.add("b", on: try day("2026-12-29"), now: now) == "Пул задач на будущее")
    #expect(file.open(.later).last == "b (29.12)")
  }

  @Test func anOldListStillTakesTasksForToday() throws {
    var file = TaskFile(Self.sample)
    let now = try day("2027-01-05")

    #expect(file.add("a", on: now, now: now) == "Сегодня (27.12.2026)")
  }

  @Test func headingsWithoutDatesWorkToo() throws {
    var file = TaskFile("## Today\n\n## Tomorrow\n\n## Later\n")
    let now = try day("2026-12-27")

    #expect(file.add("a", on: now, now: now) == "Today")
    #expect(file.add("b", on: try day("2026-12-28"), now: now) == "Tomorrow")
    #expect(file.add("c", on: try day("2026-12-30"), now: now) == "Later")
    #expect(file.add("d", on: nil, now: now) == "Later")
    #expect(file.open(.later) == ["c (30.12)", "d"])
    var small = TaskFile("## Today")
    #expect(small.add("a", on: nil, now: now) == nil)
  }

  @Test func ticksOffInPlaceOrMovesToToday() {
    var file = TaskFile(Self.sample)

    #expect(file.complete("купить лампу") == "Дом: купить лампу")
    #expect(file.text.contains("- [x] Дом: купить лампу\n- [x] Работа: отчёт"))
    #expect(file.complete("Дом: повесить полку.") == "Дом: повесить полку")
    #expect(file.open(.later).isEmpty)
    #expect(file.text.contains("- [x] Работа: отчёт\n- [x] Дом: повесить полку\n"))
    #expect(file.complete("помыть окна") == nil)
    #expect(file.complete("") == nil)
  }

  @Test func similarTasksAreNotGuessed() {
    var file = TaskFile("## Сегодня\n- [ ] купить хлеб\n- [ ] купить сыр\n- [ ] купить")

    #expect(file.complete("купи") == nil)
    #expect(file.complete("купить") == "купить")
    #expect(file.complete("Сыр") == "купить сыр")
  }
}

struct TaskListTests {
  /// Keeps one file, as GitHub does.
  private nonisolated final class Remote: @unchecked Sendable {
    private let lock = NSLock()
    private var text = "## Today\n\n- [ ] Home: tea\n- [ ] Home: milk\n\n## Later\n"
    private var version = 1
    private var strangers: Int

    /// So many times somebody else writes between reading and writing.
    init(strangers: Int = 0) { self.strangers = strangers }

    var content: String { lock.withLock { text } }

    func reply(_ request: StubProtocol.Request) -> StubProtocol.Reply {
      lock.withLock {
        guard request.authorization == "Bearer good" else { return .init(status: 401, body: "{}") }

        guard request.url == "https://api.github.com/repos/me/notes/contents/plans/tasks.md" else {
          return .init(status: 404, body: "{}")
        }

        guard let body = JSONValue(json: request.body), let new = body["content"]?.string else {
          let content = Data(text.utf8).base64EncodedString(options: .lineLength64Characters)
            .replacingOccurrences(of: "\r\n", with: "\\n")

          return .init(body: #"{"sha":"\#(version)","content":"\#(content)"}"#)
        }

        if strangers > 0 {
          strangers -= 1
          version += 1
          text += "- [ ] theirs\n"
        }

        guard body["sha"]?.string == "\(version)" else { return .init(status: 409, body: "{}") }

        version += 1
        text = Data(base64Encoded: new).map { String(decoding: $0, as: UTF8.self) } ?? ""

        return .init(body: "{}")
      }
    }
  }

  private let name = UUID().uuidString
  private let secrets = MemoryStore()

  private func list(_ remote: Remote) -> TaskList {
    let server = StubProtocol.Server { request, _ in remote.reply(request) }

    return TaskList(store: secrets, defaults: emptyDefaults(name), session: StubProtocol.session(for: server))
  }

  private func connected(_ remote: Remote) async -> TaskList {
    let list = list(remote)
    await list.connect(repository: "https://github.com/me/notes.git", path: "/plans/tasks.md", token: " good ")

    return list
  }

  @Test func connectsAndRemembers() async throws {
    let remote = Remote()
    let list = await connected(remote)
    #expect(list.state == .ready(open: 2))
    #expect(list.categories == ["Home"])

    let again = self.list(remote)
    #expect(again.isSet && again.repository == "me/notes" && again.path == "plans/tasks.md")
    #expect(try await again.read().open(.today).count == 2)

    again.disconnect()
    #expect(!again.isSet && again.state == .notSet)
    await #expect(throws: TaskError.notSet) { try await again.read() }
  }

  @Test(arguments: [
    ("me/notes", "plans/tasks.md", "bad", TaskError.badToken), ("me/notes", "other.md", "good", .notFound),
    ("notes", "tasks.md", "good", .badAddress), ("me/notes", "../x", "good", .badAddress),
    ("me/notes", "", "good", .badAddress), ("me/notes", "tasks.md", " ", .badAddress),
  ])
  func keepsNothingThatDoesNotWork(repository: String, path: String, token: String, error: TaskError) async {
    let list = list(Remote())
    await list.connect(repository: repository, path: path, token: token)

    #expect(list.state == .failed(error))
    #expect(!list.isSet)
  }

  @Test func addsAndTicksOff() async throws {
    let remote = Remote()
    let list = await connected(remote)
    let add = AddTaskTool(list: list, categories: list.categories)
    let input: JSONValue = [
      "text": "water\n the plants", "category": "Home", "day": "", "confirmation": "Записала на потом",
    ]
    let result = try await add.run(input)

    #expect(result == "Added under Later.")
    #expect(add.confirmation(of: input, result: result) == "Записала на потом.")
    #expect(remote.content.contains("## Later\n\n- [ ] Home: water the plants\n"))
    #expect(try await add.run(["text": "x", "category": "Invented", "day": ""]).hasPrefix("Added"))
    #expect(remote.content.contains("- [ ] x\n"))
    #expect(try await add.run(["text": "x", "category": "", "day": "someday"]).hasPrefix("Error"))
    #expect(try await add.run(["text": " ", "category": "", "day": ""]).hasPrefix("Error"))

    #expect(try await CompleteTaskTool(list: list).run(["text": "Home: tea"]) == "Done: Home: tea")
    #expect(remote.content.contains("- [x] Home: tea"))
    #expect(try await CompleteTaskTool(list: list).run(["text": "nothing"]).hasPrefix("Error"))
    #expect(try await ReadTasksTool(list: list).run([:]).contains("today: \n- Home: milk\ntomorrow: nothing"))
  }

  @Test func keepsWhatSomebodyElseWroteMeanwhile() async throws {
    let remote = Remote(strangers: 1)
    let list = await connected(remote)
    _ = try await AddTaskTool(list: list, categories: []).run(["text": "mine", "category": "", "day": ""])

    #expect(remote.content.contains("- [ ] theirs") && remote.content.contains("- [ ] mine"))
  }

  @Test func givesUpWhenTheFileNeverRests() async throws {
    let list = await connected(Remote(strangers: 9))

    #expect(
      try await AddTaskTool(list: list, categories: []).run(["text": "mine", "category": "", "day": ""]).hasPrefix(
        "Error"))
  }

  @Test func saysWhenItIsNotConnected() async throws {
    #expect(try await ReadTasksTool(list: list(Remote())).run([:]).contains("Settings"))
  }
}
