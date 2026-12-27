import Foundation
import Network

/// A listener on 127.0.0.1 that waits for the browser to return from sign-in.
actor CallbackListener {
  // MARK: - Properties

  private let listener: NWListener
  private var connections: [ObjectIdentifier: NWConnection] = [:]
  private var result: [String: String]?
  private var waiter: CheckedContinuation<[String: String], Error>?
  private var isStopped = false

  // MARK: - Initialization

  init() throws {
    let parameters = NWParameters.tcp
    parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
    listener = try NWListener(using: parameters)
  }

  // MARK: - Interface

  /// Starts listening and returns the port the system picked.
  func start() async throws(SignInError) -> UInt16 {
    let (states, continuation) = AsyncStream.makeStream(of: NWListener.State.self)
    listener.stateUpdateHandler = { continuation.yield($0) }
    listener.newConnectionHandler = { connection in
      Task { await self.accept(connection) }
    }
    listener.start(queue: .global(qos: .userInitiated))

    for await state in states {
      switch state {
      case .ready:
        guard let port = listener.port?.rawValue else { throw .listenerFailed }

        return port
      case .failed, .cancelled:
        throw .listenerFailed
      default:
        continue
      }
    }

    throw .listenerFailed
  }

  /// Waits for the callback. Throws `cancelled` when the listener is stopped first.
  func callback() async throws -> [String: String] {
    if let result { return result }

    if isStopped { throw SignInError.cancelled }

    return try await withCheckedThrowingContinuation { waiter = $0 }
  }

  func stop() {
    isStopped = true
    listener.cancel()
    connections.values.forEach { $0.cancel() }
    connections = [:]
    waiter?.resume(throwing: SignInError.cancelled)
    waiter = nil
  }

  // MARK: - Private

  private func accept(_ connection: NWConnection) async {
    let id = ObjectIdentifier(connection)
    connections[id] = connection
    connection.start(queue: .global(qos: .userInitiated))

    let request = await Self.readHeader(from: connection)
    let parameters = request.flatMap(CallbackRequest.parameters)
    let reply =
      parameters == nil
      ? CallbackRequest.response(status: "404 Not Found", body: "")
      : CallbackRequest.response(status: "200 OK", body: Strings.SignIn.browserDone)

    await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
      connection.send(content: reply, isComplete: true, completion: .contentProcessed { _ in done.resume() })
    }

    connections[id] = nil

    if let parameters, result == nil {
      result = parameters
      waiter?.resume(returning: parameters)
      waiter = nil
    }
  }

  private static func readHeader(from connection: NWConnection) async -> String? {
    var data = Data()

    while data.count < 32_768 {
      let chunk: Data? = await withCheckedContinuation { continuation in
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { content, _, _, _ in
          continuation.resume(returning: content)
        }
      }

      guard let chunk, !chunk.isEmpty else { return nil }

      data.append(chunk)

      if data.firstRange(of: Data("\r\n\r\n".utf8)) != nil { return String(data: data, encoding: .utf8) }
    }

    return nil
  }
}
