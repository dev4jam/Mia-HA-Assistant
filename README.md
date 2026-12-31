# Mia

![Mia answers in Russian and in English, and her words appear on the screen as she says them](docs/images/mia.gif)

Mia is a personal voice assistant for iPhone. Give a spare phone a place on a shelf or a charger, say "Hey Mia" or «Эй, Мия», and talk to it in Russian or English. She answers aloud, and the words appear on the screen as they are said.

She can:

- control the home through Home Assistant or Apple Home
- run several timers and a pomodoro, remind you once or again and again, and keep a to-do list
- tell the weather and the prices of coins, shares and currencies
- answer other questions with the models of your own ChatGPT plan, or with Claude if you add an API key
- go on listening in the background and with the screen locked

The voice and the recognition of speech run on the phone, and with Apple Intelligence so do simple requests about the home, tasks and timers. How she behaves is written in three text files that you can change.

Work in progress: everything is built, but long and noisy real use is not tested yet. See `docs/PLAN.md` and `docs/STATUS.md`.

## What you need

- A Mac with Xcode 27 and [XcodeGen](https://github.com/yonaskolb/XcodeGen)
- An iPhone with iOS 26 or later and an Apple developer team
- A ChatGPT plan. For a Business workspace see `docs/chatgpt-plan-access.md`

## Set up

1. Create your own `.env`. Git ignores it, so your signing data stays on your Mac:

   ```sh
   cp .env.example .env
   ```

2. Fill it in:

   | Name | What it is | Where to find it |
   |---|---|---|
   | `MIA_TEAM_ID` | Your Apple developer team, 10 characters | developer.apple.com/account, Membership details |
   | `MIA_BUNDLE_ID` | Any id of your own, such as `com.yourname.mia` | You make it up |
   | `MIA_DEVICE_ID` | Your iPhone, only for `./device.sh` | `xcrun devicectl list devices` |
   | `MIA_HOME_URL` | Optional: Home Assistant with its port | The address you open it with |
   | `MIA_HOME_TOKEN` | Optional: a long-lived access token | Home Assistant, your profile, Security |

   The optional ones save typing on the phone: `./device.sh` hands them to a debug build, which keeps the tokens in the Keychain. You can also enter them in the app.

3. Build and start the app on the connected, unlocked iPhone:

   ```sh
   ./device.sh
   ```

4. On the phone go through the setup and download the voice (Pokka, 497 MB, or Mini, 162 MB) and the speech recognition (GigaAM, 483 MB). Without them Mia speaks and listens with Apple's, and understands only the chosen language.

To work in Xcode, run `./generate.sh` and open `Mia.xcodeproj`. Run it again after every change of `.env` or `project.yml`, and after adding files. The simulator needs no `.env`.

## Make the assistant yours

Three files describe the assistant. Edit them in the app: Settings, Assistant.

| File | What it says |
|---|---|
| `soul.md` | How the assistant behaves and speaks |
| `identity.md` | Who the assistant is and who you are |
| `memory.md` | Facts to always remember. Empty at first |

**Put your name in first.** The starting texts call you "user". Open `identity.md` and change the lines under "User":

1. `User's name: user` - replace the last word with your name. Once is enough, "user" everywhere else means you.
2. The line about «ты» and masculine forms - change it if it does not fit you.
3. The names you and the assistant call each other, if you want others.

Until you do, the assistant calls you by no name. The starting character flirts and teases; change "Flirting and sarcasm" in `soul.md` if you do not want that. Three sliders on the same page, for sarcasm, warmth and the length of answers, change the tone without editing text.

The repository holds only these starting texts. The rules for speaking aloud are part of the app (`Mia/Brain/Instructions.swift`) and come before these files. Your own versions stay on the phone and are sent to the maker of the chosen model with every request. To write them on the Mac, put them into `Personal/`, which git ignores, and run `./persona.sh push`. It replaces the files on the phone; `./persona.sh pull` brings them back.

## Another wake word

Mia answers to «Эй, Мия» and "Hey Mia". There is no setting for it: the words are in the code, and every step is in `docs/wake-word.md`. You can give that file to your AI assistant together with the phrase you want. The name the assistant calls itself is separate, it is in `identity.md`.

## Timers, reminders, prices

"Set a timer for ten minutes for the pasta", "add two minutes", "how long is left?" - several timers run at once and are shown on the screen. A tap on one cancels it. When the time is up Mia rings and says what it was for, until you say "stop" or tap. She listens for it all the time, also while the bell sounds. While she does not listen, the alarm of the phone rings instead, if you allowed alarms.

Reminders have a day and a time and come as a notification, a tap on it opens Mia. The bell button shows them all; there you can add, change and delete them by hand. They can repeat: "remind me on the 13th of every month", "on the last day of every month", "every second Wednesday", on weekdays. Prices of coins, shares and currencies need no key.

"Start a pomodoro", or "start a pomodoro for the report": 25 minutes of work and 5 of rest, four times, the last break is 15 minutes. It goes from part to part by itself, with one sound for work and another for a break. The edge of the dial shows where you are. "Pause the pomodoro", "skip the break", "how much time is left?", "stop the pomodoro" work without a model of the network, and so does a tap on the time.

## To-do list

"Write down for tomorrow: buy bread", "what do I have today?", "the bread is bought", "move it to Friday". The list button shows the same tasks, to change by hand: for the future, tomorrow, today, and everything that is done, the latest first. Before she deletes the whole list Mia asks. Everything stays on this device: no account and no copy elsewhere, so deleting the app deletes the list.

## Home

Choose one system in Settings, Home:

- **Home Assistant** needs the Model Context Protocol Server integration and an access token. The names of your devices are sent to the model with every request.
- **Apple Home** needs only your permission. Names, rooms and states stay on the device: the model learns what you said, Mia finds the lamp and answers by herself. It works while Mia is open on the screen. Doors and locks ask for a "yes" first.

Simple requests about the home, tasks, timers and reminders are understood on the phone when it has Apple Intelligence, without a model of the network. Settings, Assistant shows an example for everything Mia can do, and whether it stays on the device.

## Claude

Settings, Claude takes an API key from the [Claude Console](https://platform.claude.com/settings/keys). Its models then stand in the menus of the fast and the expert role. The key is billed by use; a Claude subscription does not work in other apps.

## In the background

Mia goes on listening while another app is open or the screen is locked. The phone shows the orange dot of the microphone all that time, and it costs battery. Mute her or close the app to stop it. Answers come aloud and as a notification, and a Live Activity shows whether she listens.

## Logs on the phone

`./device.sh` installs a debug build. It keeps the latest 100 dialogs and a detailed log of what was said after the wake word in the app's own folder on the phone, to find mistakes. They are sent nowhere. A release build does not write them.

## Weather

The Bureau of Meteorology of Australia is the default source, Home Assistant is the second one. Choose in Settings, Weather. The place nearest to the phone is used, or one you pick. Mia calls the place by the name of your suburb; only Apple gets the rounded position, to find that name. The Bureau's free files are for personal use, not for passing on or for commercial use.

To add your own source, give `docs/weather-providers.md` to your AI assistant and name the service.

## Look

Colours, fonts and components are two local packages, see `Packages/README.md`.

## Checks

- `./test.sh` runs the tests on the simulator
- `./commit.sh "message"` commits only when it finds no keys or personal details. Put your own words to look for, one pattern per line, into `.private-words`

## Licence

MIT, see `LICENSE`: take it, change it, make it yours. The parts from others keep their own licences: the voice engine [Pokka](https://huggingface.co/bgub/pokka), which `Voice/pokka-ios.patch` changes, is Apache-2.0, and the speech recognition GigaAM is MIT. Neither model is in this repository, the app downloads them.
