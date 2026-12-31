# Mia - voice home assistant for iPhone: implementation plan

Status: approved on 27.12.2026. Stages 1-6 are built. What was checked and measured is in `STATUS.md`.

## 1. What it is

A full-screen voice app on a charging iPhone. You say «Эй, Мия», it answers aloud in Russian or English with the Pokka voice `ru-f`, controls the home through Home Assistant or Apple Home, and passes harder questions to a stronger model. Personal use only.

- Trigger: «Эй, Мия» or "Hey Mia", fixed in the code (`wake-word.md`). A short soft sound says that it was heard; the command may follow at once, without waiting. After an answer it keeps listening for 8 seconds, so a follow-up needs no trigger.
- Answers: one or two spoken sentences.
- App UI in English and Russian, by the language of the device. Only the words Mia says on the voice screen (hint, state, problems with hearing) are in the conversation language. Conversation language is a setting: Russian (default) or English.

## 2. How a request flows

```mermaid
flowchart LR
    A[Microphone] --> B[DictationTranscriber, on device]
    B --> C{Эй, Мия?}
    C -->|No| D[Text dropped]
    C -->|Yes| W[GigaAM writes the phrase, on device]
    W --> S{Understood on the phone?}
    S -->|Home, tasks, timers, reminders| F[Tools]
    S -->|Something to look up| E[Fast model]
    S -->|Everything else| G[Expert model]
    E <--> F
    G <--> F
    E -->|Hard question| G
    F --> H[Pokka ru-f, on device]
    E --> H
    G --> H
```

The phone decides first. A plain command such as "turn the fan off" is found by its words (`HomeCommand`). Apple's model on the phone sorts the rest (`AppleSorter`), and `LocalRequest` checks every word of it, so home, tasks, timers and simple reminders need no model of the network. A lookup goes to the fast model, which calls the tools itself and hands a hard question over with `ask_expert`. Everything else goes straight to the expert. Without Apple Intelligence the fast model gets what the words alone do not settle. While a model of the network thinks, Mia says a short filler phrase.

## 3. Models (through the ChatGPT plan)

| Role | Default | Why |
|---|---|---|
| Fast | GPT-6 Luna, low effort | "Fast and affordable model for easier tasks" in the model catalog |
| Expert | GPT-6.3 Astra, Light (`low`) | The owner's choice |

Both are changeable in Settings. The list comes from `GET /v1/models` for the signed-in account. Seen in the Codex catalog; the app route may show a different list. Checked with one Russian home phrase: all four tested models (5.6 Luna, 6 Luna, 6 Sol, 6.3 Astra) routed it correctly. The real speed on the phone is in `STATUS.md`.

**Sign in with ChatGPT** ([docs](https://developers.openai.com/siwc/token-sharing-open-source)):

- OAuth with PKCE in the system browser sheet, callback to a small listener on `127.0.0.1` inside the app. No server and no secret.
- Requests go straight to `POST https://api.openai.com/v1/responses` with `store: false` and `stream: true`. The app sends the needed history itself.
- Access token lives 1 hour, refresh token 30 days and renews on use. Tokens are kept in the Keychain.
- Own function tools work when grouped in a namespace. Hosted MCP, audio input and transcription do not, so MCP and speech live in the app.
- The route is for open-source and locally hosted apps. A paid or hosted product needs OpenAI's approval.

## 4. Screens

0. **Permissions** (first launch, before the sign-in): microphone, local network, location, alarms, notifications, one system question per tap on Continue. Nothing is required. A refused one shows a way to the Settings app. The screen comes back until it is left with Continue, and when a permission was never asked for.
1. **Setup** (first launch), one step per page, each with a live check:
   1. Conversation language, the fast and the expert model.
   2. Voice: download and sample, and the download of the speech recognition.
   3. Home Assistant: address and access token, then "Connected, N tools".
   4. Weather: source and place. Then straight to the voice screen, there is no separate sound check.
2. **Voice**: date, one line of weather and a round dial with the time. The dial shows four states: a dot goes round (waiting), blue marks follow the voice (listening), a blue line runs (thinking), dark marks follow the answer (speaking). Small live captions, can be hidden; the words of the user come out of a mist one by one, and so do Mia's, each as she says it. Tap to interrupt. Below: typed chat, to-do list, microphone, reminders, settings. The two lists can be read and changed by hand. She does not listen while the chat, a list or the settings are open on the screen. The screen goes dark after 90 s of waiting.

   The look is soft light and shadow on one grey surface, light from sunrise to sunset and dark at night, or as the phone is set when that is switched off. The place of the weather is kept free, so nothing moves when the report fades in. Running timers are shown under the words, above the buttons; that place is always kept free too, so the dial never moves. All timers end on a whole second and change together with the dot. While a bell rings, the same place says how to stop it. A pomodoro stands there first, and its eight parts are drawn on the raised edge of the dial: dark for what is done, blue for the running one.

   One layout serves every screen: iPhone, both screens of an iPhone Duo, also half folded, and iPad in any window, upright or on its side. `TalkPlan` decides by the room alone: one column; the dial beside the words; or, when it is low, with the buttons standing at the side. On the outer screen of a Duo the buttons use the strip beside the camera, and nothing lies on the fold. Colours, fonts and components are two local packages: `Packages/README.md`.
   **In the background** she goes on listening, with other apps open or the screen locked, until she is muted or the app is closed. A Live Activity shows the state and the next timer; answers and lasting problems also come as notifications. A phone call takes the microphone, afterwards she starts again.
3. **Settings**: conversation language, the assistant (character, memory, sliders), voice and speech recognition, home, weather, Claude, captions, theme by daylight, both models with their effort, web search, log of recent requests with timings, account. There is no setting for the trigger phrase, for single tools or for more MCP servers.

"Like Claude Duet or ChatGPT voice" is taken as layout and feel.

### Conversation language

One switch changes everything that depends on the language (`ConversationLanguage`). A third one needs its own words in `Trigger`, `TriggerTraining` and the lists of words that requests are read with.

| Part | Russian | English |
|---|---|---|
| What finds the trigger | DictationTranscriber `ru_RU` | DictationTranscriber `en_US` |
| What is said after it | GigaAM v4, both languages at once | the same |
| Trigger | «Эй, Мия» | "Hey Mia" |
| Voice | Pokka `ru-f` | The same voice, Pokka `ru-f` |
| Answers, filler phrases, confirmations | Russian | English |

One voice speaks both languages, so Mia sounds like the same person after a switch. Latin names inside Russian speech («Включаю Apple TV») are read as they are, no Cyrillic rewriting needed.

Home Assistant device names stay as they are: the model matches them in either language.

### Voice: Pokka

Chosen on 27.12.2026 after comparing recorded samples. [Pokka 1.0](https://huggingface.co/bgub/pokka), Apache-2.0, 25 languages, built-in voices only (its voice cloning is not used).

| Fact | Value | Source |
|---|---|---|
| Size | 497 MB, or Mini 162 MB (also has Russian, not listened to yet) | Model page |
| Delay before sound | 0.04 s on the Mac | Measured |
| Numbers, dates, units, stress | Prepared by its own Rust code, no Python needed on the phone | Source code |
| iPhone | No official build. A developer reports using it in an iPhone translator | [Issue 5](https://github.com/bgub/pokka/issues/5) |
| Emotion control | None, natural reading only | Model page |

**Known defect: extra speech after very short phrases.** Measured on the Mac with `ru-f`: 8 of 280 runs were far too long, all of them on short Russian phrases («Ага, сделала.» 4 of 20). Two full Russian sentences and two short English phrases: 0 of 80. Protection, in this order:

1. A reply under about 30 characters is generated completely before it plays. If it is longer than its text allows, or has speech after a long pause, it is generated again with another seed.
2. After three failed tries the sound is cut at the long pause.
3. Longer replies are streamed at once and stopped at a length limit.
4. Fixed phrases («Готово», «Секунду») are generated once, checked and kept as sound files.

Times and prices are read stiffly («восемнадцать часов сорок пять минут»), so the model is told to write them in spoken form.

### Voice models are downloaded, never bundled

- After the trigger GigaAM v4 (Core ML, 483 MB, downloaded on the Voices page) writes the phrase about twice a second: the live words, the end of the phrase and the final text all come from it. Without the download the recognition of the phone does it, in the chosen language only. Mia answers in the language of the question.
- The app ships without any voice model. Settings has a Voices page: each voice shows its languages, size and licence, with Download, Play sample, Use and Delete.
- Downloads go over Wi-Fi by default, resume after a break, and are checked by SHA-256 against a list in the app.
- Files live in Application Support and are excluded from iCloud backup. Deleting a voice removes all its files. The page shows the space used.
- Until a voice is downloaded, Mia speaks with the Apple system voice.

## 5. Extensibility

Every ability is a tool with one contract:

```swift
protocol MiaTool: Sendable {
  var name: String { get }
  var summary: String { get }        // tells the model when to use it
  var parameters: JSONValue { get }
  func risk(of input: JSONValue) -> ToolRisk   // .read, .act, .confirm
  func run(_ input: JSONValue) async throws -> String
}
```

The rest of the contract has defaults: what the app says itself after a success, what it asks before a call that needs a yes, and whether the result must stay on the device (`Mia/Tools/Tool.swift`).

| Source | Examples | To add a new one |
|---|---|---|
| MCP servers | Home Assistant now, any other later | A second server needs a small change, only Home Assistant has a page |
| Home | Home Assistant or Apple Home, one at a time | A type that fits `HomeProvider` and one line in `AppModel` |
| Built-in tools | Weather, memory, the expert, prices, timers, pomodoro, reminders, tasks | One Swift file plus a test |
| Weather sources | Bureau of Meteorology (default), Home Assistant | One Swift file and one line in the list: `weather-providers.md` |
| Web search of the model's maker | News, general facts | Switch in Settings, if the plan allows it |

**One request per command.** The model gives the word to say («Открываю») together with the call, as the argument `confirmation`, which Home Assistant never sees. Timers, reminders and tasks work the same way with a short sentence. The app says it once Home Assistant reports a full success. The model is asked again only when something failed or the message also has a question.

`.confirm` tools ask aloud first: opening doors, gates and locks, switching things without naming them, and deleting the whole to-do list. The garage opens at once, by the wish of the owner.

## 6. Parts

| Module | Job |
|---|---|
| `Ear` | DictationTranscriber, trigger, GigaAM, end of phrase |
| `Brain` | Sorting on the phone, clients for OpenAI and Claude, model choice, tool loop, history |
| `Tools` | Registry, MCP client, built-in tools |
| `Voice` | Pokka through a small Rust library, length check for short phrases, sentence queue, Apple voice until the download is done |
| `Account` | Sign-in, refresh, Keychain |
| `Talk` | The conversation from the trigger to the answer, joining the parts |

The full list of folders is in `AGENTS.md`.

- Swift 6, SwiftUI, XcodeGen.
- One outside part: `pokka-core` (Rust, Apache-2.0), built from a pinned commit into an XCFramework. The MCP client is our own small file, `MCPClient.swift`.
- What Siri and Alexa do with their intents is used where a model is weak: a [required value](https://developer.apple.com/documentation/appintents/adding-parameters-to-an-app-intent) that is missing is [asked for](https://developer.amazon.com/en-US/docs/alexa/custom-skills/define-the-dialog-to-collect-and-confirm-required-information.html) and never made up, tools check the values themselves, and the answer names what was written down. There is no fixed list of phrases for everything: the model still chooses the tool.
- Three sliders in Settings, Assistant set sarcasm, warmth and the length of answers. The models have no setting for this, so every step is a line with an example at the end of the instructions (`Manner`). The middle adds nothing.
- The assistant is three plain text files, editable in Settings: `soul.md` (behaviour), `identity.md` (who she is and who the owner is) and `memory.md` (facts).

## 7. Stages

Each stage ends with a build on the iPhone. Riskiest parts first.

| # | Stage | Done when |
|---|---|---|
| 1 | Project, sign-in, typed chat | A typed question is answered by both models through the plan; answer times logged |
| 2 | Voice Pokka and its download page | The voice downloads from Settings, survives a restart and can be deleted; typed Russian and English text is spoken on the phone; 200 short phrases play with no extra speech; full and Mini compared by ear and by speed |
| 3 | Ear | «Эй, Мия» plus a phrase becomes text from across the room; false triggers counted with the TV on |
| 4 | Home Assistant | «Включи свет на кухне», «Закрой гараж», «Что с прачечной?» work by voice |
| 5 | Voice screen, setup, English | Full setup from a clean install, all four states, interruption by tap; switching to English changes recognition, trigger, voice and answers |
| 6 | Weather, memory, character | «Какая завтра погода?» works; a remembered fact survives a restart |
| 7 | 24-hour run | No crash, no lost microphone, heat and battery logged |

Later: interrupting by voice (next, see `IDEAS.md`), more MCP servers.

## 8. Risks

| Risk | Check | Fallback |
|---|---|---|
| OpenAI documents sign-in for laptops and servers, not iPhone | First thing in stage 1 | Sign in on the Mac and transfer the session, or an API key |
| Plan limits: a Plus plan shares one five-hour limit across apps, Pro has none | Usage page after a day of use | Smaller expert use; weekly cap per app in ChatGPT settings |
| Pokka's graphics-chip (Metal) code is switched on only for macOS in its source | Start of stage 2: enable it for iOS and measure | Its processor-only mode, or Mini, which is 3-4 times faster by the author's numbers |
| 497 MB model may use too much memory next to recognition | Stage 2, memory logged | Mini, 162 MB |
| Extra speech after short phrases | Stage 2, 200-phrase test | Protection above; a newer Pokka version |
| Pokka does not work well enough on the phone | End of stage 2 | Silero xenia for Russian plus another voice for English |
| Always-on recognition may stall or heat the phone, or miss «Эй, Мия» | Stages 3 and 7 | Restart recognition on silence; run it only after sound is detected; train a small trigger model of our own |
| Mia hears herself | Stage 3 | Recognition paused while she speaks (first version does this) |
| TV or guests trigger actions | Stage 3 | `.confirm` tools, log of actions |

## 9. Privacy

Below, OpenAI stands for the maker of the chosen model. When a Claude model has a role, Anthropic gets the same for that role, plus the list of models is asked for with the key. The key lives in the Keychain.

With Apple Home nothing about the home is sent: no names, rooms, states or results, also not in the history of the conversation. Only the words of the user are.

The to-do list, timers and reminders are stored only on the phone. Tasks go to OpenAI when they are asked about or changed by voice, the texts of running timers and coming reminders with every request. Answers may be shown as notifications while the app is not open, also on the locked screen if the phone allows it. Binance and Yahoo see which price is asked for.

Speech is recognised on the phone. OpenAI receives the text said after the trigger, the names of the devices of Home Assistant with every request, their states only when they are looked up, `soul.md`, `identity.md` and `memory.md`. Text without the trigger is never stored or sent. Debug builds keep the latest dialogs and a detailed log of what was heard after the trigger in files on the phone; `./device.sh` makes such a build. Tokens never enter the repository or logs.

The last coordinates are kept on the phone and used to find the nearest place of the weather source and the name of the suburb. Apple's maps get them, rounded to about a hundred metres, to find that name. The bureau is asked for whole states and does not learn the place. The provider of the model gets the name of the suburb with every request while "Use my location" is on, never the coordinates.

The Russian Pokka voice comes from Google's FLEURS-R recordings (CC-BY-4.0), so the app's About page credits it.

## 10. Needed from the owner

1. During stage 1: sign in to ChatGPT on the phone.
2. During stage 4: a Home Assistant access token, typed on the phone or put into `.env` for a debug build. A separate token can be withdrawn without breaking anything else.
