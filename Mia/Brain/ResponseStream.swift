import Foundation

nonisolated enum ResponseEvent: Equatable, Sendable {
  case text(String)
  case call(ToolCall)
  case completed
}

/// Reads the event stream of the Responses API one line at a time.
nonisolated enum ResponseStream {
  private struct Payload: Decodable {
    struct Failure: Decodable {
      let code: String?
      let message: String?
    }

    struct Response: Decodable { let error: Failure? }

    let type: String
    let delta: String?
    let response: Response?
    let error: Failure?
    let code: String?
    let message: String?
  }

  private struct Item: Decodable { let item: ToolCall }

  private struct ItemType: Decodable { let item: TypeOnly }

  private struct TypeOnly: Decodable { let type: String }

  /// Returns `nil` for lines and events the app has no use for.
  static func event(from line: String) throws(BrainError) -> ResponseEvent? {
    guard line.hasPrefix("data:") else { return nil }

    let data = Data(line.dropFirst(5).utf8)

    guard let type = try? JSONDecoder().decode(TypeOnly.self, from: data).type else { return nil }

    // Other events carry fields of other types, so only these are decoded in full.
    switch type {
    case "response.completed":
      return .completed
    case "response.output_text.delta", "response.refusal.delta":
      return (try? JSONDecoder().decode(Payload.self, from: data))?.delta.map(ResponseEvent.text)
    case "response.output_item.done":
      guard (try? JSONDecoder().decode(ItemType.self, from: data))?.item.type == "function_call" else { return nil }

      guard let call = try? JSONDecoder().decode(Item.self, from: data).item else { throw .interrupted }

      return .call(call)
    case "response.incomplete":
      throw .interrupted
    case "response.failed", "error":
      let payload = try? JSONDecoder().decode(Payload.self, from: data)
      let failure = payload?.response?.error ?? payload?.error
      throw BrainError(
        status: 200, code: failure?.code ?? payload?.code, message: failure?.message ?? payload?.message)
    default:
      return nil
    }
  }
}
