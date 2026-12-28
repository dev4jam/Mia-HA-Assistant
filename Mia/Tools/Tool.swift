import Foundation

nonisolated enum ToolRisk: Equatable, Sendable {
  /// Changes nothing.
  case read
  case act
  /// Only after the user said yes.
  case confirm
}

/// One ability the model can use. To add one, write a type like this and add it to `AppModel.toolGroups`.
nonisolated protocol MiaTool: Sendable {
  var name: String { get }
  /// Tells the model when to use it.
  var summary: String { get }
  /// JSON Schema of the arguments.
  var parameters: JSONValue { get }
  func risk(of input: JSONValue) -> ToolRisk
  /// Returns text for the model. Errors are shown to the model too.
  func run(_ input: JSONValue) async throws -> String
  /// What to say at once when `result` is a success. With `nil` the model reads the result and answers itself.
  func confirmation(of input: JSONValue, result: String) -> String?
  /// What the app itself asks before a call that needs a yes. With `nil` the model asks.
  @MainActor func question(of input: JSONValue) -> String?
  /// Whether the answer to the question is a yes.
  func isYes(_ text: String) -> Bool
  /// The result is for the ears of the user only. No model gets it, now or later.
  var staysOnDevice: Bool { get }
}

nonisolated extension MiaTool {
  func confirmation(of input: JSONValue, result: String) -> String? { nil }

  @MainActor func question(of input: JSONValue) -> String? { nil }

  func isYes(_ text: String) -> Bool { Consent.isGiven(in: text) }

  var staysOnDevice: Bool { false }
}

/// What came out of one call.
nonisolated struct ToolResult: Sendable {
  /// For the model.
  let output: String
  /// For the log on the phone.
  var action: String?
  /// Said by the app itself, so the model is not asked again.
  var confirmation: String?
  /// Said by the app itself too, and kept from every model.
  var secret: String?
}

nonisolated struct ToolGroup: Sendable {
  let name: String
  let summary: String
  let tools: [any MiaTool]
}

nonisolated struct ToolCall: Codable, Equatable, Sendable {
  let id: String
  let group: String?
  let name: String
  /// JSON text exactly as the model wrote it.
  let arguments: String

  enum CodingKeys: String, CodingKey {
    case id = "call_id"
    case group = "namespace"
    case name, arguments
  }
}

/// Words that mean a clear yes. Anything else is a no.
nonisolated enum Consent {
  private static let yes: Set = [
    "да", "ага", "угу", "давай", "конечно", "открывай", "открой", "подтверждаю", "можно", "разрешаю", "хорошо",
    "yes", "yeah", "yep", "sure", "ok", "okay", "окей", "ок", "confirm", "open",
  ]
  private static let no: Set = ["нет", "не", "стоп", "отмена", "подожди", "no", "not", "don", "stop", "cancel", "wait"]

  static func isGiven(in text: String) -> Bool {
    let words = text.lowercased().split { !$0.isLetter }.map(String.init)

    return words.count <= 5 && words.contains(where: yes.contains) && !words.contains(where: no.contains)
  }

  /// A yes and nothing else, so there is nothing left for the model.
  static func isAll(of text: String) -> Bool {
    let words = text.lowercased().split { !$0.isLetter }.map(String.init)

    return !words.isEmpty && words.allSatisfy(yes.contains)
  }

  /// A yes to deleting. Every word has to belong to it: «давай откроем шторы» is another request.
  static func isGivenToDelete(in text: String) -> Bool {
    let words = text.lowercased().replacing("ё", with: "е").split { !$0.isLetter }.map(String.init)
    let agreed = yes.subtracting(["открывай", "открой", "open"]).union(["удаляй", "удали", "delete"])

    return words.contains(where: agreed.contains) && words.allSatisfy { agreed.contains($0) || beside.contains($0) }
  }

  /// A no and nothing else.
  static func isRefused(in text: String) -> Bool {
    let words = text.lowercased().split { !$0.isLetter }.map(String.init)

    return words.contains(where: no.contains)
      && words.allSatisfy {
        no.contains($0) || ["надо", "нужно", "удаляй", "t", "do", "it", "thanks", "спасибо"].contains($0)
      }
  }

  private static let beside: Set = [
    "все", "их", "задачи", "пожалуйста", "мия", "all", "them", "of", "it", "tasks", "please", "mia",
  ]
}

/// Runs the calls of the model and holds back the risky ones until the user says yes.
final class ToolRunner {
  // MARK: - Properties

  private struct Pending {
    let call: ToolCall
    let date: Date
  }

  /// The question may be answered this long.
  private static let patience: TimeInterval = 60

  /// Asked before every request, so new home tools are seen at once.
  var groups: [ToolGroup] { source().filter { !$0.tools.isEmpty } }

  private var source: () -> [ToolGroup] = { [] }
  private var pending: Pending?
  private let now: () -> Date
  /// No ability may keep an answer waiting longer.
  private let limit: Duration

  // MARK: - Interface

  init(now: @escaping () -> Date = { .now }, limit: Duration = .seconds(20)) {
    self.now = now
    self.limit = limit
  }

  func use(_ source: @escaping () -> [ToolGroup]) { self.source = source }

  func forget() { pending = nil }

  func run(_ call: ToolCall) async -> ToolResult {
    Trace.note("tool", "\(call.name) \(call.arguments)")
    let result = await perform(call)
    Trace.note("tool", "\(call.name) = \(result.output.prefix(1_000))")

    return result
  }

  private func perform(_ call: ToolCall) async -> ToolResult {
    guard let tool = tool(for: call) else { return ToolResult(output: "Error: there is no such tool.") }

    guard let input = JSONValue(json: call.arguments.isEmpty ? "{}" : call.arguments) else {
      return ToolResult(output: "Error: the arguments are not valid JSON.")
    }

    switch tool.risk(of: input) {
    case .confirm:
      pending = Pending(call: call, date: now())

      return ToolResult(
        output: "NOT DONE. This needs a spoken yes. Ask user one short question and wait for the answer.",
        confirmation: tool.question(of: input))
    case .act:
      return await result(of: tool, input, action: Self.describe(call, input))
    case .read:
      return await result(of: tool, input, action: nil)
    }
  }

  /// Runs the waiting call when `text` is a yes. The output is a note for the model.
  func answer(_ text: String) async -> ToolResult? {
    guard let pending else { return nil }

    self.pending = nil

    guard now().timeIntervalSince(pending.date) <= Self.patience, let tool = tool(for: pending.call),
      let input = JSONValue(json: pending.call.arguments.isEmpty ? "{}" : pending.call.arguments)
    else { return nil }

    // The app has asked, so it also hears the answer to the end.
    let isOwnQuestion = tool.question(of: input) != nil

    if isOwnQuestion, Consent.isRefused(in: text) {
      let language = ConversationLanguage.current ?? .of(text) ?? .english

      return ToolResult(
        output: "[Note from the app, not from user: user said no, nothing was done.]",
        confirmation: Strings.Speech(language).leftAlone)
    }

    guard tool.isYes(text) else { return nil }

    let result = await result(of: tool, input, action: Self.describe(pending.call, input))
    let note = """
      [Note from the app, not from user: after this yes the app has run \(pending.call.name) \
      \(pending.call.arguments). Do not run it again. Result: \(result.output)]
      """

    return ToolResult(
      output: note, action: result.action,
      confirmation: isOwnQuestion || Consent.isAll(of: text) ? result.confirmation : nil,
      secret: result.secret)
  }

  // MARK: - Private

  /// What a model hears about a result that stays on the device: always the same.
  static let kept =
    "Handled on this device. User has already heard the result, you cannot see it. Add nothing about it."

  private func result(of tool: any MiaTool, _ input: JSONValue, action: String?) async -> ToolResult {
    let output = await run(tool, input)

    if tool.staysOnDevice { return ToolResult(output: Self.kept, action: action, secret: output) }

    return ToolResult(
      output: output, action: action,
      confirmation: action == nil ? nil : tool.confirmation(of: input, result: output))
  }

  private func tool(for call: ToolCall) -> (any MiaTool)? {
    groups.first { call.group == nil || $0.name == call.group }?.tools.first { $0.name == call.name }
      ?? groups.flatMap(\.tools).first { $0.name == call.name }
  }

  private func run(_ tool: any MiaTool, _ input: JSONValue) async -> String {
    do {
      return try await Deadline.run(limit) { try await tool.run(input) }
        ?? "Error: no answer in time. It is not known whether it was done."
    } catch { return "Error: \(error)" }
  }

  /// "HassTurnOn: Kitchen Light" for the log on the phone.
  private static func describe(_ call: ToolCall, _ input: JSONValue) -> String {
    let name = call.name.split(separator: "_").last.map(String.init) ?? call.name
    let target = input["name"]?.string ?? input["area"]?.string

    return target.map { "\(name): \($0)" } ?? name
  }
}
