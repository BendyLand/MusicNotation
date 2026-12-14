package visuals

import "layer"
import "score"
import "theory"

BTN_ROW1_Y         :: f32(4.0)
BTN_ROW2_Y         :: layer.TOOLBAR_ROW_H + f32(4.0)
BTN_SIZE           :: f32(28.0)
BTN_PARTS_W        :: f32(68.0)
BTN_STEP_X         :: f32(32.0)
BTN_GROUP_GAP      :: f32(10.0)
BTN_DIVIDER_DX     :: (BTN_GROUP_GAP - 1.0) * 0.5
PARTS_VISIBLE_ROWS      :: 6
ADD_PRESET_VISIBLE_ROWS :: 9
PARTS_POPUP_MAX         :: score.MAX_PARTS
SCROLLBAR_THICK         :: f32(8.0)
SCROLLBAR_MARGIN        :: f32(3.0)
SCROLLBAR_HIT_PAD       :: f32(4.0)
SCROLL_WHEEL_PX         :: f32(84.0)

// Row 1 (17 controls): Document, Undo/Redo, Playback, Edit Tools, Measures, System Layout, Parts View, Score View & Export
BTN_NEW_X         :: f32(8.0)
BTN_UNDO_X        :: BTN_NEW_X + BTN_SIZE + BTN_GROUP_GAP
BTN_REDO_X        :: BTN_UNDO_X + BTN_STEP_X
BTN_PLAY_X        :: BTN_REDO_X + BTN_SIZE + BTN_GROUP_GAP
BTN_SELECT_X      :: BTN_PLAY_X + BTN_SIZE + BTN_GROUP_GAP
BTN_LAYOUT_X      :: BTN_SELECT_X + BTN_STEP_X
BTN_ERASER_X      :: BTN_LAYOUT_X + BTN_STEP_X
BTN_ADD_BAR_X     :: BTN_ERASER_X + BTN_SIZE + BTN_GROUP_GAP
BTN_REM_BAR_X     :: BTN_ADD_BAR_X + BTN_STEP_X
BTN_PUSH_DOWN_X   :: BTN_REM_BAR_X + BTN_SIZE + BTN_GROUP_GAP
BTN_PULL_UP_X     :: BTN_PUSH_DOWN_X + BTN_STEP_X
BTN_LOCK_SYS_X    :: BTN_PULL_UP_X + BTN_STEP_X
BTN_PARTS_X       :: BTN_LOCK_SYS_X + BTN_SIZE + BTN_GROUP_GAP
BTN_VIEW_PAGE_V_X :: BTN_PARTS_X + BTN_PARTS_W + BTN_GROUP_GAP
BTN_VIEW_PAGE_H_X :: BTN_VIEW_PAGE_V_X + BTN_STEP_X
BTN_VIEW_SCROLL_X :: BTN_VIEW_PAGE_H_X + BTN_STEP_X
BTN_EXPORT_X      :: BTN_VIEW_SCROLL_X + BTN_SIZE + BTN_GROUP_GAP

// Row 2 (15 controls): Note Durations, Rest, Augmentation Dot, Accidentals, Articulations, Dynamics, Barline & Pitch
BTN_NOTES_X0    :: f32(8.0)
BTN_REST_X      :: BTN_NOTES_X0 + 6.0 * BTN_STEP_X
BTN_DOT_X       :: BTN_REST_X + BTN_STEP_X
BTN_ACC_X0      :: BTN_DOT_X + BTN_SIZE + BTN_GROUP_GAP
BTN_ARTIC_X     :: BTN_ACC_X0 + 2.0 * BTN_STEP_X + BTN_SIZE + BTN_GROUP_GAP
BTN_DYNAMICS_X  :: BTN_ARTIC_X + BTN_STEP_X
BTN_BARLINE_X   :: BTN_DYNAMICS_X + BTN_STEP_X
BTN_TRANSPOSE_X :: BTN_BARLINE_X + BTN_SIZE + BTN_GROUP_GAP

Toolbar_Action :: enum {
	None,
	New_Score,
	Undo,
	Redo,
	Toggle_Playback,
	Select_Mode,
	Toggle_Layout_Mode,
	Toggle_Erase_Mode,
	Select_Note_Duration,
	Toggle_Rest,
	Toggle_Dot,
	Click_Accidental,
	Open_Articulation_Picker,
	Open_Dynamics_Picker,
	Add_Measure,
	Remove_Measure,
	Push_Measure_Down,
	Pull_Measure_Up,
	Toggle_System_Lock,
	Open_Barline_Picker,
	Open_Parts_Picker,
	Set_View_Mode,
	Toggle_Concert_Pitch,
	Export_Pdf,
}

Toolbar_Hit :: struct {
	action:     Toolbar_Action,
	duration:   theory.Note_Kind,
	accidental: theory.Accidental_Override,
	view_mode:  score.View_Mode,
}

Scrollbar_Axis :: enum {
	None,
	Horizontal,
	Vertical,
}

Canvas_Scrollbars :: struct {
	has_h:   bool,
	has_v:   bool,
	h_track: layer.Rect,
	h_thumb: layer.Rect,
	v_track: layer.Rect,
	v_thumb: layer.Rect,
	h_lo:    f32,
	h_hi:    f32,
	v_lo:    f32,
	v_hi:    f32,
}

Popup_Mode :: enum {
	Layout_Value,
	Barline_Picker,
	Dynamic_Picker,
	Articulation_Picker,
	Parts_Picker,
}

Popup_Action :: enum {
	None,
	Redraw,
	Select_Style,
	Select_Dynamic,
	Clear_Dynamics,
	Arm_Dynamic_Tool,
	Select_Articulation,
	Clear_Articulation,
	Arm_Articulation_Tool,
	Select_Part_View,
	Add_Part,
	Remove_Part,
	Move_Part,
	Apply,
	Reset,
	Cancel,
	Outside_Right_Click,
}

Popup_Style_Target :: enum {
	None,
	Selection,
	Layout_Barline,
}

Popup_Event_Result :: struct {
	handled:               bool,
	action:                Popup_Action,
	value:                 f32,
	value_y:               f32,
	selected_style:        theory.Barline_Style,
	selected_dynamic:      theory.Dynamic_Kind,
	selected_articulation: theory.Articulation_Kind,
	selected_part_view:    int,
	add_part_preset:       theory.Instrument_Preset,
	remove_part_idx:       int,
	move_part_src:         int,
	move_part_dst:         int,
	click_pos:             [2]f32,
}

Layout_Popup :: struct {
	active:           bool,
	mode:             Popup_Mode,
	title_buf:        [64]u8,
	title_len:        int,
	cur_val:          f32,
	default_val:      f32,
	min_val:          f32,
	max_val:          f32,
	has_y:            bool,
	is_offset_xy:     bool,
	cur_val_y:        f32,
	default_val_y:    f32,
	min_val_y:        f32,
	max_val_y:        f32,
	focus_y:          bool,
	anchor_pos:       [2]f32,
	anchor_in_screen: bool,
	has_styles:       bool,
	style_only:       bool,
	has_sel_actions:  bool,
	cur_style:        theory.Barline_Style,
	cur_dynamic:      theory.Dynamic_Kind,
	cur_articulation: theory.Articulation_Kind,
	hovered_style:    int,
	input:            layer.Text_Buf,
	caret:            int,
	sel_anchor:       int,
	input_y:          layer.Text_Buf,
	caret_y:            int,
	sel_anchor_y:       int,
	selecting_text:     bool,
	part_count:         int,
	active_part_view:   int,
	part_names:         [PARTS_POPUP_MAX][40]u8,
	part_name_lens:     [PARTS_POPUP_MAX]u8,
	part_tags:          [PARTS_POPUP_MAX][24]u8,
	part_tag_lens:      [PARTS_POPUP_MAX]u8,
	part_scroll:        int,
	hovered_part_row:   int,
	hovered_remove_idx: int,
	add_preset:         theory.Instrument_Preset,
	add_dropdown_open:  bool,
	add_scroll:         int,
	hovered_add_btn:    bool,
	hovered_add_preset: int,
	drag_part_pressed:  bool,
	drag_part_moved:    bool,
	drag_part_src:      int,
	drag_part_dst:      int,
	drag_press_y:       f32,
	drag_cur_y:         f32,
	drag_grab_dy:       f32,
}

Wizard_Bridge_Result :: struct {
	redraw:      bool,
	score_dirty: bool,
	quit:        bool,
}

Editor_Event_Result :: struct {
	redraw:           bool,
	score_dirty:      bool,
	export_pdf:       bool,
	toggle_playback:  bool,
	stop_playback:    bool,
	trigger_a440:     bool,
	open_wizard:      bool,
	quit:             bool,
	preview_note:     bool,
	preview_pitch:    theory.Pitch,
	preview_dur:      theory.Rational,
	preview_part_idx: int,
	preview_staff:    int,
	preview_measure:  int,
	preview_beat:     theory.Rational,
	preview_artic:    theory.Articulation_Kind,
}

Drag_State :: struct {
	panning:            bool,
	left_down:          bool,
	marquee:            bool,
	erasing:            bool,
	press_pos:          [2]i32,
	cur_pos:            [2]i32,
	layout:             score.Layout_Drag,
	dyn_drag:           score.Dynamic_Drag,
	popup_target:       score.Layout_Target,
	popup_style_target: Popup_Style_Target,
	popup:              Layout_Popup,
	last_add_preset:    theory.Instrument_Preset,
	scroll_drag:        Scrollbar_Axis,
	scroll_grab_off:    f32,
}
