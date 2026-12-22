package visuals

import "core:fmt"
import "layer"
import "theory"

@(private = "file")
draw_popup_input_box :: proc(
	l: ^layer.Layer,
	text_atlas: ^layer.Glyph_Atlas,
	ir: layer.Rect,
	val_str: string,
	caret, sel_anchor: int,
	focused: bool,
) {
	layer.draw_rect(l, ir, {0.09, 0.10, 0.13, 1.0})
	border := focused ? [4]f32{0.28, 0.56, 0.95, 1.0} : [4]f32{0.27, 0.30, 0.36, 1.0}
	layer.draw_rect_outline(l, ir, focused ? 1.4 : 1.0, border)

	max_x := ir.x + ir.w - POPUP_PAD_X
	if focused {
		if lo, hi, has_sel := sel_range_bounds(sel_anchor, caret, len(val_str)); has_sel {
			x0 := min(
				max_x,
				ir.x + POPUP_PAD_X + layer.measure_text(text_atlas, val_str[:lo], POPUP_INPUT_EM),
			)
			x1 := min(
				max_x,
				ir.x + POPUP_PAD_X + layer.measure_text(text_atlas, val_str[:hi], POPUP_INPUT_EM),
			)
			if x1 > x0 {
				layer.draw_rect(l, x0, ir.y + 4.0, x1 - x0, ir.h - 8.0, {0.22, 0.46, 0.82, 0.65})
			}
		}
	}
	baseline_y := layer.text_baseline_in_rect(text_atlas, ir, POPUP_INPUT_EM)
	layer.draw_text_clipped(
		l,
		text_atlas,
		val_str,
		ir.x + POPUP_PAD_X,
		baseline_y,
		ir.w - POPUP_PAD_X * 2.0,
		POPUP_INPUT_EM,
		focused ? [4]f32{0.96, 0.97, 0.99, 1.0} : [4]f32{0.80, 0.84, 0.90, 1.0},
	)
	if focused {
		cur := clamp(caret, 0, len(val_str))
		prefix_w := layer.measure_text(text_atlas, val_str[:cur], POPUP_INPUT_EM)
		caret_x := min(max_x, ir.x + POPUP_PAD_X + prefix_w)
		layer.draw_rect(l, caret_x, ir.y + 5.0, 1.5, ir.h - 10.0, {0.42, 0.72, 1.0, 0.95})
	}
}

@(private = "file")
draw_popup_btn :: proc(
	l: ^layer.Layer,
	text_atlas: ^layer.Glyph_Atlas,
	label: string,
	r: layer.Rect,
	primary: bool,
) {
	bg := primary ? [4]f32{0.22, 0.46, 0.82, 1.0} : [4]f32{0.21, 0.23, 0.27, 1.0}
	border := primary ? [4]f32{0.38, 0.62, 0.96, 1.0} : [4]f32{0.30, 0.33, 0.38, 1.0}
	fg := primary ? [4]f32{0.99, 0.99, 1.0, 1.0} : [4]f32{0.88, 0.90, 0.94, 1.0}
	layer.draw_rect(l, r, bg)
	layer.draw_rect_outline(l, r, 1.0, border)
	layer.draw_text_centered(l, text_atlas, label, r, 11.5, fg)
}

@(private = "file")
draw_style_picker_grid :: proc(
	l: ^layer.Layer,
	popup: ^Layout_Popup,
	rects: ^Popup_Rects,
) {
	for i in 0 ..< len(theory.Barline_Style) {
		style := theory.Barline_Style(i)
		sr := rects.style_btns[i]
		selected := popup.cur_style == style
		hovered := popup.hovered_style == i
		bg :=
			selected ? [4]f32{0.22, 0.46, 0.82, 1.0} : (hovered ? [4]f32{0.26, 0.30, 0.36, 1.0} : [4]f32{0.19, 0.21, 0.25, 1.0})
		border :=
			hovered ? [4]f32{0.96, 0.74, 0.24, 1.0} : (selected ? [4]f32{0.44, 0.70, 1.0, 1.0} : [4]f32{0.29, 0.32, 0.37, 1.0})
		staff_col :=
			selected ? [4]f32{0.84, 0.92, 1.0, 0.28} : [4]f32{0.64, 0.68, 0.74, 0.22}
		fg :=
			(selected || hovered) ? [4]f32{0.99, 0.99, 1.0, 1.0} : [4]f32{0.86, 0.89, 0.94, 1.0}
		layer.draw_rect(l, sr, bg)
		layer.draw_rect_outline(l, sr, hovered ? 1.4 : 1.0, border)
		staff_top := sr.y + 6.0
		staff_h := max(8.0, sr.h - 12.0)
		for line_i in 0 ..< 5 {
			ly := staff_top + (f32(line_i) / 4.0) * staff_h
			layer.draw_rect(l, sr.x + 5.0, ly, sr.w - 10.0, 1.0, staff_col)
		}
		layer.draw_barline_icon(l, style, sr.x + sr.w * 0.5, staff_top, staff_h, fg)
	}
}

@(private = "file")
draw_part_drag_grip :: proc(l: ^layer.Layer, rr: layer.Rect, col: [4]f32) {
	gx0 := rr.x + 5.5
	gx1 := rr.x + 8.8
	gy_mid := rr.y + rr.h * 0.5
	for row_i in -1 ..= 1 {
		gy := gy_mid + f32(row_i) * 4.2 - 0.8
		layer.draw_rect(l, gx0, gy, 1.6, 1.6, col)
		layer.draw_rect(l, gx1, gy, 1.6, 1.6, col)
	}
}

@(private = "file")
draw_part_row_pill :: proc(
	l: ^layer.Layer,
	text_atlas: ^layer.Glyph_Atlas,
	popup: ^Layout_Popup,
	rr: layer.Rect,
	orig_p_idx: int,
	display_num: int,
	row_sel: bool,
	row_hov: bool,
	elevated: bool,
) {
	if elevated {
		layer.draw_rect(l, rr.x + 2.0, rr.y + 3.0, rr.w, rr.h, {0.0, 0.0, 0.0, 0.45})
	}
	row_bg :=
		elevated ? [4]f32{0.25, 0.48, 0.84, 0.98} : (row_sel ? [4]f32{0.22, 0.46, 0.82, 1.0} : (row_hov ? [4]f32{0.26, 0.30, 0.36, 1.0} : [4]f32{0.19, 0.21, 0.25, 1.0}))
	row_bord :=
		(elevated || row_hov) ? [4]f32{0.96, 0.74, 0.24, 1.0} : (row_sel ? [4]f32{0.44, 0.70, 1.0, 1.0} : [4]f32{0.29, 0.32, 0.37, 1.0})
	layer.draw_rect(l, rr, row_bg)
	layer.draw_rect_outline(l, rr, (elevated || row_hov) ? 1.4 : 1.0, row_bord)

	grip_col :=
		(elevated || row_sel || row_hov) ? [4]f32{0.92, 0.96, 1.0, 0.80} : [4]f32{0.54, 0.59, 0.68, 0.72}
	draw_part_drag_grip(l, rr, grip_col)

	p_name := string(popup.part_names[orig_p_idx][:popup.part_name_lens[orig_p_idx]])
	p_tag := string(popup.part_tags[orig_p_idx][:popup.part_tag_lens[orig_p_idx]])
	tag_w: f32 = len(p_tag) > 0 ? (layer.measure_text(text_atlas, p_tag, 10.0) + 12.0) : 0.0
	lbl_buf: [56]u8
	lbl_str := fmt.bprintf(lbl_buf[:], "%d. %s", display_num, p_name)
	layer.draw_text_clipped(
		l,
		text_atlas,
		lbl_str,
		rr.x + 14.5,
		layer.text_baseline_in_rect(text_atlas, rr, 11.2),
		max(20.0, rr.w - 22.5 - tag_w),
		11.2,
		(elevated || row_sel || row_hov) ? [4]f32{0.99, 0.99, 1.0, 1.0} : [4]f32{0.88, 0.91, 0.96, 1.0},
	)
	if len(p_tag) > 0 {
		tw := layer.measure_text(text_atlas, p_tag, 10.0)
		layer.draw_text(
			l,
			text_atlas,
			p_tag,
			rr.x + rr.w - tw - 7.0,
			layer.text_baseline_in_rect(text_atlas, rr, 10.0),
			10.0,
			(elevated || row_sel) ? [4]f32{0.88, 0.94, 1.0, 0.96} : [4]f32{0.62, 0.67, 0.74, 1.0},
		)
	}
}

@(private = "file")
draw_parts_picker :: proc(
	l: ^layer.Layer,
	text_atlas: ^layer.Glyph_Atlas,
	popup: ^Layout_Popup,
	rects: ^Popup_Rects,
) {
	c := rects.card
	sub_str: string
	sub_buf: [64]u8
	if popup.part_count <= 1 {
		sub_str = "1 Part in Score (Add a part to enable part views)"
	}
	else if popup.active_part_view >= 0 && popup.active_part_view < popup.part_count {
		sub_str = "Isolated Part View (Independent Layout & PDF)"
	}
	else {
		sub_str = fmt.bprintf(sub_buf[:], "Full Score View (%d Parts)", popup.part_count)
	}
	layer.draw_text(
		l,
		text_atlas,
		sub_str,
		c.x + 10.0,
		c.y + 38.0,
		10.5,
		{0.68, 0.74, 0.82, 1.0},
	)

	if popup.part_count > 1 {
		fr := rects.part_full_btn
		full_sel := popup.active_part_view < 0
		full_hov := popup.hovered_part_row == -1
		full_bg :=
			full_sel ? [4]f32{0.22, 0.46, 0.82, 1.0} : (full_hov ? [4]f32{0.26, 0.30, 0.36, 1.0} : [4]f32{0.19, 0.21, 0.25, 1.0})
		full_bord :=
			full_hov ? [4]f32{0.96, 0.74, 0.24, 1.0} : (full_sel ? [4]f32{0.44, 0.70, 1.0, 1.0} : [4]f32{0.29, 0.32, 0.37, 1.0})
		layer.draw_rect(l, fr, full_bg)
		layer.draw_rect_outline(l, fr, full_hov ? 1.4 : 1.0, full_bord)
		full_by := layer.text_baseline_in_rect(text_atlas, fr, 11.5)
		layer.draw_text(
			l,
			text_atlas,
			"Full Score",
			fr.x + 8.0,
			full_by,
			11.5,
			(full_sel || full_hov) ? [4]f32{0.99, 0.99, 1.0, 1.0} : [4]f32{0.90, 0.92, 0.96, 1.0},
		)
		cnt_buf: [24]u8
		cnt_str := fmt.bprintf(cnt_buf[:], "All %d Parts", popup.part_count)
		cnt_w := layer.measure_text(text_atlas, cnt_str, 10.0)
		layer.draw_text(
			l,
			text_atlas,
			cnt_str,
			fr.x + fr.w - cnt_w - 8.0,
			layer.text_baseline_in_rect(text_atlas, fr, 10.0),
			10.0,
			full_sel ? [4]f32{0.86, 0.93, 1.0, 0.95} : [4]f32{0.62, 0.67, 0.74, 1.0},
		)

		vis_rows := min(popup.part_count, PARTS_VISIBLE_ROWS)
		is_dragging :=
			popup.drag_part_pressed &&
			popup.drag_part_moved &&
			popup.drag_part_src >= 0 &&
			popup.drag_part_src < popup.part_count &&
			popup.drag_part_dst >= 0 &&
			popup.drag_part_dst < popup.part_count

		for slot in 0 ..< vis_rows {
			order_pos := popup.part_scroll + slot
			if order_pos >= popup.part_count {
				break
			}
			rr := rects.part_row_btns[slot]
			xr := rects.part_rem_btns[slot]

			if is_dragging && order_pos == popup.drag_part_dst {
				layer.draw_rect(l, rr, {0.11, 0.14, 0.20, 1.0})
				layer.draw_rect_outline(l, rr, 1.3, {0.38, 0.68, 1.0, 0.92})
				layer.draw_rect(l, xr, {0.16, 0.17, 0.20, 0.65})
				layer.draw_rect_outline(l, xr, 1.0, {0.24, 0.27, 0.32, 0.65})
				continue
			}

			orig_p :=
				is_dragging ? preview_part_at_order(order_pos, popup.drag_part_src, popup.drag_part_dst) : order_pos
			row_sel := popup.active_part_view == orig_p
			row_hov := !is_dragging && (popup.hovered_part_row == order_pos || (popup.drag_part_pressed && popup.drag_part_src == order_pos))
			draw_part_row_pill(
				l,
				text_atlas,
				popup,
				rr,
				orig_p,
				order_pos + 1,
				row_sel,
				row_hov,
				false,
			)

			rem_hov := !is_dragging && popup.hovered_remove_idx == order_pos
			rem_bg := rem_hov ? [4]f32{0.74, 0.22, 0.22, 1.0} : [4]f32{0.20, 0.21, 0.25, 1.0}
			rem_bord := rem_hov ? [4]f32{0.96, 0.44, 0.42, 1.0} : [4]f32{0.29, 0.32, 0.37, 1.0}
			rem_fg := rem_hov ? [4]f32{1.0, 0.98, 0.98, 1.0} : [4]f32{0.74, 0.77, 0.82, 1.0}
			layer.draw_rect(l, xr, rem_bg)
			layer.draw_rect_outline(l, xr, 1.0, rem_bord)
			xcx := xr.x + xr.w * 0.5
			xcy := xr.y + xr.h * 0.5
			layer.draw_line(l, xcx - 3.5, xcy - 3.5, xcx + 3.5, xcy + 3.5, 1.5, rem_fg)
			layer.draw_line(l, xcx - 3.5, xcy + 3.5, xcx + 3.5, xcy - 3.5, 1.5, rem_fg)
		}

		if is_dragging {
			list_y0 := rects.part_row_btns[0].y
			list_bot := list_y0 + f32(vis_rows) * 29.0 - 3.0
			float_y := clamp(popup.drag_cur_y - popup.drag_grab_dy, list_y0 - 6.0, list_bot - 20.0)
			float_r := layer.Rect {
				x = rects.part_row_btns[0].x + 2.0,
				y = float_y,
				w = rects.part_row_btns[0].w,
				h = rects.part_row_btns[0].h,
			}
			draw_part_row_pill(
				l,
				text_atlas,
				popup,
				float_r,
				popup.drag_part_src,
				popup.drag_part_dst + 1,
				popup.active_part_view == popup.drag_part_src,
				true,
				true,
			)
		}

		if popup.part_count > PARTS_VISIBLE_ROWS {
			tr := rects.part_scroll_track
			layer.draw_rect(l, tr, {0.10, 0.11, 0.14, 1.0})
			thumb_h := max(14.0, tr.h * (f32(PARTS_VISIBLE_ROWS) / f32(popup.part_count)))
			max_sc := max(1, popup.part_count - PARTS_VISIBLE_ROWS)
			thumb_t := clamp(f32(popup.part_scroll) / f32(max_sc), 0.0, 1.0)
			layer.draw_rect(
				l,
				tr.x,
				tr.y + thumb_t * (tr.h - thumb_h),
				tr.w,
				thumb_h,
				{0.36, 0.58, 0.90, 0.85},
			)
		}
	}
	else {
		rr := rects.part_row_btns[0]
		layer.draw_rect(l, rr, {0.18, 0.22, 0.28, 1.0})
		layer.draw_rect_outline(l, rr, 1.0, {0.32, 0.44, 0.64, 1.0})
		p_name :=
			popup.part_count == 1 ? string(popup.part_names[0][:popup.part_name_lens[0]]) : "Part 1"
		p_tag :=
			popup.part_count == 1 ? string(popup.part_tags[0][:popup.part_tag_lens[0]]) : ""
		lbl_buf: [56]u8
		lbl_str := fmt.bprintf(lbl_buf[:], "1. %s", p_name)
		layer.draw_text_clipped(
			l,
			text_atlas,
			lbl_str,
			rr.x + 8.0,
			layer.text_baseline_in_rect(text_atlas, rr, 11.2),
			rr.w - 64.0,
			11.2,
			{0.94, 0.96, 1.0, 1.0},
		)
		if len(p_tag) > 0 {
			tw := layer.measure_text(text_atlas, p_tag, 10.0)
			layer.draw_text(
				l,
				text_atlas,
				p_tag,
				rr.x + rr.w - tw - 8.0,
				layer.text_baseline_in_rect(text_atlas, rr, 10.0),
				10.0,
				{0.68, 0.76, 0.88, 1.0},
			)
		}
	}

	layer.draw_rect(l, c.x + 10.0, rects.parts_sep_y, c.w - 20.0, 1.0, {0.25, 0.28, 0.33, 1.0})

	can_add := popup.part_count < PARTS_POPUP_MAX
	ab := rects.btn_add_part
	add_open := popup.add_dropdown_open && can_add
	add_hov := can_add && (popup.hovered_add_btn || popup.hovered_part_row == popup.part_count)
	add_bg :=
		add_open ? [4]f32{0.22, 0.46, 0.82, 1.0} : (add_hov ? [4]f32{0.25, 0.30, 0.38, 1.0} : [4]f32{0.19, 0.22, 0.27, 1.0})
	add_bord :=
		add_hov ? [4]f32{0.96, 0.74, 0.24, 1.0} : (add_open ? [4]f32{0.44, 0.70, 1.0, 1.0} : [4]f32{0.31, 0.36, 0.44, 1.0})
	add_fg :=
		!can_add ? [4]f32{0.48, 0.50, 0.55, 1.0} : ((add_open || add_hov) ? [4]f32{0.99, 0.99, 1.0, 1.0} : [4]f32{0.90, 0.94, 0.99, 1.0})
	layer.draw_rect(l, ab, add_bg)
	layer.draw_rect_outline(l, ab, add_hov ? 1.4 : 1.0, add_bord)
	layer.draw_text(
		l,
		text_atlas,
		can_add ? "+ Add Part" : "Max Parts Reached (16)",
		ab.x + 8.0,
		layer.text_baseline_in_rect(text_atlas, ab, 11.5),
		11.5,
		add_fg,
	)
	if can_add {
		// Nested dropdown right-pointing submenu chevron
		ax := ab.x + ab.w - 12.0
		ay := ab.y + ab.h * 0.5
		layer.draw_rect(l, ax, ay - 3.5, 1.3, 7.0, add_fg)
		layer.draw_rect(l, ax + 1.3, ay - 2.3, 1.3, 4.6, add_fg)
		layer.draw_rect(l, ax + 2.6, ay - 1.1, 1.3, 2.2, add_fg)
	}

	if add_open {
		sc := rects.add_sub_card
		layer.draw_rect(l, sc.x + 3.0, sc.y + 4.0, sc.w, sc.h, {0.0, 0.0, 0.0, 0.46})
		layer.draw_rect(l, sc, {0.14, 0.15, 0.18, 0.99})
		layer.draw_rect_outline(l, sc, 1.2, {0.30, 0.58, 0.96, 0.95})

		layer.draw_text(
			l,
			text_atlas,
			"Select Instrument",
			sc.x + 9.0,
			sc.y + 20.0,
			11.5,
			{0.95, 0.97, 1.0, 1.0},
		)

		preset_cnt :: len(theory.Instrument_Preset)
		shown_p :=
			(popup.hovered_add_preset >= 0 && popup.hovered_add_preset < preset_cnt) ? theory.Instrument_Preset(popup.hovered_add_preset) : popup.add_preset
		fam_str := preset_family_label(shown_p)
		if len(fam_str) > 0 {
			fw := layer.measure_text(text_atlas, fam_str, 10.0)
			layer.draw_text(
				l,
				text_atlas,
				fam_str,
				sc.x + sc.w - fw - 9.0,
				sc.y + 20.0,
				10.0,
				{0.64, 0.74, 0.88, 1.0},
			)
		}
		layer.draw_rect(l, sc.x + 8.0, sc.y + 27.0, sc.w - 16.0, 1.0, {0.24, 0.27, 0.32, 1.0})

		preset_vis := min(preset_cnt, ADD_PRESET_VISIBLE_ROWS)
		for slot in 0 ..< preset_vis {
			p_i := popup.add_scroll + slot
			if p_i >= preset_cnt {
				break
			}
			preset := theory.Instrument_Preset(p_i)
			spec := theory.instrument_preset_spec(preset)
			pr := rects.add_preset_btns[slot]
			p_hov := popup.hovered_add_preset == p_i
			p_sel := !p_hov && popup.hovered_add_preset < 0 && popup.add_preset == preset
			p_bg :=
				p_hov ? [4]f32{0.22, 0.46, 0.82, 1.0} : (p_sel ? [4]f32{0.20, 0.28, 0.38, 1.0} : [4]f32{0.18, 0.20, 0.24, 1.0})
			p_bord :=
				p_hov ? [4]f32{0.96, 0.74, 0.24, 1.0} : (p_sel ? [4]f32{0.38, 0.60, 0.90, 1.0} : [4]f32{0.26, 0.29, 0.34, 1.0})
			layer.draw_rect(l, pr, p_bg)
			layer.draw_rect_outline(l, pr, p_hov ? 1.3 : 1.0, p_bord)

			ptag := preset_short_tag(preset)
			ptag_w: f32 = len(ptag) > 0 ? (layer.measure_text(text_atlas, ptag, 9.5) + 10.0) : 0.0
			layer.draw_text_clipped(
				l,
				text_atlas,
				spec.name,
				pr.x + 7.0,
				layer.text_baseline_in_rect(text_atlas, pr, 11.0),
				max(20.0, pr.w - 14.0 - ptag_w),
				11.0,
				(p_hov || p_sel) ? [4]f32{0.99, 0.99, 1.0, 1.0} : [4]f32{0.88, 0.91, 0.96, 1.0},
			)
			if len(ptag) > 0 {
				tw := layer.measure_text(text_atlas, ptag, 9.5)
				layer.draw_text(
					l,
					text_atlas,
					ptag,
					pr.x + pr.w - tw - 6.0,
					layer.text_baseline_in_rect(text_atlas, pr, 9.5),
					9.5,
					p_hov ? [4]f32{0.88, 0.94, 1.0, 0.96} : [4]f32{0.60, 0.66, 0.74, 1.0},
				)
			}
		}

		if preset_cnt > ADD_PRESET_VISIBLE_ROWS {
			tr := rects.add_scroll_track
			layer.draw_rect(l, tr, {0.10, 0.11, 0.14, 1.0})
			thumb_h := max(14.0, tr.h * (f32(ADD_PRESET_VISIBLE_ROWS) / f32(preset_cnt)))
			max_sc := max(1, preset_cnt - ADD_PRESET_VISIBLE_ROWS)
			thumb_t := clamp(f32(popup.add_scroll) / f32(max_sc), 0.0, 1.0)
			layer.draw_rect(
				l,
				tr.x,
				tr.y + thumb_t * (tr.h - thumb_h),
				tr.w,
				thumb_h,
				{0.36, 0.58, 0.90, 0.85},
			)
		}
	}
}

draw_layout_popup :: proc(
	l: ^layer.Layer,
	popup: ^Layout_Popup,
	fonts: ^layer.Fonts,
	anchor_screen: [2]f32,
	win_w, win_h: f32,
) {
	if !popup.active {
		return
	}
	text_atlas := &fonts.text
	rects := compute_popup_rects(anchor_screen, win_w, win_h, popup)
	c := rects.card

	layer.draw_rect(l, c.x + 3.0, c.y + 4.0, c.w, c.h, {0.0, 0.0, 0.0, 0.44})
	layer.draw_rect(l, c, {0.14, 0.15, 0.18, 0.98})
	layer.draw_rect_outline(l, c, 1.2, {0.30, 0.58, 0.96, 0.95})

	title_str := string(popup.title_buf[:popup.title_len])
	layer.draw_text(
		l,
		text_atlas,
		title_str,
		c.x + 10.0,
		c.y + 20.0,
		12.0,
		{0.95, 0.97, 1.0, 1.0},
	)

	if popup.mode == .Parts_Picker {
		draw_parts_picker(l, text_atlas, popup, &rects)
		return
	}

	if popup.mode == .Phrase_Picker {
		shown_phr := popup.cur_phrase != .None ? popup.cur_phrase : .Slur
		if popup.hovered_style >= 0 && popup.hovered_style < len(PHRASE_PICKER_KINDS) {
			shown_phr = PHRASE_PICKER_KINDS[popup.hovered_style]
		}
		layer.draw_text(
			l,
			text_atlas,
			theory.phrase_label(shown_phr),
			c.x + 10.0,
			c.y + 39.0,
			11.0,
			popup.hovered_style >= 0 ? [4]f32{0.98, 0.80, 0.34, 1.0} : [4]f32{0.68, 0.74, 0.82, 1.0},
		)
		for i in 0 ..< len(PHRASE_PICKER_KINDS) {
			pk := PHRASE_PICKER_KINDS[i]
			pr := rects.phrase_btns[i]
			selected := popup.cur_phrase == pk
			hovered := popup.hovered_style == i
			bg :=
				selected ? [4]f32{0.22, 0.46, 0.82, 1.0} : (hovered ? [4]f32{0.26, 0.30, 0.36, 1.0} : [4]f32{0.19, 0.21, 0.25, 1.0})
			border :=
				hovered ? [4]f32{0.96, 0.74, 0.24, 1.0} : (selected ? [4]f32{0.44, 0.70, 1.0, 1.0} : [4]f32{0.29, 0.32, 0.37, 1.0})
			fg :=
				(selected || hovered) ? [4]f32{0.99, 0.99, 1.0, 1.0} : [4]f32{0.88, 0.91, 0.96, 1.0}
			layer.draw_rect(l, pr, bg)
			layer.draw_rect_outline(l, pr, hovered ? 1.4 : 1.0, border)
			layer.draw_phrase_icon(l, &fonts.music, &fonts.italic, pk, pr, fg, false)
		}
		if popup.has_sel_actions {
			draw_popup_btn(l, text_atlas, "Draw on Staff", rects.btn_apply, false)
			draw_popup_btn(l, text_atlas, "Clear Range", rects.btn_reset, false)
		}
		else {
			draw_popup_btn(
				l,
				text_atlas,
				"Exit Slur Tool",
				rects.btn_reset,
				false,
			)
		}
		return
	}

	if popup.mode == .Articulation_Picker {
		shown_art := popup.cur_articulation != .None ? popup.cur_articulation : .Accent
		if popup.hovered_style >= 0 && popup.hovered_style < len(ARTICULATION_PICKER_KINDS) {
			shown_art = ARTICULATION_PICKER_KINDS[popup.hovered_style]
		}
		sub_label :=
			(popup.hovered_style < 0 && popup.cur_articulation == .None) ? "None (Click a symbol to select)" : theory.articulation_label(shown_art)
		layer.draw_text(
			l,
			text_atlas,
			sub_label,
			c.x + 10.0,
			c.y + 39.0,
			11.0,
			popup.hovered_style >= 0 ? [4]f32{0.98, 0.80, 0.34, 1.0} : [4]f32{0.68, 0.74, 0.82, 1.0},
		)
		for i in 0 ..< len(ARTICULATION_PICKER_KINDS) {
			ak := ARTICULATION_PICKER_KINDS[i]
			ar := rects.artic_btns[i]
			selected := popup.cur_articulation == ak
			hovered := popup.hovered_style == i
			bg :=
				selected ? [4]f32{0.22, 0.46, 0.82, 1.0} : (hovered ? [4]f32{0.26, 0.30, 0.36, 1.0} : [4]f32{0.19, 0.21, 0.25, 1.0})
			border :=
				hovered ? [4]f32{0.96, 0.74, 0.24, 1.0} : (selected ? [4]f32{0.44, 0.70, 1.0, 1.0} : [4]f32{0.29, 0.32, 0.37, 1.0})
			fg :=
				(selected || hovered) ? [4]f32{0.99, 0.99, 1.0, 1.0} : [4]f32{0.88, 0.91, 0.96, 1.0}
			layer.draw_rect(l, ar, bg)
			layer.draw_rect_outline(l, ar, hovered ? 1.4 : 1.0, border)
			layer.draw_articulation_icon(l, &fonts.music, ak, ar, fg, false)
		}
		if popup.has_sel_actions {
			draw_popup_btn(l, text_atlas, "Stamp on Notes", rects.btn_apply, false)
			draw_popup_btn(l, text_atlas, "Clear Range", rects.btn_reset, false)
		}
		else {
			draw_popup_btn(
				l,
				text_atlas,
				"None / Clear Articulation",
				rects.btn_reset,
				popup.cur_articulation == .None,
			)
		}
		return
	}

	if popup.mode == .Dynamic_Picker {
		shown_dyn := popup.cur_dynamic != .None ? popup.cur_dynamic : .MF
		if popup.hovered_style >= 0 && popup.hovered_style < len(DYNAMIC_PICKER_KINDS) {
			shown_dyn = DYNAMIC_PICKER_KINDS[popup.hovered_style]
		}
		layer.draw_text(
			l,
			text_atlas,
			theory.dynamic_label(shown_dyn),
			c.x + 10.0,
			c.y + 39.0,
			11.0,
			popup.hovered_style >= 0 ? [4]f32{0.98, 0.80, 0.34, 1.0} : [4]f32{0.68, 0.74, 0.82, 1.0},
		)
		for i in 0 ..< len(DYNAMIC_PICKER_KINDS) {
			dk := DYNAMIC_PICKER_KINDS[i]
			dr := rects.dyn_btns[i]
			selected := popup.cur_dynamic == dk
			hovered := popup.hovered_style == i
			bg :=
				selected ? [4]f32{0.22, 0.46, 0.82, 1.0} : (hovered ? [4]f32{0.26, 0.30, 0.36, 1.0} : [4]f32{0.19, 0.21, 0.25, 1.0})
			border :=
				hovered ? [4]f32{0.96, 0.74, 0.24, 1.0} : (selected ? [4]f32{0.44, 0.70, 1.0, 1.0} : [4]f32{0.29, 0.32, 0.37, 1.0})
			fg :=
				(selected || hovered) ? [4]f32{0.99, 0.99, 1.0, 1.0} : [4]f32{0.88, 0.91, 0.96, 1.0}
			layer.draw_rect(l, dr, bg)
			layer.draw_rect_outline(l, dr, hovered ? 1.4 : 1.0, border)
			layer.draw_dynamic_icon(l, &fonts.music, &fonts.italic, dk, dr, fg)
		}
		if popup.has_sel_actions {
			draw_popup_btn(l, text_atlas, "Place on Notes", rects.btn_apply, false)
			draw_popup_btn(l, text_atlas, "Clear Range", rects.btn_reset, false)
		}
		return
	}

	shown_style :=
		popup.hovered_style >= 0 && popup.hovered_style < len(theory.Barline_Style) ? theory.Barline_Style(popup.hovered_style) : popup.cur_style

	if popup.style_only {
		layer.draw_text(
			l,
			text_atlas,
			theory.barline_style_label(shown_style),
			c.x + 10.0,
			c.y + 39.0,
			11.0,
			popup.hovered_style >= 0 ? [4]f32{0.98, 0.80, 0.34, 1.0} : [4]f32{0.68, 0.74, 0.82, 1.0},
		)
		draw_style_picker_grid(l, popup, &rects)
		return
	}

	info_buf: [80]u8
	info_str: string
	if popup.mode == .Tempo_Value {
		info_str = fmt.bprintf(
			info_buf[:],
			"Quarter-Note BPM: %.0f | %.0f..%.0f BPM",
			popup.cur_val,
			popup.min_val,
			popup.max_val,
		)
	}
	else if popup.is_offset_xy {
		info_str = fmt.bprintf(
			info_buf[:],
			"X Offset: %+.1f pt | %.1f..%.1f pt",
			popup.cur_val,
			popup.min_val,
			popup.max_val,
		)
	}
	else {
		delta := popup.cur_val - popup.default_val
		info_str = fmt.bprintf(
			info_buf[:],
			"X: %.1f (%+.1f) | %.1f..%.1f pt",
			popup.cur_val,
			delta,
			popup.min_val,
			popup.max_val,
		)
	}
	layer.draw_text(
		l,
		text_atlas,
		info_str,
		c.x + 10.0,
		c.y + 39.0,
		10.5,
		{0.68, 0.73, 0.80, 1.0},
	)

	x_focused := !(popup.has_y && popup.focus_y)
	draw_popup_input_box(
		l,
		text_atlas,
		rects.input,
		layer.text_buf_str(&popup.input),
		popup.caret,
		popup.sel_anchor,
		x_focused,
	)
	draw_popup_btn(l, text_atlas, "-", rects.btn_dec, false)
	draw_popup_btn(l, text_atlas, "+", rects.btn_inc, false)

	if popup.has_y {
		info_y_buf: [80]u8
		info_y_str: string
		if popup.is_offset_xy {
			info_y_str = fmt.bprintf(
				info_y_buf[:],
				"Y Offset: %+.1f pt (+down) | %.1f..%.1f pt",
				popup.cur_val_y,
				popup.min_val_y,
				popup.max_val_y,
			)
		}
		else {
			delta_y := popup.cur_val_y - popup.default_val_y
			info_y_str = fmt.bprintf(
				info_y_buf[:],
				"Y: %.1f (%+.1f) | %.1f..%.1f pt",
				popup.cur_val_y,
				delta_y,
				popup.min_val_y,
				popup.max_val_y,
			)
		}
		layer.draw_text(
			l,
			text_atlas,
			info_y_str,
			c.x + 10.0,
			c.y + 89.0,
			10.5,
			{0.68, 0.73, 0.80, 1.0},
		)
		draw_popup_input_box(
			l,
			text_atlas,
			rects.input_y,
			layer.text_buf_str(&popup.input_y),
			popup.caret_y,
			popup.sel_anchor_y,
			popup.focus_y,
		)
		draw_popup_btn(l, text_atlas, "-", rects.btn_dec_y, false)
		draw_popup_btn(l, text_atlas, "+", rects.btn_inc_y, false)
	}
	if popup.has_styles {
		style_buf: [64]u8
		style_str := fmt.bprintf(
			style_buf[:],
			"Style: %s",
			theory.barline_style_label(shown_style),
		)
		layer.draw_text(
			l,
			text_atlas,
			style_str,
			c.x + 10.0,
			c.y + 92.0,
			10.5,
			popup.hovered_style >= 0 ? [4]f32{0.98, 0.80, 0.34, 1.0} : [4]f32{0.68, 0.73, 0.80, 1.0},
		)
		draw_style_picker_grid(l, popup, &rects)
	}
	draw_popup_btn(l, text_atlas, "Apply", rects.btn_apply, true)
	draw_popup_btn(l, text_atlas, "Reset", rects.btn_reset, false)
	draw_popup_btn(l, text_atlas, "Cancel", rects.btn_cancel, false)
}
