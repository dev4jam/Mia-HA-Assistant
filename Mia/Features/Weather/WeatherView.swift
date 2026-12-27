import MiaTheme
import MiaUI
import SwiftUI

/// Picks where the weather comes from and for which place.
struct WeatherView: View {
  @Environment(AppModel.self) private var model

  private var source: Binding<String> {
    Binding {
      model.weather.source.id
    } set: { id in
      if let source = model.weather.sources.first(where: { $0.id == id }) { model.weather.use(source) }
    }
  }

  var body: some View {
    @Bindable var weather = model.weather

    SoftPage(Strings.Weather.title) {
      SoftSection(footer: model.weather.source.credit) {
        SoftMenu(Strings.Weather.source, selection: source, options: model.weather.sources.map { ($0.id, $0.title) })

        if model.weather.source.needsPlace {
          Toggle(Strings.Weather.followsLocation, isOn: $weather.followsLocation)

          NavigationLink {
            WeatherPlacesView()
          } label: {
            SoftLinkLabel(
              weather.followsLocation ? Strings.Weather.nearest : Strings.Weather.place,
              value: model.weather.place?.name ?? Strings.Weather.noPlace)
          }
        }
      }

      WeatherPreview()
        .id("\(model.weather.source.id) \(model.weather.followsLocation)")
    }
  }
}

/// The report as Mia sees it, to check that the source works.
struct WeatherPreview: View {
  @Environment(AppModel.self) private var model
  @State private var report: WeatherReport?
  @State private var error: WeatherError?

  var body: some View {
    SoftSection {
      if let report {
        if let now = report.now, let temperature = now.temperature {
          LabeledContent(Strings.Weather.now) { Text(Self.degrees(temperature)) }
        }

        ForEach(report.days, id: \.start) { day in
          LabeledContent {
            Text([day.lowest, day.highest].compactMap(\.self).map(Self.degrees).joined(separator: " / "))
          } label: {
            Text(day.start, format: .dateTime.weekday(.wide))

            if let summary = day.summary {
              Text(summary)
                .captionStyle()
            }
          }
        }
      } else if let error {
        Text(error.message)
          .foregroundStyle(Color.textSecondary)
      } else {
        ProgressView()
      }
    }
    .monospacedDigit()
    .task {
      do { report = try await model.weather.report() } catch { self.error = error as? WeatherError ?? .unreachable }
    }
  }

  static func degrees(_ value: Double) -> String { "\(value.formatted(.number.precision(.fractionLength(0))))°" }
}

struct WeatherPlacesView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var places: [WeatherPlace] = []
  @State private var error: WeatherError?
  @State private var search = ""

  private var found: [WeatherPlace] {
    search.isEmpty ? places : places.filter { $0.name.localizedStandardContains(search) }
  }

  var body: some View {
    List(found) { place in
      Button {
        model.weather.use(place)
        dismiss()
      } label: {
        LabeledContent(place.name, value: place.region)
          .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .listRowBackground(Color.surface)
      .listRowSeparatorTint(Color.outline)
    }
    .listStyle(.plain)
    .scrollContentBackground(.hidden)
    .overlay {
      if let error {
        ContentUnavailableView(error.message, systemImage: "wifi.exclamationmark")
      } else if places.isEmpty {
        ProgressView()
      }
    }
    .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always))
    .softScreen(Strings.Weather.place)
    .task {
      do { places = try await model.weather.places() } catch { self.error = error as? WeatherError ?? .unreachable }
    }
  }
}

#if DEBUG
  #Preview {
    NavigationStack { WeatherView().environment(AppModel.sample()) }
  }
#endif
