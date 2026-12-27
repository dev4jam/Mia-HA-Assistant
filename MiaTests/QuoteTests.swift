import Foundation
import Testing

@testable import Mia

struct QuoteTests {
  private nonisolated static func serve(_ request: StubProtocol.Request) -> StubProtocol.Reply {
    let url = request.url

    if url.contains("binance"), url.contains("symbol=ETHUSDT") {
      return .init(body: #"{"symbol":"ETHUSDT","lastPrice":"3401.25000000","priceChangePercent":"-1.250"}"#)
    }

    if url.contains("binance") { return .init(status: 400, body: #"{"code":-1121,"msg":"Invalid symbol."}"#) }

    if url.contains("/chart/CBA.AX") {
      return .init(
        body: """
          {"chart":{"result":[{"meta":{"currency":"AUD","symbol":"CBA.AX","longName":"Commonwealth Bank",\
          "regularMarketPrice":150.0,"chartPreviousClose":120.0,"regularMarketTime":1798322400}}],"error":null}}
          """)
    }

    if url.contains("/chart/RARE-USD") {
      return .init(
        body: #"{"chart":{"result":[{"meta":{"currency":"USD","symbol":"RARE-USD","regularMarketPrice":0.05}}]}}"#)
    }

    if url.contains("/search"), url.contains("q=commbank") {
      return .init(body: #"{"quotes":[{"index":"news"},{"symbol":"CBA.AX"}]}"#)
    }

    if url.contains("/search") { return .init(body: #"{"quotes":[]}"#) }

    return .init(status: 404, body: #"{"chart":{"result":null,"error":{"code":"Not Found"}}}"#)
  }

  private func service(_ handler: @escaping @Sendable (StubProtocol.Request) -> StubProtocol.Reply = serve)
    -> (QuoteService, StubProtocol.Server)
  {
    let server = StubProtocol.Server { request, _ in handler(request) }

    return (QuoteService(session: StubProtocol.session(for: server)), server)
  }

  @Test func readsACoin() async throws {
    let quote = try await service().0.quote("eth", kind: .coin)

    #expect(quote.symbol == "ETH" && quote.price == 3_401.25 && quote.currency == "USD" && quote.change == -1.25)
  }

  @Test func aCoinUnknownToOneSourceComesFromTheNext() async throws {
    #expect(try await service().0.quote("RARE", kind: .coin).price == 0.05)
  }

  @Test func readsAShareAndWorksOutTheChange() async throws {
    let quote = try await service().0.quote("cba.ax", kind: .other)

    #expect(quote.name == "Commonwealth Bank" && quote.currency == "AUD")
    #expect(abs((quote.change ?? 0) - 25) < 0.001)
  }

  @Test func findsAShareByName() async throws {
    #expect(try await service().0.quote("commbank", kind: .other).symbol == "CBA.AX")
  }

  @Test func anIndexAndACurrencyPairSurviveTheAddress() async throws {
    let (service, server) = service()

    for symbol in ["^GSPC", "AUDUSD=X"] { _ = try? await service.quote(symbol, kind: .other) }

    #expect(server.requests.contains { $0.url.contains("/chart/%5EGSPC") })
    #expect(server.requests.contains { $0.url.contains("/chart/AUDUSD=X") })
  }

  @Test(arguments: ["", "  ", "нет такого", "NOPE"])
  func tellsUnknownFromUnreachable(symbol: String) async {
    await #expect(throws: QuoteError.unknown) { try await service().0.quote(symbol, kind: .other) }
    await #expect(throws: QuoteError.unknown) { try await service().0.quote(symbol, kind: .coin) }
  }

  @Test(arguments: [
    StubProtocol.Reply(status: 500), .init(error: URLError(.notConnectedToInternet)), .init(body: "{}"),
  ])
  func reportsASourceThatIsDown(reply: StubProtocol.Reply) async {
    for kind in QuoteService.Kind.allCases {
      await #expect(throws: QuoteError.unreachable) { try await service { _ in reply }.0.quote("ETH", kind: kind) }
    }
  }

  @Test func theToolAnswersInShortJSON() async throws {
    let zone = try #require(TimeZone(identifier: "UTC"))
    let quote = Quote(
      symbol: "X", name: "Ex", price: 1.5, currency: "USD", change: 1.23456,
      time: Date(timeIntervalSince1970: 1_798_322_400))

    #expect(
      JSONValue(json: QuoteTool.text(quote, timeZone: zone)) == [
        "symbol": "X", "name": "Ex", "price": .number(1.5), "currency": "USD", "change_percent": .number(1.23),
        "time": "Saturday 26 Dec at 22:00",
      ])

    let tool = QuoteTool(service: service().0)
    #expect(try await tool.run(["kind": "coin", "symbol": "ETH"]).contains("3401.25"))
    #expect(try await tool.run(["kind": "coin", "symbol": "NOPE"]).hasPrefix("Error"))
    #expect(try await tool.run([:]).hasPrefix("Error"))
  }
}
