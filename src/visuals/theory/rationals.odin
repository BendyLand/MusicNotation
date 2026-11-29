package theory

import "core:strconv"
import "core:strings"

gcd_i32 :: proc(a, b: i32) -> i32 {
	x, y := a, b
	for y != 0 {
		x, y = y, x % y
	}
	return x == 0 ? 1 : x
}

gcd_i64 :: proc(a, b: i64) -> i64 {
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

note_kind_to_rational :: proc(kind: Note_Kind) -> Rational {
	switch kind {
	case .Whole:
		return {1, 1}
	case .Half:
		return {1, 2}
	case .Quarter:
		return {1, 4}
	case .Eighth:
		return {1, 8}
	case .Sixteenth:
		return {1, 16}
	case .Thirty_Second:
		return {1, 32}
	}
	return {1, 4}
}

measure_capacity :: proc(meta: Measure_Meta) -> Rational {
	if meta.time_sig.num <= 0 || meta.time_sig.den <= 0 {
		return {4, 4}
	}
	return meta.time_sig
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
	g := gcd_i32(abs(num), den)
	return {num / g, den / g}
}

rational_add :: proc(a, b: Rational) -> Rational {
	a_norm := a.den == 0 ? Rational{0, 1} : a
	b_norm := b.den == 0 ? Rational{0, 1} : b
	num := i64(a_norm.num) * i64(b_norm.den) + i64(b_norm.num) * i64(a_norm.den)
	den := i64(a_norm.den) * i64(b_norm.den)
	if den == 0 || num == 0 {
		return {0, 1}
	}
	g := gcd_i64(abs(num), abs(den))
	return {i32(num / g), i32(den / g)}
}

classify_duration :: proc(r: Rational) -> (kind: Note_Kind, dots: int) {
	if r.num <= 0 || r.den <= 0 {
		return .Quarter, 0
	}
	g := gcd_i32(r.num, r.den)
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

largest_standard_dur_le :: proc(rem: Rational) -> (Rational, bool) {
	candidates := [6]Rational{{1, 1}, {1, 2}, {1, 4}, {1, 8}, {1, 16}, {1, 32}}
	for c in candidates {
		if rational_cmp(c, rem) <= 0 {
			return c, true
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
	if norm.den <= 32 && (32 % norm.den) == 0 {
		ticks := norm.num * (32 / norm.den)
		units := [6]i32{1, 2, 4, 8, 16, 32}
		for u in units {
			if (ticks & u) != 0 {
				dur := rational_reduce({u, 32})
				inject_at(entries, idx, Entry{duration = dur})
				idx += 1
				ticks -= u
			}
		}
		for ticks >= 32 {
			inject_at(entries, idx, Entry{duration = {1, 1}})
			idx += 1
			ticks -= 32
		}
	}
	else {
		inject_at(entries, idx, Entry{duration = norm})
	}
}
