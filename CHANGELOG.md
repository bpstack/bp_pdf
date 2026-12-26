# Changelog

## 1.1.0

### New

- **Save** (`Ctrl+S`) and **Save as** (`Ctrl+Shift+S`). The first save asks for a
  name; later ones update that same file. Your original PDF is never modified.
- **Print** (`Ctrl+P`) with your annotations, fitted to the paper.
- **Recent documents** on the start screen. Reopen a document and keep editing
  its annotations. Replaces "Saved projects"; projects from 1.0.0 still appear.
- **Unsaved changes warning** before closing the app or opening another PDF.
- **Installers**: a Windows setup that needs no administrator rights, and a
  `.deb` package for Ubuntu and Debian.

### Easier to use

- Drag over an area to highlight it or cover it. A single tap still works.
- One **Move** tool scrolls, zooms and selects.
- Every tool shows its name, and colours are one tap away.
- **Edit text** button for the selected text.
- Tap the page number to jump to a page. `Esc` leaves the current tool.
- Phones: larger touch targets, and only the selected annotation moves, so
  scrolling no longer drags the others by accident.

### Fixed

- PDFs over 1 MB could occasionally never finish opening on Android.
- Exported highlights were opaque and hid the text under them.
- Exported text did not wrap as it did on screen.
- 100 % zoom showed pages at 75 % of their real size on desktop.
- The mouse wheel did not scroll over the page.
- Thumbnails could belong to the previously opened document.
- Choosing a damaged file broke the document that was already open, and the
  file was reported as password-protected.

### Good to know

- Saved PDFs contain each page as an image, so their text cannot be selected.
- On desktop, recent documents remember where the PDF is. If you move or delete
  it, the entry can no longer be opened.

## 1.0.0

First public release.
