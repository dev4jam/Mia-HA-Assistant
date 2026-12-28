import Foundation
import UIKit

/// Notes how the phone copes with listening for a day: battery, heat, memory and lost sound. Never what was said.
final class RunLog {
  private let file: URL
  private var task: Task<Void, Never>?

  private static let interval = Duration.seconds(300)
  /// About two weeks.
  private static let limit = 4_000
  nonisolated static let header = "time,event,battery,charging,heat,memory_mb,failures,renewals,calls"

  init(file: URL = .documentsDirectory.appending(path: "run-log.csv")) { self.file = file }

  func start(_ talk: Talk) {
    guard task == nil else { return }

    UIDevice.current.isBatteryMonitoringEnabled = true
    note("start", talk)
    task = Task { [weak self, weak talk] in
      while !Task.isCancelled {
        try? await Task.sleep(for: Self.interval)

        guard !Task.isCancelled, let self, let talk else { return }

        self.note("on", talk)
      }
    }
  }

  /// A "start" without a "stop" before it means that the app was killed or crashed.
  func stop(_ talk: Talk) {
    guard task != nil else { return }

    task?.cancel()
    task = nil
    note("stop", talk)
  }

  func add(_ line: String) {
    var lines = ((try? String(contentsOf: file, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)

    // An older version had fewer columns.
    if lines.first?.hasPrefix("time,") == true { lines.removeFirst() }

    lines = [Self.header] + (lines + [line]).suffix(Self.limit)
    try? Data((lines.joined(separator: "\n") + "\n").utf8).write(to: file, options: .atomic)
  }

  func note(_ event: String, _ talk: Talk) {
    let device = UIDevice.current
    let heat = ["normal", "fair", "serious", "critical"]
    let level = ProcessInfo.processInfo.thermalState.rawValue
    let values = [
      Date.now.formatted(.iso8601), event, String(Int(device.batteryLevel * 100)),
      device.batteryState == .unplugged ? "no" : "yes", heat.indices.contains(level) ? heat[level] : "unknown",
      String(Self.memory()), String(talk.failures), String(talk.renewals), String(talk.calls),
    ]
    add(values.joined(separator: ","))
  }

  // MARK: - Private

  nonisolated static func memory() -> Int {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
    let result = withUnsafeMutablePointer(to: &info) {
      $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
        task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
      }
    }

    return result == KERN_SUCCESS ? Int(info.phys_footprint) / 1_048_576 : -1
  }

  /// Files and connections. The system allows an app only so many.
  nonisolated static func openFiles() -> Int { (0..<min(getdtablesize(), 10_000)).count { fcntl($0, F_GETFD) != -1 } }
}
