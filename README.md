# BP PDF

[![CI](https://github.com/bpstack/bp_pdf/actions/workflows/ci.yml/badge.svg)](https://github.com/bpstack/bp_pdf/actions/workflows/ci.yml)

**A local-first PDF annotation editor for Windows, Linux and Android.** Write, highlight, draw, cover and sign on top of any PDF. Everything runs on your device: no server, no accounts, no internet required.

[**Download the latest version**](https://github.com/bpstack/bp_pdf/releases/latest) · [Changelog](CHANGELOG.md) · [Privacy policy](PRIVACY.md)

![Editor with a highlighted, commented and signed document](docs/screenshots/editor-light.webp)

## Features

**Annotate**

- **Text** in five font families, with any size and a choice of colours
- **Highlight** or **cover** ("tipp-ex") any area, with adjustable colour and opacity
- **Freehand drawing** with adjustable colour and width
- **Pictures** (PNG or JPG), such as a scanned signature: move, resize, fade them or remove their white background
- **Undo and redo**; every annotation stays editable: select it to move, restyle or delete it

**Open and navigate**

- **Open with** BP PDF from the file manager (Windows installer and Linux `.deb`)
- **Thumbnails**, page jump, zoom and fit to page
- **Recent documents**: pick up where you left off, with the annotations still editable

**Save and share**

- **Save** and **Save as** to a new PDF; the original file is never modified
- **Print** with annotations, fitted to the paper
- **Share** the annotated PDF from Android
- **Unsaved changes warning** before closing or opening another document

**Light and dark themes** follow the system, and the layout adapts to desktop and phone. The interface is in Spanish.

### Good to know

- Saved PDFs contain each page as an image, so their text cannot be selected.
- A signature is a picture, not a certificate-based digital signature.
- Password-protected PDFs are not supported.

## Screenshots

| Dark theme and text styles | Start screen with recent documents |
|---|---|
| ![Dark theme with the text panel open](docs/screenshots/editor-dark.webp) | ![Start screen listing recent documents](docs/screenshots/start.webp) |

**Android**

| Annotated document | Colour and opacity | Signature as a picture |
|---|---|---|
| ![Annotated document on Android](docs/screenshots/android-editor.webp) | ![Highlight colour and opacity on Android](docs/screenshots/android-highlight.webp) | ![Signature placed on the page on Android](docs/screenshots/android-signature.webp) |

## Keyboard shortcuts

| Shortcut | Action |
|---|---|
| `Ctrl+O` | Open |
| `Ctrl+S` / `Ctrl+Shift+S` | Save / Save as |
| `Ctrl+P` | Print |
| `Ctrl+Z` / `Ctrl+Y` or `Ctrl+Shift+Z` | Undo / Redo |
| `Ctrl+Enter` | Accept the text being typed |
| `Delete` | Delete the selected annotation |
| `Esc` | Leave the current tool, then the selection |

## Download

Get the latest version from [Releases](https://github.com/bpstack/bp_pdf/releases/latest):

| System | File |
|---|---|
| Windows | `…-windows-x64-setup.exe` (installer) or `…-windows-x64.zip` (portable) |
| Ubuntu / Debian | `…-linux-amd64.deb` |
| Other Linux | `…-linux-x64.tar.gz` |
| Android | `…-android.apk` |

The Windows installer is not signed, so SmartScreen may warn you: choose
**More info**, then **Run anyway**.

### Release history

| Version | Highlights |
|---|---|
| [1.2.1](https://github.com/bpstack/bp_pdf/releases/tag/v1.2.1) | Fixes: blank page on *Open with*, saving, recent documents, Android in landscape |
| [1.2.0](https://github.com/bpstack/bp_pdf/releases/tag/v1.2.0) | Pictures and signatures, *Open with*, faster saving and printing |
| [1.1.0](https://github.com/bpstack/bp_pdf/releases/tag/v1.1.0) | Save, Save as, print, recent documents, Windows and Debian installers |
| [1.0.0](https://github.com/bpstack/bp_pdf/releases/tag/v1.0.0) | First public release: text, cover, highlight, drawing, undo and redo |

Full details in the [changelog](CHANGELOG.md).

## Tech stack

| Layer | Technology |
|---|---|
| Framework | Flutter 3.44+ / Dart 3.12+ |
| State management | Riverpod 3.x |
| PDF rendering | pdfrx 2.x (pdfium via FFI) |
| PDF export | pdf 3.x + printing 5.x |
| Immutable models | freezed 3.x |
| File picking | file_selector (official Flutter plugin) |
| Fonts embedded in export | Roboto, Open Sans, Lato, Merriweather, Source Code Pro (OFL / Apache-2.0) |

Architecture: Clean Architecture feature-first in three layers (`domain` / `data` / `presentation`). The domain layer does not import Flutter; its only external package is `freezed_annotation`.

## Platforms

| Platform | Status |
|---|---|
| Windows | ✅ **Stable** — built and tested |
| Android | ✅ **Stable** — built and tested on device (incl. reopening from Recents a PDF opened with the Android file picker / SAF) |
| Linux | ✅ **Stable** — built and tested on Ubuntu (GTK window, pdfrx/pdfium rendering, full open → annotate → save → reopen flow) |
| iOS / macOS / Web | Out of scope |

## Getting started

### Prerequisites

- Flutter stable ≥ 3.44 with Dart ≥ 3.12. The exact version this project is
  developed and tested against is pinned in [`.tool-versions`](.tool-versions)
  (`flutter 3.44.1-stable`); if you use [asdf](https://asdf-vm.com) it will pick
  it up automatically (`asdf install`).
- **Windows:** Visual Studio Build Tools 2022 with the *"Desktop development with C++"* workload + Windows Developer Mode enabled (required by pdfrx Native Assets)
- **Android:** Android Studio / SDK, accepted licenses (`flutter doctor --android-licenses`)
- **Linux:** `clang cmake ninja-build pkg-config libgtk-3-dev`

Verify your setup:

```bash
flutter doctor
```

### Run in development

```powershell
# Windows
flutter run -d windows

# Android (device or emulator connected)
flutter run -d <device-id>

# Linux
flutter run -d linux
```

### Build release

```powershell
# Windows
flutter build windows --release
# Output: build\windows\x64\runner\Release\

# Android APK
flutter build apk --release

# Android App Bundle
flutter build appbundle --release

# Linux
flutter build linux --release
```

### After editing domain entities

```bash
dart run build_runner build
```

### Before sending a change

```bash
dart run tool/verify.dart
```

It runs what CI runs: locked dependencies, up-to-date generated code, analysis,
tests and a release build for your system (Windows or Linux).

## Design principles

- **Local-first:** PDFs never leave your device
- **Original untouched:** export always creates a new file
- **No accounts, no tracking, no ads, no subscriptions**
- **100% offline**
- **Open-source dependencies only** (MIT / BSD / Apache-2.0)

## License

This project is released under the **MIT License** — see [`LICENSE`](LICENSE).

All runtime dependencies are MIT, BSD-3, or Apache-2.0. Font assets are OFL-1.1 or Apache-2.0 and may be embedded and redistributed.
