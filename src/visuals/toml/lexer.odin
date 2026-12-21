package toml

import "core:math"
import "core:mem"
import "core:strconv"
import "core:strings"

@(private)
eof :: proc(p: ^Parser) -> bool {
	return p.pos >= len(p.src)
}

@(private)
peek :: proc(p: ^Parser) -> u8 {
	if p.pos >= len(p.src) {
		return 0
	}
	return p.src[p.pos]
}

@(private)
peek_at :: proc(p: ^Parser, offset: int) -> u8 {
	idx := p.pos + offset
	if idx < 0 || idx >= len(p.src) {
		return 0
	}
	return p.src[idx]
}

@(private)
advance :: proc(p: ^Parser) -> u8 {
	if p.pos >= len(p.src) {
		return 0
	}
	ch := p.src[p.pos]
	p.pos += 1
	if ch == '\n' {
		p.line += 1
		p.col = 1
	} else {
		p.col += 1
	}
	return ch
}

@(private)
fail :: proc(p: ^Parser, msg: string) -> bool {
	if !p.has_err {
		p.err = Error {
			message = msg,
			line    = p.line,
			col     = p.col,
		}
		p.has_err = true
	}
	return false
}

@(private)
skip_ws :: proc(p: ^Parser) {
	for !eof(p) {
		ch := peek(p)
		if ch == ' ' || ch == '\t' {
			advance(p)
		} else {
			break
		}
	}
}

@(private)
consume_newline :: proc(p: ^Parser) -> bool {
	if peek(p) == '\r' {
		if peek_at(p, 1) != '\n' {
			return fail(p, "Bare carriage return is not allowed")
		}
		advance(p)
		advance(p)
		return true
	}
	if peek(p) == '\n' {
		advance(p)
		return true
	}
	return false
}

@(private)
skip_comment :: proc(p: ^Parser) -> bool {
	if peek(p) != '#' {
		return true
	}
	advance(p)
	for !eof(p) {
		ch := peek(p)
		if ch == '\n' || ch == '\r' {
			return consume_newline(p)
		}
		if is_disallowed_control(ch) {
			return fail(p, "Control character not allowed in comment")
		}
		advance(p)
	}
	return true
}

@(private)
skip_ws_and_newlines :: proc(p: ^Parser) -> bool {
	for !eof(p) {
		ch := peek(p)
		if ch == ' ' || ch == '\t' {
			advance(p)
		} else if ch == '\n' || ch == '\r' {
			if !consume_newline(p) {
				return false
			}
		} else if ch == '#' {
			if !skip_comment(p) {
				return false
			}
		} else {
			break
		}
	}
	return true
}

@(private)
expect_line_end :: proc(p: ^Parser) -> bool {
	skip_ws(p)
	if eof(p) {
		return true
	}
	ch := peek(p)
	if ch == '#' {
		return skip_comment(p)
	}
	if ch == '\n' || ch == '\r' {
		return consume_newline(p)
	}
	return fail(p, "Expected end of line")
}

@(private = "file")
parse_unicode_escape :: proc(p: ^Parser, b: ^strings.Builder, digits: int) -> bool {
	val: u32 = 0
	for _ in 0 ..< digits {
		if eof(p) || !is_hex_digit(peek(p)) {
			return fail(p, "Invalid unicode escape sequence")
		}
		c := advance(p)
		d: u32
		switch c {
		case '0' ..= '9':
			d = u32(c - '0')
		case 'a' ..= 'f':
			d = u32(c - 'a' + 10)
		case 'A' ..= 'F':
			d = u32(c - 'A' + 10)
		}
		val = (val << 4) | d
	}
	if val > 0x10FFFF || (val >= 0xD800 && val <= 0xDFFF) {
		return fail(p, "Unicode escape is not a valid scalar value")
	}
	strings.write_rune(b, rune(val))
	return true
}

@(private = "file")
parse_escape :: proc(p: ^Parser, b: ^strings.Builder) -> bool {
	if eof(p) {
		return fail(p, "Unexpected EOF in escape sequence")
	}
	ch := advance(p)
	switch ch {
	case 'b':
		strings.write_byte(b, '\b')
	case 't':
		strings.write_byte(b, '\t')
	case 'n':
		strings.write_byte(b, '\n')
	case 'f':
		strings.write_byte(b, '\f')
	case 'r':
		strings.write_byte(b, '\r')
	case '"':
		strings.write_byte(b, '"')
	case '\\':
		strings.write_byte(b, '\\')
	case 'u':
		return parse_unicode_escape(p, b, 4)
	case 'U':
		return parse_unicode_escape(p, b, 8)
	case:
		return fail(p, "Invalid escape sequence")
	}
	return true
}

@(private)
parse_basic_string :: proc(p: ^Parser) -> (string, bool) {
	advance(p) // consume '"'
	b := strings.builder_make(p.allocator)
	success := false
	defer if !success {strings.builder_destroy(&b)}

	for !eof(p) {
		ch := peek(p)
		if ch == '"' {
			advance(p)
			success = true
			return strings.to_string(b), true
		}
		if ch == '\\' {
			advance(p)
			if !parse_escape(p, &b) {
				return "", false
			}
			continue
		}
		if ch == '\n' || ch == '\r' || is_disallowed_control(ch) {
			fail(p, "Invalid character in basic string")
			return "", false
		}
		strings.write_byte(&b, advance(p))
	}

	fail(p, "Unterminated basic string")
	return "", false
}

@(private)
parse_ml_basic_string :: proc(p: ^Parser) -> (string, bool) {
	advance(p); advance(p); advance(p) // consume '"""'
	if peek(p) == '\n' || peek(p) == '\r' {
		if !consume_newline(p) {
			return "", false
		}
	}

	b := strings.builder_make(p.allocator)
	success := false
	defer if !success {strings.builder_destroy(&b)}

	for !eof(p) {
		ch := peek(p)
		if ch == '"' {
			quotes := 0
			for peek_at(p, quotes) == '"' {
				quotes += 1
			}
			if quotes >= 3 {
				if quotes > 5 {
					fail(p, "Too many consecutive quotes in multiline basic string")
					return "", false
				}
				for _ in 0 ..< quotes - 3 {
					strings.write_byte(&b, '"')
				}
				for _ in 0 ..< quotes {
					advance(p)
				}
				success = true
				return strings.to_string(b), true
			}
			for _ in 0 ..< quotes {
				strings.write_byte(&b, advance(p))
			}
			continue
		}
		if ch == '\\' {
			advance(p)
			// Line-ending backslash trims trailing horizontal whitespace + newlines
			if peek(p) == ' ' || peek(p) == '\t' || peek(p) == '\n' || peek(p) == '\r' {
				skip_ws(p)
				if !(peek(p) == '\n' || peek(p) == '\r') {
					fail(p, "Invalid line-ending backslash in multiline string")
					return "", false
				}
				for !eof(p) {
					c := peek(p)
					if c == ' ' || c == '\t' {
						advance(p)
					} else if c == '\n' || c == '\r' {
						if !consume_newline(p) {
							return "", false
						}
					} else {
						break
					}
				}
				continue
			}
			if !parse_escape(p, &b) {
				return "", false
			}
			continue
		}
		if ch == '\r' {
			if !consume_newline(p) {
				return "", false
			}
			strings.write_byte(&b, '\n')
			continue
		}
		if ch == '\n' {
			strings.write_byte(&b, advance(p))
			continue
		}
		if is_disallowed_control(ch) {
			fail(p, "Control character not allowed in multiline basic string")
			return "", false
		}
		strings.write_byte(&b, advance(p))
	}

	fail(p, "Unterminated multiline basic string")
	return "", false
}

@(private)
parse_literal_string :: proc(p: ^Parser) -> (string, bool) {
	advance(p) // consume '\''
	start := p.pos
	for !eof(p) {
		ch := peek(p)
		if ch == '\'' {
			s := strings.clone(p.src[start:p.pos], p.allocator)
			advance(p)
			return s, true
		}
		if ch == '\n' || ch == '\r' || is_disallowed_control(ch) {
			fail(p, "Invalid character in literal string")
			return "", false
		}
		advance(p)
	}
	fail(p, "Unterminated literal string")
	return "", false
}

@(private)
parse_ml_literal_string :: proc(p: ^Parser) -> (string, bool) {
	advance(p); advance(p); advance(p) // consume "'''"
	if peek(p) == '\n' || peek(p) == '\r' {
		if !consume_newline(p) {
			return "", false
		}
	}

	b := strings.builder_make(p.allocator)
	success := false
	defer if !success {strings.builder_destroy(&b)}

	for !eof(p) {
		ch := peek(p)
		if ch == '\'' {
			quotes := 0
			for peek_at(p, quotes) == '\'' {
				quotes += 1
			}
			if quotes >= 3 {
				if quotes > 5 {
					fail(p, "Too many consecutive quotes in multiline literal string")
					return "", false
				}
				for _ in 0 ..< quotes - 3 {
					strings.write_byte(&b, '\'')
				}
				for _ in 0 ..< quotes {
					advance(p)
				}
				success = true
				return strings.to_string(b), true
			}
			for _ in 0 ..< quotes {
				strings.write_byte(&b, advance(p))
			}
			continue
		}
		if ch == '\r' {
			if !consume_newline(p) {
				return "", false
			}
			strings.write_byte(&b, '\n')
			continue
		}
		if ch == '\n' {
			strings.write_byte(&b, advance(p))
			continue
		}
		if is_disallowed_control(ch) {
			fail(p, "Control character not allowed in multiline literal string")
			return "", false
		}
		strings.write_byte(&b, advance(p))
	}

	fail(p, "Unterminated multiline literal string")
	return "", false
}

@(private)
mark_table_inline :: proc(t: ^Table) {
	t.kind = .Inline
	for _, v in t.entries {
		if sub, ok := v.(^Table); ok {
			mark_table_inline(sub)
		}
	}
}

@(private)
free_key_slice :: proc(keys: []string, allocator: mem.Allocator) {
	for k in keys {
		delete(k, allocator)
	}
}

@(private = "file")
parse_key_segment :: proc(p: ^Parser) -> (string, bool) {
	ch := peek(p)
	if ch == '"' {
		if peek_at(p, 1) == '"' && peek_at(p, 2) == '"' {
			fail(p, "Multiline basic string cannot be used as a key")
			return "", false
		}
		return parse_basic_string(p)
	}
	if ch == '\'' {
		if peek_at(p, 1) == '\'' && peek_at(p, 2) == '\'' {
			fail(p, "Multiline literal string cannot be used as a key")
			return "", false
		}
		return parse_literal_string(p)
	}
	start := p.pos
	for !eof(p) && is_bare_key_char(peek(p)) {
		advance(p)
	}
	if p.pos == start {
		fail(p, "Expected key")
		return "", false
	}
	return strings.clone(p.src[start:p.pos], p.allocator), true
}

@(private)
parse_key_path :: proc(p: ^Parser) -> (keys: [dynamic]string, ok: bool) {
	keys = make([dynamic]string, p.allocator)
	success := false
	defer if !success {
		free_key_slice(keys[:], p.allocator)
		delete(keys)
	}

	for {
		skip_ws(p)
		seg, seg_ok := parse_key_segment(p)
		if !seg_ok {
			return nil, false
		}
		append(&keys, seg)

		skip_ws(p)
		if peek(p) == '.' {
			advance(p)
			continue
		}
		break
	}

	success = true
	return keys, true
}

@(private = "file")
clean_digits :: proc(s: string, base: int) -> (string, bool) {
	if len(s) == 0 || s[0] == '_' || s[len(s) - 1] == '_' {
		return "", false
	}
	b := strings.builder_make()
	prev_under := false
	for i in 0 ..< len(s) {
		ch := s[i]
		if ch == '_' {
			if prev_under {
				strings.builder_destroy(&b)
				return "", false
			}
			prev_under = true
			continue
		}
		prev_under = false
		valid := false
		switch base {
		case 2:
			valid = ch == '0' || ch == '1'
		case 8:
			valid = ch >= '0' && ch <= '7'
		case 10:
			valid = is_digit(ch)
		case 16:
			valid = is_hex_digit(ch)
		}
		if !valid {
			strings.builder_destroy(&b)
			return "", false
		}
		strings.write_byte(&b, ch)
	}
	return strings.to_string(b), true
}

@(private = "file")
validate_and_clean_dec_int :: proc(raw: string) -> (string, bool) {
	s := raw
	sign: u8 = 0
	if s[0] == '+' || s[0] == '-' {
		sign = s[0]
		s = s[1:]
	}
	if len(s) == 0 {
		return "", false
	}
	// Leading zero forbidden unless single '0'
	if s[0] == '0' && len(s) > 1 {
		return "", false
	}
	digits, ok := clean_digits(s, 10)
	if !ok {
		return "", false
	}
	if sign == '-' {
		res := strings.concatenate({"-", digits})
		delete(digits)
		return res, true
	}
	return digits, true
}

@(private = "file")
validate_and_clean_float :: proc(raw: string) -> (string, bool) {
	s := raw
	b := strings.builder_make()
	success := false
	defer if !success {strings.builder_destroy(&b)}

	if s[0] == '+' || s[0] == '-' {
		if s[0] == '-' {
			strings.write_byte(&b, '-')
		}
		s = s[1:]
	}
	if len(s) == 0 {
		return "", false
	}

	exp_idx := -1
	for i in 0 ..< len(s) {
		if s[i] == 'e' || s[i] == 'E' {
			exp_idx = i
			break
		}
	}

	mantissa := exp_idx >= 0 ? s[:exp_idx] : s
	exp_part := exp_idx >= 0 ? s[exp_idx + 1:] : ""

	dot_idx := strings.index_byte(mantissa, '.')
	int_part := dot_idx >= 0 ? mantissa[:dot_idx] : mantissa
	frac_part := dot_idx >= 0 ? mantissa[dot_idx + 1:] : ""

	if len(int_part) == 0 || (int_part[0] == '0' && len(int_part) > 1) {
		return "", false
	}
	clean_int, ok_int := clean_digits(int_part, 10)
	if !ok_int {
		return "", false
	}
	defer delete(clean_int)
	strings.write_string(&b, clean_int)

	if dot_idx >= 0 {
		if len(frac_part) == 0 {
			return "", false
		}
		clean_frac, ok_frac := clean_digits(frac_part, 10)
		if !ok_frac {
			return "", false
		}
		defer delete(clean_frac)
		strings.write_byte(&b, '.')
		strings.write_string(&b, clean_frac)
	}

	if exp_idx >= 0 {
		if len(exp_part) == 0 {
			return "", false
		}
		exp_sign: u8 = 0
		if exp_part[0] == '+' || exp_part[0] == '-' {
			exp_sign = exp_part[0]
			exp_part = exp_part[1:]
		}
		clean_exp, ok_exp := clean_digits(exp_part, 10)
		if !ok_exp {
			return "", false
		}
		defer delete(clean_exp)
		strings.write_byte(&b, 'e')
		if exp_sign != 0 {
			strings.write_byte(&b, exp_sign)
		}
		strings.write_string(&b, clean_exp)
	}

	success = true
	return strings.to_string(b), true
}

@(private)
parse_number :: proc(p: ^Parser) -> (Value, bool) {
	start := p.pos
	for !eof(p) && !is_value_delim(peek(p)) {
		advance(p)
	}
	raw := p.src[start:p.pos]
	if len(raw) == 0 {
		fail(p, "Expected number")
		return nil, false
	}

	switch raw {
	case "inf", "+inf":
		return math.inf_f64(1), true
	case "-inf":
		return math.inf_f64(-1), true
	case "nan", "+nan":
		return math.nan_f64(), true
	case "-nan":
		return -math.nan_f64(), true
	}

	if len(raw) >= 2 && raw[0] == '0' && (raw[1] == 'x' || raw[1] == 'o' || raw[1] == 'b') {
		base: int
		switch raw[1] {
		case 'x':
			base = 16
		case 'o':
			base = 8
		case 'b':
			base = 2
		}
		digits := raw[2:]
		clean, ok := clean_digits(digits, base)
		if !ok {
			fail(p, "Invalid prefixed integer")
			return nil, false
		}
		defer delete(clean)
		v, parsed := strconv.parse_i64_of_base(clean, base)
		if !parsed {
			fail(p, "Integer out of 64-bit range")
			return nil, false
		}
		return v, true
	}

	is_float := false
	for i in 0 ..< len(raw) {
		if raw[i] == '.' || raw[i] == 'e' || raw[i] == 'E' {
			is_float = true
			break
		}
	}

	if is_float {
		clean, ok := validate_and_clean_float(raw)
		if !ok {
			fail(p, "Invalid float literal")
			return nil, false
		}
		defer delete(clean)
		v, parsed := strconv.parse_f64(clean)
		if !parsed {
			fail(p, "Float out of range")
			return nil, false
		}
		return v, true
	}

	clean, ok := validate_and_clean_dec_int(raw)
	if !ok {
		fail(p, "Invalid integer literal")
		return nil, false
	}
	defer delete(clean)
	v, parsed := strconv.parse_i64_of_base(clean, 10)
	if !parsed {
		fail(p, "Integer out of 64-bit range")
		return nil, false
	}
	return v, true
}

@(private)
looks_like_date :: proc(p: ^Parser) -> bool {
	return(
		is_digit(peek_at(p, 0)) &&
		is_digit(peek_at(p, 1)) &&
		is_digit(peek_at(p, 2)) &&
		is_digit(peek_at(p, 3)) &&
		peek_at(p, 4) == '-' \
	)
}

@(private)
looks_like_time :: proc(p: ^Parser) -> bool {
	return is_digit(peek_at(p, 0)) && is_digit(peek_at(p, 1)) && peek_at(p, 2) == ':'
}

@(private = "file")
parse_fixed_digits :: proc(p: ^Parser, count: int) -> (int, bool) {
	val := 0
	for _ in 0 ..< count {
		if eof(p) || !is_digit(peek(p)) {
			return 0, false
		}
		val = val * 10 + int(advance(p) - '0')
	}
	return val, true
}

@(private = "file")
parse_time_fields :: proc(p: ^Parser, dt: ^Date_Time) -> bool {
	hour, ok_h := parse_fixed_digits(p, 2)
	if !ok_h || peek(p) != ':' {
		return fail(p, "Invalid time")
	}
	advance(p)
	minute, ok_m := parse_fixed_digits(p, 2)
	if !ok_m || peek(p) != ':' {
		return fail(p, "Invalid time")
	}
	advance(p)
	second, ok_s := parse_fixed_digits(p, 2)
	if !ok_s || hour > 23 || minute > 59 || second > 59 {
		return fail(p, "Time out of range")
	}

	dt.hour = u8(hour)
	dt.minute = u8(minute)
	dt.second = u8(second)

	if peek(p) == '.' {
		advance(p)
		if !is_digit(peek(p)) {
			return fail(p, "Expected digits after decimal point in time")
		}
		ns: u32 = 0
		scale: u32 = 100_000_000
		for !eof(p) && is_digit(peek(p)) {
			d := u32(advance(p) - '0')
			if scale > 0 {
				ns += d * scale
				scale /= 10
			}
		}
		dt.nanosecond = ns
	}

	return true
}

@(private)
parse_datetime :: proc(p: ^Parser) -> (dt: Date_Time, ok: bool) {
	if looks_like_time(p) {
		if !parse_time_fields(p, &dt) {
			return {}, false
		}
		if !is_value_delim(peek(p)) {
			fail(p, "Unexpected trailing characters after local time")
			return {}, false
		}
		dt.kind = .Local_Time
		return dt, true
	}

	year, ok_y := parse_fixed_digits(p, 4)
	if !ok_y || peek(p) != '-' {
		fail(p, "Invalid date")
		return {}, false
	}
	advance(p)
	month, ok_m := parse_fixed_digits(p, 2)
	if !ok_m || peek(p) != '-' {
		fail(p, "Invalid date")
		return {}, false
	}
	advance(p)
	day, ok_d := parse_fixed_digits(p, 2)
	if !ok_d || !valid_calendar_date(year, month, day) {
		fail(p, "Invalid calendar date")
		return {}, false
	}

	dt.year = i32(year)
	dt.month = u8(month)
	dt.day = u8(day)

	sep := peek(p)
	has_time := false
	if sep == 'T' || sep == 't' {
		advance(p)
		has_time = true
	} else if sep == ' ' &&
	   is_digit(peek_at(p, 1)) &&
	   is_digit(peek_at(p, 2)) &&
	   peek_at(p, 3) == ':' {
		advance(p)
		has_time = true
	}

	if !has_time {
		if !is_value_delim(peek(p)) {
			fail(p, "Unexpected trailing characters after local date")
			return {}, false
		}
		dt.kind = .Local_Date
		return dt, true
	}

	if !parse_time_fields(p, &dt) {
		return {}, false
	}

	tz := peek(p)
	if tz == 'Z' || tz == 'z' {
		advance(p)
		dt.kind = .Offset_Date_Time
		dt.offset_minutes = 0
	} else if tz == '+' || tz == '-' {
		sign: i16 = tz == '-' ? -1 : 1
		advance(p)
		oh, ok_oh := parse_fixed_digits(p, 2)
		if !ok_oh || peek(p) != ':' {
			fail(p, "Invalid timezone offset")
			return {}, false
		}
		advance(p)
		om, ok_om := parse_fixed_digits(p, 2)
		if !ok_om || oh > 23 || om > 59 {
			fail(p, "Timezone offset out of range")
			return {}, false
		}
		dt.kind = .Offset_Date_Time
		dt.offset_minutes = sign * i16(oh * 60 + om)
	} else {
		dt.kind = .Local_Date_Time
	}

	if !is_value_delim(peek(p)) {
		fail(p, "Unexpected trailing characters after datetime")
		return {}, false
	}

	return dt, true
}
