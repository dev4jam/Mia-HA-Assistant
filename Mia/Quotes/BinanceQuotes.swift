import Foundation

/// Coins against the dollar from the public market data of Binance. Needs no key.
/// Source: developers.binance.com/docs/binance-spot-api-docs/rest-api/market-data-endpoints
nonisolated struct BinanceQuotes: QuoteSource {
  let session: WebSession

  func quote(_ symbol: String) async throws(QuoteError) -> Quote {
    let coin = symbol.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }

    guard !coin.isEmpty else { throw .unknown }

    let (json, status) = try await QuoteRequest.get(
      "https://data-api.binance.vision/api/v3/ticker/24hr", ["symbol": coin + "USDT"], session)

    guard status != 400 else { throw .unknown }

    guard status == 200, let price = json["lastPrice"]?.string.flatMap(Double.init), price > 0 else {
      throw .unreachable
    }

    return Quote(
      symbol: coin, price: price, currency: "USD",
      change: json["priceChangePercent"]?.string.flatMap(Double.init), time: .now)
  }
}
