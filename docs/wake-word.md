# Changing the wake word

Mia answers to «Эй, Мия» and "Hey Mia". There is no setting for it: the words are in the code, so a change needs a Mac with Xcode and a new build. Written for a person or an AI assistant who makes the change. If you use an assistant, give it this file and name the new phrase.

The recognition of the phone writes down what it hears, and the app looks for the phrase in that text. So there is no sound model to train. What matters is how the recognition *spells* the phrase when it hears it badly.

Tried on 29.12.2026 in a copy of the project with «Эй, Нова» and "Hey Nova", by the steps below: the app was built, and only the tests about old misreadings of "Mia" failed. How well another phrase is heard by a microphone was not measured.

## Choose a phrase

- Two words, a call and a name. The call «эй» / "hey" can stay, then only the name changes.
- A name of two or three syllables that is not an ordinary word and is no part of a common phrase in either language.
- Short names of vowels get lost from afar. "Mia" is such a name: from a few metres it was written as «Эми», «Эне» or «Эй не».

## 1. The phrase and its misreadings: `Mia/Ear/Trigger.swift`

All words in small letters, except in `hints`.

| List | What to put in |
|---|---|
| `hints` | The phrase and the name as they are written properly, for each language |
| `names` | The name in both alphabets, with its Russian cases and the usual misreadings |
| `joined` | Call and name written as one word: «эйнова», "heynova" |
| `calls`, `quietCalls` | Only when the call itself changes |
| `farNames`, `farPairs` | Empty them at first: `Set<String> = []`. They hold misreadings of "Mia" and would react to the wrong words. Fill them after measuring, step 6 |
| `body(of:isCalled:)` | The endings `["мия", "миа", "mia"]`, together with their length `suffix(3)` and the longest word `count <= 6` |

## 2. The training of the recognition: `Mia/Ear/TriggerTraining.swift`

Change `calls` for both languages and **raise `version`**. Without a new version the phone goes on using the old training.

## 3. The name inside a request

«Нова, включи свет» must mean the same as «включи свет». Replace `"мия"` and `"mia"` in the word lists of:

- `Mia/Home/HomeCommand.swift`
- `Mia/Talk/OpenRequest.swift`
- `Mia/Talk/SpokenTime.swift`
- `Mia/Talk/Talk.swift`, twice
- `Mia/Tools/Tool.swift`

## 4. What the user reads

- `speech.hint`, `tasks.emptyMessage` and `reminders.emptyMessage`: in `Mia/Resources/Localizable.xcstrings` in both languages, and the English text also in `Mia/Resources/Strings.swift`.
- The reason for the microphone, `NSMicrophoneUsageDescription`: in `project.yml` and in `Mia/Resources/InfoPlist.xcstrings`. `Mia/Info.plist` is made from `project.yml`.

## 5. Tests

Put the new name into `EarTests`, `WriterTests`, `TalkTests`, `StringsTests`, `HomeCommandTests` and `LocalRequestTests`, then run `./test.sh`. These five hold misreadings of "Mia" and need new examples or have to go:

- `findsTheCommand`
- `hearsTheOwnerFromAfar`
- `hintsHaveTheNamesOfDevices`
- `leavesTheCallOut`
- `aCallThatWasWrittenAsAnotherWordIsNotAPhrase`

Also give `ignoresOtherSpeech` and `ordinaryWordsDoNotCall` in `EarTests` ordinary words that sound like the new name.

## 6. Measure on the phone

Put the new phrase into `Mia/App/WakeTest.swift` and into `far` in `Mia/App/Lab.swift` first.

1. `./device.sh -lab wake` opens a screen that records twenty calls. Say them from where you will really talk to it.
2. `./device.sh -lab wakes` plays the recordings to the recognition. `Documents/lab-wakes.json` has every reading, with `CALLED` where Mia would react.
3. Look at the calls without `CALLED`. A reading that comes back often and is no ordinary word goes into `farNames` or `farPairs`; those count only at the start of a phrase. Then measure again.
4. `./device.sh -lab far` does the same with a generated voice, and also with phrases that must not wake her. It needs a downloaded voice.

How to copy the results from the phone is in `STATUS.md`, "Phone". The recordings stay on the phone.

## The name of the assistant is something else

- Who the assistant is and what it calls itself: `identity.md` in Settings, Assistant. No build needed.
- The name under the icon: `CFBundleDisplayName` in `project.yml`, twice.
- The name in the texts of the app: `Localizable.xcstrings` and `Strings.swift`.
