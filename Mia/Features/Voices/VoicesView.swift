import MiaTheme
import MiaUI
import SwiftUI

/// Downloads, compares and deletes voices.
struct VoicesView: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    @Bindable var settings = model.settings

    SoftPage(Strings.Voices.title) {
      SoftSection {
        VoiceChoiceRow(id: nil, title: Strings.Voices.system, detail: Strings.Voices.systemDetail)
      }

      ForEach(VoicePack.all) { VoiceSection(pack: $0) }

      WriterSection()

      SoftSection(footer: Strings.Voices.credits) {
        Toggle(Strings.Voices.mobileData, isOn: $settings.usesMobileData)

        Toggle(Strings.Voices.speakTyped, isOn: $settings.speaksTypedAnswers)
      }
    }
    .onDisappear { model.speaker.stop() }
  }
}

struct VoiceSection: View {
  @Environment(AppModel.self) private var model
  @State private var isAskingDelete = false
  let pack: VoicePack

  private var state: VoiceStore.State { model.voices.state(of: pack) }

  var body: some View {
    SoftSection {
      if state == .ready {
        VoiceChoiceRow(id: pack.id, title: pack.title, detail: details)

        Button(Strings.Voices.delete, role: .destructive) { isAskingDelete = true }
          .confirmationDialog(Strings.Voices.deleteQuestion, isPresented: $isAskingDelete, titleVisibility: .visible) {
            Button(Strings.Voices.delete, role: .destructive) {
              Task { await model.deleteVoice(pack) }
            }

            Button(Strings.Settings.cancel, role: .cancel) {}
          }
      } else {
        VoiceLabel(title: pack.title, detail: details)

        VoiceDownloadRow(pack: pack, state: state)
      }
    }
  }

  private var details: String {
    "\(Strings.Voices.languages) · \(pack.size.formatted(.byteCount(style: .file))) · \(Strings.Voices.license)"
  }
}

/// The model that writes down both languages.
struct WriterSection: View {
  @Environment(AppModel.self) private var model
  @State private var isAskingDelete = false

  private var state: VoiceStore.State { model.voices.state(of: .writer) }

  var body: some View {
    SoftSection(Strings.Voices.writing, footer: Strings.Voices.writingFooter) {
      VoiceLabel(
        title: Strings.Voices.writer,
        detail: "\(Strings.Voices.languages) · \(VoicePack.writer.size.formatted(.byteCount(style: .file))) · MIT")

      if state == .ready {
        Button(Strings.Voices.delete, role: .destructive) { isAskingDelete = true }
          .confirmationDialog(
            Strings.Voices.deleteWriterQuestion, isPresented: $isAskingDelete, titleVisibility: .visible
          ) {
            Button(Strings.Voices.delete, role: .destructive) {
              Task { await model.deleteWriter() }
            }

            Button(Strings.Settings.cancel, role: .cancel) {}
          }
      } else {
        VoiceDownloadRow(pack: .writer, state: state)
      }
    }
  }
}

struct VoiceLabel: View {
  let title: String
  let detail: String

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(title)

      Text(detail)
        .font(.footnote)
        .foregroundStyle(Color.textSecondary)
    }
  }
}

/// A voice that can be used now. Tapping it picks the voice and plays a sample.
struct VoiceChoiceRow: View {
  @Environment(AppModel.self) private var model
  let id: String?
  let title: String
  let detail: String

  private var isChosen: Bool { model.voiceInUse == id }

  var body: some View {
    Button {
      model.settings.voice = id
      model.playSample()
    } label: {
      HStack {
        VoiceLabel(title: title, detail: detail)

        Spacer()

        if isChosen {
          Image(systemName: "checkmark")
            .foregroundStyle(Color.alert)
        }
      }
      .contentShape(.rect)
    }
    .accessibilityHint(Strings.Voices.hint)
    .accessibilityAddTraits(isChosen ? .isSelected : [])
  }
}

struct VoiceDownloadRow: View {
  @Environment(AppModel.self) private var model
  let pack: VoicePack
  let state: VoiceStore.State

  var body: some View {
    switch state {
    case .missing:
      Button(Strings.Voices.download) { model.download(pack) }
    case .paused(let bytes):
      progress(bytes)
      Button(Strings.Voices.resume) { model.download(pack) }
    case .downloading(let bytes):
      progress(bytes)
      Button(Strings.Voices.pause) { model.voices.pause(pack) }
    case .failed(let error):
      Text(error.message)
        .foregroundStyle(Color.alert)
      Button(Strings.Voices.retry) { model.download(pack) }
    case .ready:
      EmptyView()
    }
  }

  private func progress(_ bytes: Int) -> some View {
    ProgressView(value: Double(bytes), total: Double(pack.size)) {
      Text(Double(bytes) / Double(pack.size), format: .percent.precision(.fractionLength(0)))
        .monospacedDigit()
    }
  }
}

extension VoicePack {
  var title: String { id == "mini" ? Strings.Voices.mini : Strings.Voices.full }
}

#if DEBUG
  #Preview {
    NavigationStack { VoicesView().environment(AppModel.sample()) }
  }
#endif
