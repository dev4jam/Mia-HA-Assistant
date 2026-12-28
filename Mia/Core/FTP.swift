import Foundation
import Network

nonisolated enum FTPError: Error, Equatable {
  case badAddress
  case unreachable
  case silent
  /// The server said no, with this code.
  case refused(Int)
  /// The connection ended before the file did.
  case cutOff
}

/// Loads a file from a public FTP server and closes the connection.
///
/// `URLSession` keeps the connection to an FTP server for the next file. When the server has dropped it in the meantime,
/// that next file never comes. On 28 and 29.12.2026 no other request of the app got through after that either.
nonisolated enum FTP {
  /// `patience` is the longest silence, not the time of the whole file.
  static func data(from url: URL, patience: Duration = .seconds(5)) async throws -> Data {
    let path = String(url.path(percentEncoded: false).drop { $0 == "/" })

    guard url.scheme == "ftp", let host = url.host(), !path.isEmpty, !path.contains(where: \.isNewline) else {
      throw FTPError.badAddress
    }

    let commands = Line(host, UInt16(clamping: url.port ?? 21), patience)
    defer { commands.close() }

    try await commands.expect(220)

    if try await commands.send("USER anonymous", expecting: 230, 331) == 331 {
      try await commands.send("PASS anonymous", expecting: 230)
    }

    try await commands.send("TYPE I", expecting: 200)
    let answer = try await commands.ask("EPSV", expecting: 229).text

    guard let port = port(in: answer) else { throw FTPError.refused(229) }

    let file = Line(host, port, patience)
    defer { file.close() }

    try await commands.send("RETR \(path)", expecting: 125, 150)
    let data = try await file.rest()
    // Without this the file may be only a part of itself.
    try await commands.expect(226, 250)
    try? await commands.write("QUIT")

    return data
  }

  /// "229 Entering Extended Passive Mode (|||20640|)."
  static func port(in answer: String) -> UInt16? {
    answer.firstMatch(of: /\(\|\|\|(\d+)\|\)/).flatMap { UInt16($0.1) }
  }
}

/// One connection. It fails as soon as there is no way to the server, and after a silence.
private nonisolated final class Line: Sendable {
  private let connection: NWConnection
  private let patience: Duration
  private let input = Input()

  /// What has come and is not read yet.
  private actor Input {
    private var bytes = Data()

    func add(_ data: Data) { bytes.append(data) }

    func line() -> String? {
      guard let end = bytes.firstIndex(of: 10) else { return nil }

      defer { bytes = Data(bytes[(end + 1)...]) }

      return String(decoding: bytes[..<end], as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
  }

  init(_ host: String, _ port: UInt16, _ patience: Duration) {
    self.patience = patience
    connection = NWConnection(
      host: NWEndpoint.Host(host), port: NWEndpoint.Port(rawValue: port) ?? .any, using: .tcp)
    connection.stateUpdateHandler = { [weak connection] state in
      switch state {
      // Waiting means that every way was tried. What is asked of a cancelled connection fails at once.
      case .waiting, .failed: connection?.cancel()
      default: break
      }
    }
    connection.start(queue: .global(qos: .userInitiated))
  }

  func close() { connection.cancel() }

  // MARK: - Commands

  @discardableResult
  func send(_ command: String, expecting codes: Int...) async throws -> Int {
    try await write(command)

    return try await answer(codes).code
  }

  func ask(_ command: String, expecting code: Int) async throws -> (code: Int, text: String) {
    try await write(command)

    return try await answer([code])
  }

  func expect(_ codes: Int...) async throws { _ = try await answer(codes) }

  func write(_ command: String) async throws {
    try await inTime { [connection] in
      try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, any Error>) in
        connection.send(
          content: Data("\(command)\r\n".utf8),
          completion: .contentProcessed { error in
            if error == nil { done.resume() } else { done.resume(throwing: FTPError.unreachable) }
          })
      }
    }
  }

  /// Everything until the server closes the connection.
  func rest() async throws -> Data {
    var data = Data()

    while true {
      let (piece, isEnd) = try await receive()
      data.append(piece)

      if isEnd { return data }
    }
  }

  // MARK: - Private

  /// An answer may have many lines. The last one has a space after the code: "220-Welcome", "220 ".
  private func answer(_ codes: [Int]) async throws -> (code: Int, text: String) {
    while true {
      let line = try await line()

      guard let code = Int(line.prefix(3)), line.count == 3 || line.dropFirst(3).first == " " else { continue }

      guard codes.contains(code) else { throw FTPError.refused(code) }

      return (code, line)
    }
  }

  private func line() async throws -> String {
    while true {
      if let line = await input.line() { return line }

      let (piece, isEnd) = try await receive()
      await input.add(piece)

      if isEnd, piece.isEmpty { throw FTPError.cutOff }
    }
  }

  private func receive() async throws -> (data: Data, isEnd: Bool) {
    try await inTime { [connection] in
      try await withCheckedThrowingContinuation { (done: CheckedContinuation<(data: Data, isEnd: Bool), any Error>) in
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 18) { data, _, isComplete, error in
          if let data, !data.isEmpty {
            done.resume(returning: (data, isComplete))
          } else if error == nil, isComplete {
            done.resume(returning: (Data(), true))
          } else {
            done.resume(throwing: FTPError.unreachable)
          }
        }
      }
    }
  }

  private func inTime<Value: Sendable>(_ work: @escaping @Sendable () async throws -> Value) async throws -> Value {
    guard let value = try await Deadline.run(patience, work) else { throw FTPError.silent }

    return value
  }
}
