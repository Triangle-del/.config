# tui-viewer

A high-performance, terminal-based document viewer for PDF, EPUB, DOCX, and HTML files. Optimized for speed and visual clarity, with specialized support for modern terminals like Alacritty, WezTerm, and Kitty.

## Features

- **Multi-Format Support**: Read PDF, EPUB, DOCX, and HTML documents directly in your terminal.
- **Robust Outline Repair**: Automatically repairs and parses corrupted PDF Table of Contents using a multi-layered approach (mutool fallback + subprocess isolation).
- **Optimized for Alacritty**: Uses **UeberzugPP** for high-resolution image overlays and a custom **2x2 Quadrant Renderer** fallback for crisp visual content without native graphics protocols.
- **Resilient UI**: Built-in signal handling and isolated parsing prevents terminal lockups and garbled output even when handling corrupted files.
- **High-Fidelity Rendering**: Supports Kitty, Sixel, and iTerm2 graphics protocols for the best possible image quality in supported terminals.
- **Smart Reading Modes**: 
    - **Text Mode**: Perfectly crisp native terminal text with reflow support.
    - **Image Mode**: Full-page high-resolution rendering (great for math, diagrams, and scanned PDFs).
    - **Auto Mode**: Intelligently switches based on page content.
- **Vietnamese Search Support**: Full UTF-8 support for searching text and fuzzy-finding files, including complex multi-byte characters.
- **Advanced Navigation**:
    - Table of Contents (ToC) support.
    - Dual-page viewing (Vertical/Horizontal).
    - Half-page navigation (Space/Shift-Space).
    - Page jumping and search hitting.
- **Reading Comfort**: Smart dark mode (HSL-based color inversion) and simple color inversion.
- **LaTeX Workflow**: Automatically reloads the document when the file changes on disk.

## Installation

### Dependencies

1. **Go**: Required to build the binary (1.26+ recommended).
2. **MuPDF (libmupdf-dev)**: Required for document parsing and rendering.
3. **mutool**: (Highly Recommended) Found in `mupdf-tools`. Used for robust Table of Contents extraction from corrupted PDFs.
4. **UeberzugPP**: (Optional but Recommended for Alacritty) For high-resolution image overlays.

### Build

```bash
go build -o tui-viewer
```

## Usage

```bash
# Open a specific file
./tui-viewer paper.pdf

# Open a directory to browse documents
./tui-viewer ~/Documents

# Start with a broad search of common directories
./tui-viewer
```

## Keybindings

### Navigation
- `j`, `Space`, `Down` : Next page / scroll down
- `k`, `Up`            : Previous page / scroll up
- `g`                  : Go to specific page
- `c`                  : Show Table of Contents
- `>` / `<`            : Next / Previous chapter
- `b`                  : Back to file picker

### Search
- `/`                  : Search text in document
- `n`                  : Next search result
- `N`                  : Previous search result

### Display
- `t`                  : Toggle view mode (Auto/Text/Image)
- `f`                  : Cycle fit modes (Height/Width/Auto)
- `i`                  : Toggle smart dark mode (preserves hue)
- `D`                  : Toggle simple dark mode (invert colors)
- `2`                  : Cycle dual-page modes (Off/Vertical/Horizontal/Half)
- `+` / `-`            : Zoom in / Zoom out
- `r`                  : Refresh display (re-detect cell size)

### Other
- `h`                  : Show help
- `d`                  : Show debug info (terminal dimensions, cell size)
- `S`                  : Open current document in **Skim** (macOS)
- `P`                  : Open current document in **Preview** (macOS)
- `O`                  : Reveal file in Finder (macOS)
- `q`                  : Quit

## Configuration

The tool saves per-document configurations (zoom level, dark mode, fit mode, crop settings) automatically in `~/.config/docviewer/`. These are stored using MD5 hashes of the absolute file paths to ensure your preferences are preserved when you return to a document.

### External Control (FIFO)

The viewer creates a control FIFO at `/tmp/docviewer_[hash].ctrl`. You can send page numbers to this file from external scripts to trigger jumps:

```bash
echo "42" > /tmp/docviewer_abcdef12.ctrl
```
