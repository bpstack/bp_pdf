# Changelog

## 1.2.1

### Fixed

- Opening a PDF with *Open with* could leave the page blank on a slow or busy
  computer.
- Tapping a recent document twice could leave the app with an empty screen.
- A PDF that could not be read failed without saying so.
- Changes made while a PDF was being saved were kept in Recents as if they were
  already part of the file.
- Typing `87,5` in the zoom field set it to 875.
- Releasing a control without changing its value used up an undo step.
- Android: in landscape, the system buttons covered part of the properties panel.
- Android: an unexpected close could leave an incomplete copy of a PDF in
  Recents.
- Linux: Recents did not work on systems without the `xdg-user-dir` tool.

### Improved

- Windows: printing needs less memory.

## 1.2.0

### New

- **Open with**: on Windows (with the installer) and Linux (with the `.deb`), open
  a PDF in BP PDF straight from the file manager.
- **Pictures**: place a PNG or JPG on the page, such as a scanned signature, then
  move it, resize it, fade it or remove its white background. It is only an
  image, not a certificate-based digital signature.

### Easier to use

- Saving and printing are faster and show their progress. The window no longer
  freezes meanwhile, and long documents need far less memory.
- The thumbnails follow the page you are on.
- A tap with the drawing tool leaves a dot.
- `Ctrl+Enter` accepts a text, and `Ctrl+Shift+Z` redoes.

### Fixed

- Android: a document in Recents could no longer be opened once the system
  emptied the app's cache. Entries saved with 1.1.0 are rescued if their file
  is still there.
- Texts that went past the right edge of the page were cut in the saved PDF. Now
  they wrap, on screen too.
- A box could be made larger than the page, and then its handle was out of reach.
- Clicking outside the text window threw away what you had typed.
- `Ctrl+Shift+Z` undid instead of redoing.
- `Ctrl+S` ignored a font size you were still typing.
- Going to a page that does not exist did nothing; now it says so.
- Linux: after a file or print dialog, the next `Ctrl+S`, `Ctrl+O` or `Ctrl+P` was
  ignored.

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
