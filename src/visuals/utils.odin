package visuals

import "core:fmt"
import "core:strconv"
import "core:strings"
import "layer"
import "theory"
import win "window"

format_popup_val :: proc(buf: []u8, val: f32) -> string {
	raw := fmt.bprintf(buf, "%.2f", val)
	end := len(raw)
	for end > 0 && raw[end - 1] == '0' {
		end -= 1
	}
	if end > 0 && raw[end - 1] == '.' {
		end -= 1
	}
	if end == 0 || (end == 1 && raw[0] == '-') {
		return "0"
	}
	return raw[:end]
}

compute_popup_rects :: proc(
	anchor_screen: [2]f32,
	win_w, win_h: f32,
	popup: ^Layout_Popup,
) -> Popup_Rects {
	is_dyn := popup.mode == .Dynamic_Picker
	is_artic := popup.mode == .Articulation_Picker
	is_phrase := popup.mode == .Phrase_Picker
	is_parts := popup.mode == .Parts_Picker
	card_w := is_parts ? POPUP_CARD_W_PARTS : POPUP_CARD_W
	card_h: f32
	if is_parts {
		vis_rows := popup.part_count > 1 ? min(popup.part_count, PARTS_VISIBLE_ROWS) : 1
		list_y0_rel: f32 = popup.part_count > 1 ? 78.0 : 48.0
		list_bot_rel := list_y0_rel + f32(vis_rows) * 29.0 - 3.0
		card_h = (list_bot_rel + 8.0) + 8.0 + 26.0 + 10.0
	}
	else if is_dyn {
		card_h = popup.has_sel_actions ? POPUP_CARD_H_DYN_SEL : POPUP_CARD_H_DYN_PICKER
	}
	else if is_artic {
		card_h = POPUP_CARD_H_ARTIC_PICKER
	}
	else if is_phrase {
		card_h = POPUP_CARD_H_PHRASE_PICKER
	}
	else if popup.style_only {
		card_h = POPUP_CARD_H_PICKER
	}
	else if popup.has_styles {
		card_h = POPUP_CARD_H_STYLES
	}
	else if popup.has_y {
		card_h = POPUP_CARD_H_XY
	}
	else {
		card_h = POPUP_CARD_H_BASE
	}

	from_toolbar := popup.anchor_in_screen
	cx := anchor_screen.x - card_w * 0.5
	if from_toolbar && anchor_screen.x > win_w * 0.65 {
		cx = anchor_screen.x - card_w
	}
	cy := from_toolbar ? anchor_screen.y : (anchor_screen.y + 12.0)
	min_cy := from_toolbar ? (BTN_ROW1_Y + BTN_SIZE + 4.0) : (layer.TOOLBAR_H + 4.0)
	max_y := max(min_cy, win_h - layer.STATUS_H - card_h - 6.0)
	if !from_toolbar && cy > max_y {
		cy = anchor_screen.y - card_h - 12.0
	}
	cx = clamp(cx, 8.0, max(8.0, win_w - card_w - 8.0))
	cy = clamp(cy, min_cy, max_y)

	action_y := popup.has_styles ? (cy + 172.0) : (popup.has_y ? (cy + 134.0) : (cy + 84.0))
	rects := Popup_Rects {
		card       = {cx, cy, card_w, card_h},
		input      = {cx + 10.0, cy + 50.0, card_w - 72.0, 26.0},
		btn_dec    = {cx + card_w - 58.0, cy + 50.0, 22.0, 26.0},
		btn_inc    = {cx + card_w - 32.0, cy + 50.0, 22.0, 26.0},
		input_y    = {cx + 10.0, cy + 98.0, card_w - 72.0, 26.0},
		btn_dec_y  = {cx + card_w - 58.0, cy + 98.0, 22.0, 26.0},
		btn_inc_y  = {cx + card_w - 32.0, cy + 98.0, 22.0, 26.0},
		btn_apply  = {cx + 10.0, action_y, 82.0, 26.0},
		btn_reset  = {cx + 98.0, action_y, 80.0, 26.0},
		btn_cancel = {cx + 184.0, action_y, 82.0, 26.0},
	}
	if is_parts {
		vis_rows := popup.part_count > 1 ? min(popup.part_count, PARTS_VISIBLE_ROWS) : 1
		has_scroll := popup.part_count > PARTS_VISIBLE_ROWS
		scroll_pad: f32 = has_scroll ? 8.0 : 0.0
		list_y0: f32
		if popup.part_count > 1 {
			rects.part_full_btn = {cx + 10.0, cy + 48.0, card_w - 20.0, 26.0}
			list_y0 = cy + 78.0
			rem_w: f32 = 24.0
			row_w := card_w - 20.0 - scroll_pad - rem_w - 4.0
			for slot in 0 ..< vis_rows {
				ry := list_y0 + f32(slot) * 29.0
				rects.part_row_btns[slot] = {cx + 10.0, ry, row_w, 26.0}
				rects.part_rem_btns[slot] = {cx + 10.0 + row_w + 4.0, ry, rem_w, 26.0}
			}
			if has_scroll {
				rects.part_scroll_track = {
					cx + card_w - 14.0,
					list_y0,
					4.0,
					f32(vis_rows) * 29.0 - 3.0,
				}
			}
		}
		else {
			list_y0 = cy + 48.0
			rects.part_row_btns[0] = {cx + 10.0, list_y0, card_w - 20.0, 26.0}
		}
		list_bot := list_y0 + f32(vis_rows) * 29.0 - 3.0
		sep_y := list_bot + 8.0
		ctrl_y := sep_y + 8.0
		rects.parts_sep_y = sep_y
		rects.btn_add_part = {cx + 10.0, ctrl_y, card_w - 20.0, 26.0}

		if popup.add_dropdown_open {
			sub_w := POPUP_SUB_W_ADD_PART
			preset_vis := min(len(theory.Instrument_Preset), ADD_PRESET_VISIBLE_ROWS)
			sub_list_y0_rel: f32 = 34.0
			sub_row_h: f32 = 24.0
			sub_row_step: f32 = 26.0
			sub_list_h := f32(preset_vis) * sub_row_step - 2.0
			sub_h := sub_list_y0_rel + sub_list_h + 10.0

			sub_x := cx + card_w + 4.0
			if sub_x + sub_w > win_w - 8.0 {
				sub_x = cx - sub_w - 4.0
			}
			if sub_x < 8.0 {
				sub_x = clamp(cx + 16.0, 8.0, max(8.0, win_w - sub_w - 8.0))
			}
			sub_max_y := max(min_cy, win_h - layer.STATUS_H - sub_h - 6.0)
			sub_y := clamp(ctrl_y - sub_list_y0_rel, min_cy, sub_max_y)

			rects.add_sub_card = {sub_x, sub_y, sub_w, sub_h}
			for slot in 0 ..< preset_vis {
				rects.add_preset_btns[slot] = {
					sub_x + 8.0,
					sub_y + sub_list_y0_rel + f32(slot) * sub_row_step,
					sub_w - 24.0,
					sub_row_h,
				}
			}
			rects.add_scroll_track = {
				sub_x + sub_w - 12.0,
				sub_y + sub_list_y0_rel,
				4.0,
				sub_list_h,
			}
		}
	}
	else if is_dyn {
		cols :: 5
		btn_w: f32 = 48.0
		btn_h: f32 = 34.0
		gap_x: f32 = 4.0
		gap_y: f32 = 5.0
		grid_y0 := cy + 48.0
		for i in 0 ..< len(DYNAMIC_PICKER_KINDS) {
			col := i % cols
			row := i / cols
			rects.dyn_btns[i] = layer.Rect {
				x = cx + 10.0 + f32(col) * (btn_w + gap_x),
				y = grid_y0 + f32(row) * (btn_h + gap_y),
				w = btn_w,
				h = btn_h,
			}
		}
		if popup.has_sel_actions {
			rects.btn_apply = {cx + 10.0, cy + 168.0, 125.0, 26.0}
			rects.btn_reset = {cx + 141.0, cy + 168.0, 125.0, 26.0}
		}
	}
	else if is_artic {
		cols :: 5
		btn_w: f32 = 48.0
		btn_h: f32 = 36.0
		gap_x: f32 = 4.0
		gap_y: f32 = 5.0
		grid_y0 := cy + 48.0
		for i in 0 ..< len(ARTICULATION_PICKER_KINDS) {
			col := i % cols
			row := i / cols
			rects.artic_btns[i] = layer.Rect {
				x = cx + 10.0 + f32(col) * (btn_w + gap_x),
				y = grid_y0 + f32(row) * (btn_h + gap_y),
				w = btn_w,
				h = btn_h,
			}
		}
		if popup.has_sel_actions {
			rects.btn_apply = {cx + 10.0, cy + 132.0, 125.0, 26.0}
			rects.btn_reset = {cx + 141.0, cy + 132.0, 125.0, 26.0}
		}
		else {
			rects.btn_reset = {cx + 10.0, cy + 132.0, POPUP_CARD_W - 20.0, 26.0}
		}
	}
	else if is_phrase {
		btn_w: f32 = 60.5
		btn_h: f32 = 38.0
		gap_x: f32 = 4.5
		grid_y0 := cy + 48.0
		for i in 0 ..< len(PHRASE_PICKER_KINDS) {
			rects.phrase_btns[i] = layer.Rect {
				x = cx + 10.0 + f32(i) * (btn_w + gap_x),
				y = grid_y0,
				w = btn_w,
				h = btn_h,
			}
		}
		if popup.has_sel_actions {
			rects.btn_apply = {cx + 10.0, cy + 94.0, 125.0, 26.0}
			rects.btn_reset = {cx + 141.0, cy + 94.0, 125.0, 26.0}
		}
		else {
			rects.btn_reset = {cx + 10.0, cy + 94.0, POPUP_CARD_W - 20.0, 26.0}
		}
	}
	else if popup.has_styles {
		cols :: 5
		btn_w: f32 = 48.0
		btn_h: f32 = popup.style_only ? 34.0 : 30.0
		gap_x: f32 = 4.0
		gap_y: f32 = popup.style_only ? 6.0 : 4.0
		grid_y0 := popup.style_only ? (cy + 48.0) : (cy + 98.0)
		for i in 0 ..< len(theory.Barline_Style) {
			col := i % cols
			row := i / cols
			rects.style_btns[i] = layer.Rect {
				x = cx + 10.0 + f32(col) * (btn_w + gap_x),
				y = grid_y0 + f32(row) * (btn_h + gap_y),
				w = btn_w,
				h = btn_h,
			}
		}
	}
	return rects
}

sel_range_bounds :: proc(sel_anchor, caret, text_len: int) -> (lo, hi: int, has_sel: bool) {
	a := clamp(sel_anchor, 0, text_len)
	b := clamp(caret, 0, text_len)
	if a == b {
		return a, b, false
	}
	return min(a, b), max(a, b), true
}

popup_set_field_str :: proc(popup: ^Layout_Popup, is_y: bool, val: f32) {
	buf: [32]u8
	s := format_popup_val(buf[:], val)
	if is_y {
		layer.text_buf_set(&popup.input_y, s)
		popup.sel_anchor_y = 0
		popup.caret_y = popup.input_y.len
	}
	else {
		layer.text_buf_set(&popup.input, s)
		popup.sel_anchor = 0
		popup.caret = popup.input.len
	}
}

popup_active_sel_range :: proc(popup: ^Layout_Popup) -> (lo, hi: int, has_sel: bool) {
	if popup.has_y && popup.focus_y {
		return sel_range_bounds(popup.sel_anchor_y, popup.caret_y, popup.input_y.len)
	}
	return sel_range_bounds(popup.sel_anchor, popup.caret, popup.input.len)
}

popup_clamp_parts_scroll :: proc(popup: ^Layout_Popup) {
	max_scroll := max(0, popup.part_count - PARTS_VISIBLE_ROWS)
	popup.part_scroll = clamp(popup.part_scroll, 0, max_scroll)
}

popup_scroll_parts_to_row :: proc(popup: ^Layout_Popup, row: int) {
	if row < 0 || row >= popup.part_count || popup.part_count <= PARTS_VISIBLE_ROWS {
		popup_clamp_parts_scroll(popup)
		return
	}
	if row < popup.part_scroll {
		popup.part_scroll = row
	}
	else if row >= popup.part_scroll + PARTS_VISIBLE_ROWS {
		popup.part_scroll = row - PARTS_VISIBLE_ROWS + 1
	}
	popup_clamp_parts_scroll(popup)
}

popup_clamp_add_scroll :: proc(popup: ^Layout_Popup) {
	max_scroll := max(0, len(theory.Instrument_Preset) - ADD_PRESET_VISIBLE_ROWS)
	popup.add_scroll = clamp(popup.add_scroll, 0, max_scroll)
}

popup_scroll_add_to_preset :: proc(popup: ^Layout_Popup, idx: int) {
	if idx < 0 || idx >= len(theory.Instrument_Preset) {
		popup_clamp_add_scroll(popup)
		return
	}
	if idx < popup.add_scroll {
		popup.add_scroll = idx
	}
	else if idx >= popup.add_scroll + ADD_PRESET_VISIBLE_ROWS {
		popup.add_scroll = idx - ADD_PRESET_VISIBLE_ROWS + 1
	}
	popup_clamp_add_scroll(popup)
}

popup_open_add_submenu :: proc(popup: ^Layout_Popup) {
	if popup.part_count >= PARTS_POPUP_MAX {
		return
	}
	popup.add_dropdown_open = true
	popup.hovered_add_preset = int(popup.add_preset)
	popup_scroll_add_to_preset(popup, popup.hovered_add_preset)
}

preset_family_label :: proc(preset: theory.Instrument_Preset) -> string {
	switch preset {
	case .Flute ..= .Tenor_Sax:
		return "Woodwinds"
	case .Trumpet_Bb ..= .Tuba:
		return "Brass"
	case .Violin ..= .Pizzicato_Strings:
		return "Strings"
	case .Piano ..= .Marimba:
		return "Keys & Plucked"
	case .Soprano ..= .Bass:
		return "Voices"
	}
	return ""
}

preset_short_tag :: proc(preset: theory.Instrument_Preset) -> string {
	spec := theory.instrument_preset_spec(preset)
	if spec.is_grand {
		return "Grand"
	}
	tr_tag := theory.TRANSPOSITION_TAGS[spec.transpose]
	if len(tr_tag) > 0 {
		return tr_tag
	}
	switch spec.clef {
	case .Treble:
		return "Treble"
	case .Treble_8vb:
		return "8vb"
	case .Alto:
		return "Alto"
	case .Tenor:
		return "Tenor"
	case .Bass:
		return "Bass"
	}
	return ""
}

popup_parse_field_value :: proc(popup: ^Layout_Popup, is_y: bool) -> (f32, bool) {
	raw := is_y ? layer.text_buf_str(&popup.input_y) : layer.text_buf_str(&popup.input)
	trimmed := strings.trim_space(raw)
	return strconv.parse_f32(trimmed)
}

popup_parse_values :: proc(popup: ^Layout_Popup) -> (val_x, val_y: f32, ok: bool) {
	vx, ok_x := popup_parse_field_value(popup, false)
	if !ok_x {
		return 0.0, 0.0, false
	}
	if popup.has_y {
		vy, ok_y := popup_parse_field_value(popup, true)
		if !ok_y {
			return 0.0, 0.0, false
		}
		return vx, vy, true
	}
	return vx, 0.0, true
}

popup_step_field_value :: proc(popup: ^Layout_Popup, is_y: bool, delta: f32) {
	base, ok := popup_parse_field_value(popup, is_y)
	if !ok {
		base = is_y ? popup.cur_val_y : popup.cur_val
	}
	lo := is_y ? popup.min_val_y : popup.min_val
	hi := is_y ? popup.max_val_y : popup.max_val
	next := clamp(base + delta, lo, hi)
	popup_set_field_str(popup, is_y, next)
}

popup_insert_numeric_bytes :: proc(popup: ^Layout_Popup, src: []u8) -> bool {
	filtered: [layer.TEXT_BUF_MAX]u8
	n := 0
	for b in src {
		if n >= len(filtered) {
			break
		}
		if (b >= '0' && b <= '9') || b == '.' || b == '-' || b == '+' {
			filtered[n] = b
			n += 1
		}
	}
	if n == 0 {
		return false
	}
	is_y := popup.has_y && popup.focus_y
	tbuf := is_y ? &popup.input_y : &popup.input
	caret_ptr := is_y ? &popup.caret_y : &popup.caret
	anchor_ptr := is_y ? &popup.sel_anchor_y : &popup.sel_anchor
	changed := false
	if lo, hi, has_sel := popup_active_sel_range(popup); has_sel {
		changed = layer.text_buf_delete_range(tbuf, lo, hi)
		caret_ptr^ = lo
		anchor_ptr^ = lo
	}
	if layer.text_buf_insert_ascii(tbuf, caret_ptr, filtered[:n]) {
		anchor_ptr^ = caret_ptr^
		changed = true
	}
	return changed
}

popup_copy_to_clipboard :: proc(popup: ^Layout_Popup) {
	is_y := popup.has_y && popup.focus_y
	tbuf := is_y ? &popup.input_y : &popup.input
	if lo, hi, has_sel := popup_active_sel_range(popup); has_sel {
		win.set_clipboard_text(string(tbuf.buf[lo:hi]))
	}
	else if tbuf.len > 0 {
		win.set_clipboard_text(layer.text_buf_str(tbuf))
	}
}

popup_cut_to_clipboard :: proc(popup: ^Layout_Popup) -> bool {
	is_y := popup.has_y && popup.focus_y
	tbuf := is_y ? &popup.input_y : &popup.input
	caret_ptr := is_y ? &popup.caret_y : &popup.caret
	anchor_ptr := is_y ? &popup.sel_anchor_y : &popup.sel_anchor
	if lo, hi, has_sel := popup_active_sel_range(popup); has_sel {
		win.set_clipboard_text(string(tbuf.buf[lo:hi]))
		layer.text_buf_delete_range(tbuf, lo, hi)
		caret_ptr^ = lo
		anchor_ptr^ = lo
		return true
	}
	if tbuf.len > 0 {
		win.set_clipboard_text(layer.text_buf_str(tbuf))
		tbuf.len = 0
		caret_ptr^ = 0
		anchor_ptr^ = 0
		return true
	}
	return false
}

popup_paste_from_clipboard :: proc(popup: ^Layout_Popup) -> bool {
	clip_buf: [layer.TEXT_BUF_MAX]u8
	n := win.get_clipboard_text(clip_buf[:])
	if n <= 0 {
		return false
	}
	return popup_insert_numeric_bytes(popup, clip_buf[:n])
}

preview_part_at_order :: proc(order_pos, src, dst: int) -> int {
	if order_pos == dst {
		return src
	}
	if src < dst {
		if order_pos >= src && order_pos < dst {
			return order_pos + 1
		}
		return order_pos
	}
	if order_pos > dst && order_pos <= src {
		return order_pos - 1
	}
	return order_pos
}
