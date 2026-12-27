# AGENTS.md

## What this is

Mia is a personal voice assistant for one iPhone (iOS 26 or later, Swift, SwiftUI). The phone stands on a charger with the app open. You say «Эй, Мия», it answers aloud in Russian or English, controls the home through Home Assistant and passes harder questions to a stronger model. It is not meant for the App Store.

## Documents

| File | What is in it |
|---|---|
| `README.md` | Setup for a new computer, including `.env` |
| `docs/STATUS.md` | **Read first.** What is done, what was measured, the next steps, phones and signing |
| `docs/PLAN.md` | The specification: requirements, architecture, stages with their "done when", risks, privacy |
| `docs/chatgpt-plan-access.md` | How to allow Mia to use a ChatGPT plan in the OpenAI admin console |

Update them together with the code they describe.

## Main decisions

- **Models:** through the owner's ChatGPT plan (Sign in with ChatGPT, Responses API). Fast is GPT-6 Luna, Expert is GPT-6.3 Astra, both with light thinking by default.
- **Voice:** Pokka 1.0, built-in voice `ru-f` for both languages, runs on the phone. No voice cloning.
- **Home:** Home Assistant through its MCP server.
- **Character:** `soul.md`, `identity.md` and `memory.md`, edited in Settings, Assistant. Unchanged files come from the app.
- **Languages:** the app's UI is English only. The conversation language (Russian or English) is a setting.

## Where things are

| Folder | Role |
|---|---|
| `Mia/Account` | Sign-in, tokens, Keychain |
| `Mia/Brain` | Models, requests, streaming, conversation, instructions |
| `Mia/Core` | Settings and the log of answer times |
| `Mia/Features` | Screens |
| `Mia/Resources` | Strings and the starting texts `soul.md` and `identity.md`. They call the owner "user"; the real name is written once, in `identity.md` on the phone |
| `Voice` | Rust library around Pokka with a C interface. `pokka-ios.patch` turns on the graphics chip on iOS |

## Rules

1. Swift 6 with main actor isolation by default, `@Observable`, no MVVM, no force unwraps, 2-space indent, lines under 120 characters. Views are small structs with a `#Preview`. No outside packages without asking.
2. UI strings are written in `tools/strings.py`. Run it from the project folder: it generates `Strings.swift`, `Localizable.xcstrings` and `StringsTests.swift`. Do not edit those by hand.
3. Voice models are never bundled. They are downloaded from Settings.
4. Tokens live only in the Keychain. Never log tokens, sign-in addresses or what was said. `RequestLog` keeps timings only.
5. Requests go only to `https://api.openai.com/v1` with `store: false` and `stream: true`. The allowed fields are checked by `requestHasExactlyTheAllowedFields`.
6. `project.yml` is the source of the Xcode project. Run `./generate.sh` after adding files: it fills in the values from `.env`.
7. Commit messages are one very short phrase about the change. No co-author or session lines.

## Public repository

This repository is public. Personal details stay in files that git ignores:

| File | What is in it |
|---|---|
| `LOCAL.md` | Notes for this computer: how to work with the owner, phones, home devices. **Read it if it exists** |
| `.env` | Signing team, bundle id and the test phone's id. `.env.example` describes it |
| `Personal/` | The owner's own `soul.md`, `identity.md` and `memory.md`. `./persona.sh push` sends them to the phone |
| `.private-words` | Patterns that must never be committed, one per line |

Never put names, e-mail addresses, device ids, home addresses, Home Assistant entity names, tokens or keys into a tracked file or a commit message. Commit only with `./commit.sh "message"`: it stops when it finds something of the kind.

## Checks

- `./test.sh` runs every test on the simulator. Every bug gets a failing test first.
- `cargo test --release --lib` in `Voice` tests the voice library (Rust is in `~/.cargo/bin`, set `CARGO_TARGET_DIR=../build/voice`).
- `Voice/build.sh` rebuilds the voice library, `./device.sh` puts the app on the phone.
- Debug builds take `-sample signin|chat|settings|assistant|soul` for screenshots without an account.
