# PKbrain
## 🔥 V4 - MAJOR UPDATE

![Project icon](icon.png)

version **2026.12.32** — [Changelog](CHANGELOG.md)

[🇬🇧 EN](README_en.md) · [🇫🇷 FR](README.md)

[![Ko-fi](https://img.shields.io/badge/Ko--fi-Support%20PK-FF5E5B?logo=ko-fi&logoColor=white)](https://ko-fi.com/pouark)

✨ Native macOS notes app inspired by PKbrain lineage, with inline calculation, command palette, and advanced shortcut management.

![PKbrain clipboard drawer](store/website/assets/drawer.png)

![PKClipboard — per-application history, clipboard and notes together](store/website/assets/library.png)

## ✅ Features
- **Individual edge tabs**: drag a note by its title bar to the left or right edge, or choose a side from the menu next to its title. Drag its colored tab up or down or across to the other side. Click it or pull it inward to return the note to the center. The side, display, and height are remembered.
- Native macOS port (SwiftUI/AppKit) inspired by PKbrain lineage.
- Command palette (`Cmd+K`) with:
  - title/content search
  - keyboard navigation
  - note opening
  - note creation
  - Preferences / About actions
- Editable keyboard shortcuts in preferences (modifier + key).
- Two configurable global shortcuts:
  - focus last note
  - create new note
- Live menu shortcut refresh when settings change.
- Inline calculator in notes:
  - real-time evaluation
  - per-line variables
  - unit conversions
  - expression parsing inside editor
- Automatic inline icons:
  - `developer-icons` catalog integration
  - icon insertion after recognized words
  - 300+ technical icons available
- Inline calculator toggle in settings.
- Enhanced editing engine:
  - list toggle
  - monospace toggle
  - zoom in/out/reset
  - typing effects
- Notes list window (active notes + trash).
- Restore notes from trash.
- Note archiving: an archived note leaves the desktop without being deleted — it no longer reopens at launch or via “Show all notes”, and stays viewable/restorable from the Archives view of the All Notes window.
- macOS 14+ widgets: WidgetKit extension with a chosen, explicitly allowed note and small/medium/large sizes. A signed extension and shared App Group are required; the ad-hoc build does not enable widgets. Status, prerequisites and validation: [docs/WIDGETS.md](docs/WIDGETS.md).
- Color/theme system:
  - color picker
  - automatic text contrast
  - color previews
- Global clipboard drawer:
  - Settings → Drawer: **Hidden / Original / Wave** strip — Hidden frees up the height, Original is discreet, Wave rolls a real animated wave; respects Reduce Motion
  - captures text, URLs, images, files, and hex colors
  - persistent history in the storage folder
  - source app icon for each item
  - instant search + type filters
  - source, type, and favorites filters
  - pinned block at the head, favorites, lock, per-item delete
  - full keyboard navigation
  - `Enter` and `Cmd+V` paste the selected card into the last active external app
  - direct paste verified from both the drawer and the standard `PKClipboard` window
  - reliable target-app restoration before injecting `Cmd+V`
  - `Cmd+Enter` converts the item to a note
  - full image preview without crop + lightbox
  - QuickLook for files
  - smart color preview with Hex/RGB/HSL/OKLCH
  - configurable drawer position: top, bottom, left, right
  - top position flush with the macOS menu bar, without a visible gap
  - clipboard-card context menu: pin, add to favorites, lock, copy, convert to note, or delete
- Persistence/storage:
  - Markdown-first per-note storage
  - JSON sidecar note version history
  - legacy JSON -> Markdown migration
  - duplicate consolidation
  - canonicalization/cleanup
- Data operations:
  - import/export
  - duplicate/backup archiving
  - automatic backups to a chosen folder, on a configurable interval, with timestamped snapshots
  - settings shell shared across PK apps (same rendering as PKmonitor): 220 pt sidebar with deep setting search (targeted highlight), APP / NOTES / PK PROJECTS groups, language flags (instant switch FR/EN/IT/DE/ES), version in the footer
  - General, Shortcuts, Lab, Stickies, PKClipboard, Drawer, Credits, Project Library, Support and About sections; About shows the installed version, exact Stable/Dev build status and a freshly checked update feed
  - Credits separates upstream resources from interface inspirations; Project Library and Support have their own dedicated pages
  - in-app Sparkle updates with Stable/Dev channels; right-click the menu bar icon for a compact Settings / Support on Ko-fi / Check for Updates / About / Quit menu, with the installed version in its footer
  - open storage folder in Finder
- Internationalization:
  - 5 languages: English, French, Spanish, German, Italian
  - all interfaces fully translated (views, settings, alerts, sidebar, context menus)
  - runtime language selection in preferences, applied on restart
- Window management:
  - native floating command palette behavior
  - focus restoration after closing palette
  - notes hidden at launch by default; the “Reopen notes at launch” option restores previously open notes
- Native menu bar integration:
  - quick actions
  - Dock icon click: show / hide all notes; right-click: same toggle with matching labels
  - settings/about/restart/quit access
- Standalone app:
  - `PKwindowsManagement/` contains the dedicated window management app
  - launch with `cd ../PKwindowsManagement && swift run`
  - use it to test snap shortcuts outside `PKbrain`
- Repository refactor:
  - `PKbrain/` for app source
  - `submodules/jorts` for upstream inspiration
  - `submodules/developer-icons` for technical icon source assets
  - `releases/` for artifacts

## 🧠 Usage
- Dev run: `./src/run-dev.sh`
- Open command palette: `Cmd+K`
- Open preferences: `Cmd+,`
- Global shortcuts (defaults, configurable):
  - `Cmd+Shift+Space`: focus last note
  - `Ctrl+Shift+Space`: create new note
  - `Ctrl+Option+V`: open / close the clipboard drawer
  - `Cmd+Option+V`: open `PKClipboard` (standard window)
- Spotlight / Raycast / Alfred integration (URLs):
  - New note: `pkbrain://new`
  - Reopen last note: `pkbrain://last`
  - Show notes list: `pkbrain://list`
  - Open clipboard: `pkbrain://clipboard`
- Default storage folder: `~/Documents/PKbrain/`

### Clipboard drawer
- Toggle: `Ctrl+Option+V` (configurable, no conflict with history managers that use `Cmd+Shift+V`)
- Open `PKClipboard` (standard window): `Cmd+Option+V`
- Navigation: left/right arrows
- `Enter`: copy, paste into the last active external app, and close the drawer or hide `PKClipboard`
- `Cmd+V`: copy and paste the selected card directly into the last active external app
- `Cmd+C`: copy the selected card to the system clipboard
- Right-click a card: pin, add to favorites, lock, copy, convert to note, or delete
- Pin: the card joins the block at the head of the strip (most recently pinned first) and is never purged; the star marks a favorite, kept through purges, available through the Favorites filter, without moving the card
- `Cmd+Enter`: convert to note
- Filters: text, URL, image, file, color, source, favorites
- Colors: copying `#2C3861` creates a color card with:
  - Hex: `#2C3861`
  - RGB: `44, 56, 97`
  - HSL: `226, 38, 28`
  - OKLCH: computed automatically

> Direct paste requires the macOS **Accessibility** permission for PKbrain. macOS prompts on the first paste; permission can also be managed in **System Settings > Privacy & Security > Accessibility**.

## ⚙️ Settings
- Shared PK settings shell (sidebar, deep search, language flags, version footer) — General shown by default (language, accessibility, storage, import/export).
- Clipboard, drawer, stickies, shortcuts, and lab preferences.
- About: installed version, exact Stable/Dev channel status, in-app Sparkle updates, and credits for inspirations.
- Inline calculator on/off.
- Clipboard drawer position.
- Automatic backups to a chosen folder, with a configurable interval.

## 🧾 Commands
- `./src/run-dev.sh`: build + package + run
- `swift build`: SwiftPM build

## 📥 Install

The [presentation site](store/website/) is a bilingual FR/EN landing page (automatic language detection, remembered manual switch) that presents the app with regenerable native captures — see `store/README.md`. The `store/website/` folder is fully self-contained: upload its whole content to any host. Listing material (copy, banners, screenshots) lives in `store/app-store/`. Local preview: `python3 -m http.server 8000 --directory store/website`, then open `http://localhost:8000/`.

```sh
brew install --cask mondary/tap/pkbrain
```

Or download straight from the terminal:

```sh
curl -LO https://github.com/mondary/PKbrain/releases/latest/download/PKbrain-2026.09.7.dmg
```

(The `releases/latest/download` URL always points to the latest version.)

## 📦 Build & Package
- `scripts/build_macos.sh` rebuilds the local `.app` bundle in `dev` mode.
- `scripts/package_macos.sh` rebuilds the local `.app` bundle in `release` mode.
- The test bundle is generated at `releases/PKbrain.app`.
- The official copy can be placed at `/Applications/PKbrain.app`.
- `dist` points to `../releases`.
- SwiftPM target path: `src/macos/PKbrain`.

## 🧪 Install (Antigravity)
- Not used for this project at this stage.

## 🧾 Changelog
- `182f57a`: inline icons added to notes.
- `d06eea4`: major repository layout refactor (`PKbrain/`, `submodules/jorts`, `releases`).
- `f9c95c5`: configurable global shortcuts + unified dev run + default storage updates.
- `45a7297`: new shortcuts + translation updates.
- `8e97ab3`: command palette added.
- `0aedc51`: inline calculation features added.

## ☕ Support
PKbrain is free and open source. If you find the app useful, [buy me a coffee on Ko-fi](https://ko-fi.com/pouark) — it helps a lot. ☕

## 🔗 Links
- Upstream inspiration (Jorts): https://github.com/elly-code/jorts
- Calculation inspirations:
  - https://github.com/bornova/numara-calculator
  - https://github.com/teamxenox/caligator
- FR README: [README.md](README.md)
