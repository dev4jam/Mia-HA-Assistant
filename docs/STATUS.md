# Status

Read this first when you continue the work. Update it at the end of every session. The specification is `PLAN.md`.

Last update: 27.12.2026.

## Where we are

| Stage | State |
|---|---|
| 1. Project, sign-in, typed chat | Done, checked on an iPhone |
| 2. Voice Pokka and its download page | Done and measured on the phone. Nobody has listened to the 200 phrases or compared Full and Mini by ear |
| 3. Ear | Built. «Эй, Мия» works with the real microphone. Not checked from across the room or with a TV |
| 4. Home Assistant | Built. The phone reaches it: 23 tools, 76 devices. Commands are confirmed with one word, 1.8-2.9 s after the text of the command, measured with made-up results. The owner checked it by voice at home on 27.12.2026 |
| 5. Voice screen, setup, English | Built, with the new look. Setup was walked through on the phone |
| 6. Weather, memory, character | Built. Weather, remembering and forgetting were checked on the phone. The nearest place by location was checked on the simulator |
| Permissions screen | Built. The local network check was measured on the phone, the refusal only by tests |
| Prices, timers, reminders, tasks | Built. Prices, timers and the choice of the right tool were checked on the phone with typed questions. Not checked: the bell aloud, the alarm of the phone, Apple's Reminders, a real list on GitHub |
| Theme by daylight | Built, checked on the simulator |
| 7. 24-hour run | The log is ready, the run has not started |

## What is left to check by hand

1. English: recognition, "Hey Mia", answers, one-word confirmations.
2. «Эй, Мия» from across the room (5 m, normal voice), then with the TV on. Count false triggers.
3. Opening and closing the garage by voice.
4. Full and Mini by ear. The character of the answers.
5. Web search, which is off by default.
6. 24 hours on the charger, then read `Documents/run-log.csv`: time, event, battery, charging, heat, memory, failures, renewals. A "start" without a "stop" before it means that the app was closed by force or crashed.

## Measured on the phone (iPhone 16 Pro Max)

| What | Result |
|---|---|
| Voice Full | loads in 2.0 s, 583 MB of memory, first sound after 0.10 s in long and 0.20-0.24 s in short phrases |
| Voice Mini | loads in 0.18 s, 298 MB, first sound after 0.03-0.07 s |
| Download of Full | 95 s |
| 200 short phrases, Full | 181 results read, 5 repeats, no extra speech |
| 200 short phrases, Mini | 101 results read, no repeats |
| Fast model | first words 1.1-1.3 s, whole answer 1.4-1.8 s |
| Fast model with a tool | first words 2.8-4.0 s |
| Handover to the expert | 3.6 s and 4.6 s, two tries |
| Bureau of Meteorology | 630 places in 7.1 s, a report in 1.9 s |

Quiet speech, generated voice with echo and noise, six commands per level:

| Level | Trigger found before | With the trained recognizer |
|---|---|---|
| 0.008 | 3 of 6 | 5 of 6 |
| 0.005 | 3 of 6 | 4 of 6 |
| 0.003 | 0 of 6 | 1 of 6 |

None of 12 other phrases at two levels was taken for a call. The gain of the microphone cannot be set on this phone, and amplifying the sound changed nothing: the commands themselves are understood, only the trigger gets lost.

Trigger: «Эй, Мия» was often heard as «Эмия», which is accepted now. «И мия» stays a miss on purpose.

## Facts worth knowing

- Sign-in on an iPhone is not described in OpenAI's docs, but it works: a system browser sheet and a listener on `127.0.0.1` inside the app. The workspace needed two admin settings: `chatgpt-plan-access.md`.
- Function tools must be inside a namespace. Tool calls arrive in `response.output_item.done`.
- `Voice/src/guard.rs` protects from extra speech: a phrase with up to 14 vowels is generated whole, its length is compared with what the text needs, and it is generated again up to 4 times.
- The dial redraws once a second while waiting, to keep the phone cool. After 90 s without a word the screen goes dark until a word or a tap.
- iOS does not tell the state of the local network permission. `LocalNetworkCheck` announces a Bonjour service of its own and looks for it, about 1.2 s on the phone. Its type is also in `NSBonjourServices`.
- Nothing may ask for a permission before the permissions screen: a connection to the home alone makes the phone ask.
- The speech files of a language load when Mia listens for the first time. On a phone that never had them the screen already says "Ready" meanwhile.
- A SwiftUI `Group` without content never starts its `.task`. Use a stack.
- The recognizer is trained for the trigger on the phone (`TriggerTraining`, about 1 s per language), and its other readings are searched too.
- Two recognizers at once stop each other.
- `preferredColorScheme` cannot go back to the theme of the phone in an open sheet, so the theme is set on the window.
- The app icon is empty. The sign-in button is text only, no official logo file was found.
- Copies of OpenAI's sign-in docs are in `build/openai-docs`. `build` is ignored by git and must never go into the app.

## Phone

- `./device.sh` builds, installs and starts the app. The phone must be unlocked. With `MIA_HOME_URL` and `MIA_HOME_TOKEN` in `.env` it also connects the home and keeps trying until it works.
- `./device.sh -lab brain` asks the questions of `Documents/questions.txt`. Other measurements: `voice`, `ear`, `weather`, `nearest`, `permissions`, `far` (the trigger in quiet speech), `abilities` (questions from `Documents/abilities.txt`: prices are real, nothing else is changed), `commands` (home commands from `Documents/commands.txt`, nothing is switched), `home`, `download`. Results are in `Documents/lab-*.json`, `xcrun devicectl device copy from --domain-type appDataContainer` brings them.
- `-lab network` tries the addresses in `LAB_HOSTS` and shows the networks of the phone. Use it when the home does not connect.
- `-lab home` reads the address and the token from `LAB_HOME` and `LAB_TOKEN` and changes nothing.
- Deleting the app from the phone loses its settings and may mean a new sign-in.
