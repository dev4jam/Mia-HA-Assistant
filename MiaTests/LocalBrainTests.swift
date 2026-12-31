import Foundation
import Testing

@testable import Mia

/// From the request to the answer, with a made-up model on the phone and a made-up one in the network.
struct LocalBrainTests {
  private final class StubClient: ModelClient {
    private(set) var questions: [Question] = []
    private let calls: [ToolCall]

    init(calls: [ToolCall] = []) { self.calls = calls }

    func answer(_ question: Question, onText: (String) -> Void) async throws -> Reply {
      questions.append(question)

      if questions.count == 1, !calls.isEmpty { return Reply(calls: calls) }

      onText("Ответ.")

      return Reply()
    }
  }

  private static let models = [
    Model(slug: "gpt-6-luna", displayName: "Luna", visibility: "list"),
    Model(slug: "gpt-6.3-astra", displayName: "Astra", visibility: "list"),
  ]

  private let speaker = StubSpeaker()
  private let client: StubClient
  private let app: AppModel

  init() throws {
    client = StubClient()
    let server = StubProtocol.Server { _, _ in .init(status: 500) }
    app = AppModel(
      store: MemoryStore(), defaults: emptyDefaults(), session: StubProtocol.session(for: server),
      persona: Persona(folder: emptyFolder()), voiceFolder: emptyFolder(), container: Database.open(isStored: false),
      sorter: StubSorter())
  }

  private func conversation(
    _ steps: [LocalStep]?, client: StubClient? = nil, messages: [ChatMessage] = []
  ) -> Conversation {
    let runner = ToolRunner()
    runner.use { [app] in
      [
        ToolGroup(name: "lists", summary: "", tools: [AddTodoTool(list: app.todos), DeleteTodoTool(list: app.todos)]),
        ToolGroup(name: "alerts", summary: "", tools: [SetTimerTool(store: app.alerts)]),
      ]
    }

    return Conversation(
      client: client ?? self.client, settings: app.settings, log: app.log, persona: app.persona, speaker: speaker,
      tools: runner, home: app.home,
      local: LocalBrain(
        sorter: StubSorter(steps), home: app.home, todos: app.todos, alerts: app.alerts, pomodoro: app.pomodoro),
      messages: messages)
  }

  private func ask(_ text: String, _ conversation: Conversation, isSpoken: Bool = true) async -> String? {
    conversation.send(text, to: .fast, models: Self.models, isSpoken: isSpoken)
    await conversation.finish()

    return conversation.messages.last?.text
  }

  private var fillers: Set<String> {
    let speech = Strings.Speech(.russian)

    return Set((speech.lookupFillers + speech.thinkingFillers).map { $0 + " " })
  }

  @Test func doesItOnThePhone() async {
    let talk = conversation([.init(kind: .addTask, what: "купить молоко", when: "на сегодня")])

    #expect(await ask("Создай задачу на сегодня купить молоко", talk) == "Записала на сегодня: Купить молоко.")
    #expect(app.todos.todos(in: .today).map(\.text) == ["Купить молоко"])
    #expect(client.questions.isEmpty && fillers.isDisjoint(with: speaker.log))
    #expect(app.log.entries.first?.actions == ["task"] && app.log.entries.first?.model == "-")
  }

  /// Even without a model on the phone, and also when it was typed.
  @Test(arguments: [true, false])
  func runsAPomodoroWithoutAnyModel(isSpoken: Bool) async {
    let talk = conversation(nil)

    #expect(await ask("Начни помодоро", talk, isSpoken: isSpoken)?.hasPrefix("Запустила помодоро.") == true)
    #expect(app.pomodoro.current != nil && client.questions.isEmpty)
    #expect(await ask("Закончи помодоро", talk, isSpoken: isSpoken) == "Остановила помодоро.")
    #expect(app.pomodoro.current == nil && client.questions.isEmpty)
    #expect(app.log.entries.first?.actions == ["pomodoro"])
  }

  @Test func readsTheListOnThePhone() async {
    app.todos.add("Полить цветы", on: .now)
    let talk = conversation([.init(kind: .readTasks)])

    #expect(await ask("Какие у меня задачи на сегодня?", talk) == "На сегодня: Полить цветы.")
    #expect(client.questions.isEmpty)
  }

  @Test(arguments: [(LocalKind.lookup, "gpt-6-luna"), (.talk, "gpt-6.3-astra"), (.off, "gpt-6.3-astra")])
  func asksTheRightModelAndSaysSo(kind: LocalKind, model: String) async {
    let talk = conversation([.init(kind: kind, what: "что-то")])

    #expect(await ask("Расскажи что-нибудь", talk) == "Ответ.")
    #expect(client.questions.map(\.model.slug) == [model])
    #expect(speaker.log.filter(fillers.contains).count == 1 && speaker.log.firstIndex(of: "Ответ.") == 2)
    // The phrase is for the ears only.
    #expect(!talk.messages.contains { fillers.contains($0.text + " ") })
  }

  @Test func withoutAModelOnThePhoneTheFastOneIsAsked() async {
    #expect(await ask("Расскажи что-нибудь", conversation(nil)) == "Ответ.")
    #expect(client.questions.map(\.model.slug) == ["gpt-6-luna"])
  }

  @Test func typedQuestionsGetNoFiller() async {
    #expect(await ask("Почему небо голубое?", conversation([.init(kind: .talk)]), isSpoken: false) == "Ответ.")
    #expect(speaker.log.isEmpty)
  }

  /// The words are the answer to something, so the phone alone cannot know what they mean.
  @Test func anAnswerToAQuestionGoesToTheBigModel() async {
    let talk = conversation(
      [.init(kind: .deleteTask, what: "все задачи")],
      messages: [
        ChatMessage(role: .user, text: "Наведи порядок"), ChatMessage(role: .assistant, text: "С чего начать?"),
      ])
    app.todos.add("Полить цветы", on: .now)

    #expect(await ask("Удали все задачи на сегодня", talk) == "Ответ.")
    #expect(app.todos.todos(in: .today).count == 1 && client.questions.map(\.model.slug) == ["gpt-6.3-astra"])
  }

  @Test(arguments: [
    ("Да, удаляй", "Удалила.", 0), ("Нет", "Хорошо, не трогаю.", 2), ("Открой шторы", "Ответ.", 2),
  ])
  func asksBeforeTheWholeListGoes(answer: String, said: String, left: Int) async {
    for text in ["Полить цветы", "Купить молоко"] { app.todos.add(text, on: .now) }
    let talk = conversation([.init(kind: .deleteTask, what: "все задачи")])

    #expect(await ask("Удали все задачи", talk) == "Задач в списке: две. Удалить все?")
    #expect(app.todos.todos.count == 2 && client.questions.isEmpty)
    #expect(await ask(answer, talk) == said)
    #expect(app.todos.todos.count == left)

    // The question is asked once, a later yes means nothing.
    _ = await ask("Да", talk)
    #expect(app.todos.todos.count == left)
  }

  @Test func anEmptyListNeedsNoQuestion() async {
    let talk = conversation([.init(kind: .deleteTask, what: "все задачи")])
    #expect(await ask("Удали все задачи", talk) == "Ничего не запланировано.")
  }

  @Test func whatHasNotWorkedIsExplained() async {
    let talk = conversation([.init(kind: .addTask, what: "без названия")])

    #expect(await ask("Добавь задачу без названия", talk) == "Ответ.")
    let question = client.questions.first
    #expect(question?.model.slug == "gpt-6.3-astra" && question?.input.count == 3)
    #expect(app.todos.todos.isEmpty)
  }

  @Test func handingOverSaysNothingMore() async {
    let client = StubClient(calls: [ToolCall(id: "1", group: nil, name: ExpertTool.name, arguments: "{}")])

    #expect(await ask("Какая погода?", conversation([.init(kind: .lookup)], client: client)) == "Ответ.")
    #expect(client.questions.map(\.model.slug) == ["gpt-6-luna", "gpt-6.3-astra"])
    #expect(speaker.log.filter(fillers.contains).count == 1)
  }
}
