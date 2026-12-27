import Foundation

/// The price of a coin, a share, a fund, a currency pair or an index.
nonisolated struct Quote: Equatable, Sendable {
  let symbol: String
  var name: String?
  let price: Double
  let currency: String
  /// Per cent since the last close, or in 24 hours for a coin.
  var change: Double?
  var time: Date?
}

nonisolated enum QuoteError: Error, Equatable {
  case unknown
  case unreachable
}

/// Where prices come from. To add a source, write a type like this and add it to `QuoteService`.
nonisolated protocol QuoteSource: Sendable {
  func quote(_ symbol: String) async throws(QuoteError) -> Quote
}

/// Asks the sources in turn until one knows the symbol.
nonisolated struct QuoteService: Sendable {
  enum Kind: String, CaseIterable, Sendable { case coin, other }

  let coins: [any QuoteSource]
  let others: [any QuoteSource]

  init(session: URLSession) {
    coins = [BinanceQuotes(session: session), YahooQuotes(session: session, suffix: "-USD")]
    others = [YahooQuotes(session: session)]
  }

  init(coins: [any QuoteSource], others: [any QuoteSource]) {
    self.coins = coins
    self.others = others
  }

  func quote(_ symbol: String, kind: Kind) async throws(QuoteError) -> Quote {
    let symbol = symbol.trimmingCharacters(in: .whitespacesAndNewlines)

    guard !symbol.isEmpty else { throw .unknown }

    var isReached = false

    for source in kind == .coin ? coins : others {
      do { return try await source.quote(symbol) } catch { isReached = isReached || error == .unknown }
    }

    throw isReached ? .unknown : .unreachable
  }
}

nonisolated enum QuoteRequest {
  /// The answer with its status. Every failure on the way counts as unreachable.
  static func get(_ base: String, _ query: [String: String], _ session: URLSession) async throws(QuoteError)
    -> (JSONValue, Int)
  {
    guard var parts = URLComponents(string: base) else { throw .unknown }

    parts.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }

    guard let url = parts.url else { throw .unknown }

    do {
      let (data, response) = try await session.data(from: url)
      let status = (response as? HTTPURLResponse)?.statusCode ?? 0

      return (JSONValue(json: String(decoding: data, as: UTF8.self)) ?? .null, status)
    } catch {
      throw .unreachable
    }
  }
}
