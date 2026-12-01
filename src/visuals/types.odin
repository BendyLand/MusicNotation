package visuals

BTN_Y           :: f32(4.0)
BTN_SIZE        :: f32(28.0)
BTN_NEW_X       :: f32(8.0)
BTN_PLAY_X      :: BTN_NEW_X + BTN_SIZE + 12.0
BTN_SELECT_X    :: BTN_PLAY_X + BTN_SIZE + 12.0
BTN_NOTES_X0    :: BTN_SELECT_X + BTN_SIZE + 12.0
BTN_STEP_X      :: f32(32.0)
BTN_REST_X      :: BTN_NOTES_X0 + 6.0 * BTN_STEP_X + 4.0
BTN_ACC_X0      :: BTN_REST_X + BTN_SIZE + 12.0
BTN_ADD_BAR_X   :: BTN_ACC_X0 + 3.0 * BTN_STEP_X + 8.0
BTN_REM_BAR_X   :: BTN_ADD_BAR_X + BTN_STEP_X
BTN_PUSH_DOWN_X :: BTN_REM_BAR_X + BTN_SIZE + 12.0
BTN_PULL_UP_X   :: BTN_PUSH_DOWN_X + BTN_STEP_X
BTN_LOCK_SYS_X  :: BTN_PULL_UP_X + BTN_STEP_X
BTN_TRANSPOSE_X :: BTN_LOCK_SYS_X + BTN_SIZE + 12.0
BTN_EXPORT_X    :: BTN_TRANSPOSE_X + BTN_SIZE + 12.0

Drag_State :: struct {
	panning:   bool,
	left_down: bool,
	marquee:   bool,
	press_pos: [2]i32,
	cur_pos:   [2]i32,
}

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
	Toggle_Concert_Pitch,
	Export_Pdf,
}
