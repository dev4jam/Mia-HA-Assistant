import MiaTheme
import SwiftUI

/// Text that is being heard right now. A new word comes out of a mist, lit up, and cools down to the colour of text. The
/// others make room for it, and a word that was heard wrong dissolves. Shows the last lines when there are too many.
///
/// The font comes from outside, like for any text.
public struct LiveText: View {
  @Environment(\.sizeFactor) private var factor
  @ScaledMetric(relativeTo: .title3) private var space = 5.5
  @State private var stream = WordStream()
  private let text: String
  private let lines: Int

  private nonisolated static let room = "LiveText"

  public init(_ text: String, lines: Int = 3) {
    self.text = text
    self.lines = lines
  }

  public var body: some View {
    WordFlow(space: space * factor, lines: lines) {
      ForEach(stream.words) { word in
        LiveWord(word: word)
          .visualEffect { content, area in
            // Lines above the first visible one fade while they move up.
            let height = max(1, area.size.height)
            let top = area.frame(in: .named(Self.room)).minY

            return content.opacity(min(1, max(0, 1 + 2 * top / height)))
          }
          .transition(.asymmetric(insertion: .identity, removal: AnyTransition(Dissolve())))
      }
    }
    .coordinateSpace(.named(Self.room))
    .onChange(of: text, initial: true) {
      withAnimation(.smooth(duration: 0.38)) { stream.update(to: text) }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(text)
    .accessibilityHidden(text.isEmpty)
  }
}

private struct LiveWord: View {
  @Environment(\.accessibilityReduceMotion) private var reducesMotion
  @State private var isClear = false
  @State private var isCool = false
  let word: WordStream.Word

  private var isMist: Bool { !isClear && !reducesMotion }

  var body: some View {
    Text(word.text)
      // A short word would now and then turn into "…", because its width is rounded on the way.
      .fixedSize()
      .foregroundStyle(isCool ? Color.textPrimary : .live)
      .shadow(color: .live.opacity(isCool ? 0 : 0.55), radius: isCool ? 0 : 7)
      .blur(radius: isMist ? 9 : 0)
      .scaleEffect(isMist ? 1.12 : 1)
      .opacity(isClear ? 1 : 0)
      // The words before it still move aside, so it starts a little further out.
      .visualEffect { [isMist] content, area in
        content.offset(x: isMist ? area.size.width / 2 + 8 : 0, y: isMist ? 5 : 0)
      }
      .onAppear {
        withAnimation(.smooth(duration: 0.45).delay(word.delay + 0.08)) { isClear = true }
        withAnimation(.easeInOut(duration: 0.9).delay(word.delay + 0.43)) { isCool = true }
      }
  }
}

private struct Dissolve: Transition {
  func body(content: Content, phase: TransitionPhase) -> some View {
    content
      .blur(radius: phase.isIdentity ? 0 : 7)
      .opacity(phase.isIdentity ? 1 : 0)
      .offset(y: phase.isIdentity ? 0 : -6)
  }
}

/// Words in centred lines. What is more than `lines` stands above the top.
private nonisolated struct WordFlow: Layout {
  let space: CGFloat
  let lines: Int

  private struct Line {
    var words: [(index: Int, size: CGSize)] = []
    var width: CGFloat = 0
    var height: CGFloat = 0
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
    let lines = lines(of: subviews, in: proposal.width ?? .infinity)

    return CGSize(
      width: proposal.width ?? lines.map(\.width).max() ?? 0,
      height: lines.suffix(self.lines).reduce(0) { $0 + $1.height })
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
    let lines = lines(of: subviews, in: bounds.width)
    var top = bounds.minY - lines.dropLast(self.lines).reduce(0) { $0 + $1.height }

    for line in lines {
      var left = bounds.midX - line.width / 2

      for word in line.words {
        subviews[word.index].place(at: CGPoint(x: left, y: top), proposal: .unspecified)
        left += word.size.width + space
      }

      top += line.height
    }
  }

  private func lines(of subviews: Subviews, in width: CGFloat) -> [Line] {
    var lines: [Line] = []

    for index in subviews.indices {
      let size = subviews[index].sizeThatFits(.unspecified)

      if lines.isEmpty || (lines.last.map { $0.width + space + size.width > width } ?? true) { lines.append(Line()) }

      let last = lines.count - 1
      lines[last].width += (lines[last].words.isEmpty ? 0 : space) + size.width
      lines[last].height = max(lines[last].height, size.height)
      lines[last].words.append((index, size))
    }

    return lines
  }
}

#Preview {
  @Previewable @State var count = 1
  let words = "Remind me on Friday to pay the bill and then turn off the lights in the living room".split(separator: " ")

  LiveText(words.prefix(count).joined(separator: " "))
    .font(.title3)
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color.surface)
    .onTapGesture { count = count % words.count + 1 }
}
