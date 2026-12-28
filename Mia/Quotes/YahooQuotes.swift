import Foundation

/// Shares, funds, indexes, currencies, raw materials and coins from Yahoo Finance. Needs no key, but it is not an official
/// interface and may change without notice.
nonisolated struct YahooQuotes: QuoteSource {
  let session: WebSession
  /// Added to every symbol: coins are "ETH-USD" there.
  var suffix = ""

  private static let host = "https://query1.finance.yahoo.com"

  func quote(_ symbol: String) async throws(QuoteError) -> Quote {
    do { return try await chart(symbol.uppercased() + suffix) } catch .unknown {
      // Not a ticker, so perhaps a name.
      guard suffix.isEmpty, let found = try await search(symbol) else { throw .unknown }

      return try await chart(found)
    }
  }

  // MARK: - Private

  private func chart(_ symbol: String) async throws(QuoteError) -> Quote {
    guard
      let path = symbol.addingPercentEncoding(
        withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-.=^")))
    else { throw .unknown }

    let (json, status) = try await QuoteRequest.get(
      "\(Self.host)/v8/finance/chart/\(path.replacingOccurrences(of: "^", with: "%5E"))",
      ["interval": "1d", "range": "1d"], session)

    guard status != 404, status != 400, status != 422 else { throw .unknown }

    guard status == 200, let meta = json["chart"]?["result"]?.array?.first?["meta"],
      let price = meta["regularMarketPrice"]?.number
    else { throw .unreachable }

    let before = meta["chartPreviousClose"]?.number
    let change = meta["regularMarketChangePercent"]?.number ?? before.flatMap { $0 > 0 ? (price / $0 - 1) * 100 : nil }

    return Quote(
      symbol: meta["symbol"]?.string ?? symbol, name: meta["longName"]?.string ?? meta["shortName"]?.string,
      price: price, currency: meta["currency"]?.string ?? "", change: change,
      time: meta["regularMarketTime"]?.number.map(Date.init(timeIntervalSince1970:)))
  }

  private func search(_ name: String) async throws(QuoteError) -> String? {
    let (json, _) = try await QuoteRequest.get(
      "\(Self.host)/v1/finance/search", ["q": name, "quotesCount": "3", "newsCount": "0"], session)

    return json["quotes"]?.array?.lazy.compactMap { $0["symbol"]?.string }.first
  }
}
