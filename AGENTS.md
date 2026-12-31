# AGENTS.md

## What this is

Mia is a personal voice assistant for one person's iPhone, iPhone Duo or iPad (iOS 26 or later, Swift, SwiftUI). The device stands on a charger with the app open. You say «Эй, Мия», it answers aloud in Russian or English, controls the home through Home Assistant and passes harder questions to a stronger model. It is not meant for the App Store.

## Documents

| File | What is in it |
|---|---|
| `README.md` | Setup for a new computer, including `.env` |
| `docs/STATUS.md` | **Read first.** What is done, what was measured, the next steps, phones and signing |
| `docs/PLAN.md` | The specification: requirements, architecture, stages with their "done when", risks, privacy |
| `docs/wake-word.md` | How to change «Эй, Мия» |
| `docs/weather-providers.md` | How to add a weather source |
| `docs/IDEAS.md` | Looked into for later: Apple Weather, full-duplex speech models |
| `Packages/README.md` | How the look is organised |
| `docs/chatgpt-plan-access.md` | How to allow Mia to use a ChatGPT plan in the OpenAI admin console |

Update them together with the code they describe.

## Main decisions

- **Models:** through the owner's ChatGPT plan (Sign in with ChatGPT, Responses API). Fast is GPT-6 Luna, Expert is GPT-6.3 Astra, both with light thinking by default. Claude is the second provider, with the owner's own API key: its models stand in the same two menus, `ModelRouter` sends each question to the right company. The sign-in to ChatGPT stays necessary.
- **Hearing:** Apple's recognition listens for the trigger, GigaAM v4 (Core ML, downloaded) writes what comes after it, in Russian and English at once.
- **On the phone first:** `HomeCommand` and `LocalBrain` do what is understood in full without the network. `LocalRequest` checks every word, because Apple's model alone is not to be trusted. In doubt a model of the network gets the request.
- **Voice:** Pokka 1.0, built-in voice `ru-f` for both languages, runs on the phone. No voice cloning.
- **Home:** systems behind the protocol `HomeProvider`, exactly one is in use (`HomeService`, Settings, Home). Home Assistant through its MCP server, with our own small client, or Apple Home through HomeKit.
- **Apple Home stays on the device:** the model gets only what the user said and calls `apple_home`. `AppleMatcher` finds the device, `LocalChooser` asks Apple's model on the phone when several fit, the app says the result itself. Neither names nor states nor results are ever sent (`staysOnDevice`, `ChatMessage.shared`), `AppleHomePrivacyTests` watches over it.
- **Prices:** without a key, sources behind the protocol `QuoteSource`: Binance for coins, then Yahoo Finance, which is unofficial and may stop working.
- **Timers and reminders:** `AlertStore` keeps them in SwiftData. Mia rings herself while she listens. Otherwise a timer is an alarm of the phone (AlarmKit) and a reminder a notification; a tap on it opens the app. A reminder can repeat (`Repeat`), also on the last day of a month; seven more times are planned with the phone, for when the app is not running.
- **To-do list:** `TodoList`, SwiftData, only on this device. No account, no sync. In the order of the owner's own plan: for the future, tomorrow, today, done with the latest first. Nothing that is done is removed.
- **Sound:** one engine for the microphone and for everything Mia plays (`SoundEngine`), in the mode of a call. A second engine would be turned down by the phone, see `docs/STATUS.md`.
- **Background:** the open microphone keeps the app alive (`UIBackgroundModes: audio`). `Presence` then shows a Live Activity with the state and sends the answers as notifications. The voice always runs on the processor, the graphics chip is not allowed there.
- **Theme:** light from sunrise to sunset, worked out on the phone from its place. A setting, on by default.
- **Weather:** sources behind the protocol `WeatherProvider`. The Bureau of Meteorology is the default.
- **Character:** `soul.md`, `identity.md` and `memory.md`, edited in Settings, Assistant. Unchanged files come from the app. The sliders for sarcasm, warmth and length (`Manner`) add a line to the instructions unless they are in the middle.
- **Languages:** the app comes in English and Russian and follows the language of the device. What Mia says, and the state and the hint on the voice screen, follow the conversation language instead, which is a setting (Russian or English).

## Where things are

| Folder | Role |
|---|---|
| `Mia/Alerts` | Timers and reminders: store, tools, alarms and notifications of the phone, the bell |
| `Mia/Pomodoro` | The pomodoro: plan of the parts, store, commands understood by their words, what Mia says, tool |
| `Mia/Quotes` | Prices of coins, shares and currencies |
| `Mia/Lists` | The database, the to-do list and its tools, the stored timers and reminders |
| `Mia/Sound` | The sound engine and the player |
| `MiaActivity`, `Shared` | The Live Activity, and what the app and it have in common |
| `Mia/Account` | Sign-in, tokens, Keychain |
| `Mia/Brain` | Models, requests, streaming, conversation, instructions; sorting requests on the phone |
| `Mia/Permissions` | What the app asks the phone for, and the rules of the first screen |
| `Mia/Location` | Where the phone is, with the last coordinates; whether the sun is up |
| `Mia/Home` | The systems that run the home: Home Assistant, Apple Home |
| `Mia/Core` | Settings, the log of answer times, network sessions, limits for every wait |
| `Mia/Ear` | Recognition, the trigger and the training of the recognizer for it, the end of a phrase |
| `Mia/Talk` | The voice conversation from trigger to answer, and the log of long runs |
| `Mia/Tools` | The protocol of all tools, the MCP client, memory, expert, words said after a call; the rule about what needs a yes |
| `Mia/Voice` | Speaking, the voices and their download |
| `Mia/Weather` | Weather sources and the weather tool |
| `Mia/Features` | Screens, made from `MiaUI` components. `Talk/TalkLayout.swift` places the voice screen on any screen size |
| `Packages/MiaTheme`, `Packages/MiaUI` | Colours, fonts, distances; components |
| `Mia/Resources` | Strings and the starting texts `soul.md` and `identity.md`. They call the owner "user"; the real name is written once, in `identity.md` on the phone |
| `Voice` | Rust library around Pokka with a C interface. `pokka-ios.patch` turns on the graphics chip on iOS |

## Rules

1. Swift 6 with main actor isolation by default, `@Observable`, no MVVM, no force unwraps, 2-space indent, lines under 120 characters. Views are small structs with a `#Preview`. No outside packages without asking.
2. No text for the user in the code. It is in the string catalog `Localizable.xcstrings`, in English and Russian, and is reached through the enum `Strings`, one inner enum for every part of the app. `Strings.Speech(language)` is for what follows the conversation language. A new text goes into the catalog, with both languages, and into `Strings.swift`; `tools/lint_strings.py`, run by `./test.sh`, compares them and looks for text in the code. Words to recognize and instructions for the models are not such text and stay in the code.
   Screens use only names from `MiaTheme` and components from `MiaUI`, no raw colours.
3. Voice models are never bundled. They are downloaded from Settings.
4. Tokens live only in the Keychain. Never log tokens, sign-in addresses, coordinates or what was said. `RequestLog` keeps timings only.
5. Questions go only to `https://api.openai.com/v1`, with `store: false` and `stream: true`, or to `https://api.anthropic.com/v1` when a Claude model is chosen. The allowed fields are checked by `requestHasExactlyTheAllowedFields` and `hasTheFieldsOfTheMessagesAPI`. For Claude the instructions, the tools and its thoughts must stay the same from the first request of an answer to the last (`Conversation.Frame`).
6. `project.yml` is the source of the Xcode project. Run `./generate.sh` after adding files: it fills in the values from `.env`.
7. Commit messages are one very short phrase about the change. No co-author or session lines.

## Public repository

This repository is public. Personal details stay in files that git ignores:

| File | What is in it |
|---|---|
| `LOCAL.md` | Notes for this computer: how to work with the owner, phones, home devices. **Read it if it exists** |
| `.env` | Signing team, bundle id, the test phone's id, address and token of Home Assistant. `.env.example` describes it |
| `Personal/` | The owner's own `soul.md`, `identity.md` and `memory.md`. `./persona.sh push` sends them to the phone |
| `.private-words` | Patterns that must never be committed, one per line |

Never put names, e-mail addresses, device ids, home addresses, Home Assistant entity names, tokens or keys into a tracked file or a commit message. Commit only with `./commit.sh "message"`: it stops when it finds something of the kind.

## Checks

- `./test.sh` runs every test on the simulator. Every bug gets a failing test first.
- `cargo test --release --lib` in `Voice` tests the voice library (Rust is in `~/.cargo/bin`, set `CARGO_TARGET_DIR=../build/voice`).
- `Voice/build.sh` rebuilds the voice library, `./device.sh` puts the app on the phone.
- Debug builds take `-sample permissions|refused|signin|setup|talk|hearing|dials|chat|settings|assistant|soul|voices|home|apple|weather|claude|tasks|reminders|timers|pomodoro` for screenshots without an account, and `-lab ...` for measurements on the phone, see `docs/STATUS.md`.
