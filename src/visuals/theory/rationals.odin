package theory

import "../../shared"
import "base:intrinsics"
import "core:strconv"
import "core:strings"

@(rodata)
NOTE_KIND_RATIONALS := [Note_Kind]Rational {
	.Whole         = {1, 1},
	.Half          = {1, 2},
	.Quarter       = {1, 4},
	.Eighth        = {1, 8},
	.Sixteenth     = {1, 16},
	.Thirty_Second = {1, 32},
}

gcd :: proc(a, b: $T) -> T where intrinsics.type_is_integer(T) {
	x, y := a, b
	for y != 0 {
		x, y = y, x % y
	}
	return x == 0 ? 1 : x
}

step_beat_unit :: proc(cur: i32, delta: int) -> i32 {
	units := [6]i32{1, 2, 4, 8, 16, 32}
	idx := 2
	for u, i in units {
		if u == cur {
			idx = i
			break
		}
	}
	idx = clamp(idx + delta, 0, len(units) - 1)
	return units[idx]
}

parse_rational :: proc(s: string) -> (r: Rational, ok: bool) {
	slash := strings.index_byte(s, '/')
	if slash < 0 {
		return {}, false
	}
	num, ok_n := strconv.parse_int(s[:slash])
	den, ok_d := strconv.parse_int(s[slash + 1:])
	if !ok_n || !ok_d || den == 0 {
		return {}, false
	}
	return Rational{i32(num), i32(den)}, true
}

rational_cmp :: proc(a, b: Rational) -> int {
	a_norm := a.den == 0 ? Rational{0, 1} : a
	b_norm := b.den == 0 ? Rational{0, 1} : b
	lhs := i64(a_norm.num) * i64(b_norm.den)
	rhs := i64(b_norm.num) * i64(a_norm.den)
	if lhs < rhs {return -1}
	if lhs > rhs {return 1}
	return 0
}

rational_to_f32 :: proc(r: Rational) -> f32 {
	if r.den == 0 {
		return 0.0
	}
	return f32(r.num) / f32(r.den)
}

rational_reduce :: proc(r: Rational) -> Rational {
	if r.den == 0 || r.num == 0 {
		return {0, 1}
	}
	num := r.num
	den := r.den
	if den < 0 {
		num = -num
		den = -den
	}
	g := gcd(abs(num), den)
	return {num / g, den / g}
}

note_kind_to_rational :: proc(kind: Note_Kind, is_dotted: bool = false) -> Rational {
	base := NOTE_KIND_RATIONALS[kind]
	if !is_dotted {
		return base
	}
	return rational_reduce({base.num * 3, base.den * 2})
}

measure_capacity :: proc(meta: Measure_Meta) -> Rational {
	if meta.time_sig.num <= 0 || meta.time_sig.den <= 0 {
		return {4, 4}
	}
	return meta.time_sig
}

rational_add :: proc(a, b: Rational) -> Rational {
	a_norm := a.den == 0 ? Rational{0, 1} : a
	b_norm := b.den == 0 ? Rational{0, 1} : b
	num := i64(a_norm.num) * i64(b_norm.den) + i64(b_norm.num) * i64(a_norm.den)
	den := i64(a_norm.den) * i64(b_norm.den)
	if den == 0 || num == 0 {
		return {0, 1}
	}
	g := gcd(abs(num), abs(den))
	return {i32(num / g), i32(den / g)}
}

classify_duration :: proc(r: Rational) -> (kind: Note_Kind, dots: int) {
	if r.num <= 0 || r.den <= 0 {
		return .Quarter, 0
	}
	g := gcd(r.num, r.den)
	num := r.num / g
	den := r.den / g

	base_den := den
	if num == 3 && den >= 2 {
		dots = 1
		base_den = den / 2
	}
	else if num == 7 && den >= 4 {
		dots = 2
		base_den = den / 4
	}
	else if num != 1 {
		val := f64(num) / f64(den)
		if val >= 0.75 {return .Whole, 0}
		if val >= 0.375 {return .Half, 0}
		if val >= 0.1875 {return .Quarter, 0}
		if val >= 0.09375 {return .Eighth, 0}
		if val >= 0.046875 {return .Sixteenth, 0}
		return .Thirty_Second, 0
	}

	switch base_den {
	case 1:
		return .Whole, dots
	case 2:
		return .Half, dots
	case 4:
		return .Quarter, dots
	case 8:
		return .Eighth, dots
	case 16:
		return .Sixteenth, dots
	case:
		if base_den < 1 {return .Whole, dots}
		return .Thirty_Second, dots
	}
}

rational_sub :: proc(a, b: Rational) -> Rational {
	return rational_add(a, {-b.num, b.den})
}

largest_standard_dur_le :: proc(
	rem: Rational,
	allow_dotted: bool = false,
) -> (
	Rational,
	bool,
) {
	if allow_dotted {
		@(static, rodata)
		dotted_and_plain := [12]Rational {
			{3, 2},
			{1, 1},
			{3, 4},
			{1, 2},
			{3, 8},
			{1, 4},
			{3, 16},
			{1, 8},
			{3, 32},
			{1, 16},
			{3, 64},
			{1, 32},
		}
		for c in dotted_and_plain {
			if rational_cmp(c, rem) <= 0 {
				return c, true
			}
		}
	}
	else {
		for c in NOTE_KIND_RATIONALS {
			if rational_cmp(c, rem) <= 0 {
				return c, true
			}
		}
	}
	if rem.num > 0 && rem.den > 0 {
		return rational_reduce(rem), true
	}
	return {}, false
}

voice_duration_sum :: proc(entries: []Entry) -> Rational {
	sum := Rational{0, 1}
	for &e in entries {
		sum = rational_add(sum, e.duration)
	}
	return sum
}

inject_remainder_rests :: proc(entries: ^[dynamic]Entry, insert_idx: int, rem: Rational) {
	norm := rational_reduce(rem)
	if norm.num <= 0 || norm.den <= 0 {
		return
	}
	idx := insert_idx
	if norm.den <= 64 && (64 % norm.den) == 0 {
		ticks := norm.num * (64 / norm.den)
		units := [7]i32{1, 2, 4, 8, 16, 32, 64}
		for u in units {
			if (ticks & u) != 0 {
				dur := rational_reduce({u, 64})
				inject_at(entries, idx, Entry{duration = dur})
				idx += 1
				ticks -= u
			}
		}
		for ticks >= 64 {
			inject_at(entries, idx, Entry{duration = {1, 1}})
			idx += 1
			ticks -= 64
		}
	}
	else {
		inject_at(entries, idx, Entry{duration = norm})
	}
}

rational_to_seconds :: proc(dur: Rational, bpm: f32) -> f32 {
	return shared.whole_to_seconds(rational_to_f32(dur), bpm)
}

beam_level :: proc(kind: Note_Kind) -> int {
	#partial switch kind {
	case .Eighth:
		return 1
	case .Sixteenth:
		return 2
	case .Thirty_Second:
		return 3
	}
	return 0
}

@(private = "file")
has_four_plain_eighths_in_window :: proc(entries: []Entry, win_lo, win_hi: Rational) -> bool {
	cur := Rational{0, 1}
	matched := 0
	for &e in entries {
		end_off := rational_add(cur, e.duration)
		if rational_cmp(end_off, win_lo) <= 0 {
			cur = end_off
			continue
		}
		if rational_cmp(cur, win_hi) >= 0 {
			break
		}
		if rational_cmp(cur, win_lo) < 0 || rational_cmp(end_off, win_hi) > 0 {
			return false
		}
		norm_dur := rational_reduce(e.duration)
		if len(e.notes) == 0 || norm_dur.num != 1 || norm_dur.den != 8 {
			return false
		}
		matched += 1
		cur = end_off
	}
	return matched == 4
}

@(private = "file")
build_measure_beam_windows :: proc(
	entries: []Entry,
	time_sig: Rational,
	out_bounds: [][2]Rational,
) -> int {
	ts := (time_sig.num > 0 && time_sig.den > 0) ? time_sig : Rational{4, 4}
	cnt := 0
	push_win :: proc(out_b: [][2]Rational, c: ^int, lo, hi: Rational) {
		if c^ < len(out_b) && rational_cmp(lo, hi) < 0 {
			out_b[c^] = {rational_reduce(lo), rational_reduce(hi)}
			c^ += 1
		}
	}

	num := ts.num
	den := ts.den
	if (den == 8 || den == 16) && (num == 3 || (num >= 6 && (num % 3) == 0)) {
		groups := int(num / 3)
		for g in 0 ..< groups {
			push_win(out_bounds, &cnt, {i32(g * 3), den}, {i32((g + 1) * 3), den})
		}
	}
	else if (den == 8 || den == 16) && num >= 5 && (num % 2) == 1 {
		// Asymmetric meters like 5/8 (3+2), 7/8 (3+2+2), etc.
		push_win(out_bounds, &cnt, {0, 1}, {3, den})
		pos: i32 = 3
		for pos < num {
			step := min(i32(2), num - pos)
			push_win(out_bounds, &cnt, {pos, den}, {pos + step, den})
			pos += step
		}
	}
	else if (den == 8 || den == 16) && (num % 2) == 0 {
		groups := int(num / 2)
		for g in 0 ..< groups {
			push_win(out_bounds, &cnt, {i32(g * 2), den}, {i32((g + 1) * 2), den})
		}
	}
	else if (num == 4 && den == 4) || den == 2 {
		// In 4/4 and N/2 meters, four consecutive plain 8ths in a half-note span [k/2, (k+1)/2)
		// beam together as a group of 4; mixed subdivisions or rests subdivide by quarter beat (1/4).
		half_count := (num == 4 && den == 4) ? 2 : int(max(i32(1), num))
		for h in 0 ..< half_count {
			h_lo := Rational{i32(h), 2}
			h_hi := Rational{i32(h + 1), 2}
			if has_four_plain_eighths_in_window(entries, h_lo, h_hi) {
				push_win(out_bounds, &cnt, h_lo, h_hi)
			}
			else {
				h_mid := Rational{i32(h * 2 + 1), 4}
				push_win(out_bounds, &cnt, h_lo, h_mid)
				push_win(out_bounds, &cnt, h_mid, h_hi)
			}
		}
	}
	else {
		// Simple meters (2/4, 3/4, 5/4, etc.): group by single beat {1, den} (or {1, 4} for quarter-based)
		unit_den := den > 0 ? den : 4
		beat_count := int(max(i32(1), num))
		for b in 0 ..< beat_count {
			push_win(out_bounds, &cnt, {i32(b), unit_den}, {i32(b + 1), unit_den})
		}
	}
	return cnt
}

// Assigns a non-negative beam group ID to each entry belonging to a beamed group of >= 2 notes,
// or -1 for rests, quarter-or-longer notes, syncopations crossing beat boundaries, and singletons.
compute_entry_beam_groups :: proc(
	entries: []Entry,
	time_sig: Rational,
	out_group_ids: []int,
) -> int {
	n := min(len(entries), len(out_group_ids))
	for i in 0 ..< n {
		out_group_ids[i] = -1
	}
	if n < 2 {
		return 0
	}

	windows: [32][2]Rational
	win_cnt := build_measure_beam_windows(entries[:n], time_sig, windows[:])

	find_win :: proc(wins: [][2]Rational, start_off, end_off: Rational) -> int {
		for w, idx in wins {
			if rational_cmp(start_off, w[0]) >= 0 && rational_cmp(start_off, w[1]) < 0 {
				if rational_cmp(end_off, w[1]) <= 0 {
					return idx
				}
				return -1
			}
		}
		// Fallback beyond nominal bar capacity: group within quarter-note {1, 4} beats
		if start_off.den > 0 && end_off.den > 0 {
			q_idx := int((i64(start_off.num) * 4) / i64(start_off.den))
			q_hi := Rational{i32(q_idx + 1), 4}
			if rational_cmp(end_off, q_hi) <= 0 {
				return 1000 + q_idx
			}
		}
		return -1
	}

	next_group := 0
	run_start := -1
	run_win := -1
	cur_off := Rational{0, 1}

	flush_run :: proc(out_ids: []int, r_start: ^int, r_end: int, next_g: ^int) {
		if r_start^ >= 0 && r_end - r_start^ >= 2 {
			gid := next_g^
			next_g^ += 1
			for k in r_start^ ..< r_end {
				out_ids[k] = gid
			}
		}
		r_start^ = -1
	}

	for i in 0 ..< n {
		e := &entries[i]
		end_off := rational_add(cur_off, e.duration)
		kind, _ := classify_duration(e.duration)
		lvl := beam_level(kind)
		if len(e.notes) > 0 && lvl >= 1 {
			w_idx := find_win(windows[:win_cnt], cur_off, end_off)
			if w_idx >= 0 {
				if run_start >= 0 && w_idx == run_win {
					// Continue current beam group
				}
				else {
					flush_run(out_group_ids, &run_start, i, &next_group)
					run_start = i
					run_win = w_idx
				}
			}
			else {
				flush_run(out_group_ids, &run_start, i, &next_group)
			}
		}
		else {
			flush_run(out_group_ids, &run_start, i, &next_group)
		}
		cur_off = end_off
	}
	flush_run(out_group_ids, &run_start, n, &next_group)
	return next_group
}

beam_breaks_sublevel :: proc(level: int, boundary_offset: Rational) -> bool {
	if level < 3 || boundary_offset.den <= 0 {
		return false
	}
	// Subdivide 32nd-note beams at eighth-note (1/8) sub-beat boundaries while keeping primary beam continuous.
	return (i64(boundary_offset.num) * 8) % i64(boundary_offset.den) == 0
}

isolated_beamlet_points_right :: proc(
	idx_in_group, group_len: int,
	onset: Rational,
	level: int,
) -> bool {
	if idx_in_group <= 0 {
		return true
	}
	if idx_in_group >= group_len - 1 {
		return false
	}
	sub_den: i64 = level >= 3 ? 16 : 8
	den := i64(max(i32(1), onset.den))
	return (i64(onset.num) * sub_den) % den == 0
}

