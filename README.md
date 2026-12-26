<img src="docs/icon.png" width="96" alt="">

# Drawer

A small, native clipboard history for macOS. Press **⌥V** and a panel opens next to your text cursor with everything you copied: text, links, images and files.

No account. Everything you copy stays on your Mac. The only network request Drawer makes is a daily check for a new version on GitHub, which you can turn off in Settings.

[**Download for Mac**](https://github.com/Drayk0/drawer/releases/latest/download/Drawer.dmg) · [Français](README.fr.md)

![The Drawer panel: clipboard history on the left, preview on the right](docs/screenshot.png)

## Install

macOS 14 or later, Apple Silicon or Intel.

1. [Download Drawer.dmg](https://github.com/Drayk0/drawer/releases/latest/download/Drawer.dmg), open it and drag **Drawer** onto the Applications folder.
2. Open it. macOS blocks it the first time, because the app is not notarized by Apple. Click **Done**.
3. Go to **System Settings › Privacy & Security**, scroll down and click **Open Anyway**.

Or do it all with one command in Terminal, without that warning:

```sh
curl -fsSL https://raw.githubusercontent.com/Drayk0/drawer/main/install.sh | bash
```

Then allow Drawer in **System Settings › Privacy & Security › Accessibility** so it can paste for you. Without it, Drawer still copies the item and you paste it yourself. If you come from version 1.0, remove Drawer from that list and add it back once. Later updates keep the permission.

Drawer adds itself to your login items the first time it runs. Untick **Open at Login** in its menu if you don't want that.

## Features

- Opens next to the text cursor (or the mouse), can be dragged around
- Search ignores accents and also finds text inside screenshots (on-device OCR with Vision)
- Filters: all, text, links, images, files
- Select several items (⌘-click, ⇧-click, ⇧↑↓, ⌘A) and paste them in one go
- Pin the items you reuse; pinned items are never cleaned up
- Delete with ⌘⌫, undo with ⌘Z
- Skips password managers, concealed clipboard types and any app you add to the ignore list
- Keeps 100, 500 or 1000 items, optionally forgets them after a day, a week or a month
- Speaks English and French, following your Mac

## Keys

| Key | Action |
|---|---|
| ⌥V | Open or close the panel (can be changed in Settings) |
| ↑ ↓ / mouse | Select (the item under the pointer is selected as you move over the list) |
| Return, ⌘V or double-click | Paste |
| ⇧⌘V or ⇧Return | Paste as plain text |
| ⌘C | Copy, then paste wherever you want |
| ⌘1 … ⌘9 | Paste the nth item |
| ⌘P | Pin |
| ⌘⌫ / ⌘Z | Delete / undo |
| Tab / ⇧Tab | Next / previous filter |
| Esc | Clear the search, then close |

## Updates

Once a day, Drawer asks GitHub whether there is a new version. You choose what happens next in **Settings**:

- **Notify me** (the default): a notification that opens the release page. Nothing is installed without you.
- **Automatic**: the update is installed while the panel is closed. Your history is kept.
- **Don't check**: Drawer never uses the network.

An update is installed only if it carries the developer's signature.

## Build from source

Requires macOS 14 and Xcode 15.3 or later (or its command line tools, Swift 5.10).

```sh
./build.sh            # builds build/Drawer.app
./build.sh --install  # copies it to /Applications and launches it
./build.sh --release  # universal app, as build/Drawer.dmg and build/Drawer.zip
```

The app is signed with your Apple Development certificate if you have one, otherwise ad hoc. With an ad hoc signature macOS sees every rebuild as a new app: after rebuilding, remove Drawer from the Accessibility list and add it again.

Self-test: `swift build && .build/debug/Drawer --selftest`

## Data

History lives in `~/Library/Application Support/Drawer/` (`items.json` and an `images/` folder), unencrypted. It is protected by FileVault if you use it and included in Time Machine backups.

## Uninstall

In **Settings**, click **Uninstall Drawer…** It removes the app, its settings, its login item and its permission to paste. Your history goes to the Trash, or stays if you plan to come back.

If Drawer is already in the Trash, this removes what is left:

```sh
rm -r ~/Library/Application\ Support/Drawer
defaults delete io.github.drayk0.drawer
```

## License

[MIT](LICENSE)
