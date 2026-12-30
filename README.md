# StickyNote

Sticky notes for macOS that can stay on top of other windows.

![Four sticky notes floating above a document on a Mac](docs/images/stickynote.png)

[Download the latest version](https://github.com/imanless/stickynote/releases/latest). It's free and
needs macOS 14 or later. See [Installing](#installing) for how to open it the first time.

<table>
  <thead>
    <tr>
      <th width="50%">Stays on top</th>
      <th width="50%">Checklists</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td><img src="docs/images/pin.png" alt="A pinned note stays in front of a document, an unpinned one goes behind it"></td>
      <td><img src="docs/images/checklist.png" alt="Three lines become a checklist, then two items are checked off"></td>
    </tr>
    <tr>
      <td>A pinned note stays in front of all other apps, even full-screen ones. Click the pin to unpin it.</td>
      <td>Select some lines and click the checklist button. Click a circle to check off an item.</td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr>
      <th width="50%">Text styles</th>
      <th width="50%">Colors and fonts</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td><img src="docs/images/styles.png" alt="A right-click menu makes words bold and larger, ⌘U underlines them"></td>
      <td><img src="docs/images/colors.png" alt="A note changes through its six colors"></td>
    </tr>
    <tr>
      <td>Right-click selected words to change their style, font or size. The Format menu works too.</td>
      <td>Click the palette button to pick one of six colors. You can also set the font and size of the note there.</td>
    </tr>
  </tbody>
</table>

| Save to Notes |
| --- |
| ![A checklist is added to Notes, gets another item, and the same note is updated](docs/images/notes.png) |
| Click the palette button, then Add to Notes, to copy a note to Apple's Notes app. You can check off the items there too. Do it again later to update the same note. The first time, macOS asks if StickyNote may control Notes. |

Notes are saved as you type, and they're back in the same place when you reopen the app. Pinned
notes show on every desktop. New notes start out pinned, but you can change that in Settings, along
with the default font and size.

About once a day the app checks for updates, if you allow it. It doesn't go online for anything
else.

## Installing

1. Download the `.dmg` file from the [latest release](https://github.com/imanless/stickynote/releases/latest).
2. Open it and drag StickyNote into Applications.
3. Open StickyNote.

The app isn't notarized by Apple yet, so macOS says it can't verify it when you open it for the
first time. Click Done, then go to System Settings → Privacy & Security, scroll down, and click
Open Anyway next to StickyNote. You only need to do this once.

When a new version is out, StickyNote shows what changed and installs it with one click. You can
also look for one yourself with Check for Updates… in the StickyNote menu. If your version is older
than 0.3.0, download the new `.dmg` once instead. Your notes are kept.

To check that a download is genuine, see [Verifying downloads](SECURITY.md#verifying-downloads).

## Keyboard shortcuts

| Action                    | Shortcut     |
| ------------------------- | ------------ |
| New note                  | ⌘N           |
| Keep on top               | ⇧⌘P          |
| Bold / Italic / Underline | ⌘B / ⌘I / ⌘U |
| Checklist                 | ⇧⌘L          |
| Check off an item         | ⇧⌘U          |
| Bigger / smaller text     | ⌘+ / ⌘-      |
| Note color                | ⌘1 – ⌘6      |
| Settings                  | ⌘,           |
| Delete note               | ⌘W           |

## Your notes

Notes are stored in `~/Library/Application Support/StickyNote/notes.json`. To store them
somewhere else, for example a synced folder:

```sh
defaults write io.github.imanless.StickyNote NotesFilePath ~/Dropbox/StickyNote/notes.json
```

To uninstall, delete StickyNote from Applications. To also remove your notes and settings:

```sh
rm -rf ~/Library/Application\ Support/StickyNote
defaults delete io.github.imanless.StickyNote
```

## Building from source

Requires Xcode 26 or later. Older versions down to Xcode 16.3 also build it, but the app then
uses the look from before macOS 26.

```sh
git clone https://github.com/imanless/stickynote.git
cd stickynote
make install
```

This builds the app and copies it to Applications. `make help` lists the other commands. See
[CONTRIBUTING.md](CONTRIBUTING.md) if you'd like to make changes.

## License

[MIT](LICENSE)
