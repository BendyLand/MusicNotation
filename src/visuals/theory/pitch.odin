package theory

import "core:fmt"
import "core:math"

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

pitch_to_staff_step :: proc(p: Pitch, clef: Clef) -> int {
	note_diatonic := int(p.octave) * 7 + int(p.step)
	return CLEF_TOP_LINE_DIATONIC[clef] - note_diatonic
}

staff_step_to_pitch :: proc(staff_step: int, clef: Clef, alter: i8) -> Pitch {
	diatonic := clamp(CLEF_TOP_LINE_DIATONIC[clef] - staff_step, 0, 10 * 7 + 6)
	return Pitch{step = Step(diatonic %% 7), octave = i8(diatonic / 7), alter = alter}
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
