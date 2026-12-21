package toml

import "core:os"
import "core:strings"
import "core:unicode/utf8"

@(private = "file")
parse_array :: proc(p: ^Parser) -> (^Array, bool) {
	advance(p) // consume '['
	arr := new(Array, p.allocator)
	arr.items = make([dynamic]Value, p.allocator)
	success := false
	defer if !success {destroy(arr, p.allocator)}

	for {
		if !skip_ws_and_newlines(p) {
			return nil, false
		}
		if eof(p) {
			fail(p, "Unterminated array")
			return nil, false
		}
		if peek(p) == ']' {
			advance(p)
			success = true
			return arr, true
		}

		val, val_ok := parse_value(p)
		if !val_ok {
			return nil, false
		}
		append(&arr.items, val)

		if !skip_ws_and_newlines(p) {
			return nil, false
		}
		if peek(p) == ',' {
			advance(p)
			continue
		}
		if peek(p) == ']' {
			advance(p)
			success = true
			return arr, true
		}
		fail(p, "Expected ',' or ']' in array")
		return nil, false
	}
}

@(private = "file")
parse_inline_table :: proc(p: ^Parser) -> (^Table, bool) {
	advance(p) // consume '{'
	tbl := new(Table, p.allocator)
	tbl.entries = make(map[string]Value, allocator = p.allocator)
	tbl.kind = .Explicit
	success := false
	defer if !success {destroy(tbl, p.allocator)}

	skip_ws(p)
	if peek(p) == '}' {
		advance(p)
		tbl.kind = .Inline
		success = true
		return tbl, true
	}

	for {
		skip_ws(p)
		if eof(p) || peek(p) == '\n' || peek(p) == '\r' {
			fail(p, "Inline table cannot contain newlines")
			return nil, false
		}
		if !parse_key_value(p, tbl, true) {
			return nil, false
		}
		skip_ws(p)
		if peek(p) == ',' {
			advance(p)
			skip_ws(p)
			if peek(p) == '}' {
				fail(p, "Trailing comma not allowed in inline table")
				return nil, false
			}
			continue
		}
		if peek(p) == '}' {
			advance(p)
			mark_table_inline(tbl)
			success = true
			return tbl, true
		}
		fail(p, "Expected ',' or '}' in inline table")
		return nil, false
	}
}

@(private = "file")
parse_value :: proc(p: ^Parser) -> (Value, bool) {
	if eof(p) {
		fail(p, "Expected value")
		return nil, false
	}

	ch := peek(p)
	switch ch {
	case '"':
		if peek_at(p, 1) == '"' && peek_at(p, 2) == '"' {
			s, ok := parse_ml_basic_string(p)
			return s, ok
		}
		s, ok := parse_basic_string(p)
		return s, ok

	case '\'':
		if peek_at(p, 1) == '\'' && peek_at(p, 2) == '\'' {
			s, ok := parse_ml_literal_string(p)
			return s, ok
		}
		s, ok := parse_literal_string(p)
		return s, ok

	case '[':
		return parse_array(p)

	case '{':
		return parse_inline_table(p)

	case 't':
		if strings.has_prefix(p.src[p.pos:], "true") && is_value_delim(peek_at(p, 4)) {
			for _ in 0 ..< 4 {advance(p)}
			return true, true
		}
		fail(p, "Invalid value")
		return nil, false

	case 'f':
		if strings.has_prefix(p.src[p.pos:], "false") && is_value_delim(peek_at(p, 5)) {
			for _ in 0 ..< 5 {advance(p)}
			return false, true
		}
		fail(p, "Invalid value")
		return nil, false

	case 'i', 'n', '+', '-':
		return parse_number(p)

	case '0' ..= '9':
		if looks_like_date(p) || looks_like_time(p) {
			dt, ok := parse_datetime(p)
			return dt, ok
		}
		return parse_number(p)
	}

	fail(p, "Unexpected character in value")
	return nil, false
}

@(private = "file")
parse_key_value :: proc(p: ^Parser, table: ^Table, in_inline: bool) -> bool {
	keys, keys_ok := parse_key_path(p)
	if !keys_ok {
		return false
	}
	defer delete(keys)

	skip_ws(p)
	if peek(p) != '=' {
		free_key_slice(keys[:], p.allocator)
		return fail(p, "Expected '=' after key")
	}
	advance(p)
	skip_ws(p)

	val, val_ok := parse_value(p)
	if !val_ok {
		free_key_slice(keys[:], p.allocator)
		return false
	}

	cur := table
	for i in 0 ..< len(keys) - 1 {
		key := keys[i]
		existing, exists := cur.entries[key]
		if !exists {
			sub := new(Table, p.allocator)
			sub.entries = make(map[string]Value, allocator = p.allocator)
			sub.kind = .Dotted
			cur.entries[key] = sub
			cur = sub
		} else {
			delete(key, p.allocator)
			sub, is_tbl := existing.(^Table)
			if !is_tbl {
				destroy(val, p.allocator)
				free_key_slice(keys[i + 1:], p.allocator)
				return fail(p, "Cannot traverse non-table with dotted key")
			}
			if sub.kind != .Dotted {
				destroy(val, p.allocator)
				free_key_slice(keys[i + 1:], p.allocator)
				return fail(p, "Cannot add dotted key to already-defined table")
			}
			cur = sub
		}
	}

	last_key := keys[len(keys) - 1]
	if last_key in cur.entries {
		delete(last_key, p.allocator)
		destroy(val, p.allocator)
		return fail(p, "Duplicate key")
	}

	if in_inline {
		if tbl, is_tbl := val.(^Table); is_tbl {
			mark_table_inline(tbl)
		}
	}

	cur.entries[last_key] = val
	return true
}

@(private = "file")
parse_table_header :: proc(p: ^Parser, root: ^Table) -> (^Table, bool) {
	advance(p) // consume '['
	is_array := false
	if peek(p) == '[' {
		is_array = true
		advance(p)
	}

	keys, keys_ok := parse_key_path(p)
	if !keys_ok {
		return nil, false
	}
	defer delete(keys)

	skip_ws(p)
	if peek(p) != ']' {
		free_key_slice(keys[:], p.allocator)
		fail(p, "Expected ']' to close table header")
		return nil, false
	}
	advance(p)
	if is_array {
		if peek(p) != ']' {
			free_key_slice(keys[:], p.allocator)
			fail(p, "Expected ']]' to close array of tables header")
			return nil, false
		}
		advance(p)
	}

	cur := root
	for i in 0 ..< len(keys) - 1 {
		key := keys[i]
		existing, exists := cur.entries[key]
		if !exists {
			sub := new(Table, p.allocator)
			sub.entries = make(map[string]Value, allocator = p.allocator)
			sub.kind = .Implicit
			cur.entries[key] = sub
			cur = sub
		} else {
			delete(key, p.allocator)
			switch v in existing {
			case ^Table:
				if v.kind == .Inline {
					free_key_slice(keys[i + 1:], p.allocator)
					fail(p, "Cannot extend inline table")
					return nil, false
				}
				cur = v
			case ^Array:
				if !v.is_table_array || len(v.items) == 0 {
					free_key_slice(keys[i + 1:], p.allocator)
					fail(p, "Cannot index non-table array in header")
					return nil, false
				}
				last := v.items[len(v.items) - 1]
				tbl, is_tbl := last.(^Table)
				if !is_tbl {
					free_key_slice(keys[i + 1:], p.allocator)
					fail(p, "Expected table element in array of tables")
					return nil, false
				}
				cur = tbl
			case string, i64, f64, bool, Date_Time:
				free_key_slice(keys[i + 1:], p.allocator)
				fail(p, "Key is already defined as a non-table value")
				return nil, false
			}
		}
	}

	last_key := keys[len(keys) - 1]
	if is_array {
		existing, exists := cur.entries[last_key]
		arr: ^Array
		if !exists {
			arr = new(Array, p.allocator)
			arr.items = make([dynamic]Value, p.allocator)
			arr.is_table_array = true
			cur.entries[last_key] = arr
		} else {
			delete(last_key, p.allocator)
			a, is_arr := existing.(^Array)
			if !is_arr || !a.is_table_array {
				fail(p, "Cannot redefine existing key as array of tables")
				return nil, false
			}
			arr = a
		}
		elem := new(Table, p.allocator)
		elem.entries = make(map[string]Value, allocator = p.allocator)
		elem.kind = .Explicit
		append(&arr.items, elem)
		return elem, true
	}

	existing, exists := cur.entries[last_key]
	if !exists {
		tbl := new(Table, p.allocator)
		tbl.entries = make(map[string]Value, allocator = p.allocator)
		tbl.kind = .Explicit
		cur.entries[last_key] = tbl
		return tbl, true
	}

	delete(last_key, p.allocator)
	tbl, is_tbl := existing.(^Table)
	if !is_tbl {
		fail(p, "Cannot redefine existing value as table")
		return nil, false
	}
	if tbl.kind != .Implicit {
		fail(p, "Cannot redefine table")
		return nil, false
	}
	tbl.kind = .Explicit
	return tbl, true
}

parse :: proc(
	input: string,
	allocator := context.allocator,
) -> (
	root: ^Table,
	err: Error,
	ok: bool,
) {
	if !utf8.valid_string(input) {
		return nil, Error{message = "Invalid UTF-8 input", line = 1, col = 1}, false
	}

	p := Parser {
		src       = input,
		pos       = 0,
		line      = 1,
		col       = 1,
		allocator = allocator,
	}

	root = new(Table, allocator)
	root.entries = make(map[string]Value, allocator = allocator)
	root.kind = .Explicit

	cur_table := root

	for !eof(&p) {
		skip_ws(&p)
		if eof(&p) {
			break
		}

		ch := peek(&p)
		if ch == '#' {
			if !skip_comment(&p) {
				destroy(root, allocator)
				return nil, p.err, false
			}
			continue
		}
		if ch == '\n' || ch == '\r' {
			if !consume_newline(&p) {
				destroy(root, allocator)
				return nil, p.err, false
			}
			continue
		}

		if ch == '[' {
			next_table, header_ok := parse_table_header(&p, root)
			if !header_ok {
				destroy(root, allocator)
				return nil, p.err, false
			}
			cur_table = next_table
		} else {
			if !parse_key_value(&p, cur_table, false) {
				destroy(root, allocator)
				return nil, p.err, false
			}
		}

		if !expect_line_end(&p) {
			destroy(root, allocator)
			return nil, p.err, false
		}
	}

	return root, {}, true
}

parse_file :: proc(
	path: string,
	allocator := context.allocator,
) -> (
	root: ^Table,
	err: Error,
	ok: bool,
) {
	data, read_err := os.read_entire_file(path, allocator)
	if read_err != nil {
		return nil, Error{message = "Failed to read file", line = 0, col = 0}, false
	}
	defer delete(data, allocator)
	return parse(string(data), allocator)
}
