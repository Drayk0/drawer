# Drawer

A small, native clipboard history for macOS. Press **⌥V** and a panel opens next to your text cursor with everything you copied: text, links, images and files.

No account. Everything you copy stays on your Mac. The only network request Drawer makes is a daily check for a new version on GitHub, which you can turn off in Settings.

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
- Tells you when a new version is out (a notification and a line in the menu; nothing is downloaded or installed for you)

## Keys

| Key | Action |
|---|---|
| ⌥V | Open or close the panel (can be changed in Settings) |
| ↑ ↓ / mouse | Select (the item under the pointer is selected as you move over the list) |
| Return or ⌘V | Paste |
| ⇧⌘V or ⇧Return | Paste as plain text |
| ⌘C or double-click | Copy, then paste wherever you want |
| ⌘1 … ⌘9 | Paste the nth item |
| ⌘P | Pin |
| ⌘⌫ / ⌘Z | Delete / undo |
| Tab / ⇧Tab | Next / previous filter |
| Esc | Clear the search, then close |

## Build

There is no prebuilt download yet: you build Drawer yourself. It requires macOS 14 and Xcode 15.3 or later (or its command line tools, Swift 5.10).

```sh
./build.sh            # builds build/Drawer.app
./build.sh --install  # copies it to /Applications and launches it
```

On first launch, allow Drawer in **System Settings › Privacy & Security › Accessibility** so it can paste for you. Without it, Drawer still copies the item and you paste it yourself.

The app is signed with your Apple Development certificate if you have one, otherwise ad hoc. With an ad hoc signature macOS sees every rebuild as a new app: after rebuilding, remove Drawer from the Accessibility list and add it again.

Drawer adds itself to your login items the first time it runs. Untick **Open at Login** in its menu if you don't want that.

Self-test: `swift build && .build/debug/Drawer --selftest`

## Data

History lives in `~/Library/Application Support/Drawer/` (`items.json` and an `images/` folder), unencrypted. It is protected by FileVault if you use it and included in Time Machine backups.

## Uninstall

Quit Drawer, then delete `/Applications/Drawer.app` and `~/Library/Application Support/Drawer/`. To also forget its settings: `defaults delete io.github.drayk0.drawer`. Remove it from **System Settings › General › Login Items** if it is still listed.

## License

MIT. Made by [Drayk0](https://github.com/Drayk0).
