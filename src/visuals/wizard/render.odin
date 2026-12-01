package wizard

import "../layer"
import "../theory"
import "core:fmt"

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

draw_wizard_button :: proc(
	l: ^layer.Layer,
	text_atlas: ^layer.Glyph_Atlas,
	label: string,
	r: layer.Rect,
	active: bool,
	primary: bool,
) {
	bg := [4]f32{0.21, 0.23, 0.27, 1.0}
	border := [4]f32{0.30, 0.33, 0.38, 1.0}
	fg := [4]f32{0.88, 0.90, 0.94, 1.0}
	if active || primary {
		bg = {0.22, 0.46, 0.82, 1.0}
		border = {0.38, 0.62, 0.96, 1.0}
		fg = {0.99, 0.99, 1.0, 1.0}
	}
	layer.draw_rect(l, r, bg)
	layer.draw_rect_outline(l, r, 1.0, border)
	layer.draw_text_centered(l, text_atlas, label, r, 12.5, fg)
}

draw_wizard_text_input :: proc(
	l: ^layer.Layer,
	text_atlas: ^layer.Glyph_Atlas,
	label: string,
	tb: ^layer.Text_Buf,
	focused: bool,
	caret: int,
	sel_anchor: int,
	r: layer.Rect,
) {
	layer.draw_text(l, text_atlas, label, r.x, r.y - 6.0, 12.0, {0.76, 0.79, 0.85, 1.0})
	bg := focused ? [4]f32{0.10, 0.11, 0.14, 1.0} : [4]f32{0.12, 0.13, 0.16, 1.0}
	border := focused ? [4]f32{0.28, 0.56, 0.95, 1.0} : [4]f32{0.28, 0.30, 0.35, 1.0}
	layer.draw_rect(l, r, bg)
	layer.draw_rect_outline(l, r, focused ? 1.5 : 1.0, border)
	val := layer.text_buf_str(tb)
	pad_x: f32 = 8.0
	em: f32 = 13.0
	max_x := r.x + r.w - pad_x
	if focused {
		a := clamp(sel_anchor, 0, tb.len)
		b := clamp(caret, 0, tb.len)
		if a != b {
			lo := min(a, b)
			hi := max(a, b)
			x0 := min(max_x, r.x + pad_x + layer.measure_text(text_atlas, string(tb.buf[:lo]), em))
			x1 := min(max_x, r.x + pad_x + layer.measure_text(text_atlas, string(tb.buf[:hi]), em))
			if x1 > x0 {
				layer.draw_rect(l, x0, r.y + 5.0, x1 - x0, r.h - 10.0, {0.22, 0.46, 0.82, 0.65})
			}
		}
	}
	baseline_y := layer.text_baseline_in_rect(text_atlas, r, em)
	layer.draw_text_clipped(
		l,
		text_atlas,
		val,
		r.x + pad_x,
		baseline_y,
		r.w - pad_x * 2.0,
		em,
		{0.95, 0.96, 0.98, 1.0},
	)
	if focused {
		cur := clamp(caret, 0, tb.len)
		prefix_w := layer.measure_text(text_atlas, string(tb.buf[:cur]), em)
		caret_x := min(max_x, r.x + pad_x + prefix_w)
		layer.draw_rect(l, caret_x, r.y + 6.0, 1.5, r.h - 12.0, {0.42, 0.70, 1.0, 0.95})
	}
}

draw_wizard :: proc(
	l: ^layer.Layer,
	wiz: ^Wizard_State,
	fonts: ^layer.Fonts,
	win_w, win_h: f32,
) {
	music_atlas := &fonts.music
	text_atlas := &fonts.text
	wl := compute_wizard_layout(win_w, win_h)
	c := wl.card
	layer.draw_rect(l, 0, 0, win_w, win_h, {0.05, 0.06, 0.08, 0.72})
	layer.draw_rect(l, c.x + 6.0, c.y + 8.0, c.w, c.h, {0.0, 0.0, 0.0, 0.45})
	layer.draw_rect(l, c, {0.16, 0.17, 0.20, 1.0})
	layer.draw_rect(l, c.x, c.y, c.w, 44.0, {0.12, 0.13, 0.16, 1.0})
	layer.draw_rect(l, c.x, c.y + 44.0, c.w, 1.0, {0.26, 0.28, 0.33, 1.0})
	layer.draw_rect(l, c.x, c.y + c.h - 52.0, c.w, 1.0, {0.26, 0.28, 0.33, 1.0})
	layer.draw_rect_outline(l, c, 1.0, {0.32, 0.35, 0.42, 1.0})
	step_titles := [Wizard_Step]string {
		.Document     = "Document Setup Wizard  -  Step 1 of 3: Document & Page",
		.Instruments  = "Document Setup Wizard  -  Step 2 of 3: Ensemble & Staves",
		.Time_And_Key = "Document Setup Wizard  -  Step 3 of 3: Time, Key & Measures",
		.Open_File    = "Open Score  -  Working Directory (.toml)",
	}
	header_by := layer.text_baseline_in_rect(text_atlas, c.y, 44.0, 13.5)
	layer.draw_text(
		l,
		text_atlas,
		step_titles[wiz.step],
		c.x + 18.0,
		header_by,
		13.5,
		{0.95, 0.96, 0.99, 1.0},
	)
	mode_label := wiz.step == .Open_File ? "New Score" : "Open File..."
	draw_wizard_button(
		l,
		text_atlas,
		mode_label,
		wl.btn_open_mode,
		wiz.step == .Open_File,
		false,
	)
	label_col := [4]f32{0.76, 0.79, 0.85, 1.0}
	switch wiz.step {
	case .Document:
		draw_wizard_text_input(
			l,
			text_atlas,
			"Title",
			&wiz.title,
			wiz.focus == .Title,
			wiz.caret,
			wiz.sel_anchor,
			wl.field_title,
		)
		draw_wizard_text_input(
			l,
			text_atlas,
			"Subtitle",
			&wiz.subtitle,
			wiz.focus == .Subtitle,
			wiz.caret,
			wiz.sel_anchor,
			wl.field_subtitle,
		)
		draw_wizard_text_input(
			l,
			text_atlas,
			"Composer",
			&wiz.composer,
			wiz.focus == .Composer,
			wiz.caret,
			wiz.sel_anchor,
			wl.field_composer,
		)
		layer.draw_text(
			l,
			text_atlas,
			"Staff Size",
			wl.btn_staff_size[.Small].x,
			wl.btn_staff_size[.Small].y - 6.0,
			12.0,
			label_col,
		)
		@(static, rodata)
		staff_labels := [Staff_Size_Preset]string {
			.Small  = "Small",
			.Medium = "Medium",
			.Large  = "Large",
		}
		for r, preset in wl.btn_staff_size {
			draw_wizard_button(
				l,
				text_atlas,
				staff_labels[preset],
				r,
				wiz.staff_size == preset,
				false,
			)
		}
		layer.draw_text(
			l,
			text_atlas,
			"Page Size",
			wl.btn_page_size[.Letter].x,
			wl.btn_page_size[.Letter].y - 6.0,
			12.0,
			label_col,
		)
		@(static, rodata)
		page_labels := [Page_Size_Preset]string {
			.Letter  = "Letter",
			.A4      = "A4",
			.Tabloid = "Tabloid",
		}
		for r, preset in wl.btn_page_size {
			draw_wizard_button(
				l,
				text_atlas,
				page_labels[preset],
				r,
				wiz.page_size == preset,
				false,
			)
		}
		layer.draw_text(
			l,
			text_atlas,
			"Orientation",
			wl.btn_orient[0].x,
			wl.btn_orient[0].y - 6.0,
			12.0,
			label_col,
		)
		draw_wizard_button(l, text_atlas, "Portrait", wl.btn_orient[0], !wiz.landscape, false)
		draw_wizard_button(l, text_atlas, "Landscape", wl.btn_orient[1], wiz.landscape, false)
		pr := wl.page_preview
		layer.draw_rect(l, pr, {0.12, 0.13, 0.16, 1.0})
		layer.draw_rect_outline(l, pr, 1.0, {0.26, 0.28, 0.33, 1.0})
		sheet_w: f32 = wiz.landscape ? 132.0 : 96.0
		sheet_h: f32 = wiz.landscape ? 96.0 : 128.0
		sx := pr.x + (pr.w - sheet_w) * 0.5
		sy := pr.y + (pr.h - sheet_h) * 0.5
		layer.draw_rect(l, sx + 3.0, sy + 4.0, sheet_w, sheet_h, {0.0, 0.0, 0.0, 0.35})
		layer.draw_rect(l, sx, sy, sheet_w, sheet_h, {0.97, 0.96, 0.93, 1.0})
		for line_i in 0 ..< 3 {
			ly := sy + 24.0 + f32(line_i) * 22.0
			if ly + 6.0 < sy + sheet_h - 10.0 {
				layer.draw_rect(l, sx + 12.0, ly, sheet_w - 24.0, 1.0, {0.35, 0.35, 0.38, 1.0})
				layer.draw_rect(l, sx + 12.0, ly + 3.0, sheet_w - 24.0, 1.0, {0.35, 0.35, 0.38, 1.0})
			}
		}
	case .Instruments:
		layer.draw_text(
			l,
			text_atlas,
			"Ensemble Presets",
			wl.btn_ensemble[.Solo].x,
			wl.btn_ensemble[.Solo].y - 5.0,
			12.0,
			label_col,
		)
		@(static, rodata)
		ens_labels := [Ensemble_Preset]string {
			.Solo             = "Solo Staff",
			.Grand_Staff      = "Piano (Grand Staff)",
			.Choir_SATB       = "Choir (SATB)",
			.String_Quartet   = "String Quartet",
			.Woodwind_Quintet = "Woodwind Quintet",
			.Brass_Quintet    = "Brass Quintet",
		}
		for r, preset in wl.btn_ensemble {
			draw_wizard_button(l, text_atlas, ens_labels[preset], r, false, false)
		}
		layer.draw_text(
			l,
			text_atlas,
			"Add Voice",
			wl.btn_add_part[0].x,
			wl.btn_add_part[0].y - 5.0,
			12.0,
			label_col,
		)
		@(static, rodata)
		add_labels := [6]string{
			"+ Treble",
			"+ Bass",
			"+ Alto",
			"+ Tenor",
			"+ Tr. 8vb",
			"+ Grand",
		}
		for i in 0 ..< 6 {
			draw_wizard_button(l, text_atlas, add_labels[i], wl.btn_add_part[i], false, false)
		}

		// Preset Instrument dropdown + Add button
		layer.draw_text(
			l,
			text_atlas,
			"Add Preset Instrument",
			wl.inst_dropdown_btn.x,
			wl.inst_dropdown_btn.y - 5.0,
			12.0,
			label_col,
		)
		inst_idx := clamp(wiz.selected_inst_preset, 0, len(Instrument_Preset) - 1)
		inst_spec := WIZ_INSTRUMENT_PRESETS[Instrument_Preset(inst_idx)]
		dd_r := wl.inst_dropdown_btn
		dd_bg := wiz.inst_dropdown_open ? [4]f32{0.10, 0.11, 0.14, 1.0} : [4]f32{0.12, 0.13, 0.16, 1.0}
		dd_border :=
			wiz.inst_dropdown_open ? [4]f32{0.38, 0.62, 0.96, 1.0} : [4]f32{0.30, 0.33, 0.38, 1.0}
		layer.draw_rect(l, dd_r, dd_bg)
		layer.draw_rect_outline(l, dd_r, wiz.inst_dropdown_open ? 1.5 : 1.0, dd_border)
		dd_by := layer.text_baseline_in_rect(text_atlas, dd_r, 12.0)
		layer.draw_text_clipped(
			l,
			text_atlas,
			inst_spec.name,
			dd_r.x + 8.0,
			dd_by,
			dd_r.w - 24.0,
			12.0,
			{0.96, 0.97, 0.99, 1.0},
		)
		arrow_glyph := wiz.inst_dropdown_open ? "^" : "v"
		layer.draw_text(
			l,
			text_atlas,
			arrow_glyph,
			dd_r.x + dd_r.w - 14.0,
			dd_by,
			11.5,
			{0.72, 0.78, 0.88, 1.0},
		)
		draw_wizard_button(l, text_atlas, "+ Add", wl.btn_add_inst, false, true)

		info_buf: [96]u8
		spec_clef := inst_spec.is_grand ? "Grand" : theory.clef_to_string(inst_spec.clef)
		spec_tr := theory.transposition_tag(theory.transposition_from_preset(inst_spec.transpose))
		info_str: string
		if len(spec_tr) > 0 {
			info_str = fmt.bprintf(
				info_buf[:],
				"Sound: %s  |  %s, %s",
				theory.sound_tag(inst_spec.sound),
				spec_clef,
				spec_tr,
			)
		}
		else {
			info_str = fmt.bprintf(
				info_buf[:],
				"Sound: %s  |  %s",
				theory.sound_tag(inst_spec.sound),
				spec_clef,
			)
		}
		layer.draw_text_clipped(
			l,
			text_atlas,
			info_str,
			dd_r.x,
			dd_r.y + dd_r.h + 14.0,
			wl.btn_add_inst.x + wl.btn_add_inst.w - dd_r.x,
			11.0,
			{0.64, 0.68, 0.75, 1.0},
		)

		hdr_buf: [64]u8
		hdr_str := fmt.bprintf(hdr_buf[:], "Score Order (%d/%d)", len(wiz.parts), WIZ_MAX_PARTS)
		layer.draw_text(
			l,
			text_atlas,
			hdr_str,
			wl.part_list.x,
			wl.part_list.y - 5.0,
			12.0,
			label_col,
		)
		layer.draw_rect(l, wl.part_list, {0.12, 0.13, 0.16, 1.0})
		layer.draw_rect_outline(l, wl.part_list, 1.0, {0.26, 0.28, 0.33, 1.0})
		for vis_i in 0 ..< WIZ_VISIBLE_PART_ROWS {
			p_idx := wiz.part_scroll + vis_i
			if p_idx >= len(wiz.parts) {
				break
			}
			rr := wl.part_rows[vis_i]
			is_sel := p_idx == wiz.selected_part
			if is_sel {
				layer.draw_rect(l, rr, {0.22, 0.46, 0.82, 1.0})
			}
			wp := &wiz.parts[p_idx]
			row_buf: [128]u8
			clef_tag := wp.is_grand ? "Grand" : theory.clef_to_string(wp.clef)
			tr_tag := theory.transposition_tag(theory.transposition_from_preset(wp.transpose))
			snd_tag := theory.sound_tag(wp.sound)
			row_str: string
			if len(tr_tag) > 0 {
				row_str = fmt.bprintf(
					row_buf[:],
					"%d. %s  [%s, %s, %s]",
					p_idx + 1,
					layer.text_buf_str(&wp.name),
					clef_tag,
					tr_tag,
					snd_tag,
				)
			}
			else {
				row_str = fmt.bprintf(
					row_buf[:],
					"%d. %s  [%s, %s]",
					p_idx + 1,
					layer.text_buf_str(&wp.name),
					clef_tag,
					snd_tag,
				)
			}
			rby := layer.text_baseline_in_rect(text_atlas, rr, 12.0)
			layer.draw_text_clipped(
				l,
				text_atlas,
				row_str,
				rr.x + 8.0,
				rby,
				rr.w - 16.0,
				12.0,
				is_sel ? {0.99, 0.99, 1.0, 1.0} : {0.86, 0.88, 0.92, 1.0},
			)
		}
		draw_wizard_button(l, text_atlas, "Move Up", wl.btn_part_up, false, false)
		draw_wizard_button(l, text_atlas, "Move Down", wl.btn_part_down, false, false)
		draw_wizard_button(l, text_atlas, "Remove", wl.btn_part_remove, false, false)
		if wiz.selected_part >= 0 && wiz.selected_part < len(wiz.parts) {
			sel_part := &wiz.parts[wiz.selected_part]
			draw_wizard_text_input(
				l,
				text_atlas,
				"Selected Part Name",
				&sel_part.name,
				wiz.focus == .Part_Name,
				wiz.caret,
				wiz.sel_anchor,
				wl.field_part_name,
			)
			@(static, rodata)
			clef_labels := [6]string{"Treble", "Tr.8vb", "Bass", "Alto", "Tenor", "Grand"}
			for i in 0 ..< 6 {
				is_act :=
					(i == 5) ? sel_part.is_grand : (!sel_part.is_grand && sel_part.clef == theory.Clef(i))
				draw_wizard_button(
					l,
					text_atlas,
					clef_labels[i],
					wl.btn_part_clef[i],
					is_act,
					false,
				)
			}
			layer.draw_text(
				l,
				text_atlas,
				"Transposition",
				wl.btn_part_trans_prev.x,
				wl.btn_part_trans_prev.y - 5.0,
				12.0,
				label_col,
			)
			draw_wizard_button(l, text_atlas, "-", wl.btn_part_trans_prev, false, false)
			layer.draw_rect(l, wl.part_trans_box, {0.12, 0.13, 0.16, 1.0})
			layer.draw_rect_outline(l, wl.part_trans_box, 1.0, {0.28, 0.30, 0.35, 1.0})
			layer.draw_text_centered(
				l,
				text_atlas,
				theory.transposition_label(sel_part.transpose),
				wl.part_trans_box,
				12.0,
				{0.96, 0.97, 0.99, 1.0},
			)
			draw_wizard_button(l, text_atlas, "+", wl.btn_part_trans_next, false, false)

			layer.draw_text(
				l,
				text_atlas,
				"Playback Sound",
				wl.btn_part_sound_prev.x,
				wl.btn_part_sound_prev.y - 5.0,
				12.0,
				label_col,
			)
			draw_wizard_button(l, text_atlas, "-", wl.btn_part_sound_prev, false, false)
			layer.draw_rect(l, wl.part_sound_box, {0.12, 0.13, 0.16, 1.0})
			layer.draw_rect_outline(l, wl.part_sound_box, 1.0, {0.28, 0.30, 0.35, 1.0})
			layer.draw_text_centered(
				l,
				text_atlas,
				theory.sound_label(sel_part.sound),
				wl.part_sound_box,
				12.0,
				{0.96, 0.97, 0.99, 1.0},
			)
			draw_wizard_button(l, text_atlas, "+", wl.btn_part_sound_next, false, false)
		}

		// Render floating preset-instrument dropdown menu on top when open
		if wiz.inst_dropdown_open {
			pop := wl.inst_dropdown_popup
			layer.draw_rect(l, pop.x + 4.0, pop.y + 5.0, pop.w, pop.h, {0.0, 0.0, 0.0, 0.55})
			layer.draw_rect(l, pop, {0.11, 0.12, 0.15, 1.0})
			layer.draw_rect_outline(l, pop, 1.5, {0.38, 0.62, 0.96, 1.0})

			total_insts := len(Instrument_Preset)
			for vis_i in 0 ..< WIZ_VISIBLE_INST_ROWS {
				idx := wiz.inst_dropdown_scroll + vis_i
				if idx >= total_insts {
					break
				}
				rr := wl.inst_dropdown_rows[vis_i]
				is_cur := idx == wiz.selected_inst_preset
				if is_cur {
					layer.draw_rect(l, rr, {0.22, 0.46, 0.82, 1.0})
				}
				entry := WIZ_INSTRUMENT_PRESETS[Instrument_Preset(idx)]
				rby := layer.text_baseline_in_rect(text_atlas, rr, 11.8)
				layer.draw_text_clipped(
					l,
					text_atlas,
					entry.name,
					rr.x + 6.0,
					rby,
					rr.w - 64.0,
					11.8,
					is_cur ? {0.99, 0.99, 1.0, 1.0} : {0.88, 0.90, 0.94, 1.0},
				)
				badge := theory.sound_tag(entry.sound)
				badge_w := layer.measure_text(text_atlas, badge, 10.5)
				layer.draw_text(
					l,
					text_atlas,
					badge,
					rr.x + rr.w - badge_w - 6.0,
					rby,
					10.5,
					is_cur ? {0.86, 0.93, 1.0, 1.0} : {0.58, 0.64, 0.74, 1.0},
				)
			}

			if total_insts > WIZ_VISIBLE_INST_ROWS {
				track_x := pop.x + pop.w - 6.0
				track_y := pop.y + 4.0
				track_h := pop.h - 8.0
				layer.draw_rect(l, track_x, track_y, 3.0, track_h, {0.18, 0.20, 0.24, 1.0})
				thumb_h := max(16.0, track_h * (f32(WIZ_VISIBLE_INST_ROWS) / f32(total_insts)))
				max_scr := max(1, total_insts - WIZ_VISIBLE_INST_ROWS)
				thumb_y :=
					track_y + (track_h - thumb_h) * (f32(wiz.inst_dropdown_scroll) / f32(max_scr))
				layer.draw_rect(l, track_x, thumb_y, 3.0, thumb_h, {0.42, 0.66, 0.96, 1.0})
			}
		}
	case .Time_And_Key:
		layer.draw_text(
			l,
			text_atlas,
			"Time Signature",
			wl.btn_ts_preset[0].x,
			wl.btn_ts_preset[0].y - 6.0,
			12.0,
			label_col,
		)
		@(static, rodata)
		ts_labels := [6]string{"4/4", "3/4", "2/4", "6/8", "2/2", "12/8"}
		for ts, i in WIZ_TS_PRESETS {
			draw_wizard_button(
				l,
				text_atlas,
				ts_labels[i],
				wl.btn_ts_preset[i],
				wiz.time_sig == ts,
				false,
			)
		}
		num_by := layer.text_baseline_in_rect(text_atlas, wl.btn_ts_num_dec, 12.0)
		layer.draw_text(l, text_atlas, "Beats:", wl.btn_ts_preset[0].x, num_by, 12.0, label_col)
		draw_wizard_button(l, text_atlas, "-", wl.btn_ts_num_dec, false, false)
		num_buf: [16]u8
		layer.draw_text_centered(
			l,
			text_atlas,
			fmt.bprintf(num_buf[:], "%d", wiz.time_sig.num),
			wl.ts_num_box,
			13.0,
			{0.96, 0.97, 0.99, 1.0},
		)
		draw_wizard_button(l, text_atlas, "+", wl.btn_ts_num_inc, false, false)
		den_by := layer.text_baseline_in_rect(text_atlas, wl.btn_ts_den_dec, 12.0)
		layer.draw_text(l, text_atlas, "Unit:", wl.btn_ts_preset[0].x, den_by, 12.0, label_col)
		draw_wizard_button(l, text_atlas, "-", wl.btn_ts_den_dec, false, false)
		den_buf: [16]u8
		layer.draw_text_centered(
			l,
			text_atlas,
			fmt.bprintf(den_buf[:], "%d", wiz.time_sig.den),
			wl.ts_den_box,
			13.0,
			{0.96, 0.97, 0.99, 1.0},
		)
		draw_wizard_button(l, text_atlas, "+", wl.btn_ts_den_inc, false, false)
		tp := wl.ts_preview
		layer.draw_rect(l, tp, {0.97, 0.96, 0.93, 1.0})
		layer.draw_rect_outline(l, tp, 1.0, {0.30, 0.32, 0.36, 1.0})
		p_space: f32 = 8.5
		p_top_y := tp.y + (tp.h - 4.0 * p_space) * 0.5
		for si in 0 ..< 5 {
			layer.draw_rect(
				l,
				tp.x + 8.0,
				p_top_y + f32(si) * p_space,
				tp.w - 16.0,
				1.0,
				{0.20, 0.20, 0.22, 1.0},
			)
		}
		layer.draw_time_sig(
			l,
			music_atlas,
			wiz.time_sig,
			tp.x + tp.w * 0.5 - 8.0,
			p_top_y + 0.5,
			p_space,
			p_space * 4.0,
			{0.08, 0.08, 0.08, 1.0},
		)
		layer.draw_text(
			l,
			text_atlas,
			"Initial Measures",
			wl.btn_bars[0].x,
			wl.btn_bars[0].y - 6.0,
			12.0,
			label_col,
		)
		bar_labels := [4]string{"-4", "-1", "+1", "+4"}
		for i in 0 ..< 4 {
			draw_wizard_button(l, text_atlas, bar_labels[i], wl.btn_bars[i], false, false)
		}
		layer.draw_rect(l, wl.bars_box, {0.12, 0.13, 0.16, 1.0})
		layer.draw_rect_outline(l, wl.bars_box, 1.0, {0.28, 0.30, 0.35, 1.0})
		mc_buf: [16]u8
		layer.draw_text_centered(
			l,
			text_atlas,
			fmt.bprintf(mc_buf[:], "%d", wiz.measure_count),
			wl.bars_box,
			13.5,
			{0.96, 0.97, 0.99, 1.0},
		)
		fill_label :=
			wiz.fill_rests ? "[x] Fill Measures with Rests" : "[ ] Fill Measures with Rests"
		draw_wizard_button(l, text_atlas, fill_label, wl.btn_fill_rests, wiz.fill_rests, false)
		// Right column: Key Signature
		layer.draw_text(
			l,
			text_atlas,
			"Key Signature",
			wl.btn_key_mode[0].x,
			wl.btn_key_mode[0].y - 6.0,
			12.0,
			label_col,
		)
		draw_wizard_button(l, text_atlas, "Major", wl.btn_key_mode[0], !wiz.is_minor, false)
		draw_wizard_button(l, text_atlas, "Minor", wl.btn_key_mode[1], wiz.is_minor, false)
		draw_wizard_button(l, text_atlas, "Flat (-)", wl.btn_key_flat, false, false)
		layer.draw_rect(l, wl.key_name_box, {0.12, 0.13, 0.16, 1.0})
		layer.draw_rect_outline(l, wl.key_name_box, 1.0, {0.28, 0.30, 0.35, 1.0})
		layer.draw_text_centered(
			l,
			text_atlas,
			theory.key_sig_name(wiz.fifths, wiz.is_minor),
			wl.key_name_box,
			12.5,
			{0.96, 0.97, 0.99, 1.0},
		)
		draw_wizard_button(l, text_atlas, "Sharp (+)", wl.btn_key_sharp, false, false)
		kp := wl.ks_preview
		layer.draw_rect(l, kp, {0.97, 0.96, 0.93, 1.0})
		layer.draw_rect_outline(l, kp, 1.0, {0.30, 0.32, 0.36, 1.0})
		preview_clef := theory.Clef.Treble
		if len(wiz.parts) > 0 && !wiz.parts[0].is_grand {
			preview_clef = wiz.parts[0].clef
		}
		k_space: f32 = 9.5
		k_em := k_space * 4.0
		k_staff_y := kp.y + (kp.h - 4.0 * k_space) * 0.5
		k_ink := [4]f32{0.08, 0.08, 0.08, 1.0}
		for si in 0 ..< 5 {
			layer.draw_rect(l, kp.x + 16.0, k_staff_y + f32(si) * k_space, kp.w - 32.0, 1.2, k_ink)
		}
		k_cur_x := kp.x + 24.0
		layer.draw_clef(l, music_atlas, preview_clef, k_cur_x, k_staff_y + 0.6, k_space, k_em, k_ink)
		k_cur_x +=
			layer.glyph_advance(music_atlas, theory.clef_glyph(preview_clef), k_em) +
			k_space * 0.9
		if wiz.fifths != 0 {
			layer.draw_key_sig(
				l,
				music_atlas,
				preview_clef,
				wiz.fifths,
				k_cur_x,
				k_staff_y + 0.6,
				k_space,
				k_em,
				k_ink,
			)
		}
	case .Open_File:
		fhdr_buf: [64]u8
		fhdr_str := fmt.bprintf(
			fhdr_buf[:],
			"Found %d .toml %s",
			len(wiz.open_files),
			len(wiz.open_files) == 1 ? "file" : "files",
		)
		layer.draw_text(
			l,
			text_atlas,
			fhdr_str,
			wl.file_list.x,
			wl.file_list.y - 6.0,
			12.0,
			label_col,
		)
		layer.draw_rect(l, wl.file_list, {0.12, 0.13, 0.16, 1.0})
		layer.draw_rect_outline(l, wl.file_list, 1.0, {0.26, 0.28, 0.33, 1.0})
		if len(wiz.open_files) == 0 {
			layer.draw_text_centered(
				l,
				text_atlas,
				"No .toml files found in the working directory.",
				wl.file_list,
				12.5,
				{0.58, 0.61, 0.68, 1.0},
			)
		}
		else {
			for vis_i in 0 ..< WIZ_VISIBLE_FILE_ROWS {
				f_idx := wiz.file_scroll + vis_i
				if f_idx >= len(wiz.open_files) {
					break
				}
				rr := wl.file_rows[vis_i]
				is_sel := f_idx == wiz.selected_file
				if is_sel {
					layer.draw_rect(l, rr, {0.22, 0.46, 0.82, 1.0})
				}
				rby := layer.text_baseline_in_rect(text_atlas, rr, 12.5)
				layer.draw_text_clipped(
					l,
					text_atlas,
					wiz.open_files[f_idx],
					rr.x + 10.0,
					rby,
					rr.w - 20.0,
					12.5,
					is_sel ? {0.99, 0.99, 1.0, 1.0} : {0.86, 0.88, 0.92, 1.0},
				)
			}
		}
	}
	if wiz.can_cancel {
		draw_wizard_button(l, text_atlas, "Cancel", wl.btn_cancel, false, false)
	}
	if wiz.step == .Instruments || wiz.step == .Time_And_Key {
		draw_wizard_button(l, text_atlas, "Back", wl.btn_back, false, false)
	}
	next_label := "Next"
	next_primary := true
	if wiz.step == .Time_And_Key {
		next_label = "Finish"
	}
	else if wiz.step == .Open_File {
		next_label = "Open"
		next_primary = len(wiz.open_files) > 0
	}
	draw_wizard_button(l, text_atlas, next_label, wl.btn_next, false, next_primary)
}

