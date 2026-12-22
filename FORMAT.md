# Score TOML Serialization Format (`version = 2`)

This document specifies the standalone file format used to serialize musical scores on save. Files are UTF-8 [TOML 1.0](https://toml.io/en/v1.0.0) documents containing structured metadata, page geometry, engraving layout overrides, instrument parts, staves, and compact domain-specific string notations for measures, voices, and dynamics.

---

## 1. Core Principles

1. **Standard TOML Container, Compact Inner Strings:** Document hierarchy (metadata, page dimensions, layout flags, parts, and staves) uses native TOML tables and arrays of tables. Musical streams (`voices`, `dynamics`, `barlines`, `breaks`, `widths`, `sys_widths`) are packed into whitespace- and pipe-delimited strings to keep files concise and diff-friendly.
2. **Concert-Pitch Storage:** Every pitch and key signature stored in a file represents **concert (sounding) pitch**, even for transposing instruments. Instrument transposition (`transpose_diatonic`, `transpose_chromatic`) and `[layout].concert_pitch` only control how pitches and key signatures are spelled when rendered on screen or exported to PDF.
3. **Absolute Pitch Spelling (Not Key-Relative):** Note tokens always include their exact concert accidental (`F#4`, `Bb3`, `C4`). Key signatures in `meta` determine which accidentals are drawn or suppressed visually, never how note tokens in `v1`, `v2`, etc. are interpreted.
4. **Whole-Note Rational Time:** Every rhythmic duration, time signature, and intra-measure beat offset is expressed as an exact integer fraction `<num>/<den>` of a **whole note** (`1/1`), eliminating floating-point drift and representing dotted values without special dot punctuation (e.g., a dotted quarter note is `3/8`).
5. **Sparse Defaults on Save:** Top-level metadata, `[page]`, `[[parts]].name`, `[[parts.staves]].clef`, and `[[parts.staves]].voices` are always emitted on save. Optional layout overrides, dynamics, articulations, and geometric nudges are omitted whenever they match default values.

---

## 2. Symbol Quick-Reference & Context Disambiguation

Because several punctuation characters and letters carry different meanings depending on where they appear, use this table to disambiguate any symbol encountered in a score file:

| Symbol | Context | Meaning | Example |
| :--- | :--- | :--- | :--- |
| `#` (outside quotes) | Anywhere in TOML | Standard TOML line comment | `# Opening fanfare` |
| `#`, `##` (in quotes) | Note pitch in `voices.v<N>` | Sharp (`+1` semitone) or double sharp (`+2` semitones) | `F#4`, `C##5` |
| `b`, `bb` | Note pitch in `voices.v<N>` (after step letter) | Flat (`-1` semitone) or double flat (`-2` semitones) | `Bb3`, `Ebb4` |
| `B` / `b` | First pitch letter of a note in `voices.v<N>` | Diatonic pitch step **B** (first letter is step; trailing `b` is flat) | `B4`, `Bb4` |
| `[ ... ]` | TOML section header | Singleton table (`[page]`, `[layout]`) | `[layout]` |
| `[[ ... ]]` | TOML array-of-tables header | Appends a part (`[[parts]]`) or staff (`[[parts.staves]]`) | `[[parts.staves]]` |
| `{ ... }` | `voices = { ... }` in `[[parts.staves]]` | Inline TOML table holding `meta` and `v1`, `v2`, ... tracks | `voices = { meta = "...", v1 = "..." }` |
| `\|` | `voices.meta` and `voices.v<N>` strings | Measure (bar) delimiter; lines must begin with `\|` to be parsed | `"\| time:4/4 key:0 \| \|"` |
| `:` | `voices.meta` tokens | Separates metadata property name (`time`, `key`) from value | `time:3/4`, `key:-1` |
| `:` | `voices.v<N>` entry tokens | Attaches a rational duration `<num>/<den>` to a note, chord, or rest | `C4:1/4`, `r:1/2` |
| `:` | `dynamics` tokens | Separates measure/beat anchor (or span) from dynamic kind | `0:pp`, `0..1@1/2:<` |
| `:` | `barlines`, `breaks`, `widths`, `sys_widths` | Separates 0-based measure or system index from style/tag/weight | `7:final`, `4:next`, `0:1.2500` |
| `/` | `time`, entry durations, dynamic `@` anchors | Fraction bar in a `<num>/<den>` rational value | `4/4`, `3/16`, `0@1/4:mf` |
| `+` | Entry body in `voices.v<N>` | Stacks multiple simultaneous notes into a chord (no spaces) | `D4+F#4+A4:1/2` |
| `+` | Numeric literals / `key:<fifths>` | Optional positive sign on integers or floats | `key:+2`, `@+0.05` |
| `-` | Numeric literals / `key:<fifths>` / octaves / offsets | Negative sign (flat key fifths, sub-zero octaves, left/up offsets) | `key:-4`, `transpose_chromatic = -2` |
| `-` | After `!` in `voices.v<N>` (loader alias) | Shorthand alias for `!tenuto` | `C4:1/4!-` |
| `~` (trailing) | After octave in a `<note>` (`voices.v<N>`) | **Tie start** — initiates a tie to the next entry with this pitch | `B3~:1/2` |
| `~` (leading) | Before step letter in a `<note>` (`voices.v<N>`) | **Tie end** — continues an incoming tie from the previous entry | `~B3:1/4`, `~B3~:1/4` |
| `!` | Suffix on note/chord entry in `voices.v<N>` | Attaches an articulation to the entry | `C5:1/4!staccato` |
| `@` | Suffix on entry in `voices.v<N>` | Manual horizontal X offset within the measure (normalized span units) | `D#4:1/8@0.0383` |
| `@` | Inside anchor in `dynamics` (before `:`) | Intra-measure beat offset `<measure>@<num>/<den>` from bar start | `0@1/4:p`, `2@1/2..3:<` |
| `..` | Between two anchors in `dynamics` (before `:`) | Spanner range connecting `<start_anchor>..<end_anchor>` | `0@1/4..0@1/1:<` |
| `( ... , ... )` | After dynamic kind in `dynamics` | Manual 2D engraving offset in staff spaces: `(dx,dy)` or `(start_dx,end_dx,dy)` | `0:p(0.2,-0.5)` |
| `<` | Dynamic kind in `dynamics` (after `:`) | Hairpin crescendo spanner | `0..1:<` |
| `>` | Dynamic kind in `dynamics` (after `:`) | Hairpin diminuendo spanner | `2..3:>` |
| `>` | After `!` in `voices.v<N>` (loader alias) | Shorthand alias for `!accent` | `G4:1/4!>` |
| `.` | Floating-point numbers | Decimal point | `staff_space_pt = 5.5` |
| `.` | After `!` in `voices.v<N>` (loader alias) | Shorthand alias for `!staccato` | `G4:1/8!.` |
| `^` | After `!` in `voices.v<N>` (loader alias) | Shorthand alias for `!marcato` | `G4:1/4!^` |
| `r` (or `R`) | Entry body in `voices.v<N>` | Rest (silent rhythmic entry) | `r:1/4`, `r` |
| `x<N>` (or `X<N>`) | Sole token of a cell in `voices.meta` (loader shorthand) | Repeats active time and key signature across `<N>` consecutive measures | `\| time:4/4 key:0 \| x7 \|` |
| `v<N>` (or `V<N>`) | Key inside `voices` table | 1-based polyphonic voice stream on a staff (`v1` = voice 1, `v2` = voice 2) | `v1 = "\| C4:1/1 \|"` |

---

## 3. Document Hierarchy & Table Reference

A serialized file appears in the following top-to-bottom section order:

1. **Root Keys** (`version`, `title`, `subtitle`, `composer`)
2. **`[page]`** (page geometry and staff scale)
3. **`[layout]`** *(optional — full-score view, barlines, breaks, and spacing overrides)*
4. **`[[parts]]`** *(repeated once per instrument/vocal part, top to bottom)*
   - **`[[parts.staves]]`** *(repeated once per staff belonging to the enclosing part, top to bottom)*

---

### 3.1 Root Metadata Keys

Placed at the top of the file before any `[table]` header. All four keys are always written on save.

| Key | TOML Type | Required | Default | Description |
| :--- | :--- | :--- | :--- | :--- |
| `version` | Integer | **Yes** | *(none)* | Format version integer. Must be `2` (files with any other version are rejected on load). |
| `title` | String | No | `""` | Primary title rendered centered at the top of page 1 (and used to derive default export filenames). |
| `subtitle` | String | No | `""` | Subtitle rendered below the title on page 1. |
| `composer` | String | No | `""` | Composer credit rendered right-aligned above the first system on page 1. |

---

### 3.2 `[page]` Table

Defines physical page dimensions and engraving scale in typographic points (`1 pt = 1/72 inch`). Both integer and float literals are accepted on load; values are formatted compactly (`%g`) on save.

| Key | TOML Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `width_pt` | Float / Int | `612` | Page width in points (`612` = 8.5 in US Letter). |
| `height_pt` | Float / Int | `792` | Page height in points (`792` = 11.0 in US Letter). |
| `margin_top` | Float / Int | `72` | Top page margin in points (`72` = 1.0 in). |
| `margin_bottom` | Float / Int | `72` | Bottom page margin in points. |
| `margin_left` | Float / Int | `72` | Left page margin in points. |
| `margin_right` | Float / Int | `54` | Right page margin in points (`54` = 0.75 in). |
| `staff_space_pt` | Float / Int | `6` | Distance in points between two adjacent staff lines (1 **staff space**; a 5-line staff is `4 * staff_space_pt` tall). Scales all glyphs, stems, beams, and staff-space offsets. |

---

### 3.3 `[layout]` Table *(Optional)*

Holds score-wide display preferences, barline styles, and full-score system/measure layout overrides. On save, `[layout]` and its individual keys are only written when they differ from their defaults.

| Key | TOML Type | Default | Save Condition | Description |
| :--- | :--- | :--- | :--- | :--- |
| `view` | String | `"page_vertical"` | Written if `!= "page_vertical"` | Canvas pagination mode (see **View Modes** below). |
| `concert_pitch` | Boolean | `false` | Written if `true` | When `true`, transposing parts are displayed in concert pitch. When `false`, transposing parts are displayed in their transposed written pitch and key. |
| `start_barline` | String | `"single_thin"` | Written if `!= "single_thin"` | Barline style drawn at the opening left edge of measure `0` (note: `"single_thin"` and `"invisible"` draw no extra opening barline). |
| `barlines` | String | `""` (all `single_thin`) | Written if any measure `!= "single_thin"` | Whitespace-separated `<measure_idx>:<style>` tokens overriding the right-hand barline of 0-based measures. |
| `breaks` | String | `""` (all `Auto`) | Written if any break `!= Auto` | Whitespace-separated `<measure_idx>:<tag>` system-break rules for the full score. |
| `widths` | String | `""` (all `1.0`) | Written if any `\|w - 1.0\| >= 0.0005` | Whitespace-separated `<measure_idx>:<weight>` horizontal width multipliers for the full score. |
| `sys_widths` | String | `""` (all `1.0`) | Written if any `\|sw - 1.0\| >= 0.0005` | Whitespace-separated `<system_idx>:<ratio>` system width ratios for the full score. |

#### View Modes (`[layout].view`)

| Canonical Value | Loader Aliases *(case-sensitive)* | Meaning |
| :--- | :--- | :--- |
| `"page_vertical"` | `"vertical"` | Discrete pages stacked top-to-bottom (default). |
| `"page_horizontal"` | `"horizontal"` | Discrete pages arranged left-to-right. |
| `"scroll"` | `"continuous"` | Single continuous horizontal system without page or line breaks. |

#### Barline Styles (`start_barline` and `barlines`)

In `barlines = "<measure_idx>:<style> ..."`, `<measure_idx>` is a **0-based** measure index (`0 <= idx < 256`), and the style applies to the **right-hand** barline of that measure. Style names are matched case-insensitively on load:

| Canonical Value | Loader Aliases | Visual Appearance & System-Break Behavior |
| :--- | :--- | :--- |
| `"single_thin"` | `"thin"`, `"single"` | Standard single thin barline (default; omitted from `barlines` on save). |
| `"single_thick"` | `"thick"`, `"heavy"` | Single heavy/thick barline. |
| `"double_thin"` | `"double"` | Double thin barline (section divider). |
| `"final"` | `"thin_thick"` | Thin-thick final barline. |
| `"double_thick"` | *(none)* | Double heavy barline. |
| `"dashed"` | *(none)* | Single dashed barline. |
| `"repeat_start"` | `"forward_repeat"` | Heavy-thin barline with right-facing repeat dots. If placed on the right edge of a measure at the end of a system (before the final measure), that system closes with a `"single_thin"` barline and the forward repeat moves to the opening of the next system. |
| `"repeat_end"` | `"backward_repeat"` | Thin-heavy barline with left-facing repeat dots. |
| `"repeat_both"` | `"double_repeat"` | Thin-heavy-thin barline with repeat dots on both sides. Across a system break, splits automatically into `"repeat_end"` at the end of the upper system and `"repeat_start"` at the start of the lower system. |
| `"invisible"` | `"none"`, `"hidden"` | Hidden barline (0 stroke width). |

#### Layout Override Strings (`breaks`, `widths`, `sys_widths`)

These three keys share the exact same syntax in `[layout]` (where they govern the full score) and in `[[parts]]` (where they govern that part when viewed or exported as an isolated part):

1. **`breaks = "<measure_idx>:<tag> ..."`**
   - Controls system wrapping **immediately before** 0-based `<measure_idx>` (valid range: `1 <= measure_idx < 64`; measure `0` always begins system `0`).
   - By default (`Auto`), paged views place `4` measures per system.
   - `<tag>` *(case-sensitive)*:
     - `next` — Forces `<measure_idx>` to begin a new system, even if the current system has fewer than 4 measures.
     - `lock` — Locks `<measure_idx>` onto the same system as `<measure_idx - 1>`, allowing systems with more than 4 measures.
   - *Example:* `breaks = "3:next 8:lock"` starts a new system at measure 3 (after 3 bars: 0, 1, 2) and keeps measure 8 on the same system as measure 7.

2. **`widths = "<measure_idx>:<weight> ..."`**
   - Adjusts the relative horizontal width of 0-based `<measure_idx>` (`0 <= measure_idx < 256`).
   - `<weight>` is a floating-point multiplier (default `1.0`, clamped to `[0.05, 16.0]` on load, serialized to 4 decimal places `%.4f`).
   - In paged views, a system's available music width is divided among its measures in proportion to their weights (`w_m / sum(w)`). In `"scroll"` view, each measure's target width scales directly by `base_bar_w * w_m`.
   - *Example:* `widths = "6:1.2256 7:0.7744"` widens measure 6 and narrows measure 7 while keeping their combined two-bar width constant (`2.0`).

3. **`sys_widths = "<system_idx>:<ratio> ..."`**
   - Scales the total horizontal width of 0-based `<system_idx>` (`0 <= system_idx < 64`) in paged views as a fraction of the printable page width (`width_pt - margin_left - margin_right`).
   - `<ratio>` is a floating-point value in `[0.05, 1.0]` (default `1.0`, serialized to `%.4f`). Commonly used to shorten a final partial system (e.g., `sys_widths = "2:0.5000"`).

---

### 3.4 `[[parts]]` Array of Tables

Each `[[parts]]` entry defines one instrument or vocal part, ordered from top to bottom of the system.

| Key | TOML Type | Default | Save Condition | Description |
| :--- | :--- | :--- | :--- | :--- |
| `name` | String | `""` | Always written | Full display name (e.g., `"Clarinet in Bb"`, `"Violin I"`). Used for system labels, automatic abbreviated labels (`Cl. I`, `Vln. I`), and fallback sound/transposition inference. |
| `sound` | String | Auto-inferred from `name` | Written if explicitly set (`!= Auto`) | Playback synthesizer timbre (see **Sound Identifiers** below). |
| `transpose_diatonic` | Integer | Inferred from `name` (or `0`) | Written if non-zero or `name` implies transposition | Diatonic staff steps from **written pitch to concert pitch** (`[-28, 28]`). |
| `transpose_chromatic` | Integer | Inferred from `name` (or `0`) | Written if non-zero or `name` implies transposition | Chromatic semitones from **written pitch to concert pitch** (`[-48, 48]`). |
| `breaks` | String | `""` | Written if non-default | Isolated-part system breaks (`<measure_idx>:<tag>`), same syntax as `[layout].breaks`. |
| `widths` | String | `""` | Written if non-default | Isolated-part measure width weights (`<measure_idx>:<weight>`), same syntax as `[layout].widths`. |
| `sys_widths` | String | `""` | Written if non-default | Isolated-part system width ratios (`<system_idx>:<ratio>`), same syntax as `[layout].sys_widths`. |

#### Sound Identifiers (`[[parts]].sound`)

Matched case-insensitively on load. Omitting `sound` (or providing an empty/unknown string) selects automatic timbre inference from `name`:

`sine`, `piano`, `harpsichord`, `guitar`, `harp`, `pizzicato`, `mallet`, `brass`, `flute`, `clarinet`, `oboe`, `strings`, `choir`

#### Transposition Convention (`transpose_diatonic` & `transpose_chromatic`)

Transposition is stored as a `(diatonic, chromatic)` vector representing **Written → Concert**:

$$\text{Concert Pitch} = \text{Written Pitch} + (\text{transpose\_diatonic},\ \text{transpose\_chromatic})$$
$$\text{Written Pitch} = \text{Concert Pitch} - (\text{transpose\_diatonic},\ \text{transpose\_chromatic})$$

For example, a written `C4` on a B♭ Trumpet sounds a Major 2nd lower (`Bb3` concert: `-1` diatonic step from C to B, `-2` chromatic semitones), so its transposition is `transpose_diatonic = -1`, `transpose_chromatic = -2`.

| Instrument Family / Preset | Written → Concert Interval | `transpose_diatonic` | `transpose_chromatic` |
| :--- | :--- | :---: | :---: |
| Concert Pitch (`in C`) | Unison (`P1`) | `0` | `0` |
| B♭ Trumpet, B♭ Clarinet, Soprano Sax | Down Major 2nd (`-M2`) | `-1` | `-2` |
| A Clarinet | Down minor 3rd (`-m3`) | `-2` | `-3` |
| Alto Flute in G | Down Perfect 4th (`-P4`) | `-3` | `-5` |
| Horn in F, English Horn | Down Perfect 5th (`-P5`) | `-4` | `-7` |
| E♭ Alto Sax, Baritone Sax | Down Major 6th (`-M6`) | `-5` | `-9` |
| Acoustic Guitar, Double Bass | Down Perfect Octave (`-P8`, `8vb`) | `-7` | `-12` |
| Tenor Sax, Bass Clarinet in B♭ | Down Major 9th (`-M9`) | `-8` | `-14` |
| E♭ Clarinet, Sopranino Sax | Up minor 3rd (`+m3`) | `2` | `3` |
| Piccolo | Up Perfect Octave (`+P8`, `8va`) | `7` | `12` |

> **Name-Inference Fallback:** On load, if *neither* `transpose_diatonic` nor `transpose_chromatic` is present on a `[[parts]]` table, the loader inspects `name` case-insensitively for standard instrument substrings (such as `"trumpet"`, `"clarinet"`, `"horn in f"`, `"english horn"`, `"alto sax"`, `"tenor sax"`, `"bass clarinet"`, `"alto flute"`, `"piccolo"`, `"guitar"`, `"double bass"`, unless `"in c"` is present) and applies the matching preset automatically. Consequently, on save, if a part's `name` matches one of those keywords—even when set to concert pitch `(0, 0)`—both `transpose_diatonic` and `transpose_chromatic` are explicitly written so reloading preserves `(0, 0)`.

---

### 3.5 `[[parts.staves]]` Array of Tables

Nested beneath its owning `[[parts]]` entry. Single-staff instruments have one `[[parts.staves]]` block; grand-staff instruments (such as Piano, Harpsichord, or Concert Harp) have two (typically `"treble"` followed by `"bass"`).

| Key | TOML Type | Default | Save Condition | Description |
| :--- | :--- | :--- | :--- | :--- |
| `clef` | String | `"treble"` | Always written | Staff clef (see **Clef Values** below). |
| `dynamics` | String | `""` | Written if staff has $\ge 1$ dynamic mark | Whitespace-separated dynamic mark tokens (see **Section 5**). |
| `slurs` | String | `""` | Written if staff has $\ge 1$ slur/portamento | Whitespace-separated slur & portamento phrase tokens (`<start>..<end>:<kind>[(start_dx,end_dx,dy)]`, where `<kind>` is `slur`, `above`, `below`, or `portamento`). |
| `voices` | Table | `{}` | Always written | Inline table containing `meta` and polyphonic voice streams `v1`, `v2`, ... (see **Section 4**). Written as `voices = {}` if the staff has 0 measures. |

#### Clef Values (`[[parts.staves]].clef`)

Matched case-sensitively on load (unrecognized strings fall back to `"treble"`):

| Canonical Value | Loader Alias | Reference Pitch | Top Staff Line |
| :--- | :--- | :--- | :--- |
| `"treble"` | *(none)* | G4 on line 2 | `F5` |
| `"treble_8vb"` | `"treble8vb"` | G3 on line 2 (vocal tenor clef, sounds 8va bassa) | `F4` |
| `"bass"` | *(none)* | F3 on line 4 | `A3` |
| `"alto"` | *(none)* | C4 on line 3 | `G4` |
| `"tenor"` | *(none)* | C4 on line 4 | `E4` |

> **Note on `"treble_8vb"` vs. `transpose_*`:** `"treble_8vb"` shifts the staff's clef positioning by an octave directly (used for vocal Tenor parts where `C4` sits in the third space from the bottom with `transpose = 0, 0`), whereas Guitar and Double Bass use standard `"treble"` or `"bass"` clefs paired with `transpose_diatonic = -7, transpose_chromatic = -12`.

---

## 4. `voices` Table & Pipe-Delimited Measure Strings

On save, `voices` is emitted as a single-line TOML inline table:

```toml
voices = { meta = "| time:4/4 key:2 | | | |", v1 = "| D4:1/2 F#4:1/4 A4 | B4:1/1 | r:1/1 | D5:1/1 |" }
```

*(On load, standard TOML subtables `[parts.staves.voices]` and multiline `"""..."""` strings are also valid.)*

### 4.1 Shared Pipe (`|`) Framing Rules

Both `meta` and `v1`, `v2`, ... follow identical line and measure framing rules:

1. The string is split into lines on `\n`, and each line is trimmed of leading/trailing whitespace.
2. **Line Filter:** Any line that is empty or **does not start with `|`** is ignored.
3. On each line starting with `|`, one leading `|` and up to one trailing `|` are stripped, and the remaining text is split on `|`.
4. Each `|`-separated cell advances the 0-based measure counter sequentially (`0, 1, 2, ...`). Splitting a long voice across multiple `| ... |` lines inside a multiline `"""` string continues incrementing the measure index seamlessly from line to line.
5. An empty cell (`| |` or `||`) produces an empty measure (inheriting active `meta` state in `meta`, or containing zero entries in `v<N>`).

---

### 4.2 The `meta` Track (`voices.meta`)

Defines per-measure **time signature** and **concert key signature** across the staff.

- **Carry-Forward State:** Initial state before measure `0` is `time:4/4` and `key:0`. Setting `time` or `key` in measure $m$ remains in effect for all subsequent measures $m, m+1, \dots$ until changed again. If `meta` has fewer measure cells than `v1`, trailing measures inherit the last active `time` and `key`.
- **Save Normalization:** Measure `0` always writes both `time:<num>/<den>` and `key:<fifths>`. Measures `1..N-1` only write `time:...` and/or `key:...` when that property changes relative to the immediately preceding measure; unchanged measures are written as empty `| |` cells.

#### Valid Tokens inside a `meta` Cell

Tokens inside a `|` cell are separated by whitespace:

| Token Syntax | Meaning | Examples |
| :--- | :--- | :--- |
| `time:<num>/<den>` | Sets the time signature to `<num>/<den>` (where `<num>` is beats per bar and `<den>` is beat unit, e.g. `4`, `8`, `2`, `16`). | `time:4/4`, `time:3/4`, `time:6/8`, `time:5/8` |
| `key:<fifths>` | Sets the **concert** key signature as a signed integer position on the circle of fifths (`-7` to `7`). Negative values = flats; positive values = sharps; `0` = C Major / A Minor. | `key:0`, `key:2` (D Maj / B min), `key:-1` (F Maj / D min), `key:-4` (A♭ Maj / F min) |
| `tempo:<bpm>` | Sets the explicit quarter-note tempo in beats per minute (`[20, 320]`; omitted when using implicit default `120` BPM). Carries forward across subsequent measures until changed. | `tempo:132`, `tempo:96` |
| `x<N>` or `X<N>` | *(Loader-only shorthand)* When `x<N>` (`N >= 1`) is the **only** token in a cell, repeats the currently active `time`, `key`, and `tempo` across `N` consecutive measures. | `\| time:3/4 key:1 \| x7 \|` (creates 8 bars of 3/4 in G Major) |

#### Circle-of-Fifths Reference (`key:<fifths>`)

| `fifths` | `-7` | `-6` | `-5` | `-4` | `-3` | `-2` | `-1` | `0` | `1` | `2` | `3` | `4` | `5` | `6` | `7` |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **Accidental Count** | 7♭ | 6♭ | 5♭ | 4♭ | 3♭ | 2♭ | 1♭ | 0 | 1♯ | 2♯ | 3♯ | 4♯ | 5♯ | 6♯ | 7♯ |
| **Major Key** | C♭ | G♭ | D♭ | A♭ | E♭ | B♭ | F | C | G | D | A | E | B | F♯ | C♯ |
| **Minor Key** | A♭m | E♭m | B♭m | Fm | Cm | Gm | Dm | Am | Em | Bm | F♯m | C♯m | G♯m | D♯m | A♯m |

---

### 4.3 Voice Tracks (`voices.v1`, `v2`, ...)

Each key other than `meta` in `voices` defines a polyphonic voice stream on that staff:

- **Voice Key Naming:** Serialized on save as `v1`, `v2`, `v3`, ... (`1`-indexed: `v1` maps to internal voice index `0`). On load, `v<N>`, `V<N>`, or bare `<N>` (for any integer `N >= 1`) are accepted.
- Within each `|`-delimited measure cell, whitespace separates sequential rhythmic **entries** (notes, chords, or rests).

#### Entry Token Grammar

Every entry token follows this strict left-to-right component order (no internal spaces):

```text
<body_or_rest>[:<num>/<den>][!<articulation>][@<x_offset>]
```

> **Suffix Ordering Rule:** Because the parser strips `@<x_offset>` from the right first, then `!<articulation>`, and finally splits `<body_or_rest>` from `:<num>/<den>`, any present suffixes **must** appear in the order `:duration` → `!articulation` → `@x_offset`. Each of the three suffixes is independently optional.

---

#### 1. Entry Body (`<body_or_rest>`)

- **Rest:** `r` (serialized as lowercase `r`; uppercase `R` is also accepted on load).
- **Single Note:** A single `<note>` token (e.g., `C#5`).
- **Chord:** Two or more `<note>` tokens joined by `+` (e.g., `D4+F#4+A4`). Notes in a chord share the entry's duration, stem/beam, articulation, and `@` offset, and are ordered from lowest pitch to highest pitch on save.

#### 2. Note Token Grammar (`<note>`)

```text
[~]<Step>[<Accidental>]<Octave>[~]
```

| Part | Required | Valid Symbols | Description |
| :--- | :---: | :--- | :--- |
| Leading `~` | No | `~` | **Incoming tie (`tie_end`):** Marks this note as tied from the same pitch in the immediately preceding entry (suppresses re-attack in playback and hides redundant accidentals). |
| `<Step>` | **Yes** | `C`, `D`, `E`, `F`, `G`, `A`, `B` | Diatonic pitch class (serialized uppercase; lowercase `a`–`g` accepted on load). |
| `<Accidental>` | No | `bb`, `b`, `#`, `##` | Absolute concert chromatic alteration: `bb` = `-2`, `b` = `-1`, *(omitted)* = `0` (natural), `#` = `+1`, `##` = `+2`. |
| `<Octave>` | **Yes** | Signed integer (`-1`..`9`) | Scientific pitch octave where **Middle C = `C4`** (MIDI note 60; `A4` = 440 Hz = MIDI 69). |
| Trailing `~` | No | `~` | **Outgoing tie (`tie_start`):** Marks this note as tied forward into the next entry. Must appear immediately after `<Octave>` (before `:duration`). |

- **Tie Chaining & Chord Ties:** A note sustained across three entries has a trailing `~` on the first, *both* leading and trailing `~` on the middle, and a leading `~` on the last:
  ```text
  B3~:1/2 ~B3~:1/4 ~B3:1/4
  ```
  Inside a `+` chord, ties attach to individual notes rather than the whole chord:
  ```text
  D4~+A4:1/2 ~D4+G4:1/2
  ```

#### 3. Duration (`:<num>/<den>`) & Sticky Duration Rule

Durations are rational fractions of a whole note:

| Base Note Value | Plain | Single-Dotted ($\times \frac{3}{2}$) | Double-Dotted ($\times \frac{7}{4}$) |
| :--- | :---: | :---: | :---: |
| **Whole** | `1/1` | `3/2` | `7/4` |
| **Half** | `1/2` | `3/4` | `7/8` |
| **Quarter** | `1/4` | `3/8` | `7/16` |
| **Eighth** | `1/8` | `3/16` | `7/32` |
| **Sixteenth** | `1/16` | `3/32` | `7/64` |
| **Thirty-second** | `1/32` | `3/64` | `7/128` |

- **Sticky Duration Within a Measure:**
  - When `:num/den` is omitted on an entry, it inherits the duration of the previous entry **in the same measure**.
  - Sticky duration **resets at every `|` barline** (defaulting to `1/4` on load if the first entry of a bar omits `:num/den`).
  - On save, the **first entry of every measure always includes `:num/den`**, and subsequent entries in that measure omit `:num/den` whenever their duration matches the preceding entry:
    ```text
    | D4:1/8 E4 F#4 G4 A4:1/4 D5 |
    ```
    Here `D4`, `E4`, `F#4`, and `G4` are all `1/8` notes; `A4` switches the sticky duration to `1/4`, which `D5` inherits.

#### 4. Articulation (`!<articulation>`)

Attaches an articulation mark to a note or chord entry (ignored on rests; omitted on save when `None`). Matched case-insensitively on load:

| Canonical Name (Saved) | Loader Shorthand Aliases | Symbol / Meaning |
| :--- | :--- | :--- |
| `staccato` | `stac`, `.` | Staccato dot |
| `staccatissimo` | `staccatiss`, `wedge` | Staccatissimo wedge |
| `tenuto` | `ten`, `-` | Tenuto bar |
| `accent` | `acc`, `>` | Accent (`>`) |
| `marcato` | `marc`, `^` | Marcato (`^`) |
| `tenuto_staccato` | `portato`, `staccato_tenuto`, `ten_stac` | Tenuto + Staccato (Portato) |
| `accent_staccato` | `staccato_accent`, `acc_stac` | Accent + Staccato |
| `marcato_staccato` | `staccato_marcato`, `marc_stac` | Marcato + Staccato |
| `tenuto_accent` | `accent_tenuto`, `ten_acc` | Tenuto + Accent |
| `marcato_tenuto` | `tenuto_marcato`, `marc_ten` | Marcato + Tenuto |

*Examples:* `A4:1/4!staccato`, `D5!accent` (inherits sticky duration), `C4+E4:1/2!tenuto_accent`.

#### 5. Horizontal Offset (`@<x_offset>`)

Manual horizontal repositioning of an entry within its measure:

- `<x_offset>` is a floating-point delta added to the entry's normalized beat coordinate $u \in [0.0, 1.0]$ across the measure's inner note span (`beat_u + x_offset`), clamped to `[-2.0, 2.0]` on load (and further collision-clamped between neighboring entries and barlines during layout).
- Positive values shift the entry **right**; negative values shift it **left**.
- Omitted on save when `|x_offset| < 0.0005`; otherwise formatted to at most 4 decimal places with trailing zeros stripped (e.g., `D#4:1/8@0.0383`, `~B3:1/4!tenuto@-0.015`).

---

## 5. `dynamics` String Syntax (`[[parts.staves]].dynamics`)

Dynamic markings live on `[[parts.staves]]` as a whitespace-separated list of tokens:

```toml
dynamics = "0:pp 0@1/4..0@1/1:<(-0.1313,-2.6216,-0.272) 1:mf"
```

*(Tokens must not contain internal spaces, including inside `(...)` offset tuples.)*

### 5.1 Token Forms

1. **Point Dynamic** (instantaneous level or accent at one musical position):
   ```text
   <anchor>:<kind>[(<start_dx>,<dy>)]
   ```
2. **Spanner Dynamic** (hairpin or written gradual change across a time span):
   ```text
   <start_anchor>..<end_anchor>:<kind>[(<start_dx>,<end_dx>,<dy>)]
   ```

### 5.2 Musical Position Anchors (`<anchor>`)

```text
<measure_idx>[@<num>/<den>]
```

- `<measure_idx>`: **0-based** measure index (`>= 0`).
- `@<num>/<den>` *(optional)*: Beat offset from the start of `<measure_idx>`, expressed as a reduced whole-note fraction:
  - Downbeat (offset `0`): `@0/1` is **omitted on save**, writing just `<measure_idx>` (e.g., `0:pp` = downbeat of measure 0; `4:f` = downbeat of measure 4).
  - Beat 2 of a `4/4` bar: `<measure_idx>@1/4`
  - Beat 3 of a `4/4` bar: `<measure_idx>@1/2` (reduced from `2/4`)
  - Beat 4 of a `4/4` bar: `<measure_idx>@3/4`
  - End of a `4/4` bar (right barline of `<measure_idx>`): `<measure_idx>@1/1` (reduced from `4/4`), or downbeat of the next bar `<measure_idx + 1>`.

### 5.3 Dynamic Kinds (`<kind>`)

Matched case-insensitively on load:

| Category | Canonical Value (Saved) | Loader Aliases | Meaning |
| :--- | :--- | :--- | :--- |
| **Point Level** | `ppp`, `pp`, `p`, `mp`, `mf`, `f`, `ff`, `fff` | *(none)* | Standard dynamic levels (*pianississimo* through *fortississimo*) |
| **Point Accent** | `fp` | *(none)* | *Fortepiano* (attack loud, drop immediately to *p*) |
| **Point Accent** | `sfz` | *(none)* | *Sforzando* (sudden strong accent on attack) |
| **Hairpin Spanner** | `<` | `hairpin_cresc`, `cresc_hairpin` | Hairpin crescendo wedge |
| **Hairpin Spanner** | `>` | `hairpin_dim`, `dim_hairpin` | Hairpin diminuendo wedge |
| **Written Spanner** | `cresc` | `cresc.` | Italic text *cresc.* spanner |
| **Written Spanner** | `dim` | `dim.` | Italic text *dim.* spanner |
| **Written Spanner** | `decresc` | `decresc.` | Italic text *decresc.* spanner |

### 5.4 2D Engraving Offsets (`(...)`)

Appended immediately after `<kind>` when any offset has magnitude `>= 0.0005` (omitted on save when all offsets are `0`):

- **Units:** Multiples of **staff spaces** (`staff_space_pt`), measured relative to the automatic default anchor position beneath the staff:
  - `start_dx` / `end_dx`: `+` shifts **right**, `-` shifts **left**.
  - `dy`: `+` shifts **downward**, `-` shifts **upward**.
- **Tuple Arity:**
  - **2-tuple `(start_dx,dy)`:** Emitted for point dynamics (e.g., `2@1/2:sfz(0.25,-0.4)`). Also accepted on spanners when `end_dx = 0`.
  - **3-tuple `(start_dx,end_dx,dy)`:** Emitted for spanner dynamics so both the left and right endpoints of a hairpin/text span can be nudged independently while sharing a vertical `dy` baseline (e.g., `0@1/4..0@1/1:<(-0.1313,-2.6216,-0.272)`).

---

## 6. Engine Limits Summary

While the TOML syntax itself is general, the layout and score engine enforces the following practical bounds on loaded data:

| Parameter | Limit / Clamp Range | Notes |
| :--- | :--- | :--- |
| `version` | Must equal `2` | Other versions fail `load`. |
| Measures (`barlines`, `widths`) | `0 ..< 256` (`MAX_MEASURES`) | Indices outside `0..255` are ignored in layout override strings. |
| System Breaks (`breaks`) | `1 ..< 256` (`MAX_MEASURES`) | Index `0` and indices `>= 256` are ignored in `breaks`. |
| Systems (`sys_widths`) | `0 ..< 64` (`MAX_SYSTEMS`) | Indices `>= 64` are ignored in `sys_widths`. |
| Measure Width Weight (`widths`) | `[0.05, 16.0]` | Clamped on load; default `1.0`. |
| System Width Ratio (`sys_widths`) | `[0.05, 1.0]` | Clamped on load; default `1.0`. |
| Entry X Offset (`@<x_offset>`) | `[-2.0, 2.0]` | Clamped on load; default `0.0`. |
| `transpose_diatonic` | `[-28, 28]` | Clamped on load ($\pm 4$ octaves). |
| `transpose_chromatic` | `[-48, 48]` | Clamped on load ($\pm 4$ octaves). |
| Entries per Voice per Measure | `128` (`MAX_VOICE_ENTRIES`) | Layout/beaming buffer cap per bar. |

---

## 7. Complete Annotated Example

The following valid `version = 2` score demonstrates every table, key, and string symbol in context:

```toml
version = 2
title = "Miniature in G Minor"
subtitle = "Format Specification Example"
composer = "Anonymous"

[page]
width_pt = 612
height_pt = 792
margin_top = 72
margin_bottom = 72
margin_left = 72
margin_right = 54
staff_space_pt = 5.5

[layout]
view = "page_vertical" # default (omitted on save, accepted on load)
concert_pitch = false  # default (omitted on save, accepted on load)
start_barline = "double_thin"
barlines = "1:repeat_end 3:final"
breaks = "2:next"
widths = "0:1.1000 1:0.9000"
sys_widths = "1:0.7500"

# Transposing single-staff part (Clarinet in Bb: written C4 sounds concert Bb3).
# Note that `key:-2` (G minor) and all note pitches below are stored in CONCERT pitch.
[[parts]]
name = "Clarinet in Bb"
sound = "clarinet"
transpose_diatonic = -1
transpose_chromatic = -2
breaks = "2:lock"

[[parts.staves]]
clef = "treble"
dynamics = "0:mp 0@1/4..1@1/2:<(0,-0.5,-0.2) 1@1/2:f 2..3@3/4:> 3@1/2:p(0.15,0)"
slurs = "0@1/4..0@3/4:slur 1@1/2..1@3/4:portamento"
voices = { meta = "| time:4/4 key:-2 tempo:108 | | time:3/4 | key:1 |", v1 = "| r:1/4 D5:3/8!tenuto C5:1/8 Bb4~:1/4 | ~Bb4:1/2 A4:1/4!staccato F#4!accent@0.025 | G4:1/2 r:1/4 | G4+B4+D5:3/4!marcato |" }

# Concert-pitch grand-staff part (Piano: 2 staves, 2 voices on the upper staff).
[[parts]]
name = "Piano"
sound = "piano"

[[parts.staves]]
clef = "treble"
dynamics = "0:p 2:mf"
voices = { meta = "| time:4/4 key:-2 | | time:3/4 | key:1 |", v1 = "| Bb4:1/2 D5 | C5:1/2 D5 | Bb4:3/4 | B4+D5+G5:3/4 |", v2 = "| G4:1/4 F#4 G4 A4 | G4:1/2 F#4 | G4:3/4 | G4:3/4 |" }

[[parts.staves]]
clef = "bass"
voices = { meta = "| time:4/4 key:-2 | | time:3/4 | key:1 |", v1 = "| G2+D3:1/1 | Eb3:1/2 D3 | G2:1/2 r:1/4 | G2+D3:3/4 |" }
```
