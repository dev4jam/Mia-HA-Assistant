import SwiftUI

/// Shows the files that make up the assistant as cards. A card opens its file.
struct AssistantView: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    ScrollView {
      VStack(spacing: 28) {
        AssistantHeader()

        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 16)], spacing: 16) {
          ForEach(PersonaFile.allCases) { file in
            NavigationLink(value: file) {
              PersonaCard(file: file, date: model.persona.editDate(file))
            }
            .buttonStyle(.plain)
          }
        }

        Text(Strings.Persona.footer)
          .font(.footnote)
          .foregroundStyle(.secondary)
      }
      .padding()
    }
    .navigationTitle(Strings.Persona.title)
    .navigationBarTitleDisplayMode(.inline)
  }
}

struct AssistantHeader: View {
  var body: some View {
    VStack(spacing: 12) {
      Image(systemName: "waveform")
        .font(.largeTitle)
        .padding(28)
        .background(.fill.tertiary, in: .circle)
        .accessibilityHidden(true)

      Text(Strings.Chat.title)
        .font(.title.bold())
    }
  }
}

struct PersonaCard: View {
  let file: PersonaFile
  let date: Date?

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(file.title)
        .font(.title3.bold())

      Text(file.summary)
        .font(.footnote)
        .fixedSize(horizontal: false, vertical: true)

      Spacer(minLength: 20)

      HStack(alignment: .lastTextBaseline) {
        if let date {
          Text(date, format: .dateTime.day().month().year())
        } else {
          Text(Strings.Persona.original)
        }

        Spacer()

        Image(systemName: file.symbol)
          .font(.title2)
          .accessibilityHidden(true)
      }
      .font(.footnote.monospaced())
    }
    .foregroundStyle(.white)
    .padding()
    .frame(maxWidth: .infinity, minHeight: 170, alignment: .leading)
    .background(
      LinearGradient(colors: file.colors, startPoint: .topLeading, endPoint: .bottomTrailing),
      in: .rect(cornerRadius: 28)
    )
    .contentShape(.rect(cornerRadius: 28))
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

  /// Dark enough for white text.
  var colors: [Color] {
    switch self {
    case .soul: [Color(red: 0.55, green: 0.24, blue: 0.29), Color(red: 0.45, green: 0.29, blue: 0.16)]
    case .identity: [Color(red: 0.18, green: 0.30, blue: 0.58), Color(red: 0.32, green: 0.20, blue: 0.50)]
    case .memory: [Color(red: 0.06, green: 0.40, blue: 0.24), Color(red: 0.05, green: 0.27, blue: 0.27)]
    }
  }
}

#if DEBUG
  #Preview {
    NavigationStack { AssistantView().environment(AppModel.sample()) }
  }
#endif
