package visuals

import "core:fmt"
import "layer"
import "score"
import "theory"
import win "window"
import "wizard"

draw_marquee :: proc(l: ^layer.Layer, x0, y0, x1, y1: f32) {
	rx := min(x0, x1)
	ry := min(y0, y1)
	rw := abs(x1 - x0)
	rh := abs(y1 - y0)
	if rw <= 0.0 || rh <= 0.0 {
		return
	}
	r := layer.Rect{rx, ry, rw, rh}
	layer.draw_rect(l, r, {0.22, 0.54, 0.96, 0.14})
	layer.draw_rect_outline(l, r, 1.0, {0.28, 0.60, 1.0, 0.85})
}

draw_ui :: proc(
	l: ^layer.Layer,
	s: ^score.Score,
	layout: ^score.Score_Layout,
	fonts: ^layer.Fonts,
	tool: score.Editor_Tool,
	sel: score.Selection,
	is_playing: bool,
	playhead: score.Playhead,
	win_w, win_h: f32,
	barline_picker_open: bool = false,
	dynamics_picker_open: bool = false,
	artic_picker_open: bool = false,
	can_undo: bool = false,
	can_redo: bool = false,
	parts_picker_open: bool = false,
) {
	atlas := &fonts.music
	text_atlas := &fonts.text

	layer.draw_rect(l, 0, 0, win_w, layer.TOOLBAR_H, {0.14, 0.15, 0.17, 0.96})
	layer.draw_rect(l, 0, layer.TOOLBAR_ROW_H, win_w, 1.0, {0.20, 0.22, 0.25, 0.85})
	layer.draw_rect(l, 0, layer.TOOLBAR_H, win_w, 1.0, {0.08, 0.08, 0.10, 1.0})

	bg_idle := [4]f32{0.20, 0.22, 0.25, 1.0}
	bg_active := [4]f32{0.22, 0.46, 0.82, 1.0}
	bg_armed := [4]f32{0.25, 0.32, 0.42, 1.0}
	fg_idle := [4]f32{0.82, 0.84, 0.88, 1.0}
	fg_dim := [4]f32{0.44, 0.46, 0.50, 1.0}
	fg_active := [4]f32{0.98, 0.99, 1.0, 1.0}
	divider_col := [4]f32{0.28, 0.30, 0.34, 1.0}
	icon_space: f32 = 3.4

	// -----------------------------------------------------------------------
	// Row 1: Document, Playback, Edit Tools, Measures, Layout, View & Export
	// -----------------------------------------------------------------------

	// New Score / Setup Wizard button
	layer.draw_rect(l, BTN_NEW_X, BTN_ROW1_Y, BTN_SIZE, BTN_SIZE, bg_idle)
	npx := BTN_NEW_X + 8.0
	npy := BTN_ROW1_Y + 6.0
	layer.draw_rect_outline(l, npx, npy, 12.0, 16.0, 1.5, fg_idle)
	layer.draw_rect(l, npx + 3.5, npy + 7.25, 5.0, 1.5, fg_idle)
	layer.draw_rect(l, npx + 5.25, npy + 5.5, 1.5, 5.0, fg_idle)
	layer.draw_rect(
		l,
		BTN_NEW_X + BTN_SIZE + BTN_DIVIDER_DX,
		BTN_ROW1_Y + 4.0,
		1.0,
		BTN_SIZE - 8.0,
		divider_col,
	)

	// Undo / Redo buttons
	undo_col := can_undo ? fg_idle : fg_dim
	layer.draw_rect(l, BTN_UNDO_X, BTN_ROW1_Y, BTN_SIZE, BTN_SIZE, bg_idle)
	ux := BTN_UNDO_X
	uy := BTN_ROW1_Y
	layer.draw_rect(l, ux + 8.0, uy + 10.0, 10.5, 1.6, undo_col)
	layer.draw_line(l, ux + 18.0, uy + 10.8, ux + 20.4, uy + 13.0, 1.6, undo_col)
	layer.draw_rect(l, ux + 19.6, uy + 12.8, 1.6, 4.4, undo_col)
	layer.draw_line(l, ux + 20.4, uy + 17.0, ux + 18.0, uy + 19.2, 1.6, undo_col)
	layer.draw_rect(l, ux + 11.5, uy + 18.4, 7.0, 1.6, undo_col)
	layer.draw_line(l, ux + 7.4, uy + 10.8, ux + 11.4, uy + 7.0, 1.6, undo_col)
	layer.draw_line(l, ux + 7.4, uy + 10.8, ux + 11.4, uy + 14.6, 1.6, undo_col)

	redo_col := can_redo ? fg_idle : fg_dim
	layer.draw_rect(l, BTN_REDO_X, BTN_ROW1_Y, BTN_SIZE, BTN_SIZE, bg_idle)
	rx_b := BTN_REDO_X
	ry_b := BTN_ROW1_Y
	layer.draw_rect(l, rx_b + 9.5, ry_b + 10.0, 10.5, 1.6, redo_col)
	layer.draw_line(l, rx_b + 10.0, ry_b + 10.8, rx_b + 7.6, ry_b + 13.0, 1.6, redo_col)
	layer.draw_rect(l, rx_b + 6.8, ry_b + 12.8, 1.6, 4.4, redo_col)
	layer.draw_line(l, rx_b + 7.6, ry_b + 17.0, rx_b + 10.0, ry_b + 19.2, 1.6, redo_col)
	layer.draw_rect(l, rx_b + 9.5, ry_b + 18.4, 7.0, 1.6, redo_col)
	layer.draw_line(l, rx_b + 20.6, ry_b + 10.8, rx_b + 16.6, ry_b + 7.0, 1.6, redo_col)
	layer.draw_line(l, rx_b + 20.6, ry_b + 10.8, rx_b + 16.6, ry_b + 14.6, 1.6, redo_col)
	layer.draw_rect(
		l,
		BTN_REDO_X + BTN_SIZE + BTN_DIVIDER_DX,
		BTN_ROW1_Y + 4.0,
		1.0,
		BTN_SIZE - 8.0,
		divider_col,
	)

	// Play / Stop button
	layer.draw_rect(
		l,
		BTN_PLAY_X,
		BTN_ROW1_Y,
		BTN_SIZE,
		BTN_SIZE,
		is_playing ? bg_active : bg_idle,
	)
	if is_playing {
		layer.draw_rect(l, BTN_PLAY_X + 9.0, BTN_ROW1_Y + 9.0, 10.0, 10.0, fg_active)
	}
	else {
		for col in 0 ..< 6 {
			half_h := f32(6 - col) * 1.0
			layer.draw_rect(
				l,
				BTN_PLAY_X + 10.0 + f32(col) * 1.6,
				BTN_ROW1_Y + 14.0 - half_h,
				1.7,
				half_h * 2.0,
				fg_idle,
			)
		}
	}
	layer.draw_rect(
		l,
		BTN_PLAY_X + BTN_SIZE + BTN_DIVIDER_DX,
		BTN_ROW1_Y + 4.0,
		1.0,
		BTN_SIZE - 8.0,
		divider_col,
	)

	// Select Mode button
	sel_active := tool.mode == .Select
	layer.draw_rect(
		l,
		BTN_SELECT_X,
		BTN_ROW1_Y,
		BTN_SIZE,
		BTN_SIZE,
		sel_active ? bg_active : bg_idle,
	)
	ret_col := sel_active ? fg_active : fg_idle
	rx0 := BTN_SELECT_X + 7.0
	ry0 := BTN_ROW1_Y + 7.0
	rx1 := BTN_SELECT_X + BTN_SIZE - 7.0
	ry1 := BTN_ROW1_Y + BTN_SIZE - 7.0
	arm: f32 = 4.0
	th: f32 = 1.5
	layer.draw_rect(l, rx0, ry0, arm, th, ret_col)
	layer.draw_rect(l, rx0, ry0, th, arm, ret_col)
	layer.draw_rect(l, rx1 - arm, ry0, arm, th, ret_col)
	layer.draw_rect(l, rx1 - th, ry0, th, arm, ret_col)
	layer.draw_rect(l, rx0, ry1 - th, arm, th, ret_col)
	layer.draw_rect(l, rx0, ry1 - arm, th, arm, ret_col)
	layer.draw_rect(l, rx1 - arm, ry1 - th, arm, th, ret_col)
	layer.draw_rect(l, rx1 - th, ry1 - arm, th, arm, ret_col)

	// Reposition Mode button (barline + handle + lateral arrows)
	lay_active := tool.mode == .Layout
	layer.draw_rect(
		l,
		BTN_LAYOUT_X,
		BTN_ROW1_Y,
		BTN_SIZE,
		BTN_SIZE,
		lay_active ? bg_active : bg_idle,
	)
	lay_col := lay_active ? fg_active : fg_idle
	lcx := BTN_LAYOUT_X + BTN_SIZE * 0.5
	layer.draw_rect(l, lcx - 0.75, BTN_ROW1_Y + 8.5, 1.5, 14.0, lay_col)
	layer.draw_rect_outline(l, lcx - 2.5, BTN_ROW1_Y + 4.5, 5.0, 5.0, 1.3, lay_col)
	ay := BTN_ROW1_Y + 15.5
	layer.draw_rect(l, BTN_LAYOUT_X + 5.0, ay - 0.75, 5.5, 1.5, lay_col)
	layer.draw_rect(l, BTN_LAYOUT_X + 5.0, ay - 2.0, 1.5, 4.0, lay_col)
	layer.draw_rect(l, BTN_LAYOUT_X + 6.5, ay - 3.0, 1.5, 6.0, lay_col)
	layer.draw_rect(l, BTN_LAYOUT_X + BTN_SIZE - 10.5, ay - 0.75, 5.5, 1.5, lay_col)
	layer.draw_rect(l, BTN_LAYOUT_X + BTN_SIZE - 6.5, ay - 2.0, 1.5, 4.0, lay_col)
	layer.draw_rect(l, BTN_LAYOUT_X + BTN_SIZE - 8.0, ay - 3.0, 1.5, 6.0, lay_col)

	// Eraser Mode button (angled block eraser + wipe baseline)
	erase_active := tool.mode == .Erase
	bg_eraser := [4]f32{0.78, 0.26, 0.24, 1.0}
	layer.draw_rect(
		l,
		BTN_ERASER_X,
		BTN_ROW1_Y,
		BTN_SIZE,
		BTN_SIZE,
		erase_active ? bg_eraser : bg_idle,
	)
	er_col := erase_active ? fg_active : fg_idle
	ex := BTN_ERASER_X
	ey := BTN_ROW1_Y
	layer.draw_line(l, ex + 14.5, ey + 6.5, ex + 21.5, ey + 13.5, 1.5, er_col)
	layer.draw_line(l, ex + 21.5, ey + 13.5, ex + 13.0, ey + 21.5, 1.5, er_col)
	layer.draw_line(l, ex + 13.0, ey + 21.5, ex + 6.0, ey + 14.5, 1.5, er_col)
	layer.draw_line(l, ex + 6.0, ey + 14.5, ex + 14.5, ey + 6.5, 1.5, er_col)
	layer.draw_line(l, ex + 10.0, ey + 10.8, ex + 17.0, ey + 17.8, 1.4, er_col)
	layer.draw_line(l, ex + 12.2, ey + 8.8, ex + 19.2, ey + 15.8, 2.6, er_col)
	layer.draw_rect(l, ex + 13.5, ey + 20.5, 9.0, 1.5, er_col)
	layer.draw_rect(
		l,
		BTN_ERASER_X + BTN_SIZE + BTN_DIVIDER_DX,
		BTN_ROW1_Y + 4.0,
		1.0,
		BTN_SIZE - 8.0,
		divider_col,
	)

	// Add / Remove Measure buttons
	total_bars := score.measure_count(s)
	add_col := total_bars < 64 ? fg_idle : fg_dim
	layer.draw_rect(l, BTN_ADD_BAR_X, BTN_ROW1_Y, BTN_SIZE, BTN_SIZE, bg_idle)
	layer.draw_rect(l, BTN_ADD_BAR_X + 6.0, BTN_ROW1_Y + 7.0, 1.5, 14.0, add_col)
	layer.draw_rect(l, BTN_ADD_BAR_X + 20.5, BTN_ROW1_Y + 7.0, 1.5, 14.0, add_col)
	layer.draw_rect(l, BTN_ADD_BAR_X + 10.5, BTN_ROW1_Y + 13.25, 7.0, 1.5, add_col)
	layer.draw_rect(l, BTN_ADD_BAR_X + 13.25, BTN_ROW1_Y + 10.5, 1.5, 7.0, add_col)

	rem_col := total_bars > 1 ? fg_idle : fg_dim
	layer.draw_rect(l, BTN_REM_BAR_X, BTN_ROW1_Y, BTN_SIZE, BTN_SIZE, bg_idle)
	layer.draw_rect(l, BTN_REM_BAR_X + 6.0, BTN_ROW1_Y + 7.0, 1.5, 14.0, rem_col)
	layer.draw_rect(l, BTN_REM_BAR_X + 20.5, BTN_ROW1_Y + 7.0, 1.5, 14.0, rem_col)
	layer.draw_rect(l, BTN_REM_BAR_X + 10.5, BTN_ROW1_Y + 13.25, 7.0, 1.5, rem_col)
	layer.draw_rect(
		l,
		BTN_REM_BAR_X + BTN_SIZE + BTN_DIVIDER_DX,
		BTN_ROW1_Y + 4.0,
		1.0,
		BTN_SIZE - 8.0,
		divider_col,
	)

	// Layout Management buttons: Push Down, Pull Up, Lock/Unlock System
	can_push := false
	can_pull := false
	sys_locked := false
	if sel.active {
		if sys_idx, ok := score.find_system_index_for_measure(layout, sel.start_measure); ok {
			sys := layout.systems[sys_idx]
			can_push = sel.start_measure > sys.start_measure
			can_pull = sel.start_measure > 0 && sel.start_measure == sys.start_measure
			sys_locked = score.is_system_range_locked(
				score.active_breaks(s),
				sys.start_measure,
				sys.end_measure,
				layout.total_measures,
			)
		}
	}

	layer.draw_rect(l, BTN_PUSH_DOWN_X, BTN_ROW1_Y, BTN_SIZE, BTN_SIZE, bg_idle)
	pd_col := can_push ? fg_idle : fg_dim
	pd_cx := BTN_PUSH_DOWN_X + 14.0
	layer.draw_rect(l, pd_cx - 1.0, BTN_ROW1_Y + 7.0, 2.0, 10.0, pd_col)
	layer.draw_rect(l, pd_cx - 4.0, BTN_ROW1_Y + 14.0, 8.0, 1.5, pd_col)
	layer.draw_rect(l, pd_cx - 2.5, BTN_ROW1_Y + 15.5, 5.0, 1.5, pd_col)
	layer.draw_rect(l, pd_cx - 1.0, BTN_ROW1_Y + 17.0, 2.0, 1.5, pd_col)
	layer.draw_rect(l, BTN_PUSH_DOWN_X + 7.0, BTN_ROW1_Y + 20.5, 14.0, 1.5, pd_col)

	layer.draw_rect(l, BTN_PULL_UP_X, BTN_ROW1_Y, BTN_SIZE, BTN_SIZE, bg_idle)
	pu_col := can_pull ? fg_idle : fg_dim
	pu_cx := BTN_PULL_UP_X + 14.0
	layer.draw_rect(l, BTN_PULL_UP_X + 7.0, BTN_ROW1_Y + 6.0, 14.0, 1.5, pu_col)
	layer.draw_rect(l, pu_cx - 1.0, BTN_ROW1_Y + 11.0, 2.0, 10.0, pu_col)
	layer.draw_rect(l, pu_cx - 4.0, BTN_ROW1_Y + 12.5, 8.0, 1.5, pu_col)
	layer.draw_rect(l, pu_cx - 2.5, BTN_ROW1_Y + 11.0, 5.0, 1.5, pu_col)
	layer.draw_rect(l, pu_cx - 1.0, BTN_ROW1_Y + 9.5, 2.0, 1.5, pu_col)

	lock_bg := (sel.active && sys_locked) ? bg_active : bg_idle
	lock_col := !sel.active ? fg_dim : (sys_locked ? fg_active : fg_idle)
	layer.draw_rect(l, BTN_LOCK_SYS_X, BTN_ROW1_Y, BTN_SIZE, BTN_SIZE, lock_bg)
	layer.draw_rect_outline(l, BTN_LOCK_SYS_X + 10.0, BTN_ROW1_Y + 7.0, 8.0, 6.5, 1.5, lock_col)
	layer.draw_rect(l, BTN_LOCK_SYS_X + 8.0, BTN_ROW1_Y + 12.5, 12.0, 8.5, lock_col)
	layer.draw_rect(
		l,
		BTN_LOCK_SYS_X + BTN_SIZE + BTN_DIVIDER_DX,
		BTN_ROW1_Y + 4.0,
		1.0,
		BTN_SIZE - 8.0,
		divider_col,
	)

	// Parts View / Manage Parts dropdown button
	iso_idx, is_iso := score.isolated_part_index(s)
	parts_active := is_iso || parts_picker_open
	parts_bg := parts_active ? bg_active : bg_idle
	parts_col := parts_active ? fg_active : fg_idle
	layer.draw_rect(l, BTN_PARTS_X, BTN_ROW1_Y, BTN_PARTS_W, BTN_SIZE, parts_bg)
	if is_iso {
		layer.draw_rect_outline(
			l,
			BTN_PARTS_X,
			BTN_ROW1_Y,
			BTN_PARTS_W,
			BTN_SIZE,
			1.0,
			{0.44, 0.72, 1.0, 0.92},
		)
	}
	part_abbr_buf: [32]u8
	parts_lbl: string
	if is_iso {
		p_name := s.parts[iso_idx].name
		parts_lbl =
			len(p_name) > 0 ? theory.abbreviate_part_name(p_name, part_abbr_buf[:]) : "Part"
	}
	else if len(s.parts) > 1 {
		parts_lbl = "Score"
	}
	else {
		parts_lbl = "+ Part"
	}
	layer.draw_text_clipped(
		l,
		text_atlas,
		parts_lbl,
		BTN_PARTS_X + 7.0,
		layer.text_baseline_in_rect(text_atlas, BTN_ROW1_Y, BTN_SIZE, 10.5),
		BTN_PARTS_W - 19.0,
		10.5,
		parts_col,
	)
	ptri_x := BTN_PARTS_X + BTN_PARTS_W - 8.5
	ptri_y := BTN_ROW1_Y + 12.5
	layer.draw_rect(l, ptri_x - 1.5, ptri_y, 5.0, 1.2, parts_col)
	layer.draw_rect(l, ptri_x - 0.5, ptri_y + 1.2, 3.0, 1.2, parts_col)
	layer.draw_rect(l, ptri_x + 0.5, ptri_y + 2.4, 1.0, 1.2, parts_col)
	layer.draw_rect(
		l,
		BTN_PARTS_X + BTN_PARTS_W + BTN_DIVIDER_DX,
		BTN_ROW1_Y + 4.0,
		1.0,
		BTN_SIZE - 8.0,
		divider_col,
	)

	// Export PDF button
	layer.draw_rect(l, BTN_EXPORT_X, BTN_ROW1_Y, BTN_SIZE, BTN_SIZE, bg_idle)
	px := BTN_EXPORT_X + 8.0
	py := BTN_ROW1_Y + 6.0
	layer.draw_rect(l, px, py, 12.0, 1.5, fg_idle)
	layer.draw_rect(l, px, py + 14.5, 12.0, 1.5, fg_idle)
	layer.draw_rect(l, px, py, 1.5, 16.0, fg_idle)
	layer.draw_rect(l, px + 10.5, py, 1.5, 16.0, fg_idle)
	cx := BTN_EXPORT_X + 14.0
	layer.draw_rect(l, cx - 1.0, py + 3.5, 2.0, 6.0, fg_idle)
	layer.draw_rect(l, cx - 3.0, py + 8.0, 6.0, 1.5, fg_idle)
	layer.draw_rect(l, cx - 2.0, py + 9.5, 4.0, 1.5, fg_idle)
	layer.draw_rect(l, cx - 1.0, py + 11.0, 2.0, 1.5, fg_idle)

	// -----------------------------------------------------------------------
	// Row 2: Note Durations, Rest, Dot, Accidentals, Articulations & Dynamics
	// -----------------------------------------------------------------------

	_, sel_wp, sel_act_alter, sel_dur, _, has_sel_note := score.selected_note_info(s, tool.sel_note)
	note_sel_active := tool.mode == .Note_Select && has_sel_note
	sel_dur_kind: theory.Note_Kind = .Quarter
	sel_dur_dots := 0
	if note_sel_active {
		sel_dur_kind, sel_dur_dots = theory.classify_duration(sel_dur)
	}

	// 6 Note Duration buttons
	for i in 0 ..< 6 {
		kind := theory.Note_Kind(i)
		bx := BTN_NOTES_X0 + f32(i) * BTN_STEP_X
		active := tool.mode == .Note_Entry && tool.duration == kind
		armed := note_sel_active && sel_dur_kind == kind
		layer.draw_rect(
			l,
			bx,
			BTN_ROW2_Y,
			BTN_SIZE,
			BTN_SIZE,
			active ? bg_active : (armed ? bg_armed : bg_idle),
		)
		fg := (active || armed) ? fg_active : fg_idle
		ncx := bx + BTN_SIZE * 0.5
		ncy := kind == .Whole ? (BTN_ROW2_Y + BTN_SIZE * 0.5) : (BTN_ROW2_Y + 19.5)
		layer.draw_note_symbol(l, atlas, kind, true, ncx, ncy, icon_space, fg)
	}

	// Rest Toggle button
	rest_active := tool.mode == .Note_Entry && tool.is_rest
	rest_armed := tool.mode != .Note_Entry && tool.mode != .Note_Select && tool.is_rest
	rest_bg := rest_active ? bg_active : (rest_armed ? bg_armed : bg_idle)
	layer.draw_rect(l, BTN_REST_X, BTN_ROW2_Y, BTN_SIZE, BTN_SIZE, rest_bg)
	rest_em := icon_space * 4.2
	rw := layer.glyph_advance(atlas, theory.SMUFL_REST_QUARTER, rest_em)
	layer.draw_glyph(
		l,
		atlas,
		theory.SMUFL_REST_QUARTER,
		BTN_REST_X + (BTN_SIZE - rw) * 0.5,
		BTN_ROW2_Y + BTN_SIZE * 0.5,
		rest_em,
		rest_active ? fg_active : fg_idle,
	)

	// Augmentation Dot Toggle button
	dot_active := tool.mode == .Note_Entry && tool.is_dotted
	dot_armed :=
		(note_sel_active && sel_dur_dots > 0) ||
		(tool.mode != .Note_Entry && tool.mode != .Note_Select && tool.is_dotted)
	dot_bg := dot_active ? bg_active : (dot_armed ? bg_armed : bg_idle)
	layer.draw_rect(l, BTN_DOT_X, BTN_ROW2_Y, BTN_SIZE, BTN_SIZE, dot_bg)
	layer.draw_glyph_centered(
		l,
		atlas,
		theory.SMUFL_AUGMENTATION_DOT,
		BTN_DOT_X + BTN_SIZE * 0.5,
		BTN_ROW2_Y + BTN_SIZE * 0.5,
		54.0,
		(dot_active || (note_sel_active && sel_dur_dots > 0)) ? fg_active : fg_idle,
	)
	layer.draw_rect(
		l,
		BTN_DOT_X + BTN_SIZE + BTN_DIVIDER_DX,
		BTN_ROW2_Y + 4.0,
		1.0,
		BTN_SIZE - 8.0,
		divider_col,
	)

	// 3 Accidental Override buttons
	acc_modes := [3]theory.Accidental_Override{.Flat, .Natural, .Sharp}
	acc_glyphs := [3]rune {
		theory.SMUFL_ACCIDENTAL_FLAT,
		theory.SMUFL_ACCIDENTAL_NATURAL,
		theory.SMUFL_ACCIDENTAL_SHARP,
	}
	acc_y_offs := [3]f32{2.0, 0.0, 0.0}
	acc_em := icon_space * 4.4
	for mode, i in acc_modes {
		bx := BTN_ACC_X0 + f32(i) * BTN_STEP_X
		sel_note_acc_match := false
		if note_sel_active {
			switch mode {
			case .None:
			case .Flat:
				sel_note_acc_match = sel_wp.alter < 0
			case .Natural:
				sel_note_acc_match = sel_wp.alter == 0 && sel_act_alter != 0
			case .Sharp:
				sel_note_acc_match = sel_wp.alter > 0
			}
		}
		active :=
			sel_note_acc_match ||
			(tool.mode == .Note_Entry && tool.accidental == mode && !tool.is_rest)
		armed := !note_sel_active && tool.accidental == mode && !active
		layer.draw_rect(
			l,
			bx,
			BTN_ROW2_Y,
			BTN_SIZE,
			BTN_SIZE,
			active ? bg_active : (armed ? bg_armed : bg_idle),
		)
		cp := acc_glyphs[i]
		aw := layer.glyph_advance(atlas, cp, acc_em)
		layer.draw_glyph(
			l,
			atlas,
			cp,
			bx + (BTN_SIZE - aw) * 0.5,
			BTN_ROW2_Y + BTN_SIZE * 0.5 + acc_y_offs[i],
			acc_em,
			active ? fg_active : fg_idle,
		)
	}
	layer.draw_rect(
		l,
		BTN_ACC_X0 + 2.0 * BTN_STEP_X + BTN_SIZE + BTN_DIVIDER_DX,
		BTN_ROW2_Y + 4.0,
		1.0,
		BTN_SIZE - 8.0,
		divider_col,
	)

	// Articulation Graphical Picker / Symbol Tool button
	sel_note_artic := note_sel_active ? score.selected_note_articulation(s, tool.sel_note) : .None
	sel_range_artic := score.selection_articulation_preview(s, sel)
	artic_mode_active :=
		tool.mode == .Articulation ||
		artic_picker_open ||
		(tool.mode == .Note_Entry && tool.articulation != .None && !tool.is_rest)
	shown_artic: theory.Articulation_Kind = .Accent
	if tool.mode == .Articulation && tool.artic_kind != .None {
		shown_artic = tool.artic_kind
	}
	else if note_sel_active && sel_note_artic != .None {
		shown_artic = sel_note_artic
	}
	else if tool.mode == .Note_Entry && tool.articulation != .None {
		shown_artic = tool.articulation
	}
	else if sel_range_artic != .None {
		shown_artic = sel_range_artic
	}
	else if tool.artic_kind != .None {
		shown_artic = tool.artic_kind
	}
	artic_armed :=
		!artic_mode_active &&
		((note_sel_active && sel_note_artic != .None) ||
			sel_range_artic != .None ||
			tool.articulation != .None)
	artic_bg := artic_mode_active ? bg_active : (artic_armed ? bg_armed : bg_idle)
	artic_col := (artic_mode_active || artic_armed) ? fg_active : fg_idle
	layer.draw_rect(l, BTN_ARTIC_X, BTN_ROW2_Y, BTN_SIZE, BTN_SIZE, artic_bg)
	layer.draw_articulation_icon(
		l,
		atlas,
		shown_artic,
		{BTN_ARTIC_X, BTN_ROW2_Y, BTN_SIZE, BTN_SIZE},
		artic_col,
		true,
	)
	atri_x := BTN_ARTIC_X + BTN_SIZE - 6.5
	atri_y := BTN_ROW2_Y + BTN_SIZE - 5.5
	layer.draw_rect(l, atri_x - 1.5, atri_y, 5.0, 1.2, artic_col)
	layer.draw_rect(l, atri_x - 0.5, atri_y + 1.2, 3.0, 1.2, artic_col)
	layer.draw_rect(l, atri_x + 0.5, atri_y + 2.4, 1.0, 1.2, artic_col)

	// Dynamics Graphical Picker / Symbol Tool button
	dyn_mode_active := tool.mode == .Dynamics || dynamics_picker_open
	sel_dyn := score.selection_dynamic_preview(s, sel)
	shown_dyn: theory.Dynamic_Kind = .F
	if tool.mode == .Dynamics && tool.dyn_kind != .None {
		shown_dyn = tool.dyn_kind
	}
	else if sel_dyn != .None {
		shown_dyn = sel_dyn
	}
	else if tool.dyn_kind != .None {
		shown_dyn = tool.dyn_kind
	}
	dyn_armed := !dyn_mode_active && sel_dyn != .None
	dyn_bg := dyn_mode_active ? bg_active : (dyn_armed ? bg_armed : bg_idle)
	dyn_col := (dyn_mode_active || dyn_armed) ? fg_active : fg_idle
	layer.draw_rect(l, BTN_DYNAMICS_X, BTN_ROW2_Y, BTN_SIZE, BTN_SIZE, dyn_bg)
	if theory.dynamic_is_hairpin(shown_dyn) {
		layer.draw_hairpin(
			l,
			shown_dyn == .Hairpin_Dim,
			BTN_DYNAMICS_X + 5.0,
			BTN_DYNAMICS_X + BTN_SIZE - 8.0,
			BTN_ROW2_Y + BTN_SIZE * 0.5,
			0.0,
			4.2,
			1.4,
			dyn_col,
		)
	}
	else {
		dyn_cp, has_dcp := theory.dynamic_glyph(shown_dyn)
		if !has_dcp {
			dyn_cp = theory.SMUFL_DYNAMIC_FORTE
		}
		layer.draw_glyph_centered(
			l,
			atlas,
			dyn_cp,
			BTN_DYNAMICS_X + BTN_SIZE * 0.5 - 1.5,
			BTN_ROW2_Y + BTN_SIZE * 0.5,
			(shown_dyn == .PPP || shown_dyn == .FFF) ? 18.0 : 23.0,
			dyn_col,
		)
	}
	dtri_x := BTN_DYNAMICS_X + BTN_SIZE - 6.5
	dtri_y := BTN_ROW2_Y + BTN_SIZE - 5.5
	layer.draw_rect(l, dtri_x - 1.5, dtri_y, 5.0, 1.2, dyn_col)
	layer.draw_rect(l, dtri_x - 0.5, dtri_y + 1.2, 3.0, 1.2, dyn_col)
	layer.draw_rect(l, dtri_x + 0.5, dtri_y + 2.4, 1.0, 1.2, dyn_col)

	// Barline Style Graphical Picker button
	cur_bar_style := score.selection_barline_preview(s, sel)
	bar_styled := sel.active && cur_bar_style != .Single_Thin
	bar_bg := barline_picker_open ? bg_active : (bar_styled ? bg_armed : bg_idle)
	bar_col := (barline_picker_open || bar_styled) ? fg_active : fg_idle
	layer.draw_rect(l, BTN_BARLINE_X, BTN_ROW2_Y, BTN_SIZE, BTN_SIZE, bar_bg)
	for line_i in 0 ..< 3 {
		ly := BTN_ROW2_Y + 8.0 + f32(line_i) * 4.5
		layer.draw_rect(
			l,
			BTN_BARLINE_X + 4.5,
			ly,
			BTN_SIZE - 11.0,
			1.0,
			{bar_col.r, bar_col.g, bar_col.b, bar_col.a * 0.28},
		)
	}
	layer.draw_barline_icon(
		l,
		cur_bar_style,
		BTN_BARLINE_X + BTN_SIZE * 0.5 - 1.5,
		BTN_ROW2_Y + 6.0,
		BTN_SIZE - 14.0,
		bar_col,
	)
	tri_x := BTN_BARLINE_X + BTN_SIZE - 6.5
	tri_y := BTN_ROW2_Y + BTN_SIZE - 5.5
	layer.draw_rect(l, tri_x - 1.5, tri_y, 5.0, 1.2, bar_col)
	layer.draw_rect(l, tri_x - 0.5, tri_y + 1.2, 3.0, 1.2, bar_col)
	layer.draw_rect(l, tri_x + 0.5, tri_y + 2.4, 1.0, 1.2, bar_col)
	layer.draw_rect(
		l,
		BTN_BARLINE_X + BTN_SIZE + BTN_DIVIDER_DX,
		BTN_ROW2_Y + 4.0,
		1.0,
		BTN_SIZE - 8.0,
		divider_col,
	)

	// Concert Pitch / Transposed View toggle button
	transposed_view := !s.concert_pitch
	layer.draw_rect(
		l,
		BTN_TRANSPOSE_X,
		BTN_ROW2_Y,
		BTN_SIZE,
		BTN_SIZE,
		transposed_view ? bg_active : bg_idle,
	)
	if transposed_view {
		b_em: f32 = 13.5
		flat_em := icon_space * 3.8
		bw := layer.measure_text(text_atlas, "B", b_em)
		fw := layer.glyph_advance(atlas, theory.SMUFL_ACCIDENTAL_FLAT, flat_em)
		total_w := bw + 0.5 + fw
		tx := BTN_TRANSPOSE_X + (BTN_SIZE - total_w) * 0.5
		ty := layer.text_baseline_in_rect(text_atlas, BTN_ROW2_Y, BTN_SIZE, b_em)
		layer.draw_text(l, text_atlas, "B", tx, ty, b_em, fg_active)
		layer.draw_glyph(
			l,
			atlas,
			theory.SMUFL_ACCIDENTAL_FLAT,
			tx + bw + 0.5,
			ty - 2.5,
			flat_em,
			fg_active,
		)
	}
	else {
		layer.draw_text_centered(
			l,
			text_atlas,
			"C",
			{BTN_TRANSPOSE_X, BTN_ROW2_Y, BTN_SIZE, BTN_SIZE},
			13.5,
			fg_idle,
		)
	}

	// Bottom status bar
	status_y := win_h - layer.STATUS_H
	layer.draw_rect(l, 0, status_y, win_w, layer.STATUS_H, {0.14, 0.15, 0.17, 0.96})
	status_buf: [256]u8
	tool_names := [score.Edit_Mode]string {
		.Select       = "Select",
		.Note_Entry   = "Note Entry",
		.Note_Select  = "Note Selected",
		.Erase        = "Eraser",
		.Layout       = "Reposition",
		.Dynamics     = "Dynamics",
		.Articulation = "Articulations",
	}
	mode_str := is_playing ? "Playing" : tool_names[tool.mode]
	base_pitch_str := s.concert_pitch ? "Concert" : "Transposed"
	view_tag_buf: [64]u8
	pitch_str := base_pitch_str
	if is_iso {
		iso_name := len(s.parts[iso_idx].name) > 0 ? s.parts[iso_idx].name : "Part"
		pitch_str = fmt.bprintf(view_tag_buf[:], "Part: %s, %s", iso_name, base_pitch_str)
	}
	status_str: string
	if playhead.active {
		status_str = fmt.bprintf(
			status_buf[:],
			"Playing [%s]  |  Bar %d/%d, Beat %d  |  Space: Stop  |  C: Pitch",
			pitch_str,
			playhead.measure_idx + 1,
			total_bars,
			playhead.beat_num,
		)
	}
	else if note_sel_active {
		p_buf: [16]u8
		pname := theory.format_pitch_name(p_buf[:], sel_wp)
		if sel_note_artic != .None {
			status_str = fmt.bprintf(
				status_buf[:],
				"Note [%s, %s, Bar %d]  |  Up/Down: Pitch  |  -/N/=: Acc  |  A: Articulation  |  Del: Erase  |  Esc: Entry",
				pname,
				theory.articulation_label(sel_note_artic),
				tool.sel_note.measure_idx + 1,
			)
		}
		else {
			status_str = fmt.bprintf(
				status_buf[:],
				"Note [%s, Bar %d]  |  Up/Down: Pitch (Shift: Oct)  |  -/N/=: Acc  |  A: Articulation  |  Del: Erase  |  Esc: Entry",
				pname,
				tool.sel_note.measure_idx + 1,
			)
		}
	}
	else if tool.mode == .Erase {
		status_str = fmt.bprintf(
			status_buf[:],
			"Eraser [%s]  |  Click or drag placed notes to remove  |  E / Esc: Exit",
			pitch_str,
		)
	}
	else if tool.mode == .Layout {
		status_str = fmt.bprintf(
			status_buf[:],
			"Reposition [%s]  |  Drag barlines, notes, or dynamics  |  Right/Dbl-Click Box: Coords & Style  |  Del: Reset  |  M: Exit",
			pitch_str,
		)
	}
	else if tool.mode == .Dynamics {
		act_dyn := tool.dyn_kind != .None ? tool.dyn_kind : .MF
		hint := theory.dynamic_is_spanner(act_dyn) ? "Click/Drag range below staff" : "Click note/beat to place"
		status_str = fmt.bprintf(
			status_buf[:],
			"Dynamics [%s]  |  %s  |  D: Picker  |  Del: Remove  |  Esc: Exit",
			theory.dynamic_label(act_dyn),
			hint,
		)
	}
	else if tool.mode == .Articulation {
		act_art := tool.artic_kind != .None ? tool.artic_kind : .Accent
		status_str = fmt.bprintf(
			status_buf[:],
			"Articulations [%s]  |  Click placed notes to apply/toggle  |  A: Picker  |  Del: Remove  |  Esc: Exit",
			theory.articulation_label(act_art),
		)
	}
	else if sel.active {
		lock_str := sys_locked ? " [Locked]" : ""
		is_sub := score.selection_is_submeasure(s, sel)
		beat_buf: [32]u8
		beat_tag := ""
		if is_sub && sel.start_measure == sel.end_measure {
			sb, eb := score.selection_beat_bounds(s, sel)
			meta := score.measure_meta_at(s, sel.start_measure)
			beat_tag = theory.format_beat_range(beat_buf[:], sb, eb, meta.time_sig)
		}
		if sel.start_measure == sel.end_measure && sel.start_staff == sel.end_staff {
			p_idx, _, p_ok := score.staff_at_flat_index(s, sel.start_staff)
			part_name := p_ok ? s.parts[p_idx].name : ""
			tr_tag := p_ok ? theory.transposition_tag(s.parts[p_idx].transpose) : ""
			if len(beat_tag) > 0 && len(tr_tag) > 0 {
				status_str = fmt.bprintf(
					status_buf[:],
					"%s [%s]  |  Bar %d/%d, %s (%s, %s)%s  |  B: Barline  |  Space: Play  |  Del: Clear",
					mode_str,
					pitch_str,
					sel.start_measure + 1,
					total_bars,
					beat_tag,
					part_name,
					tr_tag,
					lock_str,
				)
			}
			else if len(beat_tag) > 0 {
				status_str = fmt.bprintf(
					status_buf[:],
					"%s [%s]  |  Bar %d/%d, %s (%s)%s  |  B: Barline  |  Space: Play  |  Del: Clear",
					mode_str,
					pitch_str,
					sel.start_measure + 1,
					total_bars,
					beat_tag,
					part_name,
					lock_str,
				)
			}
			else if len(tr_tag) > 0 {
				status_str = fmt.bprintf(
					status_buf[:],
					"%s [%s]  |  Bar %d/%d (%s, %s)%s  |  B: Barline  |  Space: Play  |  Del: Clear",
					mode_str,
					pitch_str,
					sel.start_measure + 1,
					total_bars,
					part_name,
					tr_tag,
					lock_str,
				)
			}
			else {
				status_str = fmt.bprintf(
					status_buf[:],
					"%s [%s]  |  Bar %d/%d (%s)%s  |  B: Barline  |  Space: Play  |  Del: Clear",
					mode_str,
					pitch_str,
					sel.start_measure + 1,
					total_bars,
					part_name,
					lock_str,
				)
			}
		}
		else if sel.start_measure == sel.end_measure && len(beat_tag) > 0 {
			staff_cnt := sel.end_staff - sel.start_staff + 1
			status_str = fmt.bprintf(
				status_buf[:],
				"%s [%s]  |  Bar %d/%d, %s (%d %s)%s  |  B: Barline  |  Space: Play  |  Del: Clear",
				mode_str,
				pitch_str,
				sel.start_measure + 1,
				total_bars,
				beat_tag,
				staff_cnt,
				staff_cnt == 1 ? "staff" : "staves",
				lock_str,
			)
		}
		else {
			staff_cnt := sel.end_staff - sel.start_staff + 1
			status_str = fmt.bprintf(
				status_buf[:],
				"%s [%s]  |  Bars %d-%d/%d (%d %s)%s  |  B: Barline  |  Space: Play  |  Del: Clear",
				mode_str,
				pitch_str,
				sel.start_measure + 1,
				sel.end_measure + 1,
				total_bars,
				staff_cnt,
				staff_cnt == 1 ? "staff" : "staves",
				lock_str,
			)
		}
	}
	else {
		status_str = fmt.bprintf(
			status_buf[:],
			"%s [%s]  |  %d Bars, %d Pages  |  V: Parts  |  M: Reposition  |  Space: Play  |  C: Pitch",
			mode_str,
			pitch_str,
			total_bars,
			layout.page_count,
		)
	}
	by := layer.text_baseline_in_rect(text_atlas, status_y, layer.STATUS_H, 12.0)
	layer.draw_text(l, text_atlas, status_str, 10.0, by, 12.0, {0.72, 0.75, 0.80, 1.0})
}

draw_scene :: proc(
	scene: ^win.Scene,
	s: ^score.Score,
	fonts: ^layer.Fonts,
	cam: layer.Camera,
	sel: score.Selection,
	tool: score.Editor_Tool,
	wiz: ^wizard.Wizard_State,
	drag: Drag_State,
	is_playing: bool,
	playhead: score.Playhead = {},
	can_undo: bool = false,
	can_redo: bool = false,
) {
	win.scene_begin(scene, {0.22, 0.23, 0.25, 1.0})
	win_w := f32(scene.window.win_w)
	win_h := f32(scene.window.win_h)
	mouse := win.mouse_pos()
	wiz_open := wiz != nil && wiz.active
	inspecting := win.ctrl_held() && !wiz_open

	// Compute Score_Layout ONCE for the entire frame and pass down to all consumers
	layout := score.compute_score_layout(s, &fonts.music)

	layer.draw_page(win.scene_layer(scene, layer.LAYER_PAGE), s.page, layout.page_count)
	score.draw_score(win.scene_layer(scene, layer.LAYER_SCORE), s, &layout, fonts)

	overlay := win.scene_layer(scene, layer.LAYER_OVERLAY)
	score.draw_overlay(overlay, s, &layout, sel, &fonts.music)
	score.draw_playhead(overlay, s, &layout, &fonts.music, playhead)
	if !wiz_open && tool.mode == .Layout {
		hovered := score.Layout_Target{}
		if !drag.panning &&
		   !inspecting &&
		   !drag.layout.active &&
		   !drag.popup.active &&
		   mouse.y > layer.TOOLBAR_H &&
		   mouse.y < win_h - layer.STATUS_H {
			world_mouse := layer.screen_to_world(cam, win_w, win_h, mouse)
			hovered = score.resolve_layout_target(s, &layout, &fonts.music, world_mouse)
		}
		popup_target := drag.popup.active ? drag.popup_target : score.Layout_Target{}
		score.draw_layout_overlay(
			overlay,
			s,
			&layout,
			&fonts.music,
			drag.layout,
			hovered,
			popup_target,
		)
	}
	else if !wiz_open && tool.mode == .Note_Select && tool.sel_note.active {
		score.draw_selected_note_overlay(overlay, s, &layout, &fonts.music, tool.sel_note)
	}
	else if !wiz_open && tool.mode == .Erase && !drag.panning && !inspecting && !drag.popup.active {
		if mouse.y > layer.TOOLBAR_H && mouse.y < win_h - layer.STATUS_H {
			world_mouse := layer.screen_to_world(cam, win_w, win_h, mouse)
			etarget := score.resolve_erase_target(s, &layout, &fonts.music, world_mouse)
			score.draw_erase_cursor(overlay, s, &layout, &fonts.music, etarget)
		}
	}
	else if !wiz_open && tool.mode == .Note_Entry && !drag.panning && !inspecting {
		if mouse.y > layer.TOOLBAR_H && mouse.y < win_h - layer.STATUS_H {
			world_mouse := layer.screen_to_world(cam, win_w, win_h, mouse)
			target := score.resolve_note_target(
				s,
				&layout,
				&fonts.music,
				tool.duration,
				tool.is_dotted,
				tool.is_rest,
				tool.accidental,
				world_mouse,
			)
			score.draw_note_cursor(
				overlay,
				&layout,
				&fonts.music,
				tool,
				target,
				world_mouse,
			)
		}
	}
	else if !wiz_open && tool.mode == .Dynamics && !drag.panning && !inspecting && !drag.popup.active {
		if mouse.y > layer.TOOLBAR_H && mouse.y < win_h - layer.STATUS_H {
			world_mouse := layer.screen_to_world(cam, win_w, win_h, mouse)
			act_dyn := tool.dyn_kind != .None ? tool.dyn_kind : .MF
			target := score.resolve_dynamic_target(
				s,
				&layout,
				&fonts.music,
				world_mouse,
				drag.dyn_drag.active && theory.dynamic_is_spanner(act_dyn),
			)
			score.draw_dynamic_cursor(
				overlay,
				s,
				&layout,
				fonts,
				act_dyn,
				target,
				drag.dyn_drag,
				world_mouse,
			)
		}
	}
	else if !wiz_open &&
	        tool.mode == .Articulation &&
	        !drag.panning &&
	        !inspecting &&
	        !drag.popup.active {
		if mouse.y > layer.TOOLBAR_H && mouse.y < win_h - layer.STATUS_H {
			world_mouse := layer.screen_to_world(cam, win_w, win_h, mouse)
			act_art := tool.artic_kind != .None ? tool.artic_kind : .Accent
			target := score.resolve_articulation_target(s, &layout, &fonts.music, world_mouse)
			score.draw_articulation_cursor(
				overlay,
				&layout,
				&fonts.music,
				act_art,
				target,
				world_mouse,
			)
		}
	}

	ui_layer := win.scene_layer(scene, layer.LAYER_UI)
	if !wiz_open && drag.marquee {
		draw_marquee(
			ui_layer,
			f32(drag.press_pos.x),
			f32(drag.press_pos.y),
			f32(drag.cur_pos.x),
			f32(drag.cur_pos.y),
		)
	}
	barline_picker_open :=
		!wiz_open &&
		drag.popup.active &&
		drag.popup.mode == .Barline_Picker &&
		drag.popup.anchor_in_screen
	dynamics_picker_open :=
		!wiz_open &&
		drag.popup.active &&
		drag.popup.mode == .Dynamic_Picker &&
		drag.popup.anchor_in_screen
	artic_picker_open :=
		!wiz_open &&
		drag.popup.active &&
		drag.popup.mode == .Articulation_Picker &&
		drag.popup.anchor_in_screen
	parts_picker_open :=
		!wiz_open &&
		drag.popup.active &&
		drag.popup.mode == .Parts_Picker &&
		drag.popup.anchor_in_screen
	draw_ui(
		ui_layer,
		s,
		&layout,
		fonts,
		tool,
		sel,
		is_playing,
		playhead,
		win_w,
		win_h,
		barline_picker_open,
		dynamics_picker_open,
		artic_picker_open,
		can_undo,
		can_redo,
		parts_picker_open,
	)

	pushed_popup := false
	if !wiz_open && drag.popup.active {
		popup_copy := drag.popup
		anchor_screen :=
			popup_copy.anchor_in_screen ? popup_copy.anchor_pos : layer.world_to_screen(cam, win_w, win_h, popup_copy.anchor_pos)
		win.scene_push(scene, .Screen)
		draw_layout_popup(
			win.scene_peek(scene),
			&popup_copy,
			fonts,
			anchor_screen,
			win_w,
			win_h,
		)
		pushed_popup = true
	}

	pushed_wizard := false
	if wiz_open {
		win.scene_push(scene, .Screen)
		wizard.draw_wizard(win.scene_peek(scene), wiz, fonts, win_w, win_h)
		pushed_wizard = true
	}

	pushed_inspector := false
	if inspecting {
		hovered := win.scene_hit_test(scene, cam, mouse)
		win.scene_push(scene, .Screen)
		layer.draw_layer_badge(win.scene_peek(scene), hovered, mouse, win_w, win_h)
		pushed_inspector = true
	}

	win.scene_end(scene, cam)

	if pushed_inspector {
		win.scene_pop(scene)
	}
	if pushed_wizard {
		win.scene_pop(scene)
	}
	if pushed_popup {
		win.scene_pop(scene)
	}
}
