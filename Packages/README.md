# Look of the app

| Package | What is in it |
|---|---|
| `MiaTheme` | Colours, fonts, distances, radii and heights |
| `MiaUI` | Components made from them: page, section, buttons, toggle, menu, segments, progress, pill, dial, text that is being heard |

Three levels, each uses only the one before:

1. **Atoms** (`Atoms.swift`): raw colours. Not visible outside `MiaTheme`.
2. **Names by purpose** (`Colors.swift`, `Typography.swift`, `Spacing.swift`): `surface`, `textSecondary`, `live`. Each colour has a light and a dark value.
3. **Components** (`MiaUI`): they know nothing about the assistant.

To change the look, change atoms or names, not screens. A screen never uses a raw colour or `Color.red`. `ContrastTests` checks that text stays readable on both surfaces in both appearances.

Rules of the look: soft light and shadow instead of borders, one strong button per screen, blue (`live`) only for something that happens now, red (`alert`) only for errors and deleting, no coloured stripes on the edges of cards.
