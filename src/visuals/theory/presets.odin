package theory

import "core:strings"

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

dynamic_has_custom_offset :: proc(dm: Dynamic_Mark) -> bool {
	if abs(dm.start_dx) >= 0.0005 || abs(dm.dy) >= 0.0005 {
		return true
	}
	return dynamic_is_spanner(dm.kind) && abs(dm.end_dx) >= 0.0005
}

@(rodata)
ARTICULATION_LABELS := [Articulation_Kind]string {
	.None             = "None",
	.Staccato         = "Staccato (.)",
	.Staccatissimo    = "Staccatissimo (Wedge)",
	.Tenuto           = "Tenuto (-)",
	.Accent           = "Accent (>)",
	.Marcato          = "Marcato (^)",
	.Tenuto_Staccato  = "Tenuto-Staccato / Portato (-.)",
	.Accent_Staccato  = "Staccato-Accent (>.)",
	.Marcato_Staccato = "Marcato-Staccato (^.)",
	.Tenuto_Accent    = "Tenuto-Accent (>-)",
	.Marcato_Tenuto   = "Marcato-Tenuto (^-)",
}

@(rodata)
ARTICULATION_KEYS := [Articulation_Kind]string {
	.None             = "",
	.Staccato         = "staccato",
	.Staccatissimo    = "staccatissimo",
	.Tenuto           = "tenuto",
	.Accent           = "accent",
	.Marcato          = "marcato",
	.Tenuto_Staccato  = "tenuto_staccato",
	.Accent_Staccato  = "accent_staccato",
	.Marcato_Staccato = "marcato_staccato",
	.Tenuto_Accent    = "tenuto_accent",
	.Marcato_Tenuto   = "marcato_tenuto",
}

articulation_label :: proc(kind: Articulation_Kind) -> string {
	return ARTICULATION_LABELS[kind]
}

articulation_to_string :: proc(kind: Articulation_Kind) -> string {
	return ARTICULATION_KEYS[kind]
}

string_to_articulation :: proc(text: string) -> (Articulation_Kind, bool) {
	trimmed := strings.trim_space(text)
	if len(trimmed) == 0 {
		return .None, false
	}
	for key, kind in ARTICULATION_KEYS {
		if kind != .None && strings.equal_fold(trimmed, key) {
			return kind, true
		}
	}
	if strings.equal_fold(trimmed, "stac") || trimmed == "." {
		return .Staccato, true
	}
	if strings.equal_fold(trimmed, "staccatiss") || strings.equal_fold(trimmed, "wedge") {
		return .Staccatissimo, true
	}
	if strings.equal_fold(trimmed, "ten") || trimmed == "-" {
		return .Tenuto, true
	}
	if strings.equal_fold(trimmed, "acc") || trimmed == ">" {
		return .Accent, true
	}
	if strings.equal_fold(trimmed, "marc") || trimmed == "^" {
		return .Marcato, true
	}
	if strings.equal_fold(trimmed, "portato") ||
	   strings.equal_fold(trimmed, "staccato_tenuto") ||
	   strings.equal_fold(trimmed, "ten_stac") {
		return .Tenuto_Staccato, true
	}
	if strings.equal_fold(trimmed, "staccato_accent") || strings.equal_fold(trimmed, "acc_stac") {
		return .Accent_Staccato, true
	}
	if strings.equal_fold(trimmed, "staccato_marcato") || strings.equal_fold(trimmed, "marc_stac") {
		return .Marcato_Staccato, true
	}
	if strings.equal_fold(trimmed, "accent_tenuto") || strings.equal_fold(trimmed, "ten_acc") {
		return .Tenuto_Accent, true
	}
	if strings.equal_fold(trimmed, "tenuto_marcato") || strings.equal_fold(trimmed, "marc_ten") {
		return .Marcato_Tenuto, true
	}
	return .None, false
}

// Accents, marcatos, and two-part combined articulations always sit outside the 5-line staff.
articulation_always_outside_staff :: proc(kind: Articulation_Kind) -> bool {
	#partial switch kind {
	case .Accent,
	     .Marcato,
	     .Tenuto_Staccato,
	     .Accent_Staccato,
	     .Marcato_Staccato,
	     .Tenuto_Accent,
	     .Marcato_Tenuto:
		return true
	}
	return false
}

@(rodata)
INSTRUMENT_PRESETS := [Instrument_Preset]Instrument_Preset_Spec {
	// Woodwinds
	.Flute             = {"Flute", .Treble, false, .Concert, .Flute},
	.Piccolo           = {"Piccolo", .Treble, false, .Octave_Up, .Flute},
	.Oboe              = {"Oboe", .Treble, false, .Concert, .Oboe},
	.English_Horn      = {"English Horn", .Treble, false, .F_Horn, .Oboe},
	.Clarinet_Bb       = {"Clarinet in Bb", .Treble, false, .Bb_Treble, .Clarinet},
	.Bass_Clarinet     = {"Bass Clarinet", .Treble, false, .Bb_Tenor, .Clarinet},
	.Bassoon           = {"Bassoon", .Tenor, false, .Concert, .Oboe},
	.Alto_Sax          = {"Alto Saxophone", .Treble, false, .Eb_Alto, .Clarinet},
	.Tenor_Sax         = {"Tenor Saxophone", .Treble, false, .Bb_Tenor, .Clarinet},
	// Brass
	.Trumpet_Bb        = {"Trumpet in Bb", .Treble, false, .Bb_Treble, .Brass},
	.Horn_F            = {"Horn in F", .Treble, false, .F_Horn, .Brass},
	.Trombone          = {"Trombone", .Bass, false, .Concert, .Brass},
	.Tuba              = {"Tuba", .Bass, false, .Concert, .Brass},
	// Strings
	.Violin            = {"Violin", .Treble, false, .Concert, .Strings},
	.Viola             = {"Viola", .Alto, false, .Concert, .Strings},
	.Violoncello       = {"Violoncello", .Bass, false, .Concert, .Strings},
	.Double_Bass       = {"Double Bass", .Bass, false, .Octave_Down, .Strings},
	.Pizzicato_Strings = {"Pizzicato Strings", .Treble, false, .Concert, .Pizzicato},
	// Keyboards, Plucked & Mallets
	.Piano             = {"Piano", .Treble, true, .Concert, .Piano},
	.Harpsichord       = {"Harpsichord", .Treble, true, .Concert, .Harpsichord},
	.Acoustic_Guitar   = {"Acoustic Guitar", .Treble, false, .Octave_Down, .Guitar},
	.Concert_Harp      = {"Concert Harp", .Treble, true, .Concert, .Harp},
	.Marimba           = {"Marimba", .Treble, false, .Concert, .Mallet},
	// Choir Voices
	.Soprano           = {"Soprano", .Treble, false, .Concert, .Choir},
	.Alto              = {"Alto", .Treble, false, .Concert, .Choir},
	.Tenor             = {"Tenor", .Treble_8vb, false, .Concert, .Choir},
	.Bass              = {"Bass", .Bass, false, .Concert, .Choir},
}

instrument_preset_spec :: proc(preset: Instrument_Preset) -> Instrument_Preset_Spec {
	return INSTRUMENT_PRESETS[preset]
}
