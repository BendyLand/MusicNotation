package toml

import "base:runtime"

Table_Kind :: enum {
	Implicit, // Intermediate table created by [a.b] or [[a.b]] (can be explicitly opened later)
	Explicit, // Explicitly opened via [a] or [[a]] (cannot be re-opened)
	Dotted,   // Intermediate table created by dotted key a.b = 1 (cannot be opened via [a])
	Inline,   // Created via { ... } (completely immutable)
}

Date_Time_Kind :: enum {
	Offset_Date_Time,
	Local_Date_Time,
	Local_Date,
	Local_Time,
}

Date_Time :: struct {
	kind:           Date_Time_Kind,
	year:           i32,
	month:          u8,
	day:            u8,
	hour:           u8,
	minute:         u8,
	second:         u8,
	nanosecond:     u32,
	offset_minutes: i16, // Signed offset from UTC in minutes (for Offset_Date_Time)
}

Table :: struct {
	entries: map[string]Value,
	kind:    Table_Kind,
}

Array :: struct {
	items:          [dynamic]Value,
	is_table_array: bool,
}

Value :: union {
	string,
	i64,
	f64,
	bool,
	Date_Time,
	^Table,
	^Array,
}

Error :: struct {
	message: string,
	line:    int,
	col:     int,
}

@(private)
Parser :: struct {
	src:       string,
	pos:       int,
	line:      int,
	col:       int,
	allocator: runtime.Allocator,
	err:       Error,
	has_err:   bool,
}
