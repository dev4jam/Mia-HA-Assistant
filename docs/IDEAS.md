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
