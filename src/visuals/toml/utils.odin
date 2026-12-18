package toml

import "core:mem"
import "core:strings"

destroy_table :: proc(t: ^Table, allocator := context.allocator) {
	if t == nil {
		return
	}
	for k, v in t.entries {
		delete(k, allocator)
		destroy(v, allocator)
	}
	delete(t.entries)
	free(t, allocator)
}

destroy_array :: proc(a: ^Array, allocator := context.allocator) {
	if a == nil {
		return
	}
	for v in a.items {
		destroy(v, allocator)
	}
	delete(a.items)
	free(a, allocator)
}

destroy_value :: proc(v: Value, allocator := context.allocator) {
	switch val in v {
	case string:
		delete(val, allocator)
	case ^Table:
		destroy_table(val, allocator)
	case ^Array:
		destroy_array(val, allocator)
	case i64, f64, bool, Date_Time:
	}
}

destroy :: proc {
	destroy_table,
	destroy_array,
	destroy_value,
}

is_disallowed_control :: proc(ch: u8) -> bool {
	return (ch <= 0x08) || (ch >= 0x0A && ch <= 0x1F) || ch == 0x7F
}

is_bare_key_char :: proc(ch: u8) -> bool {
	return(
		(ch >= 'a' && ch <= 'z') ||
		(ch >= 'A' && ch <= 'Z') ||
		(ch >= '0' && ch <= '9') ||
		ch == '_' ||
		ch == '-' \
	)
}

is_digit :: proc(ch: u8) -> bool {
	return ch >= '0' && ch <= '9'
}

is_hex_digit :: proc(ch: u8) -> bool {
	return is_digit(ch) || (ch >= 'a' && ch <= 'f') || (ch >= 'A' && ch <= 'F')
}

is_value_delim :: proc(ch: u8) -> bool {
	return(
		ch == 0 ||
		ch == ' ' ||
		ch == '\t' ||
		ch == '\n' ||
		ch == '\r' ||
		ch == '#' ||
		ch == ',' ||
		ch == ']' ||
		ch == '}' \
	)
}

valid_calendar_date :: proc(year, month, day: int) -> bool {
	if month < 1 || month > 12 || day < 1 {
		return false
	}
	days_in_month := [12]int{31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31}
	max_day := days_in_month[month - 1]
	if month == 2 && ((year % 4 == 0 && year % 100 != 0) || (year % 400 == 0)) {
		max_day = 29
	}
	return day <= max_day
}

write_toml_string :: proc(b: ^strings.Builder, s: string) {
	strings.write_byte(b, '"')
	for i in 0 ..< len(s) {
		ch := s[i]
		switch ch {
		case '"':
			strings.write_string(b, `\"`)
		case '\\':
			strings.write_string(b, `\\`)
		case '\n':
			strings.write_string(b, `\n`)
		case '\r':
			strings.write_string(b, `\r`)
		case '\t':
			strings.write_string(b, `\t`)
		case:
			strings.write_byte(b, ch)
		}
	}
	strings.write_byte(b, '"')
}

get_string :: proc(t: ^Table, key: string, default_val: string) -> string {
	val, ok := t.entries[key]
	if !ok {
		return default_val
	}
	s, is_str := val.(string)
	return is_str ? s : default_val
}

get_int :: proc(t: ^Table, key: string, default_val: int) -> int {
	val, ok := t.entries[key]
	if !ok {
		return default_val
	}
	n, is_int := val.(i64)
	return is_int ? int(n) : default_val
}

get_f32 :: proc(t: ^Table, key: string, default_val: f32) -> f32 {
	val, ok := t.entries[key]
	if !ok {
		return default_val
	}
	#partial switch v in val {
	case f64:
		return f32(v)
	case i64:
		return f32(v)
	}
	return default_val
}

get_bool :: proc(t: ^Table, key: string, default_val: bool) -> bool {
	val, ok := t.entries[key]
	if !ok {
		return default_val
	}
	b, is_bool := val.(bool)
	return is_bool ? b : default_val
}

get_or :: proc {
	get_string,
	get_int,
	get_f32,
	get_bool,
}

has_key :: proc(t: ^Table, key: string) -> bool {
	return key in t.entries
}

get_table :: proc(t: ^Table, key: string) -> (^Table, bool) {
	val, ok := t.entries[key]
	if !ok {
		return nil, false
	}
	tbl, is_tbl := val.(^Table)
	return tbl, is_tbl
}

get_array :: proc(t: ^Table, key: string) -> (^Array, bool) {
	val, ok := t.entries[key]
	if !ok {
		return nil, false
	}
	arr, is_arr := val.(^Array)
	return arr, is_arr
}
