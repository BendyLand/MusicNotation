package visuals

import "layer"
import "score"
import "theory"

BTN_Y           :: f32(4.0)
BTN_SIZE        :: f32(28.0)
BTN_STEP_X      :: f32(32.0)
BTN_GROUP_GAP   :: f32(10.0)
BTN_NEW_X       :: f32(8.0)
BTN_PLAY_X      :: BTN_NEW_X + BTN_SIZE + BTN_GROUP_GAP
BTN_SELECT_X    :: BTN_PLAY_X + BTN_SIZE + BTN_GROUP_GAP
BTN_LAYOUT_X    :: BTN_SELECT_X + BTN_STEP_X
BTN_NOTES_X0    :: BTN_LAYOUT_X + BTN_SIZE + BTN_GROUP_GAP
BTN_REST_X      :: BTN_NOTES_X0 + 6.0 * BTN_STEP_X
BTN_DOT_X       :: BTN_REST_X + BTN_STEP_X
BTN_ACC_X0      :: BTN_DOT_X + BTN_SIZE + BTN_GROUP_GAP
BTN_ADD_BAR_X   :: BTN_ACC_X0 + 2.0 * BTN_STEP_X + BTN_SIZE + BTN_GROUP_GAP
BTN_REM_BAR_X   :: BTN_ADD_BAR_X + BTN_STEP_X
BTN_PUSH_DOWN_X :: BTN_REM_BAR_X + BTN_SIZE + BTN_GROUP_GAP
BTN_PULL_UP_X   :: BTN_PUSH_DOWN_X + BTN_STEP_X
BTN_LOCK_SYS_X  :: BTN_PULL_UP_X + BTN_STEP_X
BTN_BARLINE_X   :: BTN_LOCK_SYS_X + BTN_STEP_X
BTN_TRANSPOSE_X :: BTN_BARLINE_X + BTN_SIZE + BTN_GROUP_GAP
BTN_EXPORT_X    :: BTN_TRANSPOSE_X + BTN_SIZE + BTN_GROUP_GAP

Toolbar_Action :: enum {
	None,
	New_Score,
	Toggle_Playback,
	Tool_Changed,
	Add_Measure,
	Remove_Measure,
	Push_Measure_Down,
	Pull_Measure_Up,
	Toggle_System_Lock,
	Open_Barline_Picker,
	Toggle_Concert_Pitch,
	Export_Pdf,
}

Popup_Action :: enum {
	None,
	Redraw,
	Select_Style,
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
	handled:        bool,
	action:         Popup_Action,
	value:          f32,
	selected_style: theory.Barline_Style,
	click_pos:      [2]f32,
}

Layout_Popup :: struct {
	active:           bool,
	title_buf:        [64]u8,
	title_len:        int,
	cur_val:          f32,
	default_val:      f32,
	min_val:          f32,
	max_val:          f32,
	anchor_pos:       [2]f32,
	anchor_in_screen: bool,
	has_styles:       bool,
	style_only:       bool,
	cur_style:        theory.Barline_Style,
	hovered_style:    int,
	input:            layer.Text_Buf,
	caret:            int,
	sel_anchor:       int,
	selecting_text:   bool,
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
}

Drag_State :: struct {
	panning:            bool,
	left_down:          bool,
	marquee:            bool,
	press_pos:          [2]i32,
	cur_pos:            [2]i32,
	layout:             score.Layout_Drag,
	popup_target:       score.Layout_Target,
	popup_style_target: Popup_Style_Target,
	popup:              Layout_Popup,
}
