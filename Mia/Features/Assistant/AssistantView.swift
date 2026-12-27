import MiaTheme
import MiaUI
import SwiftUI

/// Shows the files that make up the assistant as cards. A card opens its file.
struct AssistantView: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    SoftPage(Strings.Persona.title) {
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: Spacing.xl)], spacing: Spacing.xl) {
        ForEach(PersonaFile.allCases) { file in
          NavigationLink(value: file) {
            PersonaCard(file: file, date: model.persona.editDate(file))
          }
          .buttonStyle(.plain)
        }
      }

      Text(Strings.Persona.footer)
        .captionStyle()
    }
  }
}

struct PersonaCard: View {
  let file: PersonaFile
  let date: Date?

  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.sm) {
      Image(systemName: file.symbol)
        .foregroundStyle(Color.textPrimary)
        .frame(width: 44, height: 44)
        .sunken(in: .circle)
        .accessibilityHidden(true)
        .padding(.bottom, Spacing.sm)

      Text(file.title)
        .font(.headline.width(.expanded))
        .foregroundStyle(Color.textPrimary)

      Text(file.summary)
        .captionStyle()
        .fixedSize(horizontal: false, vertical: true)

      Spacer(minLength: Spacing.md)

      if let date {
        Pill(date.formatted(.dateTime.day().month().year()))
      } else {
        Pill(Strings.Persona.original)
      }
    }
    .padding(Spacing.xl)
    .frame(maxWidth: .infinity, minHeight: 190, alignment: .leading)
    .raised(in: .rect(cornerRadius: Radius.card))
    .contentShape(.rect(cornerRadius: Radius.card))
    .accessibilityElement(children: .combine)
  }
}

extension PersonaFile {
  var symbol: String {
    switch self {
    case .soul: "heart.fill"
    case .identity: "person.fill"
    case .memory: "bubble.left.fill"
    }
  }
}

#if DEBUG
  #Preview {
    NavigationStack { AssistantView().environment(AppModel.sample()) }
  }
#endif
