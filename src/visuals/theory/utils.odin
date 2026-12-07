package theory

import "core:fmt"
import "core:math"
import "core:strconv"
import "core:strings"

@(rodata)
STEP_SEMITONES := [Step]int {
	.C = 0,
	.D = 2,
	.E = 4,
	.F = 5,
	.G = 7,
	.A = 9,
	.B = 11,
}

@(rodata)
TRANSPOSITION_PRESETS := [Transposition_Preset]Transposition {
	.Concert      = {0, 0},
	.Bb_Treble    = {-1, -2},
	.Bb_Tenor     = {-8, -14},
	.Eb_Alto      = {-5, -9},
	.Eb_Sop       = {2, 3},
	.F_Horn       = {-4, -7},
	.A_Clarinet   = {-2, -3},
	.G_Alto_Flute = {-3, -5},
	.Octave_Up    = {7, 12},
	.Octave_Down  = {-7, -12},
}

@(rodata)
TRANSPOSITION_LABELS := [Transposition_Preset]string {
	.Concert      = "C (Concert)",
	.Bb_Treble    = "Bb (-M2, Tpt / Clar)",
	.Bb_Tenor     = "Bb (-M9, Ten Sax / B.Cl)",
	.Eb_Alto      = "Eb (-M6, Alto Sax)",
	.Eb_Sop       = "Eb (+m3, Eb Clar / Tpt)",
	.F_Horn       = "F (-P5, Horn / Eng Hn)",
	.A_Clarinet   = "A (-m3, A Clar / Tpt)",
	.G_Alto_Flute = "G (-P4, Alto Flute)",
	.Octave_Up    = "8va (+P8, Piccolo)",
	.Octave_Down  = "8vb (-P8, Tenor / Gtr / Bass)",
}

@(rodata)
TRANSPOSITION_TAGS := [Transposition_Preset]string {
	.Concert      = "",
	.Bb_Treble    = "in Bb",
	.Bb_Tenor     = "in Bb 8vb",
	.Eb_Alto      = "in Eb",
	.Eb_Sop       = "in Eb+",
	.F_Horn       = "in F",
	.A_Clarinet   = "in A",
	.G_Alto_Flute = "in G",
	.Octave_Up    = "8va",
	.Octave_Down  = "8vb",
}

transposition_from_preset :: proc(p: Transposition_Preset) -> Transposition {
	return TRANSPOSITION_PRESETS[p]
}

preset_from_transposition :: proc(tr: Transposition) -> (Transposition_Preset, bool) {
	for val, preset in TRANSPOSITION_PRESETS {
		if val == tr {
			return preset, true
		}
	}
	return .Concert, false
}

transposition_label :: proc(p: Transposition_Preset) -> string {
	return TRANSPOSITION_LABELS[p]
}

transposition_tag :: proc(tr: Transposition) -> string {
	if preset, ok := preset_from_transposition(tr); ok {
		return TRANSPOSITION_TAGS[preset]
	}
	return tr == {} ? "" : "transposed"
}

@(rodata)
SOUND_LABELS := [Sound_Kind]string {
	.Auto        = "Auto (By Name)",
	.Sine        = "Sine Wave",
	.Piano       = "Piano",
	.Harpsichord = "Harpsichord",
	.Guitar      = "Nylon / Acoustic Guitar",
	.Harp        = "Concert Harp",
	.Pizzicato   = "Pizzicato Strings",
	.Mallet      = "Mallet (Marimba)",
	.Brass       = "Brass",
	.Flute       = "Flute / Piccolo",
	.Clarinet    = "Clarinet / Sax",
	.Oboe        = "Oboe / Bassoon",
	.Strings     = "Strings",
	.Choir       = "Choir / Voice",
}

@(rodata)
SOUND_TAGS := [Sound_Kind]string {
	.Auto        = "Auto",
	.Sine        = "Sine",
	.Piano       = "Piano",
	.Harpsichord = "Harpsichord",
	.Guitar      = "Guitar",
	.Harp        = "Harp",
	.Pizzicato   = "Pizzicato",
	.Mallet      = "Mallet",
	.Brass       = "Brass",
	.Flute       = "Flute",
	.Clarinet    = "Clarinet",
	.Oboe        = "Oboe",
	.Strings     = "Strings",
	.Choir       = "Choir",
}

@(rodata)
SOUND_TOML_KEYS := [Sound_Kind]string {
	.Auto        = "",
	.Sine        = "sine",
	.Piano       = "piano",
	.Harpsichord = "harpsichord",
	.Guitar      = "guitar",
	.Harp        = "harp",
	.Pizzicato   = "pizzicato",
	.Mallet      = "mallet",
	.Brass       = "brass",
	.Flute       = "flute",
	.Clarinet    = "clarinet",
	.Oboe        = "oboe",
	.Strings     = "strings",
	.Choir       = "choir",
}

sound_label :: proc(s: Sound_Kind) -> string {
	return SOUND_LABELS[s]
}

sound_tag :: proc(s: Sound_Kind) -> string {
	return SOUND_TAGS[s]
}

sound_to_string :: proc(s: Sound_Kind) -> string {
	return SOUND_TOML_KEYS[s]
}

string_to_sound :: proc(text: string) -> Sound_Kind {
	trimmed := strings.trim_space(text)
	if len(trimmed) == 0 {
		return .Auto
	}
	for key, kind in SOUND_TOML_KEYS {
		if kind != .Auto && strings.equal_fold(trimmed, key) {
			return kind
		}
	}
	return .Auto
}

@(rodata)
BARLINE_STYLE_LABELS := [Barline_Style]string {
	.Single_Thin  = "Single Thin",
	.Single_Thick = "Single Thick",
	.Double_Thin  = "Double Thin",
	.Final        = "Final (Thin-Thick)",
	.Double_Thick = "Double Thick",
	.Dashed       = "Dashed",
	.Repeat_Start = "Forward Repeat",
	.Repeat_End   = "End Repeat",
	.Repeat_Both  = "Start/End Repeat",
	.Invisible    = "Invisible",
}

@(rodata)
BARLINE_STYLE_KEYS := [Barline_Style]string {
	.Single_Thin  = "single_thin",
	.Single_Thick = "single_thick",
	.Double_Thin  = "double_thin",
	.Final        = "final",
	.Double_Thick = "double_thick",
	.Dashed       = "dashed",
	.Repeat_Start = "repeat_start",
	.Repeat_End   = "repeat_end",
	.Repeat_Both  = "repeat_both",
	.Invisible    = "invisible",
}

barline_style_label :: proc(style: Barline_Style) -> string {
	return BARLINE_STYLE_LABELS[style]
}

barline_style_to_string :: proc(style: Barline_Style) -> string {
	return BARLINE_STYLE_KEYS[style]
}

string_to_barline_style :: proc(text: string) -> (Barline_Style, bool) {
	trimmed := strings.trim_space(text)
	if len(trimmed) == 0 {
		return .Single_Thin, false
	}
	for key, style in BARLINE_STYLE_KEYS {
		if strings.equal_fold(trimmed, key) {
			return style, true
		}
	}
	if strings.equal_fold(trimmed, "thin") || strings.equal_fold(trimmed, "single") {
		return .Single_Thin, true
	}
	if strings.equal_fold(trimmed, "thick") || strings.equal_fold(trimmed, "heavy") {
		return .Single_Thick, true
	}
	if strings.equal_fold(trimmed, "double") {
		return .Double_Thin, true
	}
	if strings.equal_fold(trimmed, "thin_thick") {
		return .Final, true
	}
	if strings.equal_fold(trimmed, "forward_repeat") {
		return .Repeat_Start, true
	}
	if strings.equal_fold(trimmed, "backward_repeat") {
		return .Repeat_End, true
	}
	if strings.equal_fold(trimmed, "double_repeat") {
		return .Repeat_Both, true
	}
	if strings.equal_fold(trimmed, "none") || strings.equal_fold(trimmed, "hidden") {
		return .Invisible, true
	}
	return .Single_Thin, false
}

step_barline_style :: proc(cur: Barline_Style, delta: int) -> Barline_Style {
	count :: len(Barline_Style)
	return Barline_Style((int(cur) + delta) %% count)
}

barline_spec :: proc(
	style: Barline_Style,
	space: f32,
) -> (
	w0, w1, w2, gap_w, dot_span: f32,
	is_dashed, dots_left, dots_right: bool,
) {
	thin_w := max(1.0, space * 0.18)
	thick_w := max(2.2, space * 0.52)
	gap := max(1.4, space * 0.36)
	d_span := space * 1.15
	switch style {
	case .Single_Thin:
		return thin_w, 0.0, 0.0, 0.0, 0.0, false, false, false
	case .Single_Thick:
		return thick_w, 0.0, 0.0, 0.0, 0.0, false, false, false
	case .Double_Thin:
		return thin_w, thin_w, 0.0, gap, 0.0, false, false, false
	case .Final:
		return thin_w, thick_w, 0.0, gap, 0.0, false, false, false
	case .Double_Thick:
		return thick_w, thick_w, 0.0, gap, 0.0, false, false, false
	case .Dashed:
		return thin_w, 0.0, 0.0, 0.0, 0.0, true, false, false
	case .Repeat_Start:
		return thick_w, thin_w, 0.0, gap, d_span, false, false, true
	case .Repeat_End:
		return thin_w, thick_w, 0.0, gap, d_span, false, true, false
	case .Repeat_Both:
		return thin_w, thick_w, thin_w, gap, d_span, false, true, true
	case .Invisible:
		return 0.0, 0.0, 0.0, 0.0, 0.0, false, false, false
	}
	return thin_w, 0.0, 0.0, 0.0, 0.0, false, false, false
}

@(rodata)
DYNAMIC_LABELS := [Dynamic_Kind]string {
	.None            = "None",
	.PPP             = "ppp (Pianississimo)",
	.PP              = "pp (Pianissimo)",
	.P               = "p (Piano)",
	.MP              = "mp (Mezzo-piano)",
	.MF              = "mf (Mezzo-forte)",
	.F               = "f (Forte)",
	.FF              = "ff (Fortissimo)",
	.FFF             = "fff (Fortississimo)",
	.FP              = "fp (Fortepiano)",
	.SFZ             = "sfz (Sforzando)",
	.Hairpin_Cresc   = "< (Hairpin Crescendo)",
	.Hairpin_Dim     = "> (Hairpin Diminuendo)",
	.Written_Cresc   = "cresc. (Written Crescendo)",
	.Written_Dim     = "dim. (Written Diminuendo)",
	.Written_Decresc = "decresc. (Written Decrescendo)",
}

@(rodata)
DYNAMIC_KEYS := [Dynamic_Kind]string {
	.None            = "",
	.PPP             = "ppp",
	.PP              = "pp",
	.P               = "p",
	.MP              = "mp",
	.MF              = "mf",
	.F               = "f",
	.FF              = "ff",
	.FFF             = "fff",
	.FP              = "fp",
	.SFZ             = "sfz",
	.Hairpin_Cresc   = "<",
	.Hairpin_Dim     = ">",
	.Written_Cresc   = "cresc",
	.Written_Dim     = "dim",
	.Written_Decresc = "decresc",
}

dynamic_label :: proc(kind: Dynamic_Kind) -> string {
	return DYNAMIC_LABELS[kind]
}

dynamic_to_string :: proc(kind: Dynamic_Kind) -> string {
	return DYNAMIC_KEYS[kind]
}

string_to_dynamic :: proc(text: string) -> (Dynamic_Kind, bool) {
	trimmed := strings.trim_space(text)
	if len(trimmed) == 0 {
		return .None, false
	}
	for key, kind in DYNAMIC_KEYS {
		if kind != .None && strings.equal_fold(trimmed, key) {
			return kind, true
		}
	}
	if strings.equal_fold(trimmed, "cresc.") {
		return .Written_Cresc, true
	}
	if strings.equal_fold(trimmed, "dim.") {
		return .Written_Dim, true
	}
	if strings.equal_fold(trimmed, "decresc.") {
		return .Written_Decresc, true
	}
	if strings.equal_fold(trimmed, "hairpin_cresc") || strings.equal_fold(trimmed, "cresc_hairpin") {
		return .Hairpin_Cresc, true
	}
	if strings.equal_fold(trimmed, "hairpin_dim") || strings.equal_fold(trimmed, "dim_hairpin") {
		return .Hairpin_Dim, true
	}
	return .None, false
}

dynamic_is_spanner :: proc(kind: Dynamic_Kind) -> bool {
	#partial switch kind {
	case .Hairpin_Cresc, .Hairpin_Dim, .Written_Cresc, .Written_Dim, .Written_Decresc:
		return true
	}
	return false
}

dynamic_is_hairpin :: proc(kind: Dynamic_Kind) -> bool {
	return kind == .Hairpin_Cresc || kind == .Hairpin_Dim
}

dynamic_is_cresc :: proc(kind: Dynamic_Kind) -> bool {
	return kind == .Hairpin_Cresc || kind == .Written_Cresc
}

dynamic_is_level :: proc(kind: Dynamic_Kind) -> bool {
	#partial switch kind {
	case .PPP, .PP, .P, .MP, .MF, .F, .FF, .FFF:
		return true
	}
	return false
}

dynamic_written_text :: proc(kind: Dynamic_Kind) -> string {
	#partial switch kind {
	case .Written_Cresc:
		return "cresc."
	case .Written_Dim:
		return "dim."
	case .Written_Decresc:
		return "decresc."
	}
	return ""
}

// Normalized gain multiplier relative to DEFAULT_GAIN (where mf = 1.0).
dynamic_gain_mul :: proc(kind: Dynamic_Kind) -> f32 {
	#partial switch kind {
	case .PPP:
		return 0.22
	case .PP:
		return 0.36
	case .P:
		return 0.54
	case .MP:
		return 0.76
	case .MF:
		return 1.00
	case .F:
		return 1.32
	case .FF:
		return 1.68
	case .FFF:
		return 2.05
	case .FP:
		return 1.38
	case .SFZ:
		return 1.72
	}
	return 1.00
}

@(private = "file")
write_dynamic_anchor :: proc(b: ^strings.Builder, m_idx: int, beat: Rational) {
	norm := rational_reduce(beat)
	if norm.num <= 0 || norm.den <= 0 {
		fmt.sbprintf(b, "%d", m_idx)
	}
	else {
		fmt.sbprintf(b, "%d@%d/%d", m_idx, norm.num, norm.den)
	}
}

@(private = "file")
parse_dynamic_anchor :: proc(s: string) -> (m_idx: int, beat: Rational, ok: bool) {
	at := strings.index_byte(s, '@')
	if at < 0 {
		m, m_ok := strconv.parse_int(s)
		if !m_ok || m < 0 {
			return 0, {}, false
		}
		return m, {0, 1}, true
	}
	m, m_ok := strconv.parse_int(s[:at])
	r, r_ok := parse_rational(s[at + 1:])
	if !m_ok || !r_ok || m < 0 || r.num < 0 || r.den <= 0 {
		return 0, {}, false
	}
	return m, rational_reduce(r), true
}

dynamic_has_custom_offset :: proc(dm: Dynamic_Mark) -> bool {
	if abs(dm.start_dx) >= 0.0005 || abs(dm.dy) >= 0.0005 {
		return true
	}
	return dynamic_is_spanner(dm.kind) && abs(dm.end_dx) >= 0.0005
}

write_dynamic_mark :: proc(b: ^strings.Builder, dm: Dynamic_Mark) {
	if dm.kind == .None {
		return
	}
	is_span := dynamic_is_spanner(dm.kind)
	write_dynamic_anchor(b, dm.start_measure, dm.start_beat)
	if is_span {
		strings.write_string(b, "..")
		write_dynamic_anchor(b, dm.end_measure, dm.end_beat)
	}
	strings.write_byte(b, ':')
	strings.write_string(b, dynamic_to_string(dm.kind))
	if dynamic_has_custom_offset(dm) {
		strings.write_byte(b, '(')
		write_compact_f32(b, dm.start_dx)
		strings.write_byte(b, ',')
		if is_span {
			write_compact_f32(b, dm.end_dx)
			strings.write_byte(b, ',')
		}
		write_compact_f32(b, dm.dy)
		strings.write_byte(b, ')')
	}
}

parse_dynamic_mark :: proc(tok: string) -> (dm: Dynamic_Mark, ok: bool) {
	colon := strings.last_index_byte(tok, ':')
	if colon <= 0 || colon + 1 >= len(tok) {
		return {}, false
	}
	rhs := tok[colon + 1:]
	start_dx: f32 = 0.0
	end_dx: f32 = 0.0
	dy: f32 = 0.0
	if len(rhs) > 3 && rhs[len(rhs) - 1] == ')' {
		if lp := strings.index_byte(rhs, '('); lp > 0 {
			inner := rhs[lp + 1 : len(rhs) - 1]
			rhs = rhs[:lp]
			c0 := strings.index_byte(inner, ',')
			if c0 >= 0 {
				rest := inner[c0 + 1:]
				c1 := strings.index_byte(rest, ',')
				if c1 >= 0 {
					if v0, ok0 := strconv.parse_f32(inner[:c0]); ok0 {
						start_dx = v0
					}
					if v1, ok1 := strconv.parse_f32(rest[:c1]); ok1 {
						end_dx = v1
					}
					if v2, ok2 := strconv.parse_f32(rest[c1 + 1:]); ok2 {
						dy = v2
					}
				}
				else {
					if v0, ok0 := strconv.parse_f32(inner[:c0]); ok0 {
						start_dx = v0
					}
					if v1, ok1 := strconv.parse_f32(rest); ok1 {
						dy = v1
					}
				}
			}
		}
	}
	kind, k_ok := string_to_dynamic(rhs)
	if !k_ok || kind == .None {
		return {}, false
	}
	loc := tok[:colon]
	dots := strings.index(loc, "..")
	if dots >= 0 {
		sm, sb, ok0 := parse_dynamic_anchor(loc[:dots])
		em, eb, ok1 := parse_dynamic_anchor(loc[dots + 2:])
		if !ok0 || !ok1 {
			return {}, false
		}
		if em < sm || (em == sm && rational_cmp(eb, sb) < 0) {
			em = sm
			eb = sb
		}
		return Dynamic_Mark {
			kind          = kind,
			start_measure = sm,
			start_beat    = sb,
			end_measure   = em,
			end_beat      = eb,
			start_dx      = start_dx,
			end_dx        = end_dx,
			dy            = dy,
		}, true
	}
	sm, sb, ok0 := parse_dynamic_anchor(loc)
	if !ok0 {
		return {}, false
	}
	return Dynamic_Mark {
		kind          = kind,
		start_measure = sm,
		start_beat    = sb,
		end_measure   = sm,
		end_beat      = sb,
		start_dx      = start_dx,
		dy            = dy,
	}, true
}

@(private = "file")
contains_ci :: proc(s, sub: string) -> bool {
	if len(sub) == 0 {
		return true
	}
	if len(sub) > len(s) {
		return false
	}
	for i in 0 ..= len(s) - len(sub) {
		match := true
		for j in 0 ..< len(sub) {
			ca := s[i + j]
			cb := sub[j]
			if ca >= 'A' && ca <= 'Z' {
				ca += 'a' - 'A'
			}
			if cb >= 'A' && cb <= 'Z' {
				cb += 'a' - 'A'
			}
			if ca != cb {
				match = false
				break
			}
		}
		if match {
			return true
		}
	}
	return false
}

default_transposition_for_name :: proc(name: string) -> Transposition {
	if contains_ci(name, "in c") {
		return TRANSPOSITION_PRESETS[.Concert]
	}
	if contains_ci(name, "bass clarinet") || contains_ci(name, "tenor sax") {
		return TRANSPOSITION_PRESETS[.Bb_Tenor]
	}
	if contains_ci(name, "eb clarinet") || contains_ci(name, "sopranino") {
		return TRANSPOSITION_PRESETS[.Eb_Sop]
	}
	if contains_ci(name, "alto sax") ||
	   contains_ci(name, "baritone sax") ||
	   contains_ci(name, "bari sax") {
		return TRANSPOSITION_PRESETS[.Eb_Alto]
	}
	if contains_ci(name, "a clarinet") || contains_ci(name, "clarinet in a") {
		return TRANSPOSITION_PRESETS[.A_Clarinet]
	}
	if contains_ci(name, "trumpet") ||
	   contains_ci(name, "cornet") ||
	   contains_ci(name, "flugel") ||
	   contains_ci(name, "clarinet") ||
	   contains_ci(name, "soprano sax") {
		return TRANSPOSITION_PRESETS[.Bb_Treble]
	}
	if contains_ci(name, "horn in f") ||
	   contains_ci(name, "french horn") ||
	   contains_ci(name, "english horn") ||
	   contains_ci(name, "cor anglais") {
		return TRANSPOSITION_PRESETS[.F_Horn]
	}
	if contains_ci(name, "alto flute") {
		return TRANSPOSITION_PRESETS[.G_Alto_Flute]
	}
	if contains_ci(name, "piccolo") {
		return TRANSPOSITION_PRESETS[.Octave_Up]
	}
	if contains_ci(name, "guitar") ||
	   contains_ci(name, "contrabass") ||
	   contains_ci(name, "double bass") {
		return TRANSPOSITION_PRESETS[.Octave_Down]
	}
	return TRANSPOSITION_PRESETS[.Concert]
}

@(private = "file")
equal_ci :: proc(a, b: string) -> bool {
	if len(a) != len(b) {
		return false
	}
	for i in 0 ..< len(a) {
		ca := a[i]
		cb := b[i]
		if ca >= 'A' && ca <= 'Z' {
			ca += 'a' - 'A'
		}
		if cb >= 'A' && cb <= 'Z' {
			cb += 'a' - 'A'
		}
		if ca != cb {
			return false
		}
	}
	return true
}

@(private = "file")
is_key_token :: proc(tok: string) -> bool {
	if len(tok) == 0 || len(tok) > 3 {
		return false
	}
	c0 := tok[0]
	if c0 >= 'a' && c0 <= 'z' {
		c0 -= 'a' - 'A'
	}
	if c0 < 'A' || c0 > 'G' {
		return false
	}
	for i in 1 ..< len(tok) {
		if tok[i] != 'b' && tok[i] != '#' {
			return false
		}
	}
	return true
}

@(private = "file")
is_part_numeral :: proc(tok: string) -> bool {
	if len(tok) == 0 || len(tok) > 4 {
		return false
	}
	all_digits := true
	for i in 0 ..< len(tok) {
		if tok[i] < '0' || tok[i] > '9' {
			all_digits = false
			break
		}
	}
	if all_digits {
		return true
	}
	@(static, rodata)
	romans := [8]string{"I", "II", "III", "IV", "V", "VI", "VII", "VIII"}
	for r in romans {
		if equal_ci(tok, r) {
			return true
		}
	}
	return false
}

abbreviate_part_name :: proc(name: string, buf: []u8) -> string {
	Word_Abbr :: struct {
		full: string,
		abbr: string,
	}
	@(static, rodata)
	word_abbrs := [?]Word_Abbr {
		{"piano", "Pno."},
		{"violin", "Vln."},
		{"viola", "Vla."},
		{"violoncello", "Vc."},
		{"cello", "Vc."},
		{"contrabass", "Cb."},
		{"trumpet", "Tpt."},
		{"cornet", "Cnt."},
		{"flugelhorn", "Flug."},
		{"horn", "Hn."},
		{"trombone", "Tbn."},
		{"euphonium", "Euph."},
		{"tuba", "Tba."},
		{"flute", "Fl."},
		{"piccolo", "Picc."},
		{"oboe", "Ob."},
		{"clarinet", "Cl."},
		{"bassoon", "Bsn."},
		{"saxophone", "Sax."},
		{"sax", "Sax."},
		{"soprano", "Sop."},
		{"alto", "Alt."},
		{"tenor", "Ten."},
		{"baritone", "Bar."},
		{"bass", "Bs."},
		{"guitar", "Gtr."},
		{"harp", "Hp."},
		{"timpani", "Timp."},
		{"percussion", "Perc."},
		{"treble", "Tr."},
		{"grand", "Gr."},
	}
	raw_words: [8]string
	raw_count := 0
	idx := 0
	for idx < len(name) && raw_count < len(raw_words) {
		for idx < len(name) && (name[idx] == ' ' || name[idx] == '\t') {
			idx += 1
		}
		start := idx
		for idx < len(name) && name[idx] != ' ' && name[idx] != '\t' {
			idx += 1
		}
		if idx > start {
			raw_words[raw_count] = name[start:idx]
			raw_count += 1
		}
	}
	if raw_count == 0 || len(buf) == 0 {
		return ""
	}
	words: [8]string
	word_count := 0
	w_i := 0
	for w_i < raw_count {
		if word_count > 0 &&
		   w_i + 1 < raw_count &&
		   equal_ci(raw_words[w_i], "in") &&
		   is_key_token(raw_words[w_i + 1]) {
			w_i += 2
			continue
		}
		words[word_count] = raw_words[w_i]
		word_count += 1
		w_i += 1
	}
	suffix := ""
	if word_count >= 2 && is_part_numeral(words[word_count - 1]) {
		suffix = words[word_count - 1]
		word_count -= 1
	}
	pos := 0
	push_byte :: proc(dst: []u8, p: ^int, b: u8) {
		if p^ < len(dst) {
			dst[p^] = b
			p^ += 1
		}
	}
	push_str :: proc(dst: []u8, p: ^int, s: string) {
		for i in 0 ..< len(s) {
			if p^ >= len(dst) {
				break
			}
			dst[p^] = s[i]
			p^ += 1
		}
	}
	if word_count == 2 && equal_ci(words[0], "french") && equal_ci(words[1], "horn") {
		push_str(buf, &pos, "Hn.")
	}
	else if word_count == 2 && equal_ci(words[0], "double") && equal_ci(words[1], "bass") {
		push_str(buf, &pos, "Cb.")
	}
	else if word_count == 2 && equal_ci(words[0], "cor") && equal_ci(words[1], "anglais") {
		push_str(buf, &pos, "E. Hn.")
	}
	else {
		for i in 0 ..< word_count - 1 {
			c0 := words[i][0]
			if c0 >= 'a' && c0 <= 'z' {
				c0 -= 'a' - 'A'
			}
			push_byte(buf, &pos, c0)
			push_str(buf, &pos, ". ")
		}
		last := words[word_count - 1]
		matched := false
		for entry in word_abbrs {
			if equal_ci(last, entry.full) {
				push_str(buf, &pos, entry.abbr)
				matched = true
				break
			}
		}
		if !matched {
			if len(last) <= 4 {
				push_str(buf, &pos, last)
			}
			else {
				c0 := last[0]
				if c0 >= 'a' && c0 <= 'z' {
					c0 -= 'a' - 'A'
				}
				push_byte(buf, &pos, c0)
				push_str(buf, &pos, last[1:3])
				push_byte(buf, &pos, '.')
			}
		}
	}
	if len(suffix) > 0 {
		push_byte(buf, &pos, ' ')
		push_str(buf, &pos, suffix)
	}
	return string(buf[:pos])
}

format_pitch_name :: proc(buf: []u8, p: Pitch) -> string {
	step_names := [Step]string {
		.C = "C",
		.D = "D",
		.E = "E",
		.F = "F",
		.G = "G",
		.A = "A",
		.B = "B",
	}
	acc_str := ""
	switch p.alter {
	case -2:
		acc_str = "bb"
	case -1:
		acc_str = "b"
	case 1:
		acc_str = "#"
	case 2:
		acc_str = "##"
	}
	return fmt.bprintf(buf, "%s%s%d", step_names[p.step], acc_str, p.octave)
}

pitch_to_midi :: proc(p: Pitch) -> int {
	return (int(p.octave) + 1) * 12 + STEP_SEMITONES[p.step] + int(p.alter)
}

pitch_to_hz :: proc(p: Pitch) -> f32 {
	midi := pitch_to_midi(p)
	return 440.0 * math.pow_f32(2.0, f32(midi - 69) / 12.0)
}

// Returns the Concert -> Written interval (diatonic_delta, chromatic_delta) and written key signature.
effective_transposition :: proc(
	tr: Transposition,
	concert_key_sig: i8,
	display_transposed: bool,
) -> (
	diatonic_delta: int,
	chromatic_delta: int,
	written_key_sig: i8,
) {
	if !display_transposed || (tr.diatonic == 0 && tr.chromatic == 0) {
		return 0, 0, concert_key_sig
	}
	d := -int(tr.diatonic)
	c := -int(tr.chromatic)
	fifths := int(concert_key_sig) + (7 * c - 12 * d)
	for fifths > 6 {
		fifths -= 12
		d += 1
	}
	for fifths < -6 {
		fifths += 12
		d -= 1
	}
	return d, c, i8(clamp(fifths, -7, 7))
}

transpose_pitch :: proc(p: Pitch, diatonic_delta, chromatic_delta: int) -> Pitch {
	if diatonic_delta == 0 && chromatic_delta == 0 {
		return p
	}
	max_diatonic :: 10 * 7 + 6
	src_diatonic := int(p.octave) * 7 + int(p.step)
	src_midi := pitch_to_midi(p)

	dst_diatonic := clamp(src_diatonic + diatonic_delta, 0, max_diatonic)
	dst_midi := src_midi + chromatic_delta

	step := Step(dst_diatonic %% 7)
	oct := dst_diatonic / 7
	raw_alter := dst_midi - ((oct + 1) * 12 + STEP_SEMITONES[step])

	// Respell enharmonically if an extreme accidental exceeds double-sharp / double-flat.
	for raw_alter > 2 && dst_diatonic < max_diatonic {
		dst_diatonic += 1
		step = Step(dst_diatonic %% 7)
		oct = dst_diatonic / 7
		raw_alter = dst_midi - ((oct + 1) * 12 + STEP_SEMITONES[step])
	}
	for raw_alter < -2 && dst_diatonic > 0 {
		dst_diatonic -= 1
		step = Step(dst_diatonic %% 7)
		oct = dst_diatonic / 7
		raw_alter = dst_midi - ((oct + 1) * 12 + STEP_SEMITONES[step])
	}

	return Pitch {
		step   = step,
		octave = i8(oct),
		alter  = i8(clamp(raw_alter, -2, 2)),
	}
}

accidental_state_before :: proc(
	key_sig: i8,
	entries: []Entry,
	stop_idx: int,
	diatonic_delta := 0,
	chromatic_delta := 0,
) -> Bar_Accidental_State {
	state := bar_accidentals_init(key_sig)
	limit := clamp(stop_idx, 0, len(entries))
	for i in 0 ..< limit {
		for note in entries[i].notes {
			p := transpose_pitch(note.pitch, diatonic_delta, chromatic_delta)
			oct := clamp(int(p.octave), 0, len(state.active) - 1)
			state.active[oct][p.step] = p.alter
		}
	}
	return state
}

key_sig_name :: proc(fifths: i8, is_minor: bool) -> string {
	idx := clamp(int(fifths) + 7, 0, 14)
	major_names := [15]string {
		"Cb Major",
		"Gb Major",
		"Db Major",
		"Ab Major",
		"Eb Major",
		"Bb Major",
		"F Major",
		"C Major",
		"G Major",
		"D Major",
		"A Major",
		"E Major",
		"B Major",
		"F# Major",
		"C# Major",
	}
	minor_names := [15]string {
		"Ab Minor",
		"Eb Minor",
		"Bb Minor",
		"F Minor",
		"C Minor",
		"G Minor",
		"D Minor",
		"A Minor",
		"E Minor",
		"B Minor",
		"F# Minor",
		"C# Minor",
		"G# Minor",
		"D# Minor",
		"A# Minor",
	}
	return is_minor ? minor_names[idx] : major_names[idx]
}

@(rodata)
CLEF_NAMES := [Clef]string {
	.Treble     = "treble",
	.Treble_8vb = "treble_8vb",
	.Bass       = "bass",
	.Alto       = "alto",
	.Tenor      = "tenor",
}

@(rodata)
CLEF_TOP_LINE_DIATONIC := [Clef]int {
	.Treble     = 5 * 7 + int(Step.F),
	.Treble_8vb = 4 * 7 + int(Step.F),
	.Bass       = 3 * 7 + int(Step.A),
	.Alto       = 4 * 7 + int(Step.G),
	.Tenor      = 4 * 7 + int(Step.E),
}

clef_to_string :: proc(c: Clef) -> string {
	return CLEF_NAMES[c]
}

string_to_clef :: proc(s: string) -> Clef {
	if s == "treble8vb" {
		return .Treble_8vb
	}
	for name, clef in CLEF_NAMES {
		if s == name {
			return clef
		}
	}
	return .Treble
}

pitch_to_staff_step :: proc(p: Pitch, clef: Clef) -> int {
	note_diatonic := int(p.octave) * 7 + int(p.step)
	return CLEF_TOP_LINE_DIATONIC[clef] - note_diatonic
}

staff_step_to_pitch :: proc(staff_step: int, clef: Clef, alter: i8) -> Pitch {
	diatonic := clamp(CLEF_TOP_LINE_DIATONIC[clef] - staff_step, 0, 10 * 7 + 6)
	return Pitch{step = Step(diatonic %% 7), octave = i8(diatonic / 7), alter = alter}
}

bar_accidentals_init :: proc(key_sig: i8) -> Bar_Accidental_State {
	sharp_order := [7]Step{.F, .C, .G, .D, .A, .E, .B}
	flat_order := [7]Step{.B, .E, .A, .D, .G, .C, .F}
	key_alter: [Step]i8
	if key_sig > 0 {
		for i in 0 ..< min(int(key_sig), 7) {
			key_alter[sharp_order[i]] = 1
		}
	}
	else if key_sig < 0 {
		for i in 0 ..< min(int(-key_sig), 7) {
			key_alter[flat_order[i]] = -1
		}
	}
	state: Bar_Accidental_State
	for oct in 0 ..< len(state.active) {
		state.active[oct] = key_alter
	}
	return state
}

should_draw_accidental :: proc(state: ^Bar_Accidental_State, note: Note) -> bool {
	p := note.pitch
	oct := clamp(int(p.octave), 0, len(state.active) - 1)
	current := state.active[oct][p.step]
	state.active[oct][p.step] = p.alter
	if note.tie_end {
		return false
	}
	return p.alter != current
}

sort_chord_notes :: proc(notes: []Note) {
	for i := 1; i < len(notes); i += 1 {
		cur := notes[i]
		cur_key := int(cur.pitch.octave) * 14 + int(cur.pitch.step) * 2 + int(cur.pitch.alter)
		j := i - 1
		for j >= 0 {
			prev := notes[j]
			prev_key :=
				int(prev.pitch.octave) * 14 + int(prev.pitch.step) * 2 + int(prev.pitch.alter)
			if prev_key <= cur_key {
				break
			}
			notes[j + 1] = notes[j]
			j -= 1
		}
		notes[j + 1] = cur
	}
}

write_note :: proc(b: ^strings.Builder, n: Note) {
	if n.tie_end {
		strings.write_byte(b, '~')
	}
	step_chars := [Step]u8 {
		.C = 'C',
		.D = 'D',
		.E = 'E',
		.F = 'F',
		.G = 'G',
		.A = 'A',
		.B = 'B',
	}
	strings.write_byte(b, step_chars[n.pitch.step])
	switch n.pitch.alter {
	case -2:
		strings.write_string(b, "bb")
	case -1:
		strings.write_byte(b, 'b')
	case 1:
		strings.write_byte(b, '#')
	case 2:
		strings.write_string(b, "##")
	}
	fmt.sbprintf(b, "%d", n.pitch.octave)
	if n.tie_start {
		strings.write_byte(b, '~')
	}
}

parse_note :: proc(tok: string) -> (n: Note, ok: bool) {
	s := tok
	if len(s) == 0 {
		return {}, false
	}
	if s[0] == '~' {
		n.tie_end = true
		s = s[1:]
	}
	if len(s) > 0 && s[len(s) - 1] == '~' {
		n.tie_start = true
		s = s[:len(s) - 1]
	}
	if len(s) < 2 {
		return {}, false
	}
	switch s[0] {
	case 'C', 'c':
		n.pitch.step = .C
	case 'D', 'd':
		n.pitch.step = .D
	case 'E', 'e':
		n.pitch.step = .E
	case 'F', 'f':
		n.pitch.step = .F
	case 'G', 'g':
		n.pitch.step = .G
	case 'A', 'a':
		n.pitch.step = .A
	case 'B', 'b':
		n.pitch.step = .B
	case:
		return {}, false
	}
	s = s[1:]
	for len(s) > 0 {
		if s[0] == '#' {
			n.pitch.alter += 1
			s = s[1:]
		}
		else if s[0] == 'b' {
			n.pitch.alter -= 1
			s = s[1:]
		}
		else {
			break
		}
	}
	oct, oct_ok := strconv.parse_int(s)
	if !oct_ok {
		return {}, false
	}
	n.pitch.octave = i8(oct)
	return n, true
}

@(private = "file")
write_compact_f32 :: proc(b: ^strings.Builder, val: f32) {
	buf: [32]u8
	raw := fmt.bprintf(buf[:], "%.4f", val)
	end := len(raw)
	for end > 0 && raw[end - 1] == '0' {
		end -= 1
	}
	if end > 0 && raw[end - 1] == '.' {
		end -= 1
	}
	if end == 0 || (end == 1 && raw[0] == '-') {
		strings.write_byte(b, '0')
		return
	}
	strings.write_string(b, raw[:end])
}

write_entry :: proc(b: ^strings.Builder, entry: ^Entry, include_dur: bool) {
	if len(entry.notes) == 0 {
		strings.write_byte(b, 'r')
	}
	else {
		for note, i in entry.notes {
			if i > 0 {
				strings.write_byte(b, '+')
			}
			write_note(b, note)
		}
	}
	if include_dur {
		fmt.sbprintf(b, ":%d/%d", entry.duration.num, entry.duration.den)
	}
	if abs(entry.x_offset) >= 0.0005 {
		strings.write_byte(b, '@')
		write_compact_f32(b, entry.x_offset)
	}
}

parse_bar :: proc(bar_text: string, voice: ^Voice) {
	if len(bar_text) == 0 {
		return
	}
	tokens := strings.fields(bar_text)
	defer delete(tokens)
	last_dur := Rational{1, 4}
	for tok in tokens {
		raw_tok := tok
		x_off: f32 = 0.0
		if at := strings.last_index_byte(raw_tok, '@'); at >= 0 {
			if parsed_off, ok := strconv.parse_f32(raw_tok[at + 1:]); ok {
				x_off = clamp(parsed_off, -2.0, 2.0)
			}
			raw_tok = raw_tok[:at]
		}
		body := raw_tok
		dur := last_dur
		if colon := strings.index_byte(raw_tok, ':'); colon >= 0 {
			body = raw_tok[:colon]
			if parsed, ok := parse_rational(raw_tok[colon + 1:]); ok {
				dur = parsed
				last_dur = parsed
			}
		}
		entry := Entry {
			duration = dur,
			x_offset = x_off,
		}
		if body != "r" && body != "R" {
			note_rest := body
			for note_tok in strings.split_iterator(&note_rest, "+") {
				if note, ok := parse_note(note_tok); ok {
					append(&entry.notes, note)
				}
			}
		}
		append(&voice.entries, entry)
	}
}

