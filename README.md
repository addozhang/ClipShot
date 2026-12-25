# ClipShot

[![macOS 14+](https://img.shields.io/badge/macOS-14.0%2B-000000?logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white)](https://swift.org/)
[![Zero Permissions](https://img.shields.io/badge/Permissions-Zero%20Required-22c55e)](#why-clipshot)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

A native, lightweight, open-source macOS screenshot annotation editor that requires **zero system privacy permissions** — no Screen Recording, no Accessibility, and no admin rights needed.

Keep using macOS's built-in screenshots (`⌘⌃⇧4` or `⌘⇧5` → Clipboard). ClipShot automatically detects pure screenshot images on your clipboard, pops a CleanShot X-style **Quick Access Overlay** card in the corner, and lets you annotate, redact, spotlight, crop, pin, drag, and copy back with zero friction.

[简体中文](README_zh.md)

---

## Preview

### Editor Window

![ClipShot Editor](docs/images/editor-preview.png)

### Annotation & Redaction Showcase

![ClipShot Annotations Showcase](docs/images/annotations-showcase.png)

---

## Why ClipShot?

On locked-down corporate Macs without admin privileges, third-party screenshot tools cannot be granted Screen Recording permission. ClipShot cleanly decouples **capture** (handled natively by macOS) from **editing** (handled locally by ClipShot).

- **Zero Privacy Permissions**: Never imports or calls `ScreenCaptureKit`, `CGWindowListCreateImage`, `CGEvent.tapCreate`, or `AXIsProcessTrusted`. Installs directly to `~/Applications` without admin rights.
- **Smart Clipboard Monitoring**: Accepts pure macOS screenshots (`PNG`/`TIFF`), while automatically filtering out text, Finder file copies (`public.file-url`), web-copied images (`public.html`/`public.url`, optional toggle), transient pasteboard items, and ClipShot's own copies.
- **Optional Folder Watcher**: Can also watch a dedicated screenshot folder (e.g., `~/Pictures/Screenshots`) via `DispatchSource`.
- **Quick Access Overlay**: Non-activating, stackable frosted-glass corner cards with hover-to-pause auto-dismiss, drag-out sharing (`public.file-url` + `public.png` for Slack, WeChat, Feishu, Notion, Chrome, and Finder), and quick Edit / Save / Pin / Close buttons.
- **Pin Reference Windows**: Borderless always-on-top windows with scroll-wheel zoom (25%–400%), opacity slider, double-click to edit, context menu, and `Esc` to close.
- **Full Vector Annotation Editor**:
  - Select/move/resize, Arrow, Rectangle (hollow/filled), Ellipse (hollow/filled), Line, smooth Pen, multiply-blended Highlighter, inline Text (with optional pill background), Redaction (Pixelate / Gaussian Blur / Solid), Step Counter badges (`1, 2, 3…`), even-odd Spotlight dimming, and Crop with rule-of-thirds overlay.
  - Full snapshot Undo/Redo (`⌘Z` / `⌘⇧Z`).
  - **Persistent Editing Preferences**: Automatically remembers your last-used tool (excluding temporary Crop), color, stroke width, redaction style & intensity, fill toggle, text size & background, spotlight dim opacity, export scale (`1x`/`2x`), and format (`PNG`/`JPG`) across windows and app restarts. Selecting an existing annotation temporarily reflects its attributes without overwriting your saved defaults.
  - **Retina Export Control**: Toggle `1x` (72 DPI) / `2x` (144 DPI) and `PNG` / `JPG` with a live pixel readout.
  - **Zero-Friction Completion**: Press `⌘C` or `⌘↵` to copy the rendered image, close the editor, and dismiss the matching overlay card.
- **Privacy-First History**: Keeps the last 20 captures in memory by default (cleared on quit). Optionally toggle disk caching (`~/Library/Caches/com.clipshot.app/history/`) and clear history anytime.
- **Automatic Bilingual UI**: Follows system language (English / 简体中文).

---

## Keyboard Shortcuts

| Shortcut | Action |
| --- | --- |
| `V` | Select / Move / Resize |
| `A` | Arrow |
| `R` | Rectangle |
| `O` | Ellipse |
| `L` | Line |
| `P` | Pen |
| `H` | Highlighter |
| `T` | Text (double-click existing text to re-edit) |
| `B` | Redact (Pixelate / Blur / Solid) |
| `N` | Step Counter Badge (`1, 2, 3…`) |
| `S` | Spotlight |
| `C` | Crop (`Return` to apply, `Esc` to cancel) |
| `⌘Z` / `⌘⇧Z` | Undo / Redo |
| `⌘C` / `⌘↵` | Copy & close editor |
| `⌘S` | Save image to file |
| `⌘+` / `⌘-` / `⌘0` | Zoom In / Out / Fit |
| `Delete` | Delete selected annotation |
| `Esc` | Cancel crop / Deselect / Close editor or Pin window |

*(Single-key shortcuts are automatically disabled while editing inline text.)*

---

## Requirements

- macOS 14.0 (Sonoma) or later
- Apple Silicon (`arm64`)
- Xcode or Command Line Tools (to build from source)

## Build & Install (No Admin Required)

```bash
git clone https://github.com/addozhang/ClipShot.git
cd ClipShot
chmod +x scripts/build-app.sh
./scripts/build-app.sh --install
```

This builds a release binary, generates `AppIcon.icns`, assembles and ad-hoc signs `dist/ClipShot.app`, and installs it to `~/Applications/ClipShot.app`.

Run tests:

```bash
swift test
```

## Recommended Workflow

1. Launch `~/Applications/ClipShot.app` (runs quietly in the menu bar — no Dock icon).
2. Press `⌘⇧5` → **Options** → **Save to: Clipboard** (or use `⌘⌃⇧4` directly).
3. Take a screenshot → ClipShot's corner overlay card appears immediately:
   - Paste straight away (`⌘V`) if no editing is needed.
   - Drag the card directly into Slack / Feishu / WeChat / Notion / Finder.
   - Click the card to annotate, redact, spotlight, or switch `1x`/`2x`, then press `⌘C` / `⌘↵`.

## Architecture

```
Sources/
  ClipShotCore/          # Pure core library (models, settings, filtering, history, renderer, L10n)
  ClipShot/              # AppKit + SwiftUI menu bar app, overlay, pin windows, editor canvas
Tests/
  ClipShotCoreTests/     # Unit & visual rendering tests (filtering, geometry, CoreImage/CG, persistence)
scripts/
  generate-icon.swift    # Procedural macOS squircle icon generator
  build-app.sh           # Release build, icon generation, .app bundling, ad-hoc signing & install
```

## License

[MIT](LICENSE)
