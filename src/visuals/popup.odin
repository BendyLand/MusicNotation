package visuals

import "core:fmt"
import "core:strconv"
import "core:strings"
import "layer"
import "theory"
import win "window"

@(private = "file")
POPUP_CARD_W              :: f32(276.0)
@(private = "file")
POPUP_CARD_W_PARTS        :: f32(276.0)
@(private = "file")
POPUP_SUB_W_ADD_PART      :: f32(220.0)
@(private = "file")
POPUP_CARD_H_BASE       :: f32(122.0)
@(private = "file")
POPUP_CARD_H_XY         :: f32(172.0)
@(private = "file")
POPUP_CARD_H_PICKER     :: f32(134.0)
@(private = "file")
POPUP_CARD_H_DYN_PICKER   :: f32(174.0)
@(private = "file")
POPUP_CARD_H_DYN_SEL      :: f32(206.0)
@(private = "file")
POPUP_CARD_H_ARTIC_PICKER :: f32(168.0)
@(private = "file")
POPUP_CARD_H_STYLES       :: f32(208.0)
@(private = "file")
POPUP_INPUT_EM          :: f32(13.0)
@(private = "file")
POPUP_PAD_X             :: f32(8.0)

@(private = "file", rodata)
DYNAMIC_PICKER_KINDS := [15]theory.Dynamic_Kind {
	.PPP,
	.PP,
	.P,
	.MP,
	.MF,
	.F,
	.FF,
	.FFF,
	.FP,
	.SFZ,
	.Hairpin_Cresc,
	.Hairpin_Dim,
	.Written_Cresc,
	.Written_Dim,
	.Written_Decresc,
}

@(private = "file", rodata)
ARTICULATION_PICKER_KINDS := [10]theory.Articulation_Kind {
	// Row 1: Basic symbols
	.Staccato,
	.Staccatissimo,
	.Tenuto,
	.Accent,
	.Marcato,
	// Row 2: Basic combinations
	.Tenuto_Staccato,
	.Accent_Staccato,
	.Marcato_Staccato,
	.Tenuto_Accent,
	.Marcato_Tenuto,
}

@(private = "file")
Popup_Rects :: struct {
	card:       layer.Rect,
	input:      layer.Rect,
	btn_dec:    layer.Rect,
	btn_inc:    layer.Rect,
	input_y:    layer.Rect,
	btn_dec_y:  layer.Rect,
	btn_inc_y:  layer.Rect,
	style_btns: [len(theory.Barline_Style)]layer.Rect,
	dyn_btns:   [len(DYNAMIC_PICKER_KINDS)]layer.Rect,
	artic_btns:        [len(ARTICULATION_PICKER_KINDS)]layer.Rect,
	part_full_btn:     layer.Rect,
	part_row_btns:     [PARTS_VISIBLE_ROWS]layer.Rect,
	part_rem_btns:     [PARTS_VISIBLE_ROWS]layer.Rect,
	part_scroll_track: layer.Rect,
	btn_add_part:      layer.Rect,
	parts_sep_y:       f32,
	add_sub_card:      layer.Rect,
	add_preset_btns:   [ADD_PRESET_VISIBLE_ROWS]layer.Rect,
	add_scroll_track:  layer.Rect,
	btn_apply:         layer.Rect,
	btn_reset:         layer.Rect,
	btn_cancel:        layer.Rect,
}

@(private = "file")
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

@(private = "file")
compute_popup_rects :: proc(
	anchor_screen: [2]f32,
	win_w, win_h: f32,
	popup: ^Layout_Popup,
) -> Popup_Rects {
	is_dyn := popup.mode == .Dynamic_Picker
	is_artic := popup.mode == .Articulation_Picker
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

@(private = "file")
sel_range_bounds :: proc(sel_anchor, caret, text_len: int) -> (lo, hi: int, has_sel: bool) {
	a := clamp(sel_anchor, 0, text_len)
	b := clamp(caret, 0, text_len)
	if a == b {
		return a, b, false
	}
	return min(a, b), max(a, b), true
}

@(private = "file")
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

@(private = "file")
popup_active_sel_range :: proc(popup: ^Layout_Popup) -> (lo, hi: int, has_sel: bool) {
	if popup.has_y && popup.focus_y {
		return sel_range_bounds(popup.sel_anchor_y, popup.caret_y, popup.input_y.len)
	}
	return sel_range_bounds(popup.sel_anchor, popup.caret, popup.input.len)
}

popup_open :: proc(
	popup: ^Layout_Popup,
	title: string,
	cur_val, default_val, min_val, max_val: f32,
	anchor_world: [2]f32,
	has_styles: bool = false,
	cur_style: theory.Barline_Style = .Single_Thin,
	has_y: bool = false,
	cur_val_y: f32 = 0.0,
	default_val_y: f32 = 0.0,
	min_val_y: f32 = 0.0,
	max_val_y: f32 = 0.0,
	is_offset_xy: bool = false,
) {
	popup^ = Layout_Popup {
		active           = true,
		mode             = .Layout_Value,
		cur_val          = cur_val,
		default_val      = default_val,
		min_val          = min_val,
		max_val          = max_val,
		has_y            = has_y,
		is_offset_xy     = is_offset_xy,
		cur_val_y        = cur_val_y,
		default_val_y    = default_val_y,
		min_val_y        = min_val_y,
		max_val_y        = max_val_y,
		focus_y          = false,
		anchor_pos       = anchor_world,
		anchor_in_screen = false,
		has_styles       = has_styles,
		style_only       = false,
		cur_style        = cur_style,
		hovered_style    = -1,
	}
	tlen := min(len(title), len(popup.title_buf))
	copy(popup.title_buf[:tlen], title[:tlen])
	popup.title_len = tlen
	popup_set_field_str(popup, false, cur_val)
	if has_y {
		popup_set_field_str(popup, true, cur_val_y)
	}
}

popup_open_style_picker :: proc(
	popup: ^Layout_Popup,
	title: string,
	cur_style: theory.Barline_Style,
	anchor_pos: [2]f32,
	anchor_in_screen: bool,
) {
	popup^ = Layout_Popup {
		active           = true,
		mode             = .Barline_Picker,
		anchor_pos       = anchor_pos,
		anchor_in_screen = anchor_in_screen,
		has_styles       = true,
		style_only       = true,
		cur_style        = cur_style,
		hovered_style    = -1,
	}
	tlen := min(len(title), len(popup.title_buf))
	copy(popup.title_buf[:tlen], title[:tlen])
	popup.title_len = tlen
}

popup_open_dynamic_picker :: proc(
	popup: ^Layout_Popup,
	title: string,
	cur_dynamic: theory.Dynamic_Kind,
	anchor_pos: [2]f32,
	anchor_in_screen: bool,
	has_sel_actions: bool,
) {
	popup^ = Layout_Popup {
		active           = true,
		mode             = .Dynamic_Picker,
		anchor_pos       = anchor_pos,
		anchor_in_screen = anchor_in_screen,
		style_only       = true,
		has_sel_actions  = has_sel_actions,
		cur_dynamic      = cur_dynamic,
		hovered_style    = -1,
	}
	tlen := min(len(title), len(popup.title_buf))
	copy(popup.title_buf[:tlen], title[:tlen])
	popup.title_len = tlen
}

popup_open_articulation_picker :: proc(
	popup: ^Layout_Popup,
	title: string,
	cur_articulation: theory.Articulation_Kind,
	anchor_pos: [2]f32,
	anchor_in_screen: bool,
	has_sel_actions: bool,
) {
	popup^ = Layout_Popup {
		active           = true,
		mode             = .Articulation_Picker,
		anchor_pos       = anchor_pos,
		anchor_in_screen = anchor_in_screen,
		style_only       = true,
		has_sel_actions  = has_sel_actions,
		cur_articulation = cur_articulation,
		hovered_style    = -1,
	}
	tlen := min(len(title), len(popup.title_buf))
	copy(popup.title_buf[:tlen], title[:tlen])
	popup.title_len = tlen
}

popup_open_parts_picker :: proc(
	popup: ^Layout_Popup,
	anchor_pos: [2]f32,
	anchor_in_screen: bool,
	default_preset: theory.Instrument_Preset,
) {
	popup^ = Layout_Popup {
		active             = true,
		mode               = .Parts_Picker,
		anchor_pos         = anchor_pos,
		anchor_in_screen   = anchor_in_screen,
		style_only         = true,
		active_part_view   = -1,
		hovered_style      = -1,
		hovered_part_row   = -2,
		hovered_remove_idx = -1,
		add_preset         = default_preset,
		hovered_add_preset = -1,
	}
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

@(private = "file")
popup_clamp_add_scroll :: proc(popup: ^Layout_Popup) {
	max_scroll := max(0, len(theory.Instrument_Preset) - ADD_PRESET_VISIBLE_ROWS)
	popup.add_scroll = clamp(popup.add_scroll, 0, max_scroll)
}

@(private = "file")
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

@(private = "file")
popup_open_add_submenu :: proc(popup: ^Layout_Popup) {
	if popup.part_count >= PARTS_POPUP_MAX {
		return
	}
	popup.add_dropdown_open = true
	popup.hovered_add_preset = int(popup.add_preset)
	popup_scroll_add_to_preset(popup, popup.hovered_add_preset)
}

@(private = "file")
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

@(private = "file")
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

popup_close :: proc(popup: ^Layout_Popup) {
	popup^ = {}
}

@(private = "file")
popup_parse_field_value :: proc(popup: ^Layout_Popup, is_y: bool) -> (f32, bool) {
	raw := is_y ? layer.text_buf_str(&popup.input_y) : layer.text_buf_str(&popup.input)
	trimmed := strings.trim_space(raw)
	return strconv.parse_f32(trimmed)
}

@(private = "file")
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

@(private = "file")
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

@(private = "file")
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

@(private = "file")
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

@(private = "file")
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

@(private = "file")
popup_paste_from_clipboard :: proc(popup: ^Layout_Popup) -> bool {
	clip_buf: [layer.TEXT_BUF_MAX]u8
	n := win.get_clipboard_text(clip_buf[:])
	if n <= 0 {
		return false
	}
	return popup_insert_numeric_bytes(popup, clip_buf[:n])
}

popup_handle_event :: proc(
	popup: ^Layout_Popup,
	event: win.Event,
	text_atlas: ^layer.Glyph_Atlas,
	anchor_screen: [2]f32,
	win_w, win_h: f32,
) -> Popup_Event_Result {
	if !popup.active {
		return {}
	}

	#partial switch e in event {
	case win.Event_Text_Input:
		if popup.style_only || win.ctrl_held() {
			return {handled = true}
		}
		text := e.text
		changed := popup_insert_numeric_bytes(popup, text[:e.len])
		return {handled = true, action = changed ? .Redraw : .None}

	case win.Event_Key_Down:
		if popup.mode == .Parts_Picker {
			preset_cnt :: len(theory.Instrument_Preset)
			if popup.add_dropdown_open {
				cur_p :=
					(popup.hovered_add_preset >= 0 && popup.hovered_add_preset < preset_cnt) ? popup.hovered_add_preset : int(popup.add_preset)
				#partial switch e.key {
				case .Escape, .Left:
					popup.add_dropdown_open = false
					popup.hovered_add_preset = -1
					return {handled = true, action = .Redraw}
				case .V:
					popup_close(popup)
					return {handled = true, action = .Cancel}
				case .Up:
					next_p := (cur_p - 1) %% preset_cnt
					popup.hovered_add_preset = next_p
					popup.add_preset = theory.Instrument_Preset(next_p)
					popup_scroll_add_to_preset(popup, next_p)
					return {handled = true, action = .Redraw}
				case .Down:
					next_p := (cur_p + 1) %% preset_cnt
					popup.hovered_add_preset = next_p
					popup.add_preset = theory.Instrument_Preset(next_p)
					popup_scroll_add_to_preset(popup, next_p)
					return {handled = true, action = .Redraw}
				case .Home:
					popup.hovered_add_preset = 0
					popup.add_preset = theory.Instrument_Preset(0)
					popup_scroll_add_to_preset(popup, 0)
					return {handled = true, action = .Redraw}
				case .End:
					last_p := preset_cnt - 1
					popup.hovered_add_preset = last_p
					popup.add_preset = theory.Instrument_Preset(last_p)
					popup_scroll_add_to_preset(popup, last_p)
					return {handled = true, action = .Redraw}
				case .Enter:
					if popup.part_count < PARTS_POPUP_MAX {
						chosen := theory.Instrument_Preset(cur_p)
						popup.add_preset = chosen
						popup.add_dropdown_open = false
						popup.hovered_add_preset = -1
						return {
							handled         = true,
							action          = .Add_Part,
							add_part_preset = chosen,
						}
					}
				}
				return {handled = true}
			}

			#partial switch e.key {
			case .Escape:
				if popup.drag_part_pressed {
					popup.drag_part_pressed = false
					popup.drag_part_moved = false
					return {handled = true, action = .Redraw}
				}
				popup_close(popup)
				return {handled = true, action = .Cancel}
			case .V:
				popup_close(popup)
				return {handled = true, action = .Cancel}
			case .Right, .Equals:
				if popup.part_count < PARTS_POPUP_MAX {
					popup_open_add_submenu(popup)
					return {handled = true, action = .Redraw}
				}
			case .Up:
				if popup.part_count > 1 {
					if e.shift {
						src_p :=
							(popup.hovered_part_row >= 0 && popup.hovered_part_row < popup.part_count) ? popup.hovered_part_row : popup.active_part_view
						if src_p > 0 && src_p < popup.part_count {
							dst_p := src_p - 1
							popup.hovered_part_row = dst_p
							popup.hovered_add_btn = false
							popup_scroll_parts_to_row(popup, dst_p)
							return {
								handled       = true,
								action        = .Move_Part,
								move_part_src = src_p,
								move_part_dst = dst_p,
							}
						}
						return {handled = true}
					}
					has_add_row := popup.part_count < PARTS_POPUP_MAX
					max_row := has_add_row ? popup.part_count : (popup.part_count - 1)
					cur :=
						(popup.hovered_part_row >= -1 && popup.hovered_part_row <= max_row) ? popup.hovered_part_row : popup.active_part_view
					total_items := max_row + 2
					next := ((cur + 1 - 1) %% total_items) - 1
					popup.hovered_part_row = next
					popup.hovered_add_btn = has_add_row && next == popup.part_count
					if next >= 0 && next < popup.part_count {
						popup_scroll_parts_to_row(popup, next)
					}
					return {handled = true, action = .Redraw}
				}
				else if popup.part_count < PARTS_POPUP_MAX {
					popup.hovered_add_btn = true
					return {handled = true, action = .Redraw}
				}
			case .Down:
				if popup.part_count > 1 {
					if e.shift {
						src_p :=
							(popup.hovered_part_row >= 0 && popup.hovered_part_row < popup.part_count) ? popup.hovered_part_row : popup.active_part_view
						if src_p >= 0 && src_p + 1 < popup.part_count {
							dst_p := src_p + 1
							popup.hovered_part_row = dst_p
							popup.hovered_add_btn = false
							popup_scroll_parts_to_row(popup, dst_p)
							return {
								handled       = true,
								action        = .Move_Part,
								move_part_src = src_p,
								move_part_dst = dst_p,
							}
						}
						return {handled = true}
					}
					has_add_row := popup.part_count < PARTS_POPUP_MAX
					max_row := has_add_row ? popup.part_count : (popup.part_count - 1)
					cur :=
						(popup.hovered_part_row >= -1 && popup.hovered_part_row <= max_row) ? popup.hovered_part_row : popup.active_part_view
					total_items := max_row + 2
					next := ((cur + 1 + 1) %% total_items) - 1
					popup.hovered_part_row = next
					popup.hovered_add_btn = has_add_row && next == popup.part_count
					if next >= 0 && next < popup.part_count {
						popup_scroll_parts_to_row(popup, next)
					}
					return {handled = true, action = .Redraw}
				}
				else if popup.part_count < PARTS_POPUP_MAX {
					popup.hovered_add_btn = true
					return {handled = true, action = .Redraw}
				}
			case .Enter:
				if popup.part_count <= 1 ||
				   (popup.hovered_part_row == popup.part_count && popup.part_count < PARTS_POPUP_MAX) {
					if popup.part_count < PARTS_POPUP_MAX {
						popup_open_add_submenu(popup)
						return {handled = true, action = .Redraw}
					}
				}
				else if popup.part_count > 1 {
					chosen :=
						(popup.hovered_part_row >= -1 && popup.hovered_part_row < popup.part_count) ? popup.hovered_part_row : popup.active_part_view
					popup_close(popup)
					return {
						handled            = true,
						action             = .Select_Part_View,
						selected_part_view = chosen,
					}
				}
			case .Backspace, .Delete:
				if popup.part_count > 1 {
					rem_idx :=
						(popup.hovered_part_row >= 0 && popup.hovered_part_row < popup.part_count) ? popup.hovered_part_row : popup.active_part_view
					if rem_idx >= 0 && rem_idx < popup.part_count {
						return {
							handled         = true,
							action          = .Remove_Part,
							remove_part_idx = rem_idx,
						}
					}
				}
			}
			return {handled = true}
		}
		if popup.mode == .Articulation_Picker {
			art_cnt :: len(ARTICULATION_PICKER_KINDS)
			cur_idx := 3 // default Accent
			for k, idx in ARTICULATION_PICKER_KINDS {
				if k == popup.cur_articulation {
					cur_idx = idx
					break
				}
			}
			if popup.hovered_style >= 0 && popup.hovered_style < art_cnt {
				cur_idx = popup.hovered_style
			}
			#partial switch e.key {
			case .Escape, .A:
				popup_close(popup)
				return {handled = true, action = .Cancel}
			case .Enter:
				chosen := ARTICULATION_PICKER_KINDS[cur_idx]
				popup_close(popup)
				return {
					handled               = true,
					action                = .Select_Articulation,
					selected_articulation = chosen,
				}
			case .Backspace, .Delete:
				popup_close(popup)
				return {handled = true, action = .Clear_Articulation}
			case .Left:
				popup.hovered_style = (cur_idx - 1) %% art_cnt
				return {handled = true, action = .Redraw}
			case .Right:
				popup.hovered_style = (cur_idx + 1) %% art_cnt
				return {handled = true, action = .Redraw}
			case .Up, .Down:
				popup.hovered_style = (cur_idx + 5) %% art_cnt
				return {handled = true, action = .Redraw}
			}
			return {handled = true}
		}
		if popup.mode == .Dynamic_Picker {
			dyn_cnt :: len(DYNAMIC_PICKER_KINDS)
			cur_idx := 4 // default MF
			for k, idx in DYNAMIC_PICKER_KINDS {
				if k == popup.cur_dynamic {
					cur_idx = idx
					break
				}
			}
			if popup.hovered_style >= 0 && popup.hovered_style < dyn_cnt {
				cur_idx = popup.hovered_style
			}
			#partial switch e.key {
			case .Escape, .D:
				popup_close(popup)
				return {handled = true, action = .Cancel}
			case .Enter:
				chosen := DYNAMIC_PICKER_KINDS[cur_idx]
				popup_close(popup)
				return {
					handled          = true,
					action           = .Select_Dynamic,
					selected_dynamic = chosen,
				}
			case .Backspace, .Delete:
				if popup.has_sel_actions {
					popup_close(popup)
					return {handled = true, action = .Clear_Dynamics}
				}
			case .Left:
				popup.hovered_style = (cur_idx - 1) %% dyn_cnt
				return {handled = true, action = .Redraw}
			case .Right:
				popup.hovered_style = (cur_idx + 1) %% dyn_cnt
				return {handled = true, action = .Redraw}
			case .Up:
				popup.hovered_style = (cur_idx - 5) %% dyn_cnt
				return {handled = true, action = .Redraw}
			case .Down:
				popup.hovered_style = (cur_idx + 5) %% dyn_cnt
				return {handled = true, action = .Redraw}
			}
			return {handled = true}
		}
		if popup.style_only {
			#partial switch e.key {
			case .Escape, .B:
				popup_close(popup)
				return {handled = true, action = .Cancel}
			case .Enter:
				chosen :=
					popup.hovered_style >= 0 && popup.hovered_style < len(theory.Barline_Style) ? theory.Barline_Style(popup.hovered_style) : popup.cur_style
				popup_close(popup)
				return {
					handled        = true,
					action         = .Select_Style,
					selected_style = chosen,
				}
			case .Left:
				cur_idx := popup.hovered_style >= 0 ? popup.hovered_style : int(popup.cur_style)
				popup.hovered_style = (cur_idx - 1) %% len(theory.Barline_Style)
				return {handled = true, action = .Redraw}
			case .Right:
				cur_idx := popup.hovered_style >= 0 ? popup.hovered_style : int(popup.cur_style)
				popup.hovered_style = (cur_idx + 1) %% len(theory.Barline_Style)
				return {handled = true, action = .Redraw}
			case .Up, .Down:
				cur_idx := popup.hovered_style >= 0 ? popup.hovered_style : int(popup.cur_style)
				popup.hovered_style = (cur_idx + 5) %% len(theory.Barline_Style)
				return {handled = true, action = .Redraw}
			}
			return {handled = true}
		}
		is_y := popup.has_y && popup.focus_y
		tbuf := is_y ? &popup.input_y : &popup.input
		caret_ptr := is_y ? &popup.caret_y : &popup.caret
		anchor_ptr := is_y ? &popup.sel_anchor_y : &popup.sel_anchor
		if e.ctrl {
			#partial switch e.key {
			case .A:
				anchor_ptr^ = 0
				caret_ptr^ = tbuf.len
				return {handled = true, action = .Redraw}
			case .C, .Insert:
				popup_copy_to_clipboard(popup)
				return {handled = true}
			case .X:
				return {handled = true, action = popup_cut_to_clipboard(popup) ? .Redraw : .None}
			case .V:
				return {handled = true, action = popup_paste_from_clipboard(popup) ? .Redraw : .None}
			}
		}
		if e.shift {
			if e.key == .Insert {
				return {handled = true, action = popup_paste_from_clipboard(popup) ? .Redraw : .None}
			}
			if e.key == .Delete {
				return {handled = true, action = popup_cut_to_clipboard(popup) ? .Redraw : .None}
			}
		}
		#partial switch e.key {
		case .Escape:
			popup_close(popup)
			return {handled = true, action = .Cancel}
		case .Tab:
			if popup.has_y {
				popup.focus_y = !popup.focus_y
				popup.selecting_text = false
				if popup.focus_y {
					popup.sel_anchor_y = 0
					popup.caret_y = popup.input_y.len
				}
				else {
					popup.sel_anchor = 0
					popup.caret = popup.input.len
				}
				return {handled = true, action = .Redraw}
			}
			return {handled = true}
		case .Enter:
			if vx, vy, ok := popup_parse_values(popup); ok {
				popup_close(popup)
				return {handled = true, action = .Apply, value = vx, value_y = vy}
			}
			return {handled = true}
		case .Up:
			popup_step_field_value(popup, is_y, e.shift ? 5.0 : 1.0)
			return {handled = true, action = .Redraw}
		case .Down:
			popup_step_field_value(popup, is_y, e.shift ? -5.0 : -1.0)
			return {handled = true, action = .Redraw}
		case .Backspace:
			if lo, hi, has_sel := popup_active_sel_range(popup); has_sel {
				layer.text_buf_delete_range(tbuf, lo, hi)
				caret_ptr^ = lo
				anchor_ptr^ = lo
				return {handled = true, action = .Redraw}
			}
			if layer.text_buf_backspace(tbuf, caret_ptr, e.ctrl) {
				anchor_ptr^ = caret_ptr^
				return {handled = true, action = .Redraw}
			}
			return {handled = true}
		case .Delete:
			if lo, hi, has_sel := popup_active_sel_range(popup); has_sel {
				layer.text_buf_delete_range(tbuf, lo, hi)
				caret_ptr^ = lo
				anchor_ptr^ = lo
				return {handled = true, action = .Redraw}
			}
			if layer.text_buf_delete(tbuf, caret_ptr) {
				anchor_ptr^ = caret_ptr^
				return {handled = true, action = .Redraw}
			}
			return {handled = true}
		case .Left:
			if e.shift {
				if caret_ptr^ > 0 {
					caret_ptr^ -= 1
					return {handled = true, action = .Redraw}
				}
				return {handled = true}
			}
			if lo, _, has_sel := popup_active_sel_range(popup); has_sel {
				caret_ptr^ = lo
				anchor_ptr^ = lo
				return {handled = true, action = .Redraw}
			}
			if caret_ptr^ > 0 {
				caret_ptr^ -= 1
				anchor_ptr^ = caret_ptr^
				return {handled = true, action = .Redraw}
			}
			return {handled = true}
		case .Right:
			if e.shift {
				if caret_ptr^ < tbuf.len {
					caret_ptr^ += 1
					return {handled = true, action = .Redraw}
				}
				return {handled = true}
			}
			if _, hi, has_sel := popup_active_sel_range(popup); has_sel {
				caret_ptr^ = hi
				anchor_ptr^ = hi
				return {handled = true, action = .Redraw}
			}
			if caret_ptr^ < tbuf.len {
				caret_ptr^ += 1
				anchor_ptr^ = caret_ptr^
				return {handled = true, action = .Redraw}
			}
			return {handled = true}
		case .Home:
			caret_ptr^ = 0
			if !e.shift {
				anchor_ptr^ = 0
			}
			return {handled = true, action = .Redraw}
		case .End:
			caret_ptr^ = tbuf.len
			if !e.shift {
				anchor_ptr^ = caret_ptr^
			}
			return {handled = true, action = .Redraw}
		}
		return {handled = true}

	case win.Event_Mouse_Down:
		mx := f32(e.x)
		my := f32(e.y)
		rects := compute_popup_rects(anchor_screen, win_w, win_h, popup)
		if popup.mode == .Parts_Picker &&
		   popup.add_dropdown_open &&
		   layer.rect_contains(rects.add_sub_card, mx, my) {
			if e.button != .Left {
				return {handled = true}
			}
			preset_cnt :: len(theory.Instrument_Preset)
			preset_vis := min(preset_cnt, ADD_PRESET_VISIBLE_ROWS)
			for slot in 0 ..< preset_vis {
				p_i := popup.add_scroll + slot
				if p_i >= preset_cnt {
					break
				}
				if layer.rect_contains(rects.add_preset_btns[slot], mx, my) {
					if popup.part_count < PARTS_POPUP_MAX {
						chosen := theory.Instrument_Preset(p_i)
						popup.add_preset = chosen
						popup.add_dropdown_open = false
						popup.hovered_add_preset = -1
						return {
							handled         = true,
							action          = .Add_Part,
							add_part_preset = chosen,
						}
					}
					return {handled = true}
				}
			}
			tr := rects.add_scroll_track
			if mx >= tr.x - 4.0 && mx <= tr.x + tr.w + 6.0 && my >= tr.y && my <= tr.y + tr.h {
				max_sc := max(0, preset_cnt - ADD_PRESET_VISIBLE_ROWS)
				rel_t := clamp((my - tr.y) / max(1.0, tr.h), 0.0, 1.0)
				popup.add_scroll = int(rel_t * f32(max_sc) + 0.5)
				popup_clamp_add_scroll(popup)
				return {handled = true, action = .Redraw}
			}
			return {handled = true}
		}
		if layer.rect_contains(rects.card, mx, my) {
			if e.button != .Left {
				return {handled = true}
			}
			if popup.mode == .Parts_Picker {
				if popup.part_count > 1 {
					if layer.rect_contains(rects.part_full_btn, mx, my) {
						popup_close(popup)
						return {
							handled            = true,
							action             = .Select_Part_View,
							selected_part_view = -1,
						}
					}
					vis_rows := min(popup.part_count, PARTS_VISIBLE_ROWS)
					for slot in 0 ..< vis_rows {
						p_idx := popup.part_scroll + slot
						if p_idx >= popup.part_count {
							break
						}
						if layer.rect_contains(rects.part_row_btns[slot], mx, my) {
							popup.add_dropdown_open = false
							popup.hovered_add_preset = -1
							popup.drag_part_pressed = true
							popup.drag_part_moved = false
							popup.drag_part_src = p_idx
							popup.drag_part_dst = p_idx
							popup.drag_press_y = my
							popup.drag_cur_y = my
							popup.drag_grab_dy = my - rects.part_row_btns[slot].y
							popup.hovered_part_row = p_idx
							return {handled = true, action = .Redraw}
						}
						if layer.rect_contains(rects.part_rem_btns[slot], mx, my) {
							return {
								handled         = true,
								action          = .Remove_Part,
								remove_part_idx = p_idx,
							}
						}
					}
				}
				if layer.rect_contains(rects.btn_add_part, mx, my) {
					if popup.part_count < PARTS_POPUP_MAX {
						if popup.add_dropdown_open {
							popup.add_dropdown_open = false
							popup.hovered_add_preset = -1
						}
						else {
							popup_open_add_submenu(popup)
						}
						return {handled = true, action = .Redraw}
					}
				}
				return {handled = true}
			}
			if popup.mode == .Articulation_Picker {
				for i in 0 ..< len(ARTICULATION_PICKER_KINDS) {
					if layer.rect_contains(rects.artic_btns[i], mx, my) {
						chosen := ARTICULATION_PICKER_KINDS[i]
						popup_close(popup)
						return {
							handled               = true,
							action                = .Select_Articulation,
							selected_articulation = chosen,
						}
					}
				}
				if popup.has_sel_actions {
					if layer.rect_contains(rects.btn_apply, mx, my) {
						chosen := popup.cur_articulation != .None ? popup.cur_articulation : .Accent
						popup_close(popup)
						return {
							handled               = true,
							action                = .Arm_Articulation_Tool,
							selected_articulation = chosen,
						}
					}
					if layer.rect_contains(rects.btn_reset, mx, my) {
						popup_close(popup)
						return {handled = true, action = .Clear_Articulation}
					}
				}
				else if layer.rect_contains(rects.btn_reset, mx, my) {
					popup_close(popup)
					return {handled = true, action = .Clear_Articulation}
				}
				return {handled = true}
			}
			if popup.mode == .Dynamic_Picker {
				for i in 0 ..< len(DYNAMIC_PICKER_KINDS) {
					if layer.rect_contains(rects.dyn_btns[i], mx, my) {
						chosen := DYNAMIC_PICKER_KINDS[i]
						popup_close(popup)
						return {
							handled          = true,
							action           = .Select_Dynamic,
							selected_dynamic = chosen,
						}
					}
				}
				if popup.has_sel_actions {
					if layer.rect_contains(rects.btn_apply, mx, my) {
						chosen := popup.cur_dynamic != .None ? popup.cur_dynamic : .MF
						popup_close(popup)
						return {
							handled          = true,
							action           = .Arm_Dynamic_Tool,
							selected_dynamic = chosen,
						}
					}
					if layer.rect_contains(rects.btn_reset, mx, my) {
						popup_close(popup)
						return {handled = true, action = .Clear_Dynamics}
					}
				}
				return {handled = true}
			}
			if popup.has_styles {
				for i in 0 ..< len(theory.Barline_Style) {
					if layer.rect_contains(rects.style_btns[i], mx, my) {
						next_style := theory.Barline_Style(i)
						if popup.style_only {
							popup_close(popup)
							return {
								handled        = true,
								action         = .Select_Style,
								selected_style = next_style,
							}
						}
						popup.cur_style = next_style
						return {
							handled        = true,
							action         = .Select_Style,
							selected_style = next_style,
						}
					}
				}
			}
			if popup.style_only {
				return {handled = true}
			}
			if layer.rect_contains(rects.input, mx, my) {
				popup.focus_y = false
				if e.clicks >= 2 {
					popup.sel_anchor = 0
					popup.caret = popup.input.len
					popup.selecting_text = false
					return {handled = true, action = .Redraw}
				}
				next_caret := layer.caret_from_click(
					text_atlas,
					layer.text_buf_str(&popup.input),
					rects.input.x + POPUP_PAD_X,
					mx,
					POPUP_INPUT_EM,
				)
				if !win.shift_held() {
					popup.sel_anchor = next_caret
				}
				popup.caret = next_caret
				popup.selecting_text = true
				return {handled = true, action = .Redraw}
			}
			if layer.rect_contains(rects.btn_dec, mx, my) {
				popup.focus_y = false
				popup_step_field_value(popup, false, win.shift_held() ? -5.0 : -1.0)
				return {handled = true, action = .Redraw}
			}
			if layer.rect_contains(rects.btn_inc, mx, my) {
				popup.focus_y = false
				popup_step_field_value(popup, false, win.shift_held() ? 5.0 : 1.0)
				return {handled = true, action = .Redraw}
			}
			if popup.has_y {
				if layer.rect_contains(rects.input_y, mx, my) {
					popup.focus_y = true
					if e.clicks >= 2 {
						popup.sel_anchor_y = 0
						popup.caret_y = popup.input_y.len
						popup.selecting_text = false
						return {handled = true, action = .Redraw}
					}
					next_caret := layer.caret_from_click(
						text_atlas,
						layer.text_buf_str(&popup.input_y),
						rects.input_y.x + POPUP_PAD_X,
						mx,
						POPUP_INPUT_EM,
					)
					if !win.shift_held() {
						popup.sel_anchor_y = next_caret
					}
					popup.caret_y = next_caret
					popup.selecting_text = true
					return {handled = true, action = .Redraw}
				}
				if layer.rect_contains(rects.btn_dec_y, mx, my) {
					popup.focus_y = true
					popup_step_field_value(popup, true, win.shift_held() ? -5.0 : -1.0)
					return {handled = true, action = .Redraw}
				}
				if layer.rect_contains(rects.btn_inc_y, mx, my) {
					popup.focus_y = true
					popup_step_field_value(popup, true, win.shift_held() ? 5.0 : 1.0)
					return {handled = true, action = .Redraw}
				}
			}
			if layer.rect_contains(rects.btn_apply, mx, my) {
				if vx, vy, ok := popup_parse_values(popup); ok {
					popup_close(popup)
					return {handled = true, action = .Apply, value = vx, value_y = vy}
				}
				return {handled = true}
			}
			if layer.rect_contains(rects.btn_reset, mx, my) {
				popup_close(popup)
				return {handled = true, action = .Reset}
			}
			if layer.rect_contains(rects.btn_cancel, mx, my) {
				popup_close(popup)
				return {handled = true, action = .Cancel}
			}
			return {handled = true}
		}

		popup_close(popup)
		if e.button == .Right {
			return {
				handled   = true,
				action    = .Outside_Right_Click,
				click_pos = {mx, my},
			}
		}
		return {handled = true, action = .Cancel}

	case win.Event_Mouse_Move:
		rects := compute_popup_rects(anchor_screen, win_w, win_h, popup)
		if popup.selecting_text && !popup.style_only {
			is_y := popup.has_y && popup.focus_y
			ir := is_y ? rects.input_y : rects.input
			tbuf := is_y ? &popup.input_y : &popup.input
			caret_ptr := is_y ? &popup.caret_y : &popup.caret
			next_caret := layer.caret_from_click(
				text_atlas,
				layer.text_buf_str(tbuf),
				ir.x + POPUP_PAD_X,
				f32(e.x),
				POPUP_INPUT_EM,
			)
			if next_caret != caret_ptr^ {
				caret_ptr^ = next_caret
				return {handled = true, action = .Redraw}
			}
			return {handled = true}
		}
		if popup.mode == .Parts_Picker {
			mx := f32(e.x)
			my := f32(e.y)
			if popup.drag_part_pressed && popup.part_count > 1 {
				popup.drag_cur_y = my
				if !popup.drag_part_moved && abs(my - popup.drag_press_y) > 4.0 {
					popup.drag_part_moved = true
				}
				if popup.drag_part_moved {
					vis_rows := min(popup.part_count, PARTS_VISIBLE_ROWS)
					list_y0 := rects.part_row_btns[0].y
					list_bot := list_y0 + f32(vis_rows) * 29.0 - 3.0
					if popup.part_count > PARTS_VISIBLE_ROWS {
						if my < list_y0 && popup.part_scroll > 0 {
							popup.part_scroll -= 1
						}
						else if my > list_bot &&
						        popup.part_scroll < popup.part_count - PARTS_VISIBLE_ROWS {
							popup.part_scroll += 1
						}
					}
					pill_cy := (my - popup.drag_grab_dy) + 13.0
					rel_slot := pill_cy < list_y0 ? 0 : int((pill_cy - list_y0) / 29.0)
					rel_slot = clamp(rel_slot, 0, vis_rows - 1)
					popup.drag_part_dst = clamp(
						popup.part_scroll + rel_slot,
						0,
						popup.part_count - 1,
					)
					popup.hovered_part_row = popup.drag_part_dst
					popup.hovered_remove_idx = -1
					return {handled = true, action = .Redraw}
				}
				return {handled = true}
			}
			next_row := -2
			next_rem := -1
			next_add_btn := false
			next_add_preset := -1
			if popup.add_dropdown_open && layer.rect_contains(rects.add_sub_card, mx, my) {
				preset_cnt :: len(theory.Instrument_Preset)
				preset_vis := min(preset_cnt, ADD_PRESET_VISIBLE_ROWS)
				for slot in 0 ..< preset_vis {
					p_i := popup.add_scroll + slot
					if p_i >= preset_cnt {
						break
					}
					if layer.rect_contains(rects.add_preset_btns[slot], mx, my) {
						next_add_preset = p_i
						break
					}
				}
			}
			else if layer.rect_contains(rects.card, mx, my) {
				if popup.part_count > 1 {
					if layer.rect_contains(rects.part_full_btn, mx, my) {
						next_row = -1
					}
					else {
						vis_rows := min(popup.part_count, PARTS_VISIBLE_ROWS)
						for slot in 0 ..< vis_rows {
							p_idx := popup.part_scroll + slot
							if p_idx >= popup.part_count {
								break
							}
							if layer.rect_contains(rects.part_row_btns[slot], mx, my) {
								next_row = p_idx
								break
							}
							if layer.rect_contains(rects.part_rem_btns[slot], mx, my) {
								next_rem = p_idx
								break
							}
						}
					}
				}
				if layer.rect_contains(rects.btn_add_part, mx, my) {
					next_add_btn = true
					next_row = popup.part_count
				}
			}
			if next_row != popup.hovered_part_row ||
			   next_rem != popup.hovered_remove_idx ||
			   next_add_btn != popup.hovered_add_btn ||
			   next_add_preset != popup.hovered_add_preset {
				popup.hovered_part_row = next_row
				popup.hovered_remove_idx = next_rem
				popup.hovered_add_btn = next_add_btn
				popup.hovered_add_preset = next_add_preset
				return {handled = true, action = .Redraw}
			}
			return {}
		}
		if popup.mode == .Articulation_Picker {
			mx := f32(e.x)
			my := f32(e.y)
			next_hover := -1
			if layer.rect_contains(rects.card, mx, my) {
				for i in 0 ..< len(ARTICULATION_PICKER_KINDS) {
					if layer.rect_contains(rects.artic_btns[i], mx, my) {
						next_hover = i
						break
					}
				}
			}
			if next_hover != popup.hovered_style {
				popup.hovered_style = next_hover
				return {handled = true, action = .Redraw}
			}
			return {}
		}
		if popup.mode == .Dynamic_Picker {
			mx := f32(e.x)
			my := f32(e.y)
			next_hover := -1
			if layer.rect_contains(rects.card, mx, my) {
				for i in 0 ..< len(DYNAMIC_PICKER_KINDS) {
					if layer.rect_contains(rects.dyn_btns[i], mx, my) {
						next_hover = i
						break
					}
				}
			}
			if next_hover != popup.hovered_style {
				popup.hovered_style = next_hover
				return {handled = true, action = .Redraw}
			}
			return {}
		}
		if popup.has_styles {
			mx := f32(e.x)
			my := f32(e.y)
			next_hover := -1
			if layer.rect_contains(rects.card, mx, my) {
				for i in 0 ..< len(theory.Barline_Style) {
					if layer.rect_contains(rects.style_btns[i], mx, my) {
						next_hover = i
						break
					}
				}
			}
			if next_hover != popup.hovered_style {
				popup.hovered_style = next_hover
				return {handled = true, action = .Redraw}
			}
		}
		return {}

	case win.Event_Mouse_Up:
		if e.button == .Left && popup.mode == .Parts_Picker && popup.drag_part_pressed {
			mx := f32(e.x)
			my := f32(e.y)
			rects := compute_popup_rects(anchor_screen, win_w, win_h, popup)
			was_moved := popup.drag_part_moved
			src := popup.drag_part_src
			dst := popup.drag_part_dst
			popup.drag_part_pressed = false
			popup.drag_part_moved = false
			if was_moved {
				if src != dst &&
				   src >= 0 &&
				   src < popup.part_count &&
				   dst >= 0 &&
				   dst < popup.part_count {
					popup.hovered_part_row = dst
					return {
						handled       = true,
						action        = .Move_Part,
						move_part_src = src,
						move_part_dst = dst,
					}
				}
				return {handled = true, action = .Redraw}
			}
			slot := src - popup.part_scroll
			vis_rows := min(popup.part_count, PARTS_VISIBLE_ROWS)
			if slot >= 0 &&
			   slot < vis_rows &&
			   src >= 0 &&
			   src < popup.part_count &&
			   layer.rect_contains(rects.part_row_btns[slot], mx, my) {
				popup_close(popup)
				return {
					handled            = true,
					action             = .Select_Part_View,
					selected_part_view = src,
				}
			}
			return {handled = true, action = .Redraw}
		}
		if e.button == .Left && popup.selecting_text {
			popup.selecting_text = false
			return {handled = true}
		}
		return {}

	case win.Event_Mouse_Wheel:
		if popup.mode == .Parts_Picker {
			if e.dy != 0 {
				rects := compute_popup_rects(anchor_screen, win_w, win_h, popup)
				mouse := win.mouse_pos()
				if popup.add_dropdown_open &&
				   (layer.rect_contains(rects.add_sub_card, mouse.x, mouse.y) ||
					   !layer.rect_contains(rects.card, mouse.x, mouse.y)) {
					prev_sc := popup.add_scroll
					popup.add_scroll += e.dy > 0 ? -1 : 1
					popup_clamp_add_scroll(popup)
					return {
						handled = true,
						action  = popup.add_scroll != prev_sc ? .Redraw : .None,
					}
				}
				if popup.part_count > PARTS_VISIBLE_ROWS {
					prev_scroll := popup.part_scroll
					popup.part_scroll += e.dy > 0 ? -1 : 1
					popup_clamp_parts_scroll(popup)
					return {
						handled = true,
						action  = popup.part_scroll != prev_scroll ? .Redraw : .None,
					}
				}
			}
			return {handled = true}
		}
	}

	return {}
}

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
	if popup.is_offset_xy {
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
