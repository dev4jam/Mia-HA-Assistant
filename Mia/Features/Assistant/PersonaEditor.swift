import MiaTheme
import MiaUI
import SwiftUI

/// Edits one persona file. Changes are saved when the page closes.
struct PersonaEditor: View {
  @Environment(AppModel.self) private var model
  @Environment(\.scenePhase) private var scenePhase
  @State private var text: String
  @State private var isAskingReset = false
  @State private var hasFailed = false
  let file: PersonaFile

  /// `text` is where editing starts. Later changes of the file do not replace what the user types.
  init(file: PersonaFile, text: String) {
    self.file = file
    _text = State(initialValue: text)
  }

  var body: some View {
    TextEditor(text: $text)
      .scrollContentBackground(.hidden)
      .bodyStyle()
      .padding(Spacing.md)
      .sunken(in: .rect(cornerRadius: Radius.card))
      .padding(Spacing.xl)
      .autocorrectionDisabled()
      .accessibilityLabel(file.summary)
      .overlay {
        if text.isEmpty {
          Text(file.summary)
            .foregroundStyle(Color.textSecondary)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
      }
      .background(Color.surface.ignoresSafeArea())
      .navigationTitle(Text(verbatim: file.fileName))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        Button(Strings.Persona.reset, systemImage: "arrow.counterclockwise") { isAskingReset = true }
          .disabled(model.persona.editDate(file) == nil && text == file.bundledText)
          .confirmationDialog(Strings.Persona.resetQuestion, isPresented: $isAskingReset, titleVisibility: .visible) {
            Button(Strings.Persona.reset, role: .destructive, action: reset)

            Button(Strings.Settings.cancel, role: .cancel) {}
          }
      }
      .alert(Strings.Persona.failed, isPresented: $hasFailed) {
        Button(Strings.Settings.ok) {}
      }
      .onDisappear(perform: save)
      .onChange(of: scenePhase) {
        if scenePhase != .active { save() }
      }
  }

  // MARK: - Private

  private func save() {
    do { try model.persona.save(text, as: file) } catch { hasFailed = true }
  }

  private func reset() {
    do {
      try model.persona.reset(file)
      text = file.bundledText
    } catch {
      hasFailed = true
    }
  }
}

#if DEBUG
  #Preview {
    NavigationStack {
      PersonaEditor(file: .soul, text: PersonaFile.soul.bundledText).environment(AppModel.sample())
    }
  }
#endif
