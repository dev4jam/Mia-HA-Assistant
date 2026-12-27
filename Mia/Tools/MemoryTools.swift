import Foundation

/// Adds a line to `memory.md`.
nonisolated struct RememberTool: MiaTool {
  let persona: Persona
  let name = "remember"
  let summary = """
    Saves one fact for all future conversations. Use it when user asks to remember something, or tells a lasting fact \
    about themselves or the home. Never save passwords, codes, or anything about other people's private life.
    """
  let parameters: JSONValue = [
    "type": "object",
    "properties": ["fact": ["type": "string", "description": "One short sentence that makes sense on its own"]],
    "required": ["fact"], "additionalProperties": false,
  ]

  func risk(of input: JSONValue) -> ToolRisk { .act }

  func run(_ input: JSONValue) async throws -> String {
    guard let fact = input["fact"]?.string, await persona.remember(fact) else { return "Error: nothing was saved." }

    return "Saved."
  }
}

/// Removes lines from `memory.md`.
nonisolated struct ForgetTool: MiaTool {
  let persona: Persona
  let name = "forget"
  let summary = "Removes a saved fact when user asks to forget it. Give the exact line from WHAT YOU REMEMBER."
  let parameters: JSONValue = [
    "type": "object", "properties": ["fact": ["type": "string"]], "required": ["fact"], "additionalProperties": false,
  ]

  func risk(of input: JSONValue) -> ToolRisk { .act }

  func run(_ input: JSONValue) async throws -> String {
    guard let fact = input["fact"]?.string, await persona.forget(fact) else {
      return "Error: there is no such line, nothing was removed."
    }

    return "Removed."
  }
}

/// Never runs: when the model calls it, the conversation goes on with the expert model.
nonisolated struct ExpertTool: MiaTool {
  static let name = "ask_expert"

  var name: String { Self.name }
  let summary = """
    Hands the current message to a stronger, slower model that answers user directly. Use it for advice, reasoning, \
    explanations, plans, emotions and any real conversation. Do not use it for home control, weather, time, memory or \
    small talk. Call it without writing any text.
    """
  let parameters: JSONValue = ["type": "object", "properties": [:], "additionalProperties": false]

  func risk(of input: JSONValue) -> ToolRisk { .read }

  func run(_ input: JSONValue) async throws -> String { "" }
}
