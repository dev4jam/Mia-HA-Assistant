import Foundation

/// The coordinates of the bureau's places, from its public table `IDM00013.dbf` (dBASE: a header with the columns,
/// then rows of fixed width).
nonisolated enum BureauPlaces {
  /// By the same ids that the forecasts use.
  static func coordinates(_ data: Data) -> [String: Coordinate] {
    let bytes = [UInt8](data)

    guard bytes.count > 32 else { return [:] }

    let count = number(bytes[4..<8])
    let start = number(bytes[8..<10])
    let width = number(bytes[10..<12])
    var columns: [String: Range<Int>] = [:]
    var field = 32
    // The first byte of a row marks deleted rows.
    var position = 1

    while field + 32 <= min(start, bytes.count), bytes[field] != 0x0D {
      let size = Int(bytes[field + 16])
      columns[text(bytes[field..<field + 11].prefix { $0 != 0 })] = position..<position + size
      position += size
      field += 32
    }

    guard let id = columns["AAC"], let latitude = columns["LAT"], let longitude = columns["LON"], width >= position,
      start > 32
    else { return [:] }

    var result: [String: Coordinate] = [:]

    for row in 0..<count {
      let offset = start + row * width

      guard offset + width <= bytes.count else { break }

      func value(_ column: Range<Int>) -> String {
        text(bytes[offset + column.lowerBound..<offset + column.upperBound])
      }

      if let latitude = Double(value(latitude)), let longitude = Double(value(longitude)) {
        result[value(id)] = Coordinate(latitude: latitude, longitude: longitude)
      }
    }

    return result
  }

  private static func number(_ bytes: ArraySlice<UInt8>) -> Int { bytes.reversed().reduce(0) { $0 << 8 | Int($1) } }

  private static func text(_ bytes: ArraySlice<UInt8>) -> String {
    String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespaces)
  }
}
