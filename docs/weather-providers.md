# Adding a weather source

Written for a person or an AI assistant who adds a source to this app. Nothing outside the new file, one list and one test file has to change.

## How it is divided

| Part | One job |
|---|---|
| `WeatherProvider` | Protocol: gives a `WeatherReport` for one place |
| `WeatherPlaces` | Protocol: lists the places to choose from. Only for sources that need a choice |
| `WeatherSource` | Name, credit and how to make the two above. `WeatherSource.all` is the list in Settings, the first one is the default |
| `WeatherService` | Remembers the chosen source and place, finds the place nearest to the phone, keeps the last report, also over a new start of the app, so that an answer does not wait for the source |
| `WeatherTool` | Gives the report to the model as text |

The service, the tool and the screens know only the protocols. Nothing asks which source it is.

## Steps

1. Make `Mia/Weather/Providers/YourSource.swift` with a `nonisolated struct` that conforms to `WeatherProvider`, and to `WeatherPlaces` if the user must pick a place.
2. In the same file add `nonisolated extension WeatherSource { static let yourSource = WeatherSource(id:title:credit:makePlaces:makeProvider:) }`. The `id` is saved on the phone, so never change it. `makePlaces` is `nil` when there is nothing to pick.
3. Add `.yourSource` to `WeatherSource.all` in `WeatherSource.swift`.
4. In `MiaTests/WeatherTests.swift` add sample answers of the server to `WeatherContractTests.answer`, and a place to `places` if needed. The contract tests then check the new source by themselves.
5. Run `./test.sh`, then look at Settings, Weather.

## Rules

- Units: Celsius, millimetres, kilometres per hour. Convert inside the source. Leave out what the source does not know.
- `days` are in order of time, today first.
- Errors: `.unreachable` when the server does not answer, `.unreadable` when the answer makes no sense, `.notConnected` when something else has to be set up first.
- Give every period, and `now` if the source has it, its `sky` (`WeatherSky`). The main screen draws it as an emoji next to the temperature. For a state that does not fit leave it empty: the words of the source are shown instead.
- Give every `WeatherPlace` its `coordinate` when the source knows it. Then the app finds the nearest place by itself, up to 300 km away. Without coordinates the user picks one.
- Use only `context.session` for requests, and `context.file` for files of an FTP server: `URLSession` must not load those, see `Mia/Core/FTP.swift`. Neither keeps anything on disk. `WeatherService` keeps the last report.
- Throw `WeatherError.unreachable` when the server does not answer. The last forecast is used then.
- Send the server as little as possible: a place, never the name of the user, the home or the devices.
- A source with an access key keeps the key in the Keychain and asks for it in Settings. Never write a key into the code.
- Read the conditions of the source and name its owner in `credit`.

`BureauOfMeteorology.swift` shows a source with places, `HomeAssistantWeather.swift` one without.

## Bureau of Meteorology

Files come from the bureau's [anonymous FTP service](https://www.bom.gov.au/catalogue/anon-ftp.shtml): one forecast and one file with measurements per state. The bureau allows personal use. Passing the data on or using it commercially needs an agreement with them.

- Checked on 27.12.2026: 630 places, the list takes about 7 s, a report about 2 s on Wi-Fi.
- The coordinates of the places are in the table `anon/home/adfd/spatial/IDM00013.dbf` (0.8 MB), by the same ids. All 630 places are in it.
- There is no hourly forecast in these files.
- The current conditions come from a station in the same forecast district, and the report names it.
