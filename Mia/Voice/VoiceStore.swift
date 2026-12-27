import Foundation
import Observation

/// Which voices and which model for writing are on the phone, and their downloads.
@Observable
final class VoiceStore {
  enum State: Equatable {
    case missing
    /// Stopped halfway, continues from there.
    case paused(bytes: Int)
    case downloading(bytes: Int)
    case ready
    case failed(VoiceError)
  }

  // MARK: - Properties

  private(set) var states: [String: State] = [:]
  let packs: [VoicePack]

  @ObservationIgnored private let folder: URL
  @ObservationIgnored private let downloader: VoiceDownloader
  @ObservationIgnored private var tasks: [String: Task<Void, Never>] = [:]

  // MARK: - Initialization

  init(
    folder: URL = VoiceStore.defaultFolder, downloader: VoiceDownloader, packs: [VoicePack] = VoicePack.all + [.writer]
  ) {
    self.folder = folder
    self.downloader = downloader
    self.packs = packs

    for pack in packs { states[pack.id] = stateOnDisk(pack) }
  }

  // MARK: - Interface

  func state(of pack: VoicePack) -> State { states[pack.id] ?? .missing }

  /// The folder of a voice that is ready to use.
  func directory(of id: String) -> URL? { states[id] == .ready ? readyFolder(id) : nil }

  func download(_ pack: VoicePack, usesMobileData: Bool) {
    guard tasks[pack.id] == nil, states[pack.id] != .ready else { return }

    let partial = partialFolder(pack.id)
    states[pack.id] = .downloading(bytes: VoiceDownloader.size(of: pack, in: partial))
    tasks[pack.id] = Task {
      do {
        try prepareFolder()
        try await downloader.download(pack, to: partial, usesMobileData: usesMobileData) { bytes in
          await self.report(bytes, for: pack)
        }
        try Task.checkCancellation()
        try? FileManager.default.removeItem(at: readyFolder(pack.id))
        try FileManager.default.moveItem(at: partial, to: readyFolder(pack.id))
        states[pack.id] = .ready
      } catch {
        states[pack.id] = error is CancellationError ? stateOnDisk(pack) : .failed(error as? VoiceError ?? .noSpace)
      }

      tasks[pack.id] = nil
    }
  }

  func pause(_ pack: VoicePack) { tasks[pack.id]?.cancel() }

  /// Removes everything the voice has on disk.
  func delete(_ pack: VoicePack) async {
    pause(pack)
    await finish(pack)
    try? FileManager.default.removeItem(at: partialFolder(pack.id))
    try? FileManager.default.removeItem(at: readyFolder(pack.id))
    states[pack.id] = stateOnDisk(pack)
  }

  /// Waits for the running download.
  func finish(_ pack: VoicePack) async { await tasks[pack.id]?.value }

  // MARK: - Private

  nonisolated static var defaultFolder: URL { .applicationSupportDirectory.appending(path: "Voices") }

  private func readyFolder(_ id: String) -> URL { folder.appending(path: id) }

  private func partialFolder(_ id: String) -> URL { folder.appending(path: "\(id).partial") }

  private func report(_ bytes: Int, for pack: VoicePack) {
    if case .downloading = states[pack.id] { states[pack.id] = .downloading(bytes: bytes) }
  }

  private func stateOnDisk(_ pack: VoicePack) -> State {
    if VoiceDownloader.size(of: pack, in: readyFolder(pack.id)) == pack.size { return .ready }

    let bytes = VoiceDownloader.size(of: pack, in: partialFolder(pack.id))

    return bytes > 0 ? .paused(bytes: bytes) : .missing
  }

  /// Voices can be downloaded again, so they stay out of the backup.
  private func prepareFolder() throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    var url = folder
    try url.setResourceValues(values)
  }
}
