package visuals

import "core:fmt"
import "core:strconv"
import "core:strings"
import "layer"
import "theory"
import win "window"

@(private = "file")
POPUP_CARD_W            :: f32(276.0)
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
	artic_btns: [len(ARTICULATION_PICKER_KINDS)]layer.Rect,
	btn_apply:  layer.Rect,
	btn_reset:  layer.Rect,
	btn_cancel: layer.Rect,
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
	card_h: f32
	if is_dyn {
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
	cx := anchor_screen.x - POPUP_CARD_W * 0.5
	if from_toolbar && anchor_screen.x > win_w * 0.65 {
		cx = anchor_screen.x - POPUP_CARD_W
	}
	cy := from_toolbar ? anchor_screen.y : (anchor_screen.y + 12.0)
	min_cy := from_toolbar ? (BTN_ROW1_Y + BTN_SIZE + 4.0) : (layer.TOOLBAR_H + 4.0)
	max_y := max(min_cy, win_h - layer.STATUS_H - card_h - 6.0)
	if !from_toolbar && cy > max_y {
		cy = anchor_screen.y - card_h - 12.0
	}
	cx = clamp(cx, 8.0, max(8.0, win_w - POPUP_CARD_W - 8.0))
	cy = clamp(cy, min_cy, max_y)

	action_y := popup.has_styles ? (cy + 172.0) : (popup.has_y ? (cy + 134.0) : (cy + 84.0))
	rects := Popup_Rects {
		card       = {cx, cy, POPUP_CARD_W, card_h},
		input      = {cx + 10.0, cy + 50.0, POPUP_CARD_W - 72.0, 26.0},
		btn_dec    = {cx + POPUP_CARD_W - 58.0, cy + 50.0, 22.0, 26.0},
		btn_inc    = {cx + POPUP_CARD_W - 32.0, cy + 50.0, 22.0, 26.0},
		input_y    = {cx + 10.0, cy + 98.0, POPUP_CARD_W - 72.0, 26.0},
		btn_dec_y  = {cx + POPUP_CARD_W - 58.0, cy + 98.0, 22.0, 26.0},
		btn_inc_y  = {cx + POPUP_CARD_W - 32.0, cy + 98.0, 22.0, 26.0},
		btn_apply  = {cx + 10.0, action_y, 82.0, 26.0},
		btn_reset  = {cx + 98.0, action_y, 80.0, 26.0},
		btn_cancel = {cx + 184.0, action_y, 82.0, 26.0},
	}
	if is_dyn {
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
		if layer.rect_contains(rects.card, mx, my) {
			if e.button != .Left {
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
		if e.button == .Left && popup.selecting_text {
			popup.selecting_text = false
			return {handled = true}
		}
		return {}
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
