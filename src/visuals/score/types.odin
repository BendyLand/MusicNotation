package score

import "../layer"
import "../theory"

FORMAT_VERSION          :: 2
DEFAULT_BARS_PER_SYSTEM :: 4
MAX_SYSTEMS             :: 64
MAX_MEASURES            :: 256
MAX_VOICE_ENTRIES       :: 128

// ---------------------------------------------------------------------------
// Enums (zero struct dependencies)
// ---------------------------------------------------------------------------

Measure_Break :: enum {
	Auto,
	Force_Next,
	Lock_Prev,
}

Edit_Mode :: enum {
	Select,
	Note_Entry,
	Layout,
}

Note_Target_Kind :: enum {
	None,
	Append_Entry,
	Existing_Entry,
}

Layout_Target_Kind :: enum {
	None,
	Barline,
	Note_Handle,
}

// ---------------------------------------------------------------------------
// Primitive-only geometry & editor state structs
// ---------------------------------------------------------------------------

System_Layout :: struct {
	page_idx:      int,
	start_measure: int,
	end_measure:   int, // exclusive
	y:             f32,
	header_w:      f32,
	music_x0:      f32,
	staff_w:       f32,
	measure_w:     f32,
}

Score_Layout :: struct {
	staff_w:        f32,
	space:          f32,
	line_thick:     f32,
	staff_h:        f32,
	staff_step_y:   f32,
	system_h:       f32,
	system_step_y:  f32,
	first_staff_y:  f32,
	total_staves:   int,
	total_measures: int,
	page_count:     int,
	page_step_y:    f32,
	systems:        [MAX_SYSTEMS]System_Layout,
	system_count:   int,
	measure_x:      [MAX_MEASURES]f32,
	measure_w:      [MAX_MEASURES]f32,
}

Selection :: struct {
	active:        bool,
	start_staff:   int, // flat staff index across all parts (inclusive)
	end_staff:     int, // inclusive
	start_measure: int, // inclusive
	end_measure:   int, // inclusive
}

Playhead :: struct {
	active:      bool,
	measure_idx: int,
	beat_frac:   f32, // Normalized [0.0, 1.0] progress across `measure_idx`'s capacity
	beat_num:    int, // 1-based beat number in current measure for status display
}

Entry_Span :: struct {
	cx:        f32,
	left_ext:  f32,
	right_ext: f32,
}

Layout_Target :: struct {
	kind:        Layout_Target_Kind,
	sys_idx:     int,
	part_idx:    int,
	staff_idx:   int,
	measure_idx: int,
	voice_idx:   int,
	entry_idx:   int,
	x:           f32,
	y:           f32,
	min_x:       f32,
	max_x:       f32,
}

Layout_Drag :: struct {
	active:        bool,
	target:        Layout_Target,
	cur_x:         f32,
	orig_x_offset: f32,
	moved:         bool,
}

Layout_Target_Metrics :: struct {
	cur_val:     f32,
	default_val: f32,
	min_val:     f32,
	max_val:     f32,
	world_pos:   [2]f32,
}

// ---------------------------------------------------------------------------
// Theory & document model structs (strictly bottom-up)
// ---------------------------------------------------------------------------

Editor_Tool :: struct {
	mode:       Edit_Mode,
	duration:   theory.Note_Kind,
	is_dotted:  bool,
	is_rest:    bool,
	accidental: theory.Accidental_Override,
}

Note_Target :: struct {
	kind:          Note_Target_Kind,
	part_idx:      int,
	staff_idx:     int,
	measure_idx:   int,
	entry_idx:     int,
	cx:            f32,
	top_center_y:  f32,
	staff_step:    int,
	clef:          theory.Clef,
	pitch:         theory.Pitch,
	written_pitch: theory.Pitch,
	draw_acc:      bool,
	will_delete:   bool,
	effective_dur: theory.Rational,
}

Staff_Measure :: struct {
	meta:   theory.Measure_Meta,
	voices: [dynamic]theory.Voice,
}

Staff :: struct {
	clef:     theory.Clef,
	measures: [dynamic]Staff_Measure,
}

Part :: struct {
	name:      string,
	sound:     theory.Sound_Kind,
	transpose: theory.Transposition,
	staves:    [dynamic]Staff,
}

Score :: struct {
	version:         int,
	file_path:       string,
	title:           string,
	subtitle:        string,
	composer:        string,
	page:            layer.Page_Setup,
	parts:           [dynamic]Part,
	breaks:          [dynamic]Measure_Break,
	start_barline:   theory.Barline_Style,
	barlines:        [dynamic]theory.Barline_Style,
	measure_weights: [dynamic]f32,
	sys_widths:      [dynamic]f32,
	concert_pitch:   bool,
}
