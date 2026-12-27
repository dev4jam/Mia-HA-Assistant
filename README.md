# Mia

A personal voice assistant for iPhone: it is meant to listen for a phrase, answer aloud in Russian or English and control the home through Home Assistant. It uses the models of your own ChatGPT plan.

Work in progress. Today the app has the ChatGPT sign-in, a typed chat with a fast and an expert model, and an editable character. The voice library builds, but the app does not speak or listen yet. See `docs/PLAN.md` and `docs/STATUS.md`.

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

The repository holds neutral starting texts for the first two. Your own versions stay on the phone and are sent to OpenAI with every request. To write them on the Mac, put them into `Personal/`, which git ignores, and run `./persona.sh push`. It replaces the files on the phone; `./persona.sh pull` brings them back.

## Checks

- `./test.sh` runs the tests on the simulator
- `./commit.sh "message"` commits only when it finds no keys or personal details. Put your own words to look for, one pattern per line, into `.private-words`
