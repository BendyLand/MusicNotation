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

clamp_tempo_bpm :: proc "contextless" (bpm: f32) -> f32 {
	return clamp(bpm, MIN_TEMPO_BPM, MAX_TEMPO_BPM)
}

effective_tempo_bpm :: proc "contextless" (meta: Measure_Meta) -> f32 {
	if meta.tempo_bpm <= 0.0 {
		return shared.DEFAULT_BPM
	}
	return clamp_tempo_bpm(meta.tempo_bpm)
}

rational_to_seconds :: proc(dur: Rational, bpm: f32) -> f32 {
	return shared.whole_to_seconds(rational_to_f32(dur), bpm)
}
