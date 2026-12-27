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
}

nonisolated extension MiaTool {
  func confirmation(of input: JSONValue, result: String) -> String? { nil }
}

/// What came out of one call.
nonisolated struct ToolResult: Sendable {
  /// For the model.
  let output: String
  /// For the log on the phone.
  var action: String?
  /// Said by the app itself, so the model is not asked again.
  var confirmation: String?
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

  // MARK: - Interface

  init(now: @escaping () -> Date = { .now }) { self.now = now }

  func use(_ source: @escaping () -> [ToolGroup]) { self.source = source }

  func forget() { pending = nil }

  func run(_ call: ToolCall) async -> ToolResult {
    guard let tool = tool(for: call) else { return ToolResult(output: "Error: there is no such tool.") }

    guard let input = JSONValue(json: call.arguments.isEmpty ? "{}" : call.arguments) else {
      return ToolResult(output: "Error: the arguments are not valid JSON.")
    }

    switch tool.risk(of: input) {
    case .confirm:
      pending = Pending(call: call, date: now())

      return ToolResult(output: "NOT DONE. This needs a spoken yes. Ask user one short question and wait for the answer.")
    case .act:
      let output = await run(tool, input)

      return ToolResult(
        output: output, action: Self.describe(call, input),
        confirmation: tool.confirmation(of: input, result: output))
    case .read:
      return ToolResult(output: await run(tool, input))
    }
  }

  /// Runs the waiting call when `text` is a yes. The output is a note for the model.
  func answer(_ text: String) async -> ToolResult? {
    guard let pending else { return nil }

    self.pending = nil

    guard now().timeIntervalSince(pending.date) <= Self.patience, Consent.isGiven(in: text),
      let tool = tool(for: pending.call),
      let input = JSONValue(json: pending.call.arguments.isEmpty ? "{}" : pending.call.arguments)
    else { return nil }

    let output = await run(tool, input)
    let note = """
      [Note from the app, not from user: after this yes the app has run \(pending.call.name) \
      \(pending.call.arguments). Do not run it again. Result: \(output)]
      """

    return ToolResult(
      output: note, action: Self.describe(pending.call, input),
      confirmation: Consent.isAll(of: text) ? tool.confirmation(of: input, result: output) : nil)
  }

  // MARK: - Private

  private func tool(for call: ToolCall) -> (any MiaTool)? {
    groups.first { call.group == nil || $0.name == call.group }?.tools.first { $0.name == call.name }
      ?? groups.flatMap(\.tools).first { $0.name == call.name }
  }

  private func run(_ tool: any MiaTool, _ input: JSONValue) async -> String {
    do { return try await tool.run(input) } catch { return "Error: \(error)" }
  }

  /// "HassTurnOn: Kitchen Light" for the log on the phone.
  private static func describe(_ call: ToolCall, _ input: JSONValue) -> String {
    let name = call.name.split(separator: "_").last.map(String.init) ?? call.name
    let target = input["name"]?.string ?? input["area"]?.string

    return target.map { "\(name): \($0)" } ?? name
  }
}
