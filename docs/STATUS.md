# Status

Read this first when you continue the work. Update it at the end of every session. The specification is `PLAN.md`.

Last update: 27.12.2026.

## Where we are

| Stage | State |
|---|---|
| 1. Project, sign-in, typed chat | Done. Checked on an iPhone: sign-in works, both models answer |
| 2. Voice Pokka and its download page | Started. The library builds for iPhone and is measured on the Mac. Nothing of it is in the app yet |
| 3-7 | Not started |

The work was approved as one run through the stages with one report at the end, not a review after each step.

## Stage 1 facts

- First words / whole answer on the phone, one request each: GPT-6 Luna 1.3 s / 1.6 s, GPT-6.3 Astra 2.5 s / 2.8 s.
- Sign-in on an iPhone is not described in OpenAI's docs, but it works: a system browser sheet plus a listener on `127.0.0.1` inside the app.
- The workspace needed two admin settings: `chatgpt-plan-access.md`.
- Fast or Expert is chosen by hand. Automatic choice (`ask_expert`) comes with tools in stage 4.
- The assistant's `soul.md`, `identity.md` and `memory.md` are edited in Settings, Assistant, and sent with every request. The texts in the repository say "user" instead of a name, `README.md` tells what to replace. Rules for speaking aloud live in `Instructions.voiceRules`, not in the files. Mia does not write to `memory.md` herself yet, that is stage 6.
- The app icon is empty. The sign-in button is text only, no official logo file was found.

## Stage 2: what exists

`Voice` is a Rust library around `pokka-core` with a C interface (`Voice/include/mia_voice.h`, module `MiaVoiceC`):

- `Voice/build.sh` fetches Pokka at a pinned commit, applies `pokka-ios.patch` and makes `build/MiaVoice.xcframework` (iPhone and simulator).
- The patch only widens `macos` conditions to `ios`: Metal, Accelerate, thread priority. If Metal does not start, the library uses the processor.
- `src/guard.rs` protects from extra speech: a phrase with up to 14 vowels is generated whole, its length is compared with what the text needs, and it is generated again with another seed, up to 4 times. Longer text is streamed.
- `examples/phrases.rs` speaks a list of phrases on the Mac: `phrases <voice folder> examples/phrases.txt <out folder> <seeds>`. It writes raw 24 kHz mono float files.

Measured on the Mac, full model, voice `ru-f`, 200 short phrases (150 Russian, 50 English) twice:

- 4 of 400 runs were too long at first and were repeated. After that every phrase was within its length limit.
- Only the length was checked. Nobody has listened to the 400 files or run them through recognition yet, so wrong or missing words are possible.
- Median time to the first sound for these short phrases is 0.27 s, because they are generated whole. The Mac was busy with other builds.
- Mini: five phrases only, first sound in 0.02-0.11 s, not listened to. Nothing is measured on the phone.

Local test copies of both models: `build/voice-full` (474 MB) and `build/voice-mini` (162 MB). `build` is ignored by git and must never go into the app.

## Stage 2: next steps

1. Add `build/MiaVoice.xcframework` to `project.yml`, with Metal and Accelerate, and wrap it in Swift. The library works on one thread at a time and blocks, so keep it off the main actor. Stop speech when the app leaves the screen, because iOS does not allow graphics work in the background.
2. Voices page in Settings: Full and Mini with size, licence, Download, progress, Play sample, Use, Delete. Downloads resume after a restart and are checked by size and SHA-256. Files go to Application Support, excluded from backup.
3. Speaker: sentence queue fed by the streamed answer, markdown removed, Apple's system voice until a download is ready.
4. On the phone: load time, memory, time to the first sound, 200 phrases, Full against Mini by ear. A debug launch argument that runs the phrases and writes a results file saves handwork.
5. Fixed phrases («Готово», «Секунду») generated once and kept.

Files one voice needs, from `https://huggingface.co/bgub/pokka/resolve/b446ce463298e0b45565b8885c6ab5d74b5e141e/` and then `pokka-q8/` or `pokka-mini-q8/`:

`config.json`, `tokenizer-v5.json`, `model.safetensors`, `assets/en_us.json.gz`, `assets/en_pos.bin.gz`, `assets/ru_stress.json.gz`, `voices/voices.json`, `voices/presets/ru-f.safetensors`.

This set is enough: `voice-mini` holds exactly these files and spoke five test phrases in both languages on the Mac. `voice-full` holds the whole folder.

## Phone and signing

- Signing team, bundle id and the phone's id go into `.env`, see `README.md`.
- `./device.sh` builds, installs and starts the app on that phone. The phone must be unlocked.
- Answer times without touching the phone: copy the app's preferences file with `xcrun devicectl device copy from --domain-type appDataContainer` and read `requestLog`.
- Deleting the app from the phone loses its settings and may mean a new sign-in.

## For stage 4

Home Assistant answers MCP at `/api/mcp` and `/api/mcp/assist` with a long-lived token. The owner creates a separate token and types it on the phone.

## Background

Copies of OpenAI's sign-in and request docs: `build/openai-docs`, from https://developers.openai.com/siwc/token-sharing-open-source.
