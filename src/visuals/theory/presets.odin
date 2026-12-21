package theory

import "../../shared"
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

default_transposition_for_name :: proc(name: string) -> Transposition {
	if shared.contains_ci(name, "in c") {
		return TRANSPOSITION_PRESETS[.Concert]
	}
	if shared.contains_ci(name, "bass clarinet") || shared.contains_ci(name, "tenor sax") {
		return TRANSPOSITION_PRESETS[.Bb_Tenor]
	}
	if shared.contains_ci(name, "eb clarinet") || shared.contains_ci(name, "sopranino") {
		return TRANSPOSITION_PRESETS[.Eb_Sop]
	}
	if shared.contains_ci(name, "alto sax") ||
	   shared.contains_ci(name, "baritone sax") ||
	   shared.contains_ci(name, "bari sax") {
		return TRANSPOSITION_PRESETS[.Eb_Alto]
	}
	if shared.contains_ci(name, "a clarinet") || shared.contains_ci(name, "clarinet in a") {
		return TRANSPOSITION_PRESETS[.A_Clarinet]
	}
	if shared.contains_ci(name, "trumpet") ||
	   shared.contains_ci(name, "cornet") ||
	   shared.contains_ci(name, "flugel") ||
	   shared.contains_ci(name, "clarinet") ||
	   shared.contains_ci(name, "soprano sax") {
		return TRANSPOSITION_PRESETS[.Bb_Treble]
	}
	if shared.contains_ci(name, "horn in f") ||
	   shared.contains_ci(name, "french horn") ||
	   shared.contains_ci(name, "english horn") ||
	   shared.contains_ci(name, "cor anglais") {
		return TRANSPOSITION_PRESETS[.F_Horn]
	}
	if shared.contains_ci(name, "alto flute") {
		return TRANSPOSITION_PRESETS[.G_Alto_Flute]
	}
	if shared.contains_ci(name, "piccolo") {
		return TRANSPOSITION_PRESETS[.Octave_Up]
	}
	if shared.contains_ci(name, "guitar") ||
	   shared.contains_ci(name, "contrabass") ||
	   shared.contains_ci(name, "double bass") {
		return TRANSPOSITION_PRESETS[.Octave_Down]
	}
	return TRANSPOSITION_PRESETS[.Concert]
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
		if shared.equal_ci(tok, r) {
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
		   shared.equal_ci(raw_words[w_i], "in") &&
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
	if word_count == 2 && shared.equal_ci(words[0], "french") && shared.equal_ci(words[1], "horn") {
		push_str(buf, &pos, "Hn.")
	}
	else if word_count == 2 && shared.equal_ci(words[0], "double") && shared.equal_ci(words[1], "bass") {
		push_str(buf, &pos, "Cb.")
	}
	else if word_count == 2 && shared.equal_ci(words[0], "cor") && shared.equal_ci(words[1], "anglais") {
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
			if shared.equal_ci(last, entry.full) {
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
