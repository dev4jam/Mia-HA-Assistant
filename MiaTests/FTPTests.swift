import Foundation
import Network
import Synchronization
import Testing

@testable import Mia

/// A small FTP server on this device.
private nonisolated final class FTPServer: Sendable {
  enum Mode { case works, silentAtStart, silentFile, missing, cutOff }

  static let file = Data((0..<300_000).map { UInt8(truncatingIfNeeded: $0) })

  private let mode: Mode
  private let commands: NWListener
  private let files: NWListener
  private let queue = DispatchQueue(label: "ftp")
  private let log = Mutex<[String]>([])
  private let open = Mutex(0)

  var asked: [String] { log.withLock { $0 } }
  var openConnections: Int { open.withLock { $0 } }

  init(_ mode: Mode) throws {
    self.mode = mode
    commands = try NWListener(using: .tcp)
    files = try NWListener(using: .tcp)
  }

  func start() async throws -> URL {
    files.newConnectionHandler = { [self] connection in
      connection.start(queue: queue)

      guard mode != .silentFile, mode != .missing else { return }

      let part = mode == .cutOff ? Self.file.prefix(1_000) : Self.file[...]
      connection.send(content: part, contentContext: .finalMessage, completion: .contentProcessed { _ in })
    }
    commands.newConnectionHandler = { [self] connection in
      open.withLock { $0 += 1 }
      connection.start(queue: queue)

      guard mode != .silentAtStart else { return }

      say("220-Welcome\r\n220-230 is a number in the text\r\n220 ", connection)
      listen(connection)
    }

    for listener in [files, commands] {
      let (states, continuation) = AsyncStream.makeStream(of: NWListener.State.self)
      listener.stateUpdateHandler = { continuation.yield($0) }
      listener.start(queue: queue)

      for await state in states { if state == .ready { break } }
    }

    return try #require(URL(string: "ftp://127.0.0.1:\(commands.port?.rawValue ?? 0)/anon/gen/a file.xml".encoded))
  }

  func stop() {
    commands.cancel()
    files.cancel()
  }

  private func say(_ text: String, _ connection: NWConnection) {
    connection.send(content: Data("\(text)\r\n".utf8), completion: .contentProcessed { _ in })
  }

  private func listen(_ connection: NWConnection) {
    connection.receive(minimumIncompleteLength: 1, maximumLength: 4_096) { [self] data, _, isComplete, error in
      for line in String(decoding: data ?? Data(), as: UTF8.self).split(whereSeparator: \.isNewline) {
        log.withLock { $0.append(String(line)) }
        answer(String(line), connection)
      }

      if isComplete || error != nil { open.withLock { $0 -= 1 } } else { listen(connection) }
    }
  }

  private func answer(_ line: String, _ connection: NWConnection) {
    switch line.prefix(4) {
    case "USER": say("331 Password, please.", connection)
    case "PASS": say("230 Welcome.", connection)
    case "TYPE": say("200 Binary.", connection)
    case "EPSV": say("229 Entering Extended Passive Mode (|||\(files.port?.rawValue ?? 0)|).", connection)
    case "RETR":
      if mode == .missing { return say("550 No such file.", connection) }

      say("150 Here it comes.", connection)

      if mode == .works { say("226 Done.", connection) }

      if mode == .cutOff { say("426 Broken off.", connection) }
    default: break
    }
  }
}

private extension String {
  nonisolated var encoded: String { replacing(" ", with: "%20") }
}

struct FTPTests {
  private func load(_ mode: FTPServer.Mode) async throws -> (Data, FTPServer) {
    let server = try FTPServer(mode)
    let url = try await server.start()
    defer { server.stop() }

    return (try await FTP.data(from: url, patience: .milliseconds(500)), server)
  }

  @Test func loadsAFileAndClosesTheConnection() async throws {
    let (data, server) = try await load(.works)

    #expect(data == FTPServer.file)
    #expect(server.asked.contains("RETR anon/gen/a file.xml"))

    for _ in 0..<50 where server.openConnections > 0 { try await Task.sleep(for: .milliseconds(20)) }

    #expect(server.openConnections == 0)
  }

  @Test(arguments: [FTPServer.Mode.silentAtStart, .silentFile])
  fileprivate func aSilentServerIsGivenUp(mode: FTPServer.Mode) async throws {
    let start = ContinuousClock.now
    await #expect(throws: FTPError.silent) { try await load(mode) }
    #expect(start.duration(to: .now) < .seconds(4))
  }

  @Test func aPartOfAFileIsNotAFile() async throws {
    await #expect(throws: FTPError.refused(426)) { try await load(.cutOff) }
  }

  @Test func aMissingFileIsAnError() async throws {
    await #expect(throws: FTPError.refused(550)) { try await load(.missing) }
  }

  @Test func nobodyThereIsAnErrorAtOnce() async throws {
    let start = ContinuousClock.now
    let url = try #require(URL(string: "ftp://127.0.0.1:1/file"))
    await #expect(throws: (any Error).self) { try await FTP.data(from: url) }
    #expect(start.duration(to: .now) < .seconds(4))
  }

  @Test(arguments: ["https://example.com/a", "ftp://example.com/", "ftp://example.com/a%0D%0ADELE%20b"])
  func refusesStrangeAddresses(text: String) async throws {
    let url = try #require(URL(string: text))
    await #expect(throws: FTPError.badAddress) { try await FTP.data(from: url) }
  }

  @Test func readsThePort() {
    #expect(FTP.port(in: "229 Entering Extended Passive Mode (|||20640|).") == 20_640)
    #expect(FTP.port(in: "229 (|||70000|)") == nil)
    #expect(FTP.port(in: "229 no") == nil)
  }
}
