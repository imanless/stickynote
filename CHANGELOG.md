# Changelog

All notable changes to StickyNote are listed here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.9.0] - 2026-12-30

### Changed

- Add to Notes keeps checklists, and bold, italic and underlined text. It now saves straight to
  Notes. The first time, macOS asks whether StickyNote may control Notes. If you don't allow it, you
  get Notes' own panel as before.
- Saving a note again updates its copy in Notes instead of adding another one. If the copy was
  changed in Notes, StickyNote asks before replacing it. A change made on another device counts once
  Notes on this Mac has it.

## [0.8.1] - 2026-12-29

### Changed

- Updates are now installed with Sparkle 2.10.1, which has small fixes.

## [0.8.0] - 2026-12-29

### Added

- Checklists. Click the checklist button in a note's title bar or press ⇧⌘L, then click a circle to
  check off an item.
- Checklists copied to another note stay checklists. Other apps get them as text, such as "- [ ] milk".

### Fixed

- Changes made with Undo and Redo are now saved. Before, text brought back with ⌘Z was lost if you
  quit right after.

## [0.7.0] - 2026-10-21

### Added

- Add to Notes… saves a copy of a note in Apple's Notes app. It's in the note's palette, and in
  the File menu.

## [0.6.0] - 2026-10-16

### Added

- Words within a note can have their own font and size. Select them, then right-click and
  choose Font or Size, or use the Format menu. "Same as Note" changes them back.
- Text copied from one note to another keeps its fonts.

## [0.5.1] - 2026-10-16

### Fixed

- Released copies now use the current macOS look on macOS 26, for example in the Font and Size
  menus. They were built with an older Xcode than local builds.

## [0.5.0] - 2026-10-16

### Added

- Each note can have its own font and text size. Click the note's palette button and choose
  them below the colors; "Default" follows the font and size set in Settings.
- Note → Bigger (⌘+) and Smaller (⌘-) change the text size of the current note.

## [0.4.0] - 2026-10-16

### Changed

- The palette button now shows the note colors themselves instead of a list of their names.
  Click a color to use it; the current one has a checkmark.

## [0.3.0] - 2026-10-16

### Added

- StickyNote now updates itself. It checks for new versions about once a day, after asking
  permission, and installs them in place. Use StickyNote → Check for Updates… to check at any
  time, or turn automatic checks off in Settings. Earlier versions have to be updated by
  downloading this one manually.

## [0.2.0] - 2026-10-16

### Changed

- New notes are kept on top of other windows by default. Turn this off in Settings with
  "Keep new notes on top".

## [0.1.0] - 2026-10-16

### Added

- Keep on Top: pin a note above all other windows, on every desktop and over full-screen apps.
- Bold, italic, underline and strikethrough from the right-click menu, the Format menu, or ⌘B / ⌘I / ⌘U.
- Settings window (⌘,) to choose the font and text size for all notes.
- Six note colors.
- Notes save automatically and reopen where you left them.

[Unreleased]: https://github.com/imanless/stickynote/compare/v0.9.0...HEAD
[0.9.0]: https://github.com/imanless/stickynote/compare/v0.8.1...v0.9.0
[0.8.1]: https://github.com/imanless/stickynote/compare/v0.8.0...v0.8.1
[0.8.0]: https://github.com/imanless/stickynote/compare/v0.7.0...v0.8.0
[0.7.0]: https://github.com/imanless/stickynote/compare/v0.6.0...v0.7.0
[0.6.0]: https://github.com/imanless/stickynote/compare/v0.5.1...v0.6.0
[0.5.1]: https://github.com/imanless/stickynote/compare/v0.5.0...v0.5.1
[0.5.0]: https://github.com/imanless/stickynote/compare/v0.4.0...v0.5.0
[0.4.0]: https://github.com/imanless/stickynote/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/imanless/stickynote/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/imanless/stickynote/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/imanless/stickynote/releases/tag/v0.1.0
