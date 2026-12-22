package theory

import "core:fmt"
import "core:strconv"
import "core:strings"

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

write_phrase_mark :: proc(b: ^strings.Builder, pm: Phrase_Mark) {
	if pm.kind == .None {
		return
	}
	write_dynamic_anchor(b, pm.start_measure, pm.start_beat)
	strings.write_string(b, "..")
	write_dynamic_anchor(b, pm.end_measure, pm.end_beat)
	strings.write_byte(b, ':')
	strings.write_string(b, phrase_to_string(pm.kind))
	if phrase_has_custom_offset(pm) {
		strings.write_byte(b, '(')
		write_compact_f32(b, pm.start_dx)
		strings.write_byte(b, ',')
		write_compact_f32(b, pm.end_dx)
		strings.write_byte(b, ',')
		write_compact_f32(b, pm.dy)
		strings.write_byte(b, ')')
	}
}

parse_phrase_mark :: proc(tok: string) -> (pm: Phrase_Mark, ok: bool) {
	dots := strings.index(tok, "..")
	if dots <= 0 {
		return {}, false
	}
	start_dx: f32 = 0.0
	end_dx: f32 = 0.0
	dy: f32 = 0.0
	work := tok
	if len(work) > 3 && work[len(work) - 1] == ')' {
		if lp := strings.last_index_byte(work, '('); lp > dots {
			inner := work[lp + 1 : len(work) - 1]
			work = work[:lp]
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
	kind := Phrase_Kind.Slur
	loc := work
	if colon := strings.last_index_byte(work, ':'); colon > dots {
		parsed_kind, k_ok := string_to_phrase(work[colon + 1:])
		if !k_ok || parsed_kind == .None {
			return {}, false
		}
		kind = parsed_kind
		loc = work[:colon]
	}
	sm, sb, ok0 := parse_dynamic_anchor(loc[:dots])
	em, eb, ok1 := parse_dynamic_anchor(loc[dots + 2:])
	if !ok0 || !ok1 {
		return {}, false
	}
	if em < sm || (em == sm && rational_cmp(eb, sb) < 0) {
		em = sm
		eb = sb
	}
	return Phrase_Mark {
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
	if len(entry.notes) > 0 && entry.articulation != .None {
		strings.write_byte(b, '!')
		strings.write_string(b, articulation_to_string(entry.articulation))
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
		artic: Articulation_Kind = .None
		if bang := strings.last_index_byte(raw_tok, '!'); bang >= 0 {
			if parsed_artic, ok := string_to_articulation(raw_tok[bang + 1:]); ok {
				artic = parsed_artic
			}
			raw_tok = raw_tok[:bang]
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
		if len(entry.notes) > 0 {
			entry.articulation = artic
		}
		append(&voice.entries, entry)
	}
}

format_beat_range :: proc(
	buf: []u8,
	start_beat, end_beat, time_sig: Rational,
) -> string {
	sb := rational_reduce(start_beat)
	eb := rational_reduce(end_beat)
	den := time_sig.den > 0 ? time_sig.den : 4
	s_den := max(i32(1), sb.den)
	e_den := max(i32(1), eb.den)
	if (i64(sb.num) * i64(den)) % i64(s_den) == 0 &&
	   (i64(eb.num) * i64(den)) % i64(e_den) == 0 {
		b0 := int((i64(sb.num) * i64(den)) / i64(s_den)) + 1
		b1 := int((i64(eb.num) * i64(den)) / i64(e_den))
		if b1 <= b0 {
			return fmt.bprintf(buf, "Beat %d", b0)
		}
		return fmt.bprintf(buf, "Beats %d-%d", b0, b1)
	}
	if sb.num <= 0 {
		return fmt.bprintf(buf, "0..%d/%d", eb.num, e_den)
	}
	return fmt.bprintf(buf, "%d/%d..%d/%d", sb.num, s_den, eb.num, e_den)
}
