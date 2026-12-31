# Status

Read this first when you continue the work. Update it at the end of every session. The specification is `PLAN.md`.

Last update: 31.12.2026.

## Where we are

| Stage | State |
|---|---|
| 1. Project, sign-in, typed chat | Done, checked on an iPhone |
| 2. Voice Pokka and its download page | Done and measured on the phone. Nobody has listened to the 200 phrases or compared Full and Mini by ear |
| 3. Ear | Built. «Эй, Мия» works with the real microphone. Not checked from across the room or with a TV |
| 4. Home Assistant | Built. The phone reaches it: 23 tools, 76 devices. Commands are confirmed with one word, 1.8-2.9 s after the text of the command, measured with made-up results. The owner checked it by voice at home on 27.12.2026 |
| 5. Voice screen, setup, English | Built, with the new look. Setup was walked through on the phone |
| 6. Weather, memory, character | Built. Weather, remembering and forgetting were checked on the phone. The weather comes from the nearest place of the source and is shown under the name of the real suburb, checked on the phone |
| Permissions screen | Built. The local network check was measured on the phone, the refusal only by tests |
| Prices, timers, reminders, to-do list | Built. Tasks and reminders are local (SwiftData) since the evening of 27.12.2026; the list on GitHub and Apple's Reminders are gone. Typed questions on the phone chose the right tools. Not checked: the bell aloud, the alarm of the phone, a tap on a reminder on the phone. A swipe to the left on a task shows two actions at the right edge (iOS 27): done or back to today, and delete without a question. What is opened again always goes to today. |
| Pomodoro | Built on 31.12.2026 (`Mia/Pomodoro`): 25 and 5 minutes four times, the last break is 15. It goes on by itself, two bells going up mean work, two going down a break, then a short phrase. The edge of the dial shows the parts, the pill below the time left; a tap offers pause, next part and stop. The commands are found by their words (`PomodoroCommand`), without any model; other phrases go to a model with the tool `pomodoro`. The recognition was tried on the Mac with made-up speech: it writes «помодора», «помадора», "poma doro", all are accepted. Screens looked at on the simulator. Not checked on the phone: the voice, the bells by ear, the alarm of the phone at a change while Mia does not listen. Other lengths and statistics are not built |
| Examples in Settings | Built on 31.12.2026: Settings, Assistant, at the bottom. One phrase per ability, marked "On device" or "Cloud". `AbilityTests` checks every mark with the code that does the work, so change both together |
| Repeated reminders | Built on the evening of 27.12.2026. Typed questions on the phone set the 13th, the last day of the month, every second Wednesday and weekdays right |
| Claude | Built, never run with a real key: tested with a made-up server, and the answer to a wrong key was seen. The owner makes the key |
| Apple Home | Built, never run with real accessories. The way from the question to the device was tried on the phone with a made-up home (`-lab apple`). The owner has to choose it and allow the access |
| Background | Built, measured on the phone with Settings in front. Not checked: hours in the background, a real phone call, the locked screen |
| Theme by daylight | Built, checked on the simulator |
| iPad and iPhone Duo | Built, checked on the simulator only: every screen, both directions, half folded |
| Sound | One engine for microphone and voice, in the mode of a loudspeaker call. The owner compared seven ways by ear and chose this one. The other microphone setups and the microphone test are gone. To be tried by voice from across the room |
| English and Russian UI | Built, the screens were looked at in Russian on the simulator |
| Requests without the part that matters | "Create a task for today" with a pause was cut off, and the model made up a task. Since 28.12.2026 (`OpenRequest`): Mia waits 2.5 s instead of 1.1 s for the rest, asks for what is missing at once and without a model, refuses made-up texts, says the task that was written down, and changes it when it is corrected. Checked with typed questions on the phone, not yet by voice |
| Recognition of commands | Apple's recognition on the phone writes «удали все» as «удалили все» (2 of 10 phrases of the app's own voice), and tasks were ticked off instead of deleted. Such starts are put right now (`Misheard`). Tasks are deleted and ticked off several at once or by day, and the answer names them. GigaAM v4 (Russian and English, MIT, 483 MB for Core ML) is in use for everything said after the trigger, see below |
| Home commands without a model | Since 28.12.2026 "turn the fan off" and the like go straight from the phone to Home Assistant (`HomeCommand`): on, off, open and close, when the words name exactly one device. Everything else goes to the model, and so does what needs a "yes" |
| Requests sorted on the phone | Since 28.12.2026 Apple's model on the phone reads every request that is not a plain home command (`AppleSorter`), and `LocalRequest` checks it against the words that were said: a word left over, a time with two meanings or a device that is not known, and nothing is done. Home, tasks, timers and simple reminders are done without the network. A lookup goes to the fast model, everything else straight to the expert |
| Deleting the whole to-do list | Needs a yes since 28.12.2026: the app itself says how many tasks there are and asks. Only an answer that is nothing but a yes counts. All tasks of one day still go at once |
| While a model thinks | A spoken request that goes to the network is answered at once with one of 20 short phrases per language (`Fillers`), none of the last five again |
| Mia's words on the screen | Since 29.12.2026 they appear one by one with her voice, like the words of the user (`SaidWords`). The voice does not say where a word begins, so the length of a sentence is shared out among its words: against 17 recordings of her voice in English a word came 0.2 s early on average, 0.6 s at most, before a pause. Looked at in the simulator without sound, not yet judged on the phone |
| Crash in a conversation | On 31.12.2026 the app crashed after a few phrases, at the first word of an answer. At the end of a listening its sound ends too, and now and then that counted as a lost microphone (`Ear.run`), so the engine was closed while Mia already said one of the short phrases. The next sentence took the meter of the loudness off a mixer whose engine was gone (`AudioPlayer.forget`), and AVFAudio ends the app for that. Now only sound that is really lost closes the engine, and the player asks a node for its engine first. `SoundTests` repeats both without a loudspeaker. Not yet tried by voice on the phone |
| "Okay", "yes", "well done" | Without a question before they ask for nothing: she says and does nothing and goes on listening (`Goodbye.isReceipt`) |
| Language | The models are told to think in English and to answer in the language most words of the request are in (`ConversationLanguage.of`) |
| OpenAI says nothing | On 28.12.2026 a command failed after 25 s: two requests in a row got no answer and no error. Now a second and a third request go out after 4 s each while the earlier ones may still answer, it ends after 16 s, and the connections are opened as soon as the trigger is heard |
| The network of the app got stuck | On 28 and 29.12.2026 no request of the app opened a connection for hours, to any address, while other programs on the phone had a network; only a new start cured it. Replacing the session (`WebSession`) did not help. In the detailed log every one of these stops began at the second or third load of the weather files over FTP in one run of the app, 20 to 30 minutes after the one before. `URLSession` keeps the FTP connection open, and on the Mac the next file never came when the server had silently dropped it; there other requests went on, so why everything stops on the phone is not proven. Now `FTP.swift` loads these files itself and closes the connection each time. On 29.12.2026 the phone ran for 45 minutes without a stop: four loads of the weather, 15 minutes apart, and a new token half an hour after the start. A check over several hours is still open. If it comes back, look for `[web]` and `[weather]` in the detailed log |
| No answer to a question about rain | On 29.12.2026 she waited 20 s for the weather and 16 s for the model, then said that the details were on the screen, where nothing was. Now the main screen loads the weather every 15 minutes and keeps it, also over a new start, and answers come from there at once. A report older than two hours is loaded again first; if the source cannot be reached, its forecast serves for a day and the model learns its age. When there is no answer, Mia says the reason, such as "The network is not available", and the main screen shows the same words for a minute. All this only while the app is open |
| Words from before the call | On 28.12.2026 a text dictated minutes before was sent as a question: each listening began to read before the old sound was thrown away. Now the sound is forgotten when a listening begins, and a late piece of the old one is refused (`RecentSound.begin`) |
| Murmurs read again and again | On 28.12.2026 the recognition of the phone put a call into one piece with murmurs from more than a minute before. The sound of the beginning was gone from memory, so every writing read all of it again: 1.2 s instead of 0.4-0.6 s. Since 29.12.2026 a phrase begins at most 10 s before the call (`PhraseWriter`) |
| "Okay." that nobody said | GigaAM writes "Okay." or "Oh." for plain noise (93 of 168 samples of made-up noise). One word or a murmur counts only when the recognition of the phone heard something as well. A real "okay" after an answer ends the conversation without a word, unless Mia has asked something. `-lab talk -list room` checks both |
| Detailed log | Debug builds write everything into `Documents/trace.log` (`Trace`): what was heard after the trigger, every request with its times and errors, tools, what Mia says, changes of the network. What is said before the trigger is not noted, keys are masked. 5 MB, then a new file, the one before is kept. Release builds do not have it |
| Dialogs for debugging | Debug builds keep the latest 100 dialogs in `Documents/dialog.json` on the phone, with what the tools were asked. Release builds do not |
| Sound after the trigger | The owner found the first one harsh and ringing. Since 28.12.2026 two soft notes going up, nearly pure tones, chosen by the owner out of three |
| Words while the user speaks | Since 29.12.2026 each new word comes out of a mist, lit up in blue, and cools down to the colour of text (`LiveText`, `WordStream`). Words that were there keep their place, a word that is put right dissolves. `-sample hearing` shows it in the simulator. With "Reduce Motion" the words only fade in |
| Another wake word | No setting, the words are in the code. `wake-word.md` has the steps. Tried with «Эй, Нова» in a copy: built and tested on the simulator, not heard by a microphone |
| Speed of the voice | 20 % faster than the voice speaks by itself, at the same height (`Tempo`). On the phone the recognition read 7 of 7 sentences the same before and after. Not yet judged by ear |
| Sliders for the manner | Built: sarcasm, warmth, length of answers. The answers were compared with `-lab manner` |
| 7. 24-hour run | First night, 27.12.2026: 8.5 hours without a gap or a failure, 199-210 MB, no heat. In the morning the first question hung, see "Waiting" below. A new run started with the fixed version on 28.12.2026 |

## Next

1. Interrupting by voice while she speaks: experiment 1 under "Full duplex" in `IDEAS.md`. The single engine it needs is there now.
2. Smart Turn, the end of a sentence: experiment 2. Needs a download of 17 MB, ask the owner first.

## What is left to check by hand

0. Loudness and the volume buttons, a phone call while she listens, an hour with another app open, a reminder that comes while the phone is locked.
- Claude: key, an answer, a command at home, a question handed to an Expert of the other company, web search.
- Apple Home: the question of the system, a lamp, a room, a scene, a lock with its "yes", a reading; the answer while another app is open.
1. English: recognition, "Hey Mia", answers, one-word confirmations.
2. «Эй, Мия» from across the room (5 m, normal voice), then with the TV on. Count false triggers.
3. Opening and closing the garage by voice. The phrases said while a model thinks, by ear. "Okay" and "well done" after an answer.
4. Full and Mini by ear. The character of the answers.
5. Web search, which is off by default.
6. 24 hours on the charger, then read `Documents/run-log.csv`: time, event, battery, charging, heat, memory, failures, renewals, calls (how often the trigger was heard). A "start" without a "stop" before it means that the app was closed by force or crashed.
7. Pomodoro by voice: start, pause, skip, stop; the bells at a change while she listens, with her muted and with the phone locked.

## Measured on the phone (iPhone 16 Pro Max)

| What | Result |
|---|---|
| Voice Full, processor | 0.30 s of work for a second of speech, first sound after about 0.37 s, 603 MB. Used always |
| Voice Full, graphics chip | 0.21 s, about 0.26 s, 754 MB. Not allowed in the background |
| Voice Mini | processor 0.09 s, first sound after 0.12 s; graphics chip 0.05 s and 0.06 s |
| Download of Full | 95 s |
| 200 short phrases, Full | 181 results read, 5 repeats, no extra speech |
| 200 short phrases, Mini | 101 results read, no repeats |
| Fast model | first words 1.1-1.3 s, whole answer 1.4-1.8 s |
| Fast model with a tool | first words 2.8-4.0 s |
| Handover to the expert | 3.6 s and 4.6 s, two tries |
| Loudness of the same quiet tone, heard by the microphone | two engines 0.0063 (before), one engine 0.025: about four times as loud |
| In the background | microphone, network, the voice, the trigger, an answer in 2.4 s, a timer, notifications and a new start of the microphone all work; 160 MB waiting, up to 340 MB speaking |
| Bureau of Meteorology | 630 places in 7.1 s, a report in 1.9 s |

Quiet speech, generated voice with echo and noise, six commands per level:

| Level | Trigger found before | With the trained recognizer |
|---|---|---|
| 0.008 | 3 of 6 | 5 of 6 |
| 0.005 | 3 of 6 | 4 of 6 |
| 0.003 | 0 of 6 | 1 of 6 |

None of 12 other phrases at two levels was taken for a call. The gain of the microphone cannot be set on this phone, and amplifying the sound changed nothing: the commands themselves are understood, only the trigger gets lost.

Real calls of the owner from a few metres away (28.12.2026, `-lab wake` records, `-lab wakes` measures). Counted are the 8 calls of each microphone that were recorded whole:

| Microphone | Before | Now |
|---|---|---|
| Processing of a call, as Mia listens | 3 of 8 | 6 of 8 |
| Without processing | 2 of 8 | 7 of 8 |

The recognition writes these calls as «Эми», «Эне», «Эй не». Such readings count now at the start of a phrase, and the training has «Эмия» as one word. The stop words in the training made no difference. The readings were chosen from the same recordings, so other rooms may give less. None of 16 other phrases at two levels was taken for a call. The recordings are private and stay on the phone in `Documents/wake`.

Trigger: «Эй, Мия» was often heard as «Эмия», which is accepted now. «И мия» stays a miss on purpose.

### The model of the phone as a sorter, 28.12.2026

136 phrases, two thirds Russian, through the shipped code with nothing carried out (`-lab local`). No wrong command came out. What the phone does not take goes to a model of the network.

| What | Seconds |
|---|---|
| Plain home command, by words, no model | 0.00 |
| Command, task, timer, reminder | 1.4-2.7, two at once up to 3.5 |
| Question, only its kind | 0.9-1.5 |

By itself the model is not to be trusted: it took "do not switch off the light" for "off", mixed up on and off with two devices, and translated "Friday" into «воскресенье». That is why every word is checked. The first request after a start needs over 4 s, so the model is loaded when the app starts and again when the trigger is heard. Apple does not list Russian as supported.

Fast model against the expert, first words: lookups 4.1-7.0 s against 5.8-12.1 s, general questions 4.2-5.7 s (it hands them over) against 2.5-3.1 s.

## Facts worth knowing

- Sign-in on an iPhone is not described in OpenAI's docs, but it works: a system browser sheet and a listener on `127.0.0.1` inside the app. The workspace needed two admin settings: `chatgpt-plan-access.md`.
- Function tools must be inside a namespace. Tool calls arrive in `response.output_item.done`.
- `Voice/src/guard.rs` protects from extra speech: a phrase with up to 14 vowels is generated whole, its length is compared with what the text needs, and it is generated again up to 4 times.
- The dial redraws once a second while waiting, to keep the phone cool. After 90 s without a word the screen goes dark until a word or a tap, less so in the light theme.
- iOS does not tell the state of the local network permission. `LocalNetworkCheck` announces a Bonjour service of its own and looks for it, about 1.2 s on the phone. Its type is also in `NSBonjourServices`.
- Nothing may ask for a permission before the permissions screen: a connection to the home alone makes the phone ask.
- The speech files of a language load when Mia listens for the first time. On a phone that never had them the screen already says "Ready" meanwhile.
- A SwiftUI `Group` without content never starts its `.task`. Use a stack.
- The recognizer is trained for the trigger on the phone (`TriggerTraining`, about 1 s per language), and its other readings are searched too.
- Two recognizers at once stop each other.
- **Waiting.** On 28.12.2026 a question hung for 200 s: it waited for the list of devices, then for a new token, and "stop" was not heard. Now a question waits for nothing that can be done ahead: `AppModel.keepReady` renews the token and the list in the background. Every wait has an end (`Deadline`), a silent connection is replaced after 10 s, and stopping works at once. Why the network was silent is not known. The log of requests has the time of every step (`Steps`).
- The list of devices is loaded at the start of the app, once a day, and when the owner asks for it (`update_home_devices`).
- While a bell rings Mia listens in one unbroken session. Before, she listened only between two bells and missed "stop". Measured on the phone with a generated voice while the bell was running: silent 1.6 s after the test began to say "Стоп", which includes making the word.
- **Loudness.** While the processing of a call runs, the phone turns down every other engine, also in the same app. That is why Mia was hardly heard. One engine for both is not turned down. The phone keeps separate volumes for calls and for media, the buttons change the one of the running mode.
- Voice processing stops the engine right after its start. It has to be started again on `AVAudioEngineConfigurationChange`.
- A recording that mixes with other apps cannot be started in the background. There it starts without mixing, and mixing is added when the app is in front again.
- A node of `AVAudioEngine` does not keep its engine alive. `removeTap` and `play` on a node without one raise an exception that Swift cannot catch, and the app ends. The crash report does not name the reason.
- A cancelled task ends its `AsyncStream` as if the source had stopped. Look at `Task.isCancelled` before taking it for a failure.
- A `ModelContext` does not keep its container alive. Without the container in hand the app crashes at the first change.
- The model writes the words to say together with the call, and sometimes they name another day than the call does. `AlertTools.text` then drops them, and the model answers from the result.
- iPhone Duo: the outer screen has 84 points of safe area on one side only, with the camera in its corner. On its side the inner screen names the edge for upright bars in `toolbarVerticalEdge` but keeps no room there for good, so the plan takes 104 points and the buttons stand there in full size. The fold is a `.division` region that is active only while the phone is half open.
- `preferredColorScheme` cannot go back to the theme of the phone in an open sheet, so the theme is set on the window.
- The app icon is a first try from 31.12.2026: the dial while it listens, with "Mia" and "Ready" in the middle, light and dark. `./icon.sh` draws it again with the dial of the app. The sign-in button is text only, no official logo file was found.
- Copies of OpenAI's sign-in docs are in `build/openai-docs`. `build` is ignored by git and must never go into the app.

## Phone

- `./device.sh` builds, installs and starts the app. The phone must be unlocked. With `MIA_HOME_URL` and `MIA_HOME_TOKEN` in `.env` it also connects the home and keeps trying until it works.
- `./device.sh -lab brain` asks the questions of `Documents/questions.txt`. Other measurements: `background` (open another app a few seconds after the start), `cue` (the microphone while the sound after the trigger plays), `manner` (the same questions with other positions of the sliders), `bell` (a quiet timer that the phone stops by itself), `voice`, `ear`, `weather`, `nearest`, `permissions`, `wake` (a screen that records twenty calls) and `wakes` (measures them), `tempo` (the voice as it is and faster), `far` (the trigger in quiet speech), `speech` (a screen that records the lines of `Documents/speech.txt`), `speeches` (they in the recognition of the phone), `giga` (they in GigaAM), `talk` (they through the whole hearing, `-list speech`, `calls` or `old`), `abilities` (questions from `Documents/abilities.txt`: prices are real, the lists are made up for the test), `commands` (home commands from `Documents/commands.txt`, nothing is switched), `local` (phrases from `Documents/local-cases.txt` sorted on the phone, nothing is carried out), `microphone` (what the microphone can do in each mode), `home`, `download`. Results are in `Documents/lab-*.json`, `xcrun devicectl device copy from --domain-type appDataContainer` brings them.
- `tools/screens/run.sh` takes screenshots on a simulator in every pose, also of a half folded iPhone Duo, and presses the buttons on its outer screen. Samples do not listen, so they leave the microphone and the speaker of the Mac alone.
- `-lab network` tries the addresses in `LAB_HOSTS` and shows the networks of the phone. Use it when the home does not connect.
- `-lab home` reads the address and the token from `LAB_HOME` and `LAB_TOKEN` and changes nothing.
- Deleting the app from the phone loses its settings and may mean a new sign-in.

### GigaAM v4 and the recognition of the phone, 28.12.2026

16 phrases read once by the owner in one room through the processing of a call (`-lab speech`, `-lab speeches`). GigaAM ran on the Mac.

| Phrases | Phone, Russian | Phone, English | GigaAM v4, one model |
|---|---|---|---|
| 9 Russian | 8 right, 1 wrong ending | none | 6 right, 3 with a wrong form or small word |
| 5 English | none | 5 right | 5 right |
| 2 mixed | meaning of 1 | none | meaning of both |

All of its mistakes are endings and small words. Whisper large-v3-turbo changed the meaning of 3 of the 16.

On the phone (iPhone 16 Pro Max, `-lab giga`, `-lab talk`):

- One writing takes 0.16 to 0.25 s whatever the length, also behind another app.
- The first start after an installation prepares the model for 15 s, later starts need no time. Until then the recognition of the phone is used. Once after an installation the lab did not start at all, which did not happen again.
- All 16 phrases came through the whole hearing with the meaning right. Mia had the phrase 1.7 s after the last word on average, with the recognition of the phone 1.6 s.
- The trigger is still found by the recognition of the phone.

### Both readings of a phrase, 29.12.2026

The phone has a second reading of every phrase, the one of Apple. The idea was to give both to the model. Measured and not built:

- The 16 phrases of the owner through the model of the phone and `LocalRequest`: the 9 Russian ones lead to the same action with either reading, also where GigaAM has a wrong ending. In 5 of the 7 others the reading of Apple loses the request.
- 40 Russian commands in a voice of the Mac, each clean, with echo and noise, and with more noise (GigaAM and Apple's recognition on the Mac, without the training for the trigger). All words right: GigaAM 38, 31 and 11 of 40, Apple 39, 11 and 1. Apple alone was right once in 120, and in noise it sometimes had another meaning: "10" instead of "9", "7" instead of "50".

Not checked: a long day with it, heat, other people talking or the TV.
