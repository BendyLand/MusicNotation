package wizard

import "../layer"

compute_wizard_layout :: proc(win_w, win_h: f32) -> Wizard_Layout {
	l: Wizard_Layout
	card_w := min(WIZ_CARD_W, max(300.0, win_w - 24.0))
	card_h := min(WIZ_CARD_H, max(220.0, win_h - 24.0))
	cx := (win_w - card_w) * 0.5
	cy := (win_h - card_h) * 0.5
	l.card = {cx, cy, card_w, card_h}
	l.btn_open_mode = {cx + card_w - 116.0, cy + 8.0, 100.0, 28.0}

	footer_y := cy + card_h - 40.0
	l.btn_cancel = {cx + 20.0, footer_y, 88.0, 28.0}
	l.btn_back = {cx + card_w - 204.0, footer_y, 88.0, 28.0}
	l.btn_next = {cx + card_w - 108.0, footer_y, 88.0, 28.0}

	body_x := cx + 20.0
	body_y := cy + 62.0
	body_w := card_w - 40.0

	// Step 1: Document
	left_w := body_w * 0.56
	l.field_title = {body_x, body_y + 18.0, left_w, 32.0}
	l.field_subtitle = {body_x, body_y + 80.0, left_w, 32.0}
	l.field_composer = {body_x, body_y + 142.0, left_w, 32.0}
	ss_w := (left_w - 12.0) / 3.0
	for &r, preset in l.btn_staff_size {
		r = {body_x + f32(int(preset)) * (ss_w + 6.0), body_y + 214.0, ss_w, 28.0}
	}

	right_x := body_x + left_w + 20.0
	right_w := body_w - left_w - 20.0
	ps_w := (right_w - 12.0) / 3.0
	for &r, preset in l.btn_page_size {
		r = {right_x + f32(int(preset)) * (ps_w + 6.0), body_y + 18.0, ps_w, 28.0}
	}
	or_w := (right_w - 8.0) * 0.5
	l.btn_orient[0] = {right_x, body_y + 80.0, or_w, 28.0}
	l.btn_orient[1] = {right_x + or_w + 8.0, body_y + 80.0, or_w, 28.0}
	l.page_preview = {right_x, body_y + 124.0, right_w, 198.0}

	// Step 2: Instruments
	col1_w: f32 = 206.0
	for &r, preset in l.btn_ensemble {
		r = {body_x, body_y + 14.0 + f32(int(preset)) * 26.0, col1_w, 23.0}
	}
	add_w := (col1_w - 6.0) * 0.5
	for i in 0 ..< 6 {
		col := i % 2
		row := i / 2
		l.btn_add_part[i] = {
			body_x + f32(col) * (add_w + 6.0),
			body_y + 190.0 + f32(row) * 27.0,
			add_w,
			24.0,
		}
	}
	l.inst_dropdown_btn = {body_x, body_y + 293.0, col1_w - 52.0, 27.0}
	l.btn_add_inst = {body_x + col1_w - 46.0, body_y + 293.0, 46.0, 27.0}

	inst_row_h: f32 = 24.0
	popup_h := f32(WIZ_VISIBLE_INST_ROWS) * inst_row_h + 6.0
	popup_w := col1_w + 26.0
	popup_y := l.inst_dropdown_btn.y - popup_h - 2.0
	l.inst_dropdown_popup = {body_x, popup_y, popup_w, popup_h}
	for i in 0 ..< WIZ_VISIBLE_INST_ROWS {
		l.inst_dropdown_rows[i] = {
			body_x + 3.0,
			popup_y + 3.0 + f32(i) * inst_row_h,
			popup_w - 12.0,
			inst_row_h - 1.0,
		}
	}

	col2_x := body_x + col1_w + 18.0
	col2_w := body_w - col1_w - 18.0
	row_h: f32 = 26.0
	list_h := f32(WIZ_VISIBLE_PART_ROWS) * row_h + 6.0
	l.part_list = {col2_x, body_y + 14.0, col2_w, list_h}
	for i in 0 ..< WIZ_VISIBLE_PART_ROWS {
		l.part_rows[i] = {col2_x + 4.0, body_y + 17.0 + f32(i) * row_h, col2_w - 8.0, row_h - 2.0}
	}
	ctrl_y := l.part_list.y + l.part_list.h + 6.0
	ctrl_w := (col2_w - 12.0) / 3.0
	l.btn_part_up = {col2_x, ctrl_y, ctrl_w, 24.0}
	l.btn_part_down = {col2_x + ctrl_w + 6.0, ctrl_y, ctrl_w, 24.0}
	l.btn_part_remove = {col2_x + (ctrl_w + 6.0) * 2.0, ctrl_y, ctrl_w, 24.0}

	l.field_part_name = {col2_x, body_y + 200.0, col2_w, 26.0}
	clef_w := (col2_w - 20.0) / 6.0
	for i in 0 ..< 6 {
		l.btn_part_clef[i] = {col2_x + f32(i) * (clef_w + 4.0), body_y + 231.0, clef_w, 24.0}
	}
	trans_y := body_y + 275.0
	l.btn_part_trans_prev = {col2_x, trans_y, 32.0, 24.0}
	l.part_trans_box = {col2_x + 38.0, trans_y, col2_w - 76.0, 24.0}
	l.btn_part_trans_next = {col2_x + col2_w - 32.0, trans_y, 32.0, 24.0}

	sound_y := body_y + 319.0
	l.btn_part_sound_prev = {col2_x, sound_y, 32.0, 24.0}
	l.part_sound_box = {col2_x + 38.0, sound_y, col2_w - 76.0, 24.0}
	l.btn_part_sound_next = {col2_x + col2_w - 32.0, sound_y, 32.0, 24.0}

	// Step 3: Time & Key
	half_w := (body_w - 24.0) * 0.5
	tk_rx := body_x + half_w + 24.0
	ts_bw := (half_w - 12.0) / 3.0
	for i in 0 ..< 6 {
		col := i % 3
		row := i / 3
		l.btn_ts_preset[i] = {
			body_x + f32(col) * (ts_bw + 6.0),
			body_y + 18.0 + f32(row) * 34.0,
			ts_bw,
			28.0,
		}
	}
	l.btn_ts_num_dec = {body_x + 64.0, body_y + 96.0, 28.0, 26.0}
	l.ts_num_box = {body_x + 94.0, body_y + 96.0, 36.0, 26.0}
	l.btn_ts_num_inc = {body_x + 132.0, body_y + 96.0, 28.0, 26.0}
	l.btn_ts_den_dec = {body_x + 64.0, body_y + 130.0, 28.0, 26.0}
	l.ts_den_box = {body_x + 94.0, body_y + 130.0, 36.0, 26.0}
	l.btn_ts_den_inc = {body_x + 132.0, body_y + 130.0, 28.0, 26.0}
	l.ts_preview = {body_x + 174.0, body_y + 96.0, half_w - 174.0, 60.0}

	bars_y := body_y + 200.0
	l.btn_bars[0] = {body_x, bars_y, 44.0, 28.0}
	l.btn_bars[1] = {body_x + 50.0, bars_y, 40.0, 28.0}
	l.bars_box = {body_x + 96.0, bars_y, half_w - 192.0, 28.0}
	l.btn_bars[2] = {body_x + half_w - 90.0, bars_y, 40.0, 28.0}
	l.btn_bars[3] = {body_x + half_w - 44.0, bars_y, 44.0, 28.0}
	l.btn_fill_rests = {body_x, body_y + 248.0, half_w, 28.0}

	km_w := (half_w - 8.0) * 0.5
	l.btn_key_mode[0] = {tk_rx, body_y + 18.0, km_w, 28.0}
	l.btn_key_mode[1] = {tk_rx + km_w + 8.0, body_y + 18.0, km_w, 28.0}
	l.btn_key_flat = {tk_rx, body_y + 56.0, 74.0, 28.0}
	l.key_name_box = {tk_rx + 80.0, body_y + 56.0, half_w - 160.0, 28.0}
	l.btn_key_sharp = {tk_rx + half_w - 74.0, body_y + 56.0, 74.0, 28.0}
	l.ks_preview = {tk_rx, body_y + 100.0, half_w, 176.0}

	// Open File view
	file_row_h: f32 = 30.0
	file_list_h := f32(WIZ_VISIBLE_FILE_ROWS) * file_row_h + 8.0
	l.file_list = {body_x, body_y + 18.0, body_w, file_list_h}
	for i in 0 ..< WIZ_VISIBLE_FILE_ROWS {
		l.file_rows[i] = {
			body_x + 4.0,
			body_y + 22.0 + f32(i) * file_row_h,
			body_w - 8.0,
			file_row_h - 2.0,
		}
	}

	return l
}

wizard_focused_rect :: proc(wl: Wizard_Layout, focus: Wizard_Field) -> (layer.Rect, bool) {
	switch focus {
	case .Title:
		return wl.field_title, true
	case .Subtitle:
		return wl.field_subtitle, true
	case .Composer:
		return wl.field_composer, true
	case .Part_Name:
		return wl.field_part_name, true
	case .None:
		return {}, false
	}
	return {}, false
}
