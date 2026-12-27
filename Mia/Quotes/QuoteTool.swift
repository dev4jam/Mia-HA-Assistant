import Foundation

/// Gives the model one current price.
nonisolated struct QuoteTool: MiaTool {
  let service: QuoteService

  let name = "get_quote"
  let summary = """
    The current price and the change for the day of a cryptocurrency, share, fund, index, currency pair or raw \
    material. Use it whenever user asks what something costs on a market. Call it once for each symbol, all calls \
    together. Say the price rounded as people say it, and the change.
    """
  let parameters: JSONValue = [
    "type": "object",
    "properties": [
      "kind": ["type": "string", "enum": ["coin", "other"], "description": "coin for a cryptocurrency"],
      "symbol": [
        "type": "string",
        "description": """
        For a coin its code: ETH, BTC. For the rest the ticker of Yahoo Finance: AAPL, CBA.AX, ^GSPC, AUDUSD=X, GC=F. \
        If you do not know the ticker, the name of the company.
        """,
      ],
    ],
    "required": ["kind", "symbol"], "additionalProperties": false,
  ]

  func risk(of input: JSONValue) -> ToolRisk { .read }

  func run(_ input: JSONValue) async throws -> String {
    let kind = input["kind"]?.string.flatMap(QuoteService.Kind.init) ?? .other

    do {
      return Self.text(try await service.quote(input["symbol"]?.string ?? "", kind: kind))
    } catch .unknown {
      return "Error: there is no such symbol. Try the exact ticker or the full name once."
    } catch {
      return "Error: the source of prices does not answer right now."
    }
  }

  static func text(_ quote: Quote, timeZone: TimeZone = .current) -> String {
    var values: [String: JSONValue] = [
      "symbol": .string(quote.symbol), "price": .number(quote.price), "currency": .string(quote.currency),
    ]
    values["name"] = quote.name.map(JSONValue.string)
    values["change_percent"] = quote.change.map { .number(($0 * 100).rounded() / 100) }
    values["time"] = quote.time.map {
      .string(
        $0.formatted(
          Date.FormatStyle(locale: Locale(identifier: "en_GB"), timeZone: timeZone).weekday(.wide).day()
            .month(.abbreviated).hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)))
    }
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys

    return (try? encoder.encode(JSONValue.object(values))).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
  }
}
