import MiaTheme
import SwiftUI

/// How the parts of the voice screen share the room they get. It looks only at the room and the fold, never at the kind
/// of device, so every iPhone, both screens of an iPhone Duo and an iPad in any window work the same way.
nonisolated struct TalkPlan: Equatable {
  enum Shape {
    /// Everything in one column.
    case tall
    /// The dial on the left, the words and buttons on the right.
    case wide
    /// Like wide, but too low for the row of buttons: they stand on the right.
    case low
  }

  struct Parts: Equatable {
    var header = CGRect.zero
    var dial = CGRect.zero
    var caption = CGRect.zero
    var extras = CGRect.zero
    var bar = CGRect.zero

    var all: [CGRect] { [header, dial, caption, extras, bar] }
  }

  let size: CGSize
  /// Safe area at the sides.
  let leading: CGFloat
  let trailing: CGFloat
  /// The part of the screen around the fold that has to stay empty while the phone is half open.
  let fold: CGRect?
  let shape: Shape
  let factor: CGFloat

  /// Date and weather in one row when there is little height for the dial.
  var hasCompactHeader: Bool { shape == .tall && (fold != nil || (size.height < 700 && strip == nil)) }

  /// The five things in the row of buttons, as they stand from left to right.
  enum BarItem: CaseIterable { case chat, tasks, microphone, reminders, settings }

  var isBarVertical: Bool { shape == .low || strip != nil }

  /// The strip beside the outer screen of an iPhone Duo has less room, and its camera needs some of it.
  var isBarSmall: Bool { shape != .wide && strip != nil || (shape == .low && inner.height < 310) }

  var bar: CGSize {
    if isBarSmall { return CGSize(width: 70, height: 264) }

    return isBarVertical
      ? CGSize(width: 88, height: min(360, inner.height))
      : CGSize(width: min(360 * factor, columnWidth), height: 88 * factor)
  }

  /// A phone on its side has the same row at the same edge, only turned: what was on the left is at the bottom.
  var barItems: [BarItem] {
    shape == .low && strip == nil ? BarItem.allCases.reversed() : BarItem.allCases
  }

  private static let largest: CGFloat = 1.6
  /// Room for a row of full size with the same space on both sides.
  private static let panel: CGFloat = 104
  private static let edge = CGSize(width: 24, height: 14)

  private var gap: CGFloat { (size.height < 700 ? 10 : 16) * factor }

  /// `panel` is the side where the system puts its own bars upright. On the inner screen of an iPhone Duo it keeps 84
  /// points there right after the start and none later, so the plan always takes its own room.
  init(
    size: CGSize, leading: CGFloat = 0, trailing: CGFloat = 0, fold: CGRect? = nil, panel: HorizontalEdge? = nil
  ) {
    self.size = size
    self.fold = fold
    let isWide = if let fold { fold.height > fold.width } else { size.width > size.height }
    shape = !isWide ? .tall : size.height < 540 ? .low : .wide
    self.leading = shape == .wide && panel == .leading ? Self.panel : leading
    self.trailing = shape == .wide && panel == .trailing ? Self.panel : trailing

    let room =
      switch shape {
      case .tall: min(size.width / 440, size.height / 800)
      case .wide: min(size.width / 860, size.height / 580)
      case .low: CGFloat(1)
      }
    factor = min(max(room, 1), Self.largest)
  }

  /// The width of the column with the words.
  var columnWidth: CGFloat {
    switch shape {
    case .tall: min(inner.width, 440 * factor)
    case .wide: min(right.width, 400 * factor)
    case .low: max(0, inner.width - lowDial - gap - barRoom)
    }
  }

  func parts(header: CGFloat) -> Parts {
    switch shape {
    case .tall: tall(header)
    case .wide: wide(header)
    case .low: low(header)
    }
  }

  // MARK: - Private

  private var caption: CGFloat { 78 * factor }
  private var extras: CGFloat { 68 * factor }

  private var inner: CGRect {
    CGRect(
      x: leading + Self.edge.width, y: Self.edge.height,
      width: max(0, size.width - leading - trailing - Self.edge.width * 2),
      height: max(0, size.height - Self.edge.height * 2))
  }

  /// The side of an iPhone Duo that is kept free for buttons, and on the outer screen for its camera. Ours stand there.
  private var strip: CGRect? {
    guard abs(leading - trailing) >= 68 else { return nil }

    return leading > trailing
      ? CGRect(x: 0, y: 0, width: leading, height: size.height)
      : CGRect(x: size.width - trailing, y: 0, width: trailing, height: size.height)
  }

  private var left: CGRect {
    let end = (fold?.minX ?? size.width / 2) - gap

    return CGRect(x: inner.minX, y: inner.minY, width: max(0, end - inner.minX), height: inner.height)
  }

  private var right: CGRect {
    let start = (fold?.maxX ?? size.width / 2) + gap

    return CGRect(x: start, y: inner.minY, width: max(0, inner.maxX - start), height: inner.height)
  }

  /// What the vertical buttons take from the other parts.
  private var barRoom: CGFloat { strip == nil ? (isBarSmall ? 70 : 88) + gap : 0 }
  private var lowDial: CGFloat { max(0, min(inner.height, (inner.width - barRoom) * 0.48)) }

  private func tall(_ header: CGFloat) -> Parts {
    let x = inner.midX - columnWidth / 2
    var parts = Parts()
    parts.header = CGRect(x: x, y: inner.minY, width: columnWidth, height: header)

    if let strip {
      parts.bar = Self.centered(bar, in: strip)
      parts.extras = CGRect(x: x, y: inner.maxY - extras, width: columnWidth, height: extras)
    } else {
      parts.bar = CGRect(
        x: inner.midX - bar.width / 2, y: inner.maxY - bar.height, width: bar.width, height: bar.height)
      parts.extras = CGRect(x: x, y: parts.bar.minY - gap - extras, width: columnWidth, height: extras)
    }

    if let fold {
      let room = CGRect(
        x: x, y: parts.header.maxY + gap, width: columnWidth, height: fold.minY - gap * 2 - parts.header.maxY)
      parts.dial = Self.square(min(room.width, room.height), in: room)
      parts.caption = CGRect(x: x, y: fold.maxY + gap, width: columnWidth, height: caption)

      return parts
    }

    // The dial and the words stay together in the middle of what is left.
    let room = parts.extras.minY - parts.header.maxY - gap * 2
    let side = max(0, min(columnWidth, room - gap - caption, 300 * factor))
    let start = parts.header.maxY + gap + max(0, room - side - gap - caption) / 2
    parts.dial = CGRect(x: inner.midX - side / 2, y: start, width: side, height: side)
    parts.caption = CGRect(x: x, y: start + side + gap, width: columnWidth, height: caption)

    return parts
  }

  private func wide(_ header: CGFloat) -> Parts {
    let x = right.midX - columnWidth / 2
    var parts = Parts()
    parts.dial = Self.square(min(left.width, left.height, 360 * factor), in: left)
    parts.header = CGRect(x: x, y: inner.minY, width: columnWidth, height: header)

    if let strip {
      parts.bar = Self.centered(bar, in: strip)
      parts.extras = CGRect(x: x, y: inner.maxY - extras, width: columnWidth, height: extras)
    } else {
      parts.bar = CGRect(
        x: right.midX - bar.width / 2, y: inner.maxY - bar.height, width: bar.width, height: bar.height)
      parts.extras = CGRect(x: x, y: parts.bar.minY - gap - extras, width: columnWidth, height: extras)
    }

    parts.caption = Self.middle(caption, x, columnWidth, from: parts.header.maxY, to: parts.extras.minY)

    return parts
  }

  private func low(_ header: CGFloat) -> Parts {
    let x = inner.minX + lowDial + gap
    var parts = Parts()
    parts.dial = CGRect(x: inner.minX, y: inner.midY - lowDial / 2, width: lowDial, height: lowDial)
    parts.header = CGRect(x: x, y: inner.minY, width: columnWidth, height: header)
    parts.bar = Self.centered(
      bar, in: strip ?? CGRect(x: inner.maxX - bar.width, y: 0, width: bar.width, height: size.height))
    parts.extras = CGRect(x: x, y: inner.maxY - extras, width: columnWidth, height: extras)
    parts.caption = Self.middle(caption, x, columnWidth, from: parts.header.maxY, to: parts.extras.minY)

    return parts
  }

  private static func middle(
    _ height: CGFloat, _ x: CGFloat, _ width: CGFloat, from top: CGFloat, to bottom: CGFloat
  ) -> CGRect {
    CGRect(x: x, y: (top + bottom - height) / 2, width: width, height: height)
  }

  private static func centered(_ size: CGSize, in room: CGRect) -> CGRect {
    CGRect(x: room.midX - size.width / 2, y: room.midY - size.height / 2, width: size.width, height: size.height)
  }

  private static func square(_ side: CGFloat, in room: CGRect) -> CGRect {
    let side = max(0, side)

    return CGRect(x: room.midX - side / 2, y: room.midY - side / 2, width: side, height: side)
  }
}

/// Places the five parts by the plan. One layout for all shapes, so the parts keep their state when the phone is
/// turned, opened or folded.
nonisolated struct TalkLayout: Layout {
  let plan: TalkPlan

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize { plan.size }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
    guard subviews.count == 5 else { return }

    let header = subviews[0].sizeThatFits(ProposedViewSize(width: plan.columnWidth, height: nil)).height

    for (view, part) in zip(subviews, plan.parts(header: header).all) {
      view.place(
        at: CGPoint(x: bounds.minX + part.minX, y: bounds.minY + part.minY), proposal: ProposedViewSize(part.size))
    }
  }
}

extension GeometryProxy {
  /// Where the screen is folded right now. Nothing on a flat screen.
  var fold: CGRect? {
    if #available(iOS 27.1, *) { reservedRegions(kind: .division).first(where: \.isActive)?.frame } else { nil }
  }
}

/// Gives its content the side where the system would put its bars upright, if there is one.
struct PanelReader<Content: View>: View {
  @ViewBuilder let content: (HorizontalEdge?) -> Content

  var body: some View {
    if #available(iOS 27.1, *) { EdgeReader(content: content) } else { content(nil) }
  }

  @available(iOS 27.1, *)
  private struct EdgeReader: View {
    @Environment(\.toolbarVerticalEdge) private var edge
    let content: (HorizontalEdge?) -> Content

    var body: some View { content(edge) }
  }
}
