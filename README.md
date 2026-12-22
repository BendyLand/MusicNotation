# Notation

A lightweight desktop music notation and engraving editor written in Odin with SDL2 and OpenGL 3.3.

> **Status:** Early work in progress.

## Features

- **SMuFL Engraving:** Hardware-accelerated 2D page rendering using `Bravura.otf` glyph atlases, automatic beaming, curved ties & slurs, articulations, dynamics, and isolated part views.
- **Interactive Note Entry & Playback:** Finale-style ghost cursor with beat snapping, chord stacking, automatic rest splitting, expressive physical-modeling synthesis (legato/portamento retargeting, waveguides, body formants, dynamics swells), tempo markings, and repeat-aware playback.
- **TOML Score Serialization:** Custom zero-dependency TOML parser and compact pipe-delimited measure/voice notation format (`FORMAT.md`).
- **Vector PDF Export:** Native PDF 1.4 generation using outlined Bézier glyph paths, tapered Bézier ties/slurs, and vector staff geometry.

## Requirements & Build

- [Odin](https://odin-lang.org/) compiler
- SDL2 & OpenGL 3.3 development libraries
- `Bravura.otf` placed in the project root

```sh
# Build and run with Odin directly
odin run src -out:notation

# Or via lash
lash run

# Run headless unit & round-trip test suite (with leak tracking)
odin test src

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
| **Mouse Wheel** | Zoom in / out around cursor (`0` to reset camera, `Home` / `End` to jump to start / end) |
| **`Shift + Mouse Wheel`** | Scroll score vertically |
| **`Ctrl + Mouse Wheel`** | Scroll score horizontally |
| **`W` / Toolbar View Buttons** | Switch between Vertical Pages, Horizontal Pages, and continuous Scroll View |
| **`Tab`** | Toggle Select and Note Entry modes (`Shift + Tab` or `M` for Reposition mode) |
| **`E` / Toolbar Eraser Button** | Toggle Eraser mode (click or drag placed notes to remove them) |
| **`Up` / `Down` (Selected Note)** | Step selected note pitch up or down on the staff (`Shift + Up/Down` for octave; `Left/Right` to walk notes) |
| **`M`** | Toggle Reposition mode (drag barlines to reflow, note handles horizontally, or dynamic markings/hairpin endpoints in 2D) |
| **`B` / Toolbar Barline Button** | Open graphical barline picker popup menu (Single Thin, Single Thick, Double Thin, Final, Double Thick, Dashed, Forward Repeat, End Repeat, Start/End Repeat, Invisible) |
| **`A` / Toolbar Articulations Button** | Open graphical articulations picker (Staccato, Staccatissimo, Tenuto, Accent, Marcato & combinations); applies to selected note/range or arms interactive tool |
| **`S` / Toolbar Slur Button** | Open graphical slur & portamento picker (`Slur`, `Slur Above`, `Slur Below`, `Portamento`); applies to selected range or enters interactive click/drag placement |
| **`D` / Toolbar Dynamics Button** | Open graphical dynamics picker (`ppp`–`fff`, `fp`, `sfz`, `<`, `>`, `cresc.`, `dim.`, `decresc.`); applies to selected measures or enters interactive click/drag placement |
| **`V` / Toolbar Parts Button** | Open part management & isolated part view menu (add, remove, drag-reorder parts, or isolate a part) |
| **`Ctrl + T` / Toolbar Tempo Button** | Open score / measure-range quarter-note Tempo (BPM) popup |
| **`1` – `6`** | Switch to Note Entry with Whole, Half, Quarter, 8th, 16th, or 32nd duration |
| **`R`** | Toggle rest input |
| **`.` / Toolbar Dot Button** | Toggle dotted note / rest duration |
| **`T` / Toolbar Tie Button** | Toggle tie on selected note, tie consecutive matching pitches in selection, or toggle auto-tie in Note Entry |
| **`-` / `N` / `=`** | Apply/toggle Flat, Natural, or Sharp on selected note, or toggle accidental override in Note Entry |
| **`Ctrl + Z` / `Ctrl + Y`** | Undo / Redo (`Ctrl + Shift + Z` also redoes) |
| **`Backspace` / `Delete`** | Remove selected note, pop last entry (Note Entry), clear measure (Select), or reset hovered barline/note/dynamic/slur offset (Reposition) |
| **`Ctrl + S`** | Save score to `<title>.toml` (or opened file path) |
| **`Ctrl + E` / `Ctrl + P`** | Export score (or isolated part) to `<title>.pdf` |
| **Hold `Ctrl` (Hover Toolbar)** | Show toolbar button help label |
| **`Escape`** | Exit Note Entry / Clear selection / Quit |

## License

See [LICENSE](./LICENSE) for details.
