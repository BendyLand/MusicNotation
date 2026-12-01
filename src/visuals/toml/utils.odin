package toml

import "core:strings"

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
