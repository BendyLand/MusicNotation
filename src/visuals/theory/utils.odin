package theory

import "core:fmt"
import "core:math"
import "core:strconv"
import "core:strings"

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

clef_to_string :: proc(c: Clef) -> string {
	switch c {
	case .Treble:
		return "treble"
	case .Bass:
		return "bass"
	case .Alto:
		return "alto"
	case .Tenor:
		return "tenor"
	}
	return "treble"
}

string_to_clef :: proc(s: string) -> Clef {
	switch s {
	case "bass":
		return .Bass
	case "alto":
		return .Alto
	case "tenor":
		return .Tenor
	case:
		return .Treble
	}
}

pitch_to_staff_step :: proc(p: Pitch, clef: Clef) -> int {
	top_line_diatonic: int
	switch clef {
	case .Treble:
		top_line_diatonic = 5 * 7 + int(Step.F)
	case .Bass:
		top_line_diatonic = 3 * 7 + int(Step.A)
	case .Alto:
		top_line_diatonic = 4 * 7 + int(Step.G)
	case .Tenor:
		top_line_diatonic = 4 * 7 + int(Step.E)
	}
	note_diatonic := int(p.octave) * 7 + int(p.step)
	return top_line_diatonic - note_diatonic
}

staff_step_to_pitch :: proc(staff_step: int, clef: Clef, alter: i8) -> Pitch {
	top_line_diatonic: int
	switch clef {
	case .Treble:
		top_line_diatonic = 5 * 7 + int(Step.F)
	case .Bass:
		top_line_diatonic = 3 * 7 + int(Step.A)
	case .Alto:
		top_line_diatonic = 4 * 7 + int(Step.G)
	case .Tenor:
		top_line_diatonic = 4 * 7 + int(Step.E)
	}
	diatonic := clamp(top_line_diatonic - staff_step, 0, 10 * 7 + 6)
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

accidental_state_before :: proc(
	key_sig: i8,
	entries: []Entry,
	stop_idx: int,
) -> Bar_Accidental_State {
	state := bar_accidentals_init(key_sig)
	limit := clamp(stop_idx, 0, len(entries))
	for i in 0 ..< limit {
		for note in entries[i].notes {
			p := note.pitch
			oct := clamp(int(p.octave), 0, len(state.active) - 1)
			state.active[oct][p.step] = p.alter
		}
	}
	return state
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
}

parse_bar :: proc(bar_text: string, voice: ^Voice) {
	if len(bar_text) == 0 {
		return
	}
	tokens := strings.fields(bar_text)
	defer delete(tokens)
	last_dur := Rational{1, 4}
	for tok in tokens {
		body := tok
		dur := last_dur
		if colon := strings.index_byte(tok, ':'); colon >= 0 {
			body = tok[:colon]
			if parsed, ok := parse_rational(tok[colon + 1:]); ok {
				dur = parsed
				last_dur = parsed
			}
		}
		entry := Entry {
			duration = dur,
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

pitch_to_hz :: proc(p: Pitch) -> f32 {
	step_semitones := [Step]int {
		.C = 0,
		.D = 2,
		.E = 4,
		.F = 5,
		.G = 7,
		.A = 9,
		.B = 11,
	}
	midi := (int(p.octave) + 1) * 12 + step_semitones[p.step] + int(p.alter)
	return 440.0 * math.pow_f32(2.0, f32(midi - 69) / 12.0)
}

rational_to_seconds :: proc(dur: Rational, bpm: f32) -> f32 {
	return rational_to_f32(dur) * (240.0 / max(bpm, 1.0))
}
