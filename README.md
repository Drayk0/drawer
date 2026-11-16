# Drawer

A small, native clipboard history for macOS. Press **⌥V** and a panel opens next to your text cursor with everything you copied: text, links, images and files.

No account, no network access. Everything stays on your Mac.

The interface follows your Mac's language: English or French.

## Features

- Opens next to the text cursor (or the mouse), can be dragged around
- Search ignores accents and also finds text inside screenshots (on-device OCR with Vision)
- Filters: all, text, links, images, files
- Select several items (⌘-click, ⇧-click, ⇧↑↓, ⌘A) and paste them in one go
- Pin the items you reuse; pinned items are never cleaned up
- Delete with ⌘⌫, undo with ⌘Z
- Skips password managers, concealed clipboard types and any app you add to the ignore list
- Keeps 100, 500 or 1000 items, optionally forgets them after a day, a week or a month

## Keys

| Key | Action |
|---|---|
| ⌥V | Open or close the panel (can be changed in Settings) |
| ↑ ↓ / click | Select |
| Return or ⌘V | Paste |
| ⇧⌘V | Paste as plain text |
| ⌘C or double-click | Copy, then paste wherever you want |
| ⌘1 … ⌘9 | Paste the nth item |
| ⌘P | Pin |
| ⌘⌫ / ⌘Z | Delete / undo |
| Tab | Next filter |
| Esc | Clear the search, then close |

## Build

Requires macOS 14 and the Xcode command line tools.

```sh
./build.sh            # builds build/Drawer.app
./build.sh --install  # copies it to /Applications and launches it
```

On first launch, allow Drawer in **System Settings › Privacy & Security › Accessibility** so it can paste for you. Without it, Drawer still copies the item and you paste it yourself.

Self-test: `swift build && .build/debug/Drawer --selftest`

## Data

History lives in `~/Library/Application Support/Drawer/` (`items.json` and an `images/` folder), unencrypted. It is protected by FileVault if you use it and included in Time Machine backups.

## License

MIT. Made by [Drayk0](https://github.com/Drayk0).
