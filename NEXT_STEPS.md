# Recommended Next Steps for Notation

This roadmap is based on an audit of the ~30.5k-line Odin codebase (`src/`), the TOML v2 specification (`FORMAT.md`), sample scores (`tests/*.toml`), headless tests (`src/headless_test.odin`), and release tooling (`scripts/build_releases.sh`).

## Current State Assessment

All previously half-wired engine features are now completed end-to-end and verified under `odin test src`:
- **Strict Acyclic Package DAG:** `shared`, `visuals/toml`, `visuals/theory`, `audio/timbre`, `audio/dsp`, `visuals/layer`, `audio`, `visuals/window`, `visuals/score`, `visuals/wizard`, `visuals`, and `main` maintain unidirectional dependencies with zero circular imports.
- **Unified Screen & Print Pipeline:** `score.draw_score` drives both the OpenGL 3.3 world layer and the zero-dependency vector PDF 1.4 writer (`src/visuals/layer/pdf.odin`), including outlined Bézier SMuFL/text glyphs, tapered cubic Bézier ties & slurs (`Pdf_Curve`), sloped beams, hairpins, barlines, and metronome tempo markings.
- **Full Expressive Playback Pipeline:** `src/playback_bake.odin` and `src/audio/` connect ties, slurs (`.Legato` single-voice pitch glide retargeting), portamento slides (`.Portamento`), articulations, mid-note dynamic curves (`Expr_Event`), per-measure tempo (`tempo:<bpm>`), and repeat barline unrolling (`Repeat_Start`, `Repeat_End`, `Repeat_Both`) in frame-accurate sync with the visual playhead.
- **Headless Leak-Tracked Test Suite:** `src/headless_test.odin` (`odin test src`) validates TOML round-trips across all `tests/*.toml` samples, tie/slur/PDF rendering, DSP voice retargeting, repeat/tempo scheduling, undo/redo snapshots, and 256-measure scaling.

With no unfinished or partially-wired subsystems remaining, the highest-leverage next steps focus on **authoring productivity**, **polyphonic/chord engraving polish**, **file & layout scalability**, and **standard format interoperability**.

---

## Tier 1: Core Authoring & Engraving Completeness

### 1. Score Clipboard (`Ctrl+C` / `Ctrl+X` / `Ctrl+V`) & Range Pitch Operations
- **Why this is #1:** `src/visuals/score/selection.odin` already supports sub-measure beat-accurate and multi-staff rectangular `Selection`, and `src/visuals/window/utils.odin` already wraps `sdl.SetClipboardText` / `sdl.GetClipboardText` (currently used only for popup text inputs). Copy/paste and range transposition are the biggest productivity multipliers for composing real pieces.
- **What to build:**
  - Wire `Ctrl+C`, `Ctrl+X`, and `Ctrl+V` in `src/visuals/input_keys.odin` when a score `Selection` (or `Selected_Note`) is active, serializing multi-staff beat ranges in concert pitch using the existing `theory/notation.odin` token grammar so snippets remain human-readable and pasteable across scores.
  - Handle barline overflow, rest splitting, and tie/slur boundary cleanup cleanly on paste.
  - Add range pitch operations on active selections (diatonic/chromatic step up/down, octave shift, and accidental respelling).

### 2. In-Place Editing of Time Signatures, Key Signatures, Clefs, and Document Metadata
- **Why now:** `FORMAT.md`, `score/io.odin`, `score/layout.odin`, and `score/render.odin` already support mid-score `time:` and `key:` changes, per-staff clefs, and page geometry—but once the initial `Wizard` closes, none of these can be modified in the UI without hand-editing the `.toml` file.
- **What to build:**
  - Allow clicking (or opening a picker popup on) time signatures, key signatures, and clefs—or applying changes to the active measure `Selection`—to insert mid-score meter/key/clef changes with undo/redo support.
  - Add a Document / Score Properties modal (reusing `wizard`'s title/subtitle/composer and page-size/staff-size controls) so metadata and page layout can be edited at any time.

### 3. Chord Collision Avoidance (Seconds & Accidentals) and Multi-Voice (`v1`/`v2`) UI
- **Why now:**
  - In `src/visuals/layer/layer.odin` (`draw_entry`), every notehead in a chord is placed at `cx - head_w * 0.5` and every accidental at `head_x - acc_w - space * 0.25`. Chords containing harmonic 2nds (e.g. `C4+D4`) overlap noteheads, and chords with multiple accidentals overlap glyphs horizontally.
  - `Staff_Measure.voices` and TOML I/O already support polyphonic voices (`v1`, `v2`, ...), but interactive note entry only targets voice `0` and stems/rests do not automatically oppose when two voices share a measure.
- **What to build:**
  - Offset adjacent-step chord noteheads onto the opposite side of the stem, and stagger chord accidentals into non-overlapping columns (updating `compute_voice_entry_spans` `left_ext`/`right_ext` to share the exact same metrics).
  - Add active voice switching (`v1`..`v4` via toolbar or `Alt+1`..`Alt+4`), dim inactive voices slightly during `Note_Entry`, and default `v1` stems-up / `v2` stems-down (with vertically offset rests) whenever multiple voices occupy a measure.

### 4. Tuplets (Triplets, etc.), Volta Endings (1st/2nd Endings), & Multi-Measure Rests
- **Why now:** `theory.Rational` already represents arbitrary tuplet durations exactly (e.g., `1/12` for eighth-note triplets, `1/6` for quarter-note triplets) without format breakage, while `theory.classify_duration` currently recognizes only power-of-two denominators (plus augmentation dots).
- **What to build:**
  - Extend duration classification and beaming (`src/visuals/theory/`) to recognize tuplet ratios (starting with `3:2` triplets via a `Ctrl+3` / toolbar toggle, extendable to `N:M`), and render tuplet numbers/brackets in `score.draw_score`.
  - Add 1st/2nd ending volta brackets on top of the existing `build_playback_schedule` repeat unroller.
  - Render centered whole-measure rests for empty/full-rest bars in any meter (including `3/4`, `6/8`, etc.), and support consolidated multi-measure rest bars (`H`-bars with bar counts) in isolated part views (`s.isolate_part`).

### 5. UTF-8 Text Annotations, Lyrics, and Rehearsal Marks
- **Why now:** Combined with `LiberationSerif` / `LiberationSans` fonts already in `liberation/` and PAF choral synthesis already in `src/audio/dsp/formant.odin`, text attachments unlock vocal/choral scores and practical ensemble parts.
- **What to build:**
  - Extend `src/visuals/layer/atlas.odin` (`fonts_create`) and `layer.text_buf_*` beyond 95-char ASCII (`0x20..0x7E`) to support UTF-8 Latin-1/extended glyphs (accents in composer names like *Dvořák*, ©, en/em dashes, etc.).
  - Add rehearsal marks, measure numbers at system starts, staff/system expression text (*pizz.*, *arco*, *rit.*, *a tempo*), and syllable-aligned lyrics beneath vocal staves.

---

## Tier 2: File Workflow, Layout Scalability & Asset Packaging

### 6. File Lifecycle UX (`Ctrl+O`, `Ctrl+Shift+S`, Explicit Dirty State vs. Immediate Overwrite)
- **Why now:**
  - `src/main.odin` currently calls `score.save_score(s)` on every mutation, immediately overwriting the opened file on disk (including sample files opened via `./notation tests/brass.toml`) with no confirmation or Save As path.
  - `wizard_refresh_files` (`src/visuals/wizard/utils.odin`) only lists `.toml` files in `"."` (the current working directory), so users cannot browse into subdirectories (such as `tests/`), navigate parent directories, or type a file path, and there is no direct `Ctrl+O` shortcut.
  - Font loading in `src/visuals/layer/atlas.odin` uses relative CWD paths (`"Bravura.otf"`, `"liberation/..."`), so launching the binary from outside its install folder fails to find fonts; meanwhile `liberation/` ships 16 `.ttf` files in every release bundle even though only 2 (`Regular` and `Italic`) are loaded.
- **What to build:**
  - Decouple in-memory dirty tracking (`*` indicator in window title and status bar, plus prompt on quit/new/open—or crash-recovery `.autosave` sidecar) from explicit `Ctrl+S` (Save) and `Ctrl+Shift+S` (Save As).
  - Add `Ctrl+O` directly opening a directory-navigable file browser (supporting folder traversal and path input).
  - Resolve runtime font assets relative to `sdl.GetBasePath()` (or embed `Bravura.otf` and the used Liberation fonts via Odin `#load` for a true single-file executable), and prune unused `.ttf` weights from `scripts/build_releases.sh` bundles unless used for bold titles/headers.

### 7. Dynamic Vertical Skyline Spacing, Multi-Page Headers, and Unbounded Layout Slices
- **Why now:**
  - `Score_Layout` (`src/visuals/score/types.odin`) embeds fixed arrays (`[256]f32` for `MAX_MEASURES :: 256` and `[64]System_Layout` for `MAX_SYSTEMS :: 64`) and is returned by value across rendering and input handlers. Scores longer than 256 bars (~6–8 minutes of music) hit hard caps.
  - `staff_step_y` and `system_step_y` (`src/visuals/score/layout.odin`) use fixed multiples of `space`, so extreme ledger lines or stacked dynamics/slurs can collide vertically between adjacent staves/systems, and pages 2+ do not yet draw page numbers or running headers.
- **What to build:**
  - Replace fixed `[MAX_MEASURES]` / `[MAX_SYSTEMS]` arrays in `Score_Layout` with dynamically sized (or persistent cache-owned) slices, and pass the cached `frame_layout` into input handlers rather than recomputing `compute_score_layout` inside individual key/mouse branches.
  - Compute per-staff vertical skylines (accounting for ledger lines, stems/beams, articulations, slurs, tempo marks, and dynamics) to expand `staff_step_y` and `system_step_y` automatically when needed, plus manual vertical staff/system drag handles in `Layout` mode.
  - Add automatic page numbers and running title/part headers on page 2+ in `score.draw_score`.

---

## Tier 3: CI Automation & Standard Format Interoperability

### 8. GitHub Actions CI & Property/Fuzz Testing
- **What to build:**
  - Add `.github/workflows/ci.yml` running `odin test src` (under Odin's leak tracker) and `odin check src` on every push/PR, and running `./scripts/build_releases.sh` on version tags.
  - Expand `src/headless_test.odin` to cover beaming across compound/asymmetric meters, chord accidental state edge cases, and randomized edit/undo/redo stress sequences.

### 9. Ecosystem Interoperability: Offline WAV, MIDI, and MusicXML
- **Why now:** Custom TOML v2 is great for version control and fast iteration, but real-world adoption requires getting audio and notation in and out of standard tools (DAWs, engravers, sharing recordings).
- **What to build:**
  1. **Offline `.wav` Audio Export (Lowest Effort, Immediate Value):** Drive `bake_score_playback` and `audio.mixer_step_frame` in a tight non-realtime loop on a scratch `Mixer` instance and write a standard 16-bit or 32-bit float stereo RIFF `.wav` file in milliseconds.
  2. **Standard MIDI (`.mid`) Export & Import:** Map parts/voices, concert pitches, tempo map, and dynamics (`Expr_Event` -> CC11/velocity) to Type-1 SMF files, and allow importing `.mid` files with basic quantization.
  3. **MusicXML (`.musicxml`) Import & Export:** Bridge Notation with MuseScore, Dorico, Sibelius, and public-domain sheet music libraries.
