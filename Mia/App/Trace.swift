import Foundation

/// Everything the app does, line by line, to see later what went wrong. Only debug builds write it, and it stays on the
/// phone in `Documents/trace.log` until somebody copies it over the cable. What is said before the trigger is not noted.
nonisolated enum Trace {
  static func note(_ area: String, _ text: @autoclosure () -> String) {
    #if DEBUG
      TraceFile.current.withLock { $0 }?.add(area, text())
    #endif
  }

  /// Opens a connection without `URLSession` and notes whether it works.
  static func tryPlainConnection(_ host: String) {
    #if DEBUG
      let start = ContinuousClock.now
      let connection = NWConnection(host: NWEndpoint.Host(host), port: .https, using: .tls)
      connection.stateUpdateHandler = { state in
        note("web", "plain connection to \(host): \(state), \(Int(start.duration(to: .now) / .milliseconds(1))) ms")

        if case .ready = state { connection.cancel() }
      }
      connection.start(queue: .global(qos: .utility))
      Task.detached {
        try? await Task.sleep(for: .seconds(10))
        connection.cancel()
      }
    #endif
  }

  /// One line of an answer of OpenAI. The words come later in one piece, so only what tells about the request is noted.
  static func event(_ line: String) {
    #if DEBUG
      guard line.hasPrefix("data:"), !line.contains(".delta\""), let event = JSONValue(json: String(line.dropFirst(5)))
      else { return }

      let response = event["response"]

      switch event["type"]?.string {
      case "response.created": note("openai", "started, id \(response?["id"]?.string ?? "?")")
      case "response.completed":
        let usage = response?["usage"]
        let counts = [
          ("read", usage?["input_tokens"]), ("of them known", usage?["input_tokens_details"]?["cached_tokens"]),
          ("written", usage?["output_tokens"]),
        ].map { "\($0) \(Int($1?.number ?? -1))" }.joined(separator: ", ")
        note("openai", "complete, tokens: \(counts)")
      case "error", "response.failed", "response.incomplete":
        let reason = event["error"] ?? response?["error"] ?? response?["incomplete_details"]
        note("openai", "error: \(reason.map { "\($0)" } ?? String(line.prefix(1_000)))")
      default: break
      }
    #endif
  }
}

#if DEBUG
  import Network
  import Synchronization
  import UIKit

  nonisolated final class TraceFile: Sendable {
    /// Nothing is written before `begin`, so tests and samples leave no file.
    static let current = Mutex<TraceFile?>(nil)

    let file: URL
    /// The file before this one.
    var older: URL { file.deletingPathExtension().appendingPathExtension("old.log") }

    private let limit: Int
    private let queue = DispatchQueue(label: "trace", qos: .utility)

    init(file: URL = .documentsDirectory.appending(path: "trace.log"), limit: Int = 5_000_000) {
      self.file = file
      self.limit = limit
    }

    func add(_ area: String, _ text: String) {
      let date = Date.now
      queue.async { [self] in
        let time = date.formatted(
          Date.ISO8601FormatStyle(timeZone: .current).year().month().day().time(includingFractionalSeconds: true))
        write("\(time) [\(area)] \(Self.masked(text).replacing("\n", with: " ⏎ "))\n")
      }
    }

    /// Waits until everything is in the file.
    func flush() { queue.sync {} }

    /// Keys and tokens never get into the file, whoever passes them on.
    static func masked(_ text: String) -> String {
      text.replacing(/(Bearer\s+|sk-|eyJ)[A-Za-z0-9._\-]{8,}/) { "\($0.output.1)***" }
    }

    // MARK: - Private

    private func write(_ line: String) {
      let manager = FileManager.default
      let path = file.path(percentEncoded: false)
      let size = (try? manager.attributesOfItem(atPath: path)[.size] as? Int) ?? 0

      if size > limit {
        try? manager.removeItem(at: older)
        try? manager.moveItem(at: file, to: older)
      }

      if !manager.fileExists(atPath: path) {
        manager.createFile(
          atPath: path, contents: nil,
          attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
      }

      guard let handle = try? FileHandle(forWritingTo: file) else { return }

      defer { try? handle.close() }

      _ = try? handle.seekToEnd()
      try? handle.write(contentsOf: Data(line.utf8))
    }
  }

  extension TraceFile {
    @MainActor private static let paths = NWPathMonitor()

    /// Called once, when the app starts.
    @MainActor static func begin() {
      current.withLock { $0 = TraceFile() }
      let version = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
      Trace.note("app", "started, build \(version), iOS \(UIDevice.current.systemVersion)")

      for (name, text) in [
        (UIApplication.didEnterBackgroundNotification, "in the background"),
        (UIApplication.willEnterForegroundNotification, "in front"),
        (UIApplication.didReceiveMemoryWarningNotification, "memory warning"),
        (UIApplication.willTerminateNotification, "ends"),
      ] {
        NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { _ in
          Trace.note("app", "\(text), \(RunLog.memory()) MB")
        }
      }

      paths.pathUpdateHandler = { path in
        let ways = path.availableInterfaces.map { "\($0.type)" }.joined(separator: ", ")
        Trace.note("network", "\(path.status), \(ways)\(path.isConstrained ? ", low data" : "")")
      }
      paths.start(queue: .global(qos: .utility))
    }
  }

  /// Notes for every request how far it got: this tells a dead connection from a server that keeps silent.
  nonisolated final class RequestTrace: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
      let error = task.error.map { $0 as NSError }.map { error in
        // The app does this itself after the last word of an answer and when a faster try has won.
        error.code == NSURLErrorCancelled
          ? ", closed by the app" : ", error \(error.domain) \(error.code) \(error.localizedDescription)"
      }

      for part in metrics.transactionMetrics where part.resourceFetchType != .localCache {
        Trace.note("http", Self.line(part) + (error ?? ""))
      }
    }

    static func line(_ part: URLSessionTaskTransactionMetrics) -> String {
      let request = part.request
      let response = part.response as? HTTPURLResponse
      let stage =
        if part.responseStartDate != nil { "answered" } else if part.requestEndDate != nil {
          "sent, no answer"
        } else if part.requestStartDate != nil { "not sent to the end" } else { "no connection" }
      let id = response?.value(forHTTPHeaderField: "x-request-id").map { "id \($0)" }

      return [
        "\(request.httpMethod ?? "GET") \(request.url?.host() ?? "")\(request.url?.path() ?? "")", stage,
        response.map { "status \($0.statusCode)" }, part.networkProtocolName,
        part.isReusedConnection ? "old connection" : "new connection", part.isCellular ? "mobile data" : nil,
        time("dns", part.domainLookupStartDate, part.domainLookupEndDate),
        time("connect", part.connectStartDate, part.connectEndDate),
        time("tls", part.secureConnectionStartDate, part.secureConnectionEndDate),
        time("sending", part.requestStartDate, part.requestEndDate),
        time("waiting", part.requestEndDate, part.responseStartDate),
        time("reading", part.responseStartDate, part.responseEndDate),
        "\(part.countOfRequestBodyBytesSent) bytes up, \(part.countOfResponseBodyBytesReceived) down", id,
      ].compactMap(\.self).joined(separator: ", ")
    }

    private static func time(_ name: String, _ start: Date?, _ end: Date?) -> String? {
      guard let start else { return nil }

      guard let end else { return "\(name) never ended" }

      return "\(name) \(end.timeIntervalSince(start).formatted(.number.precision(.fractionLength(2)))) s"
    }
  }
#endif
