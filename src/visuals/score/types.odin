package score

import "../layer"
import "../theory"

FORMAT_VERSION          :: 2
DEFAULT_BARS_PER_SYSTEM :: 4
MAX_PARTS               :: 16
MAX_SYSTEMS             :: 64
MAX_MEASURES            :: 256
MAX_VOICE_ENTRIES       :: 128
MAX_BEAM_SEGMENTS       :: 256
MAX_MEASURE_DIVISIONS   :: 128
MAX_HISTORY_STEPS       :: 128

// ---------------------------------------------------------------------------
// Enums (zero struct dependencies)
// ---------------------------------------------------------------------------

Measure_Break :: enum {
	Auto,
	Force_Next,
	Lock_Prev,
}

View_Mode :: enum {
	Page_Vertical,
	Page_Horizontal,
	Scroll,
}

Edit_Mode :: enum {
	Select,
	Note_Entry,
	Note_Select,
	Erase,
	Layout,
	Dynamics,
	Articulation,
	Phrase,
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
	Dynamic_Point,
	Dynamic_Start,
	Dynamic_End,
	Dynamic_Body,
	Phrase_Start,
	Phrase_End,
	Phrase_Body,
}

// ---------------------------------------------------------------------------
// Primitive-only geometry & editor state structs
// ---------------------------------------------------------------------------

System_Layout :: struct {
	page_idx:      int,
	start_measure: int,
	end_measure:   int, // exclusive
	page_x:        f32,
	x:             f32,
	y:             f32,
	header_w:      f32,
	music_x0:      f32,
	staff_w:       f32,
	measure_w:     f32,
}

Score_Layout :: struct {
	view_mode:      View_Mode,
	staff_w:        f32,
	base_bar_w:     f32,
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
	sheet_w:        f32,
	sheet_h:        f32,
	page_step_x:    f32,
	page_step_y:    f32,
	canvas_w:       f32,
	canvas_h:       f32,
	systems:        [MAX_SYSTEMS]System_Layout,
	system_count:   int,
	measure_x:      [MAX_MEASURES]f32,
	measure_w:      [MAX_MEASURES]f32,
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

Entry_Beam_Stem :: struct {
	beamed:     bool,
	stem_up:    bool,
	stem_x:     f32,
	stem_top:   f32,
	stem_bot:   f32,
	stem_thick: f32,
	overhead_y: f32,
}

Beam_Segment :: struct {
	x0, y0: f32,
	x1, y1: f32,
	thick:  f32,
}

Layout_Target :: struct {
	kind:        Layout_Target_Kind,
	sys_idx:     int,
	part_idx:    int,
	staff_idx:   int,
	measure_idx: int,
	voice_idx:   int,
	entry_idx:   int,
	dynamic_idx: int,
	phrase_idx:  int,
	x:           f32,
	y:           f32,
	min_x:       f32,
	max_x:       f32,
	min_y:       f32,
	max_y:       f32,
}

Layout_Drag :: struct {
	active:        bool,
	target:        Layout_Target,
	cur_x:         f32,
	cur_y:         f32,
	orig_x_offset: f32,
	orig_start_dx: f32,
	orig_end_dx:   f32,
	orig_dy:       f32,
	moved:         bool,
}

Layout_Target_Metrics :: struct {
	cur_val:       f32,
	default_val:   f32,
	min_val:       f32,
	max_val:       f32,
	has_y:         bool,
	cur_val_y:     f32,
	default_val_y: f32,
	min_val_y:     f32,
	max_val_y:     f32,
	world_pos:     [2]f32,
}

Dynamic_Sys_Geometry :: struct {
	visible:       bool,
	starts_on_sys: bool,
	ends_on_sys:   bool,
	base_x0:       f32,
	base_x1:       f32,
	base_cy:       f32,
	x0:            f32,
	x1:            f32,
	cy:            f32,
	half_w:        f32,
	handle_y:      f32,
	min_y:         f32,
	max_y:         f32,
}

Phrase_Port_Seg :: struct {
	x0, y0: f32,
	x1, y1: f32,
}

Phrase_Note_Anchor :: struct {
	cx:      f32,
	head_w:  f32,
	top_y:   f32,
	bot_y:   f32,
	mid_y:   f32,
	stem_up: bool,
}

MAX_PHRASE_PORT_SEGS :: 32
MAX_PHRASE_ANCHORS   :: 96

Phrase_Sys_Geometry :: struct {
	visible:       bool,
	starts_on_sys: bool,
	ends_on_sys:   bool,
	above:         bool,
	is_portamento: bool,
	base_x0:       f32,
	base_x1:       f32,
	base_y0:       f32,
	base_y1:       f32,
	x0:            f32,
	y0:            f32,
	x1:            f32,
	y1:            f32,
	arch_h:        f32,
	min_y:         f32,
	max_y:         f32,
	port_segs:     [MAX_PHRASE_PORT_SEGS]Phrase_Port_Seg,
	port_seg_cnt:  int,
}

Selected_Note :: struct {
	active:      bool,
	part_idx:    int,
	staff_idx:   int,
	measure_idx: int,
	voice_idx:   int,
	entry_idx:   int,
	note_idx:    int,
}

Erase_Target :: struct {
	valid:        bool,
	is_rest:      bool,
	part_idx:     int,
	staff_idx:    int,
	measure_idx:  int,
	voice_idx:    int,
	entry_idx:    int,
	note_idx:     int,
	cx:           f32,
	cy:           f32,
	top_center_y: f32,
	staff_step:   int,
}

// ---------------------------------------------------------------------------
// Theory & document model structs (strictly bottom-up)
// ---------------------------------------------------------------------------

Selection :: struct {
	active:        bool,
	start_staff:   int,             // flat staff index across all parts (inclusive)
	end_staff:     int,             // inclusive
	start_measure: int,             // inclusive
	end_measure:   int,             // inclusive
	start_beat:    theory.Rational, // inclusive beat offset within start_measure
	end_beat:      theory.Rational, // exclusive beat offset within end_measure (<= 0 defaults to full end_measure)
}

Editor_Tool :: struct {
	mode:         Edit_Mode,
	duration:     theory.Note_Kind,
	is_dotted:    bool,
	is_tied:      bool,
	is_rest:      bool,
	accidental:   theory.Accidental_Override,
	articulation: theory.Articulation_Kind,
	artic_kind:   theory.Articulation_Kind,
	dyn_kind:     theory.Dynamic_Kind,
	phrase_kind:  theory.Phrase_Kind,
	sel_note:     Selected_Note,
}

Articulation_Target :: struct {
	valid:        bool,
	part_idx:     int,
	staff_idx:    int,
	measure_idx:  int,
	voice_idx:    int,
	entry_idx:    int,
	cx:           f32,
	top_center_y: f32,
	min_step:     int,
	max_step:     int,
	stem_up:      bool,
	existing:     theory.Articulation_Kind,
}

Dynamic_Target :: struct {
	valid:        bool,
	part_idx:     int,
	staff_idx:    int,
	flat_staff:   int,
	measure_idx:  int,
	beat:         theory.Rational,
	measure_cap:  theory.Rational,
	world_x:      f32,
	dyn_y:        f32,
	existing_idx: int,
}

Dynamic_Drag :: struct {
	active: bool,
	start:  Dynamic_Target,
	cur:    Dynamic_Target,
	moved:  bool,
}

Phrase_Target :: struct {
	valid:       bool,
	part_idx:    int,
	staff_idx:   int,
	flat_staff:  int,
	measure_idx: int,
	beat:        theory.Rational,
	measure_cap: theory.Rational,
	world_x:     f32,
	staff_y:     f32,
}

Phrase_Drag :: struct {
	active: bool,
	start:  Phrase_Target,
	cur:    Phrase_Target,
	moved:  bool,
}

Note_Target :: struct {
	kind:           Note_Target_Kind,
	part_idx:       int,
	staff_idx:      int,
	measure_idx:    int,
	entry_idx:      int,
	match_note_idx: int,
	cx:             f32,
	top_center_y:   f32,
	staff_step:     int,
	clef:           theory.Clef,
	pitch:          theory.Pitch,
	written_pitch:  theory.Pitch,
	draw_acc:       bool,
	will_select:    bool,
	effective_dur:  theory.Rational,
}

Staff_Measure_Frame :: struct {
	bar_x:        f32,
	bar_w:        f32,
	left_inset:   f32,
	right_inset:  f32,
	notes_x0:     f32,
	usable_w:     f32,
	d_to_written: int,
	c_to_written: int,
	written_key:  i8,
	cap:          theory.Rational,
}

Staff_Measure :: struct {
	meta:   theory.Measure_Meta,
	voices: [dynamic]theory.Voice,
}

Staff :: struct {
	clef:     theory.Clef,
	measures: [dynamic]Staff_Measure,
	dynamics: [dynamic]theory.Dynamic_Mark,
	phrases:  [dynamic]theory.Phrase_Mark,
}

Part :: struct {
	name:            string,
	sound:           theory.Sound_Kind,
	transpose:       theory.Transposition,
	staves:          [dynamic]Staff,
	breaks:          [dynamic]Measure_Break,
	measure_weights: [dynamic]f32,
	sys_widths:      [dynamic]f32,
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
	view_mode:       View_Mode,
	isolate_part:    bool,
	active_part:     int,
}

History_Entry :: struct {
	snapshot: Score,
	sel:      Selection,
	mode:     Edit_Mode,
	sel_note: Selected_Note,
}

History :: struct {
	undo_stack:     [dynamic]History_Entry,
	redo_stack:     [dynamic]History_Entry,
	pending:        History_Entry,
	has_pending:    bool,
	stroke_active:  bool,
	stroke_mutated: bool,
}
