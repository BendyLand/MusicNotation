# Notation

A lightweight desktop music notation and engraving editor written in Odin with SDL2 and OpenGL 3.3.

> **Status:** Early work in progress.

## Features

- **SMuFL Engraving:** Hardware-accelerated 2D page rendering using `Bravura.otf` glyph atlases.
- **Interactive Note Entry:** Finale-style ghost cursor with beat snapping, chord stacking, automatic rest splitting, and accidental overrides.
- **TOML Score Serialization:** Custom zero-dependency TOML parser and compact pipe-delimited measure/voice notation format (`demo.toml`).
- **Vector PDF Export:** Native PDF 1.4 generation (`score.pdf`) using outlined Bézier glyph paths and vector staff geometry.

## Requirements & Build

- [Odin](https://odin-lang.org/) compiler
- SDL2 & OpenGL 3.3 development libraries
- `Bravura.otf` placed in the project root

```sh
# Build and run with Odin directly
odin run src -out:notation

# Or via lash
lash run

# Cross-compile optimized (-o:speed) release .tar.gz bundles into dist/ (requires Zig)
lash dist
# or: ./scripts/build_releases.sh v0.1.0
```

## Controls

| Input | Action |
| :--- | :--- |
| **Left Click / Drag** | Select measure (Select mode) / Place note or click placed note to select & edit it (Note Entry) / Erase placed notes (Eraser mode) / Drag barlines, note handles, & dynamic markings (Reposition mode) |
| **Right / Double Click (Handle Box)** | Open numeric X/Y coordinate & barline style popup in Reposition mode |
| **Right Drag / Scrollbar Drag** | Pan canvas freely or scroll along active horizontal/vertical scrollbar |
| **Mouse Wheel** | Scroll score vertically (Vertical Pages) or horizontally (Horizontal Pages / Scroll View); hold `Ctrl` for opposing axis |
| **`Shift + Mouse Wheel`** | Zoom in / out around cursor (`0` to reset camera, `Home` / `End` to jump to start / end) |
| **`W` / Toolbar View Buttons** | Switch between Vertical Pages, Horizontal Pages, and continuous Scroll View |
| **`Tab`** | Toggle Select and Note Entry modes (`Shift + Tab` or `M` for Reposition mode) |
| **`E` / Toolbar Eraser Button** | Toggle Eraser mode (click or drag placed notes to remove them) |
| **`Up` / `Down` (Selected Note)** | Step selected note pitch up or down on the staff (`Shift + Up/Down` for octave; `Left/Right` to walk notes) |
| **`M`** | Toggle Reposition mode (drag barlines to reflow, note handles horizontally, or dynamic markings/hairpin endpoints in 2D) |
| **`B` / Toolbar Barline Button** | Open graphical barline picker popup menu (Single Thin, Single Thick, Double Thin, Final, Double Thick, Dashed, Forward Repeat, End Repeat, Start/End Repeat, Invisible) |
| **`D` / Toolbar Dynamics Button** | Open graphical dynamics picker (`ppp`–`fff`, `fp`, `sfz`, `<`, `>`, `cresc.`, `dim.`, `decresc.`); applies to selected measures or enters interactive click/drag placement |
| **`1` – `6`** | Switch to Note Entry with Whole, Half, Quarter, 8th, 16th, or 32nd duration |
| **`R`** | Toggle rest input |
| **`.` / Toolbar Dot Button** | Toggle dotted note / rest duration |
| **`-` / `N` / `=`** | Apply/toggle Flat, Natural, or Sharp on selected note, or toggle accidental override in Note Entry |
| **`Backspace` / `Delete`** | Remove selected note, pop last entry (Note Entry), clear measure (Select), or reset hovered barline/note/dynamic offset (Reposition) |
| **`Ctrl + S`** | Save score to `demo.toml` |
| **`Ctrl + E` / `Ctrl + P`** | Export page to `score.pdf` |
| **Hold `Ctrl` (Hover Toolbar)** | Show toolbar button help label |
| **`Escape`** | Exit Note Entry / Clear selection / Quit |

## License

See [LICENSE](./LICENSE) for details.
