import MiaTheme
import SwiftUI

/// A screen that scrolls: large title, sections, the look of all controls inside.
public struct SoftPage<Content: View>: View {
  private let title: String
  private let content: Content

  public init(_ title: String, @ViewBuilder content: () -> Content) {
    self.title = title
    self.content = content()
  }

  public var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Spacing.xxl) {
        Text(title)
          .titleStyle()
          .accessibilityAddTraits(.isHeader)

        content
      }
      .padding(.horizontal, Spacing.xl)
      .padding(.bottom, Spacing.xxxl)
      .frame(maxWidth: .infinity, alignment: .leading)
      .readableWidth()
    }
    .scrollDismissesKeyboard(.interactively)
    .softScreen(title)
  }
}

extension View {
  /// Keeps lines short in a wide window.
  public func readableWidth(_ width: CGFloat = 640) -> some View {
    frame(maxWidth: width).frame(maxWidth: .infinity)
  }

  /// Background and controls of a screen that brings its own layout.
  public func softScreen(_ title: String) -> some View {
    background(Color.surface.ignoresSafeArea())
      .navigationTitle(title)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar(removing: .title)
      .toggleStyle(SoftToggleStyle())
      .progressViewStyle(SoftProgressStyle())
      .tint(Color.textPrimary)
  }
}

/// A raised card with rows, a line between them, and text below.
public struct SoftSection<Content: View>: View {
  private let title: String?
  private let footer: String?
  private let content: Content

  public init(_ title: String? = nil, footer: String? = nil, @ViewBuilder content: () -> Content) {
    self.title = title
    self.footer = footer
    self.content = content()
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: Spacing.md) {
      if let title {
        Text(title)
          .headlineStyle()
          .padding(.horizontal, Spacing.sm)
          .accessibilityAddTraits(.isHeader)
      }

      VStack(spacing: 0) {
        Group(subviews: content) { rows in
          ForEach(rows) { row in
            if row.id != rows.first?.id {
              Rectangle()
                .fill(Color.outline.opacity(0.5))
                .frame(height: 1)
            }

            row
              .padding(.vertical, Spacing.md)
              .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
          }
        }
      }
      .font(Typography.body)
      .foregroundStyle(Color.textPrimary)
      .buttonStyle(SoftRowButtonStyle())
      .labeledContentStyle(SoftLabeledStyle())
      .padding(.horizontal, Spacing.xl)
      // A row that is swiped aside stays inside the card.
      .clipShape(.rect(cornerRadius: Radius.card))
      .raised(in: .rect(cornerRadius: Radius.card))

      if let footer {
        Text(footer)
          .captionStyle()
          .padding(.horizontal, Spacing.sm)
      }
    }
  }
}

struct SoftLabeledStyle: LabeledContentStyle {
  func makeBody(configuration: Configuration) -> some View {
    HStack(spacing: Spacing.md) {
      VStack(alignment: .leading, spacing: 2) {
        configuration.label
      }

      Spacer(minLength: Spacing.sm)

      configuration.content
        .foregroundStyle(Color.textSecondary)
        .multilineTextAlignment(.trailing)
    }
  }
}

/// The inside of a row that opens another page.
public struct SoftLinkLabel: View {
  private let title: String
  private let symbol: String?
  private let value: String?

  public init(_ title: String, symbol: String? = nil, value: String? = nil) {
    self.title = title
    self.symbol = symbol
    self.value = value
  }

  public var body: some View {
    HStack(spacing: Spacing.md) {
      if let symbol {
        Image(systemName: symbol)
          .frame(width: 26)
          .accessibilityHidden(true)
      }

      Text(title)

      Spacer(minLength: Spacing.sm)

      if let value {
        Text(value)
          .foregroundStyle(Color.textSecondary)
          .lineLimit(1)
      }

      Image(systemName: "chevron.right")
        .font(.footnote.weight(.semibold))
        .foregroundStyle(Color.textSecondary)
        .accessibilityHidden(true)
    }
  }
}
