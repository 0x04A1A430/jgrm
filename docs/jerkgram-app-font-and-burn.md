# App font and Burn (private fork additions)

Two features added on top of Jerkgram v1.3.1 (upstream Telegram iOS release-13.5).

## App-wide font

Settings path: **Settings ▸ Jerkgram ▸ Appearance ▸ Font**.

- `JerkgramAppFont` (`submodules/Display/Source/JerkgramAppFont.swift`) owns the choice:
  - `UserDefaults` key `jerkgram.Appearance.FontFamily` (empty/absent = system font),
  - `jerkgram.Appearance.ImportedFontFamilies` for fonts the user added,
  - imported files are copied to `Documents/JerkgramFonts/` and registered with
    `CTFontManagerRegisterFontsForURL(..., .persistent)`; they are re-registered lazily on
    first font resolution after launch, so no `Info.plist` / bundle change is needed.
- `Font` (`submodules/Display/Source/Font.swift`) consults the override for **regular-design**
  text only (`Font.with(design: .regular)` and the `regular/medium/semibold/bold/heavy/light/
  italic/*Italic` helpers). Serif, monospace and camera designs keep their own faces, so code
  blocks and the camera UI stay readable. When the chosen family is unavailable the system
  font is used.
- Face selection matches the requested weight/italic by name (`bold`, `semibold`, `light`,
  `italic`, …) and falls back to the family's regular face when a face is missing.
- Changing the font clears the `Font` face cache and the current screens re-lay out on their
  next presentation-data update; screens that cache attributes may need an app restart (the
  settings screen says so).
- The font screen (`submodules/SettingsUI/Sources/Jerkgram/JerkgramFontSettingsController.swift`)
  lists the system font, a curated set of readable system families and every imported family,
  marks families without Cyrillic coverage with ⚠︎, and imports `.ttf`/`.otf`/`.ttc` through
  the Files picker (`legacyICloudFilePicker`).
- Text drawn with bare `UIFont.systemFont(...)` (mostly icons and a few one-off labels) is not
  affected.

## Burn on TTL media

`SecretMediaPreviewController` (the viewer for view-once and self-destructing timer media)
shows a red **Burn** / **Сжечь** bar button next to the existing Save button whenever the
message has `autoclearAttribute` or `autoremoveAttribute`.

- Confirmation alert, then `engine.messages.deleteMessagesInteractively`:
  - own media, and any media in a secret chat: `.forEveryone` (removes it for both sides),
  - someone else's media in a cloud chat: `.forLocalPeer` (the server does not allow revoking
    another user's message).
- The viewer dismisses immediately; the chat updates from the message view.

## Verifying (needs macOS)

This change was written on Linux, where the app cannot be built or run. Verify with the normal
Bazel flow from `CLAUDE.md`:

```sh
python3 build-system/Make/Make.py --overrideXcodeVersion --cacheDir ~/telegram-bazel-cache \
 build --configurationPath build-system/appstore-configuration.json \
 --gitCodesigningRepository git@gitlab.com:peter-iakovlev/fastlanematch.git \
 --gitCodesigningType development --gitCodesigningUseCurrent --buildNumber=1 --configuration=debug_sim_arm64
```

Then, per `AGENTS.md`, record the simulator and judge the frames:

1. Appearance ▸ Font: pick a family, confirm chat list and chat text change; import a `.ttf`
   and confirm it appears and applies; pick System and confirm the revert.
2. Open a view-once / TTL media: the Burn button appears beside Save; burning removes it for
   both accounts (two-account test for a secret chat and for your own cloud-chat media).
