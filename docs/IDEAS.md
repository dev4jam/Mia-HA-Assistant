# Ideas for later

Looked into, not built. Facts were read on 27.12.2026, check them again before starting.

## Apple Weather (WeatherKit) as a third weather source

Decision of the owner on 27.12.2026: not now. Worth it for trips, because the Bureau of Meteorology covers Australia only.

- Free: 500,000 calls a month for the whole developer membership, then from US$49.99 a month for a million. Mia asks at most once in 15 minutes, about 3,000 times a month. Apple does not say what counts as one call. [Source](https://developer.apple.com/weatherkit/)
- Needs a paid membership and WeatherKit switched on for the App ID. No key in the app.
- The screen must show the Apple Weather mark and a link to the sources. Nothing is said about answers by voice.
- Data may be kept only for a short time and only to make the app faster (licence agreement, attachment 8, 1.6). The 15 minutes in memory should fit.
- Has: now, 240 hours, 10 days, sunrise and sunset, worldwide. Rain by the minute and warnings only in some countries. The [list of sources](https://developer.apple.com/weatherkit/data-source-attribution/) names no Australian radar or warning service, so probably neither works in Australia. A test request would settle it.
- Work: one file in `Mia/Weather/Providers`, see `weather-providers.md`.

## Apple Home instead of or beside Home Assistant

Technically possible with the HomeKit framework, but the licence is in the way of an assistant whose model runs in the cloud.

- The app sees the same homes, rooms, accessories and scenes as Apple's Home app, can read, switch and get changes, Matter accessories included. Only while it is in the foreground, which suits Mia. [Source](https://developer.apple.com/documentation/homekit/hmhomemanager)
- Needs the HomeKit capability, a text for the permission and one question to the user. A free account is enough.
- **The obstacle:** the [licence agreement](https://developer.apple.com/support/terms/apple-developer-program-license-agreement/), 3.3.3(I), does not let HomeKit data leave the device. Today the names of the devices go to OpenAI with every request. That would not be allowed for HomeKit, even with consent and outside the App Store. This is our reading, not legal advice.
- The way around it: the model gets only the words of the user and returns a general wish ("light", "kitchen", "on"). The app finds the accessory, reads its state and says the result on the device.
- Missing: robot vacuums, washing machines, energy. Control of HomePod and Apple TV playback was not found.
- Locks and garage doors can be written. No question from the system was found, so the app has to ask by itself.
- Home Assistant can show its devices to Apple Home (HomeKit Bridge), but a vacuum becomes a plain switch there.
- Shortcuts and Siri are no way in: an app cannot run them silently.

Recommendation: stay with Home Assistant. HomeKit makes sense later as a second source of devices for a home without a server, with matching on the device.

## Full duplex: listening and speaking at the same time

The question: is there a small model that hears and speaks at once, runs on the phone (8 GB), knows Russian, and leaves the thinking and the tools to another model? Read, not tried. Sizes and licences marked with * were checked at the source, the rest comes from one round of research.

**Answer: not yet.** No Russian full-duplex model was found running on any iPhone.

| Model | Russian | Size | Why not now |
|---|---|---|---|
| [Haru-4B](https://huggingface.co/higurashi-ai/Haru-4B), 11.2026, Apache-2.0* | In and out* | 4.5 GB (4 bit), 6.6 GB (8 bit) | 4 bit breaks the speech, 8 bit is too big. The author of a [Swift port](https://github.com/VincentGourbin/haru-swift-mlx) expects it to be too slow on an iPhone 15 Pro Max*. The port can make it speak the words of another model |
| [russian-omni-duplex](https://github.com/ai-forever/russian-omni-duplex), 12.2026 | Made for it* | 5.7 GB for the speaking part | Speech and thinking are separate, the thinking model can be exchanged, tools and MCP are planned*. No instructions yet, "coming soon"*. Non-commercial licence. **Watch this one** |
| [AmphionLive 1.7B](https://huggingface.co/AmphionLive/AmphionLive-1.0-1.7B-MLX-4bit), 12.2026, Apache-2.0* | Hardly tested | 3.2 GB in memory on a Mac | Passes questions on to another model by design, but answers most talk that is not meant for it |
| [Moshi](https://github.com/kyutai-labs/moshi) | No | 4.8 GB | Did not fit into 8 GB |

An app on an iPhone 16 Pro Max was reported to get about 3.3 GB, or 6 GB with the entitlement for more memory. A phone that computes all the time gets slower from heat within minutes.

**Full duplex from the parts there are.** Order of the experiments:

1. Keep the microphone open while Mia speaks, with the processing of a call taking her own voice out, so that "stop" or a new question interrupts her by voice. Nothing to download. **Next to do**: microphone and voice share one engine since 27.12.2026, which this needs. Measure: how often she hears herself at three volumes, how fast she stops, how well «Эй, Мия» is heard from far away. Risk: the processing makes distant speech worse.
2. [Smart Turn v3.2](https://huggingface.co/aufklarer/Smart-Turn-v3.2-CoreML), 17 MB*, BSD-2*: hears whether a sentence is finished, instead of waiting 1.1 s of silence. Russian: 93% right, but in 9.5% of the cases it cuts in too early. Compare with the plain pause.
3. [Nemotron 3.5 streaming](https://huggingface.co/aufklarer/Nemotron-3.5-ASR-Streaming-0.6B-CoreML-INT8), 640 MB*, as other ears. Runs on an iPhone in a demo. Only if Apple's recognition stays the weak point; no comparison in Russian was found, and it would run all day.
