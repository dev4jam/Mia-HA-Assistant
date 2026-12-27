# Mia

A personal voice assistant for iPhone: it listens for a phrase, answers aloud in Russian or English and controls the home through Home Assistant. It uses the models of your own ChatGPT plan.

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

   The last two save typing on the phone: `./device.sh` hands them to a debug build, which keeps the token in the Keychain. You can also enter them in the app.

3. Build and start the app on the connected, unlocked iPhone:

   ```sh
   ./device.sh
   ```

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

Until you do, the assistant calls you by no name. The starting character flirts and teases; change "Flirting and sarcasm" in `soul.md` if you do not want that.

The repository holds only these starting texts. The rules for speaking aloud are part of the app (`Mia/Brain/Instructions.swift`) and come before these files. Your own versions stay on the phone and are sent to OpenAI with every request. To write them on the Mac, put them into `Personal/`, which git ignores, and run `./persona.sh push`. It replaces the files on the phone; `./persona.sh pull` brings them back.

## Weather

The Bureau of Meteorology of Australia is the default source, Home Assistant is the second one. Choose in Settings, Weather. The place nearest to the phone is used, or one you pick; the coordinates stay on the phone. The Bureau's free files are for personal use, not for passing on or for commercial use.

To add your own source, give `docs/weather-providers.md` to your AI assistant and name the service.

## Look

Colours, fonts and components are two local packages, see `Packages/README.md`.

## Checks

- `./test.sh` runs the tests on the simulator
- `./commit.sh "message"` commits only when it finds no keys or personal details. Put your own words to look for, one pattern per line, into `.private-words`
