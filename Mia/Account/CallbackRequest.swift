import Foundation

/// Reads the one HTTP request the browser sends to the listener inside the app.
nonisolated enum CallbackRequest {
  /// The query of `GET /auth/callback?…`, or `nil` for any other request (a favicon, a stray probe).
  static func parameters(from request: String) -> [String: String]? {
    guard let line = request.split(whereSeparator: \.isNewline).first else { return nil }

    let words = line.split(separator: " ")

    guard
      words.count == 3, words[0] == "GET",
      let components = URLComponents(string: String(words[1])),
      components.path == OAuth.callbackPath
    else { return nil }

    var result: [String: String] = [:]

    for pair in (components.percentEncodedQuery ?? "").split(separator: "&") {
      let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
      let name = decode(parts[0])

      // A repeated parameter is not something the server sends, so the request is not trusted.
      guard result[name] == nil else { return nil }

      result[name] = parts.count == 2 ? decode(parts[1]) : ""
    }

    return result
  }

  static func response(status: String, body: String) -> Data {
    let page = """
      <!doctype html><meta name="viewport" content="width=device-width"><meta charset="utf-8">\
      <body style="font:-apple-system-body;text-align:center;padding-top:30vh">\(body)</body>
      """

    return Data(
      """
      HTTP/1.1 \(status)\r
      Content-Type: text/html; charset=utf-8\r
      Content-Length: \(page.utf8.count)\r
      Cache-Control: no-store\r
      Connection: close\r
      \r
      \(page)
      """.utf8)
  }

  private static func decode(_ text: Substring) -> String {
    let spaced = text.replacing("+", with: " ")

    return String(spaced).removingPercentEncoding ?? String(spaced)
  }
}
