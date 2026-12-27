import CryptoKit
import Foundation

nonisolated enum VoiceError: Error, Equatable {
  case network
  /// Only mobile data is available and the user did not allow it.
  case needsWiFi
  case noSpace
  /// A file does not match its pinned size or hash.
  case damaged
  case cannotLoad
}

/// Downloads a voice in pieces. Finished pieces stay on disk, so a break or a restart costs one piece at most.
nonisolated struct VoiceDownloader: Sendable {
  let session: URLSession
  var pieceSize = 16 * 1_024 * 1_024

  /// Fills `folder` with checked files. `onBytes` gets the total number of bytes that are on disk.
  @concurrent
  func download(
    _ pack: VoicePack, to folder: URL, usesMobileData: Bool, onBytes: @Sendable (Int) async -> Void
  ) async throws {
    var finished = 0

    for file in pack.files {
      let target = folder.appending(path: file.path)
      let before = finished

      do {
        if !FileManager.default.fileExists(atPath: target.path(percentEncoded: false)) {
          try await fetch(file, of: pack, to: target, usesMobileData: usesMobileData) { await onBytes(before + $0) }
        }
      } catch let error as CocoaError where error.code == .fileWriteOutOfSpace {
        throw VoiceError.noSpace
      }

      finished += file.size
      await onBytes(finished)
    }
  }

  /// Bytes of the pack that are already on disk.
  static func size(of pack: VoicePack, in folder: URL) -> Int {
    pack.files.reduce(0) { sum, file in
      let target = folder.appending(path: file.path)

      return sum + (fileSize(target) ?? fileSize(target.appendingPathExtension("part")) ?? 0)
    }
  }

  // MARK: - Private

  private func fetch(
    _ file: VoicePack.File, of pack: VoicePack, to target: URL, usesMobileData: Bool,
    onBytes: (Int) async -> Void
  ) async throws {
    guard let url = pack.url(of: file) else { throw VoiceError.damaged }

    let part = target.appendingPathExtension("part")
    try FileManager.default.createDirectory(
      at: target.deletingLastPathComponent(), withIntermediateDirectories: true)

    if !FileManager.default.fileExists(atPath: part.path(percentEncoded: false)) { try Data().write(to: part) }

    let handle = try FileHandle(forWritingTo: part)
    defer { try? handle.close() }
    var offset = Int(try handle.seekToEnd())

    while offset < file.size {
      try Task.checkCancellation()
      var request = URLRequest(url: url, timeoutInterval: 60)
      request.allowsExpensiveNetworkAccess = usesMobileData
      request.setValue(
        "bytes=\(offset)-\(min(offset + pieceSize, file.size) - 1)", forHTTPHeaderField: "Range")
      let (data, status) = try await load(request)

      // A server that ignores the range sends the file from its start.
      if status == 200 {
        try handle.truncate(atOffset: 0)
        offset = 0
      }

      guard !data.isEmpty, offset + data.count <= file.size else {
        try? FileManager.default.removeItem(at: part)

        throw VoiceError.damaged
      }

      try handle.write(contentsOf: data)
      offset += data.count
      await onBytes(offset)
    }

    guard try Self.sha256(of: part) == file.sha256 else {
      try FileManager.default.removeItem(at: part)

      throw VoiceError.damaged
    }

    try FileManager.default.moveItem(at: part, to: target)
  }

  private func load(_ request: URLRequest) async throws -> (Data, Int) {
    do {
      let (data, response) = try await session.data(for: request)

      guard let status = (response as? HTTPURLResponse)?.statusCode, status == 200 || status == 206 else {
        throw VoiceError.network
      }

      return (data, status)
    } catch let error as URLError {
      if error.code == .cancelled { throw CancellationError() }

      throw error.networkUnavailableReason == .expensive ? VoiceError.needsWiFi : .network
    }
  }

  private static func fileSize(_ url: URL) -> Int? {
    (try? FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false)))?[.size] as? Int
  }

  static func sha256(of url: URL) throws -> String {
    let handle = try FileHandle(forReadingFrom: url)
    defer { try? handle.close() }
    var hash = SHA256()

    while let data = try handle.read(upToCount: 4 * 1_024 * 1_024), !data.isEmpty { hash.update(data: data) }

    return hash.finalize().map { String(format: "%02x", $0) }.joined()
  }
}
