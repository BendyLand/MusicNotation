package visuals

import "core:fmt"
import "core:strconv"
import "core:strings"
import "layer"
import "theory"
import win "window"

@(private = "file")
POPUP_CARD_W        :: f32(276.0)
@(private = "file")
POPUP_CARD_H_BASE   :: f32(122.0)
@(private = "file")
POPUP_CARD_H_PICKER :: f32(134.0)
@(private = "file")
POPUP_CARD_H_STYLES :: f32(208.0)
@(private = "file")
POPUP_INPUT_EM      :: f32(13.0)
@(private = "file")
POPUP_PAD_X         :: f32(8.0)

@(private = "file")
Popup_Rects :: struct {
	card:       layer.Rect,
	input:      layer.Rect,
	btn_dec:    layer.Rect,
	btn_inc:    layer.Rect,
	style_btns: [len(theory.Barline_Style)]layer.Rect,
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
	has_styles: bool,
	style_only: bool,
	from_toolbar: bool,
) -> Popup_Rects {
	card_h := style_only ? POPUP_CARD_H_PICKER : (has_styles ? POPUP_CARD_H_STYLES : POPUP_CARD_H_BASE)
	cx := from_toolbar ? (anchor_screen.x - POPUP_CARD_W) : (anchor_screen.x - POPUP_CARD_W * 0.5)
	cy := from_toolbar ? anchor_screen.y : (anchor_screen.y + 12.0)
	max_y := max(layer.TOOLBAR_H + 4.0, win_h - layer.STATUS_H - card_h - 6.0)
	if !from_toolbar && cy > max_y {
		cy = anchor_screen.y - card_h - 12.0
	}
	cx = clamp(cx, 8.0, max(8.0, win_w - POPUP_CARD_W - 8.0))
	cy = clamp(cy, layer.TOOLBAR_H + 4.0, max_y)

	action_y := has_styles ? (cy + 172.0) : (cy + 84.0)
	rects := Popup_Rects {
		card       = {cx, cy, POPUP_CARD_W, card_h},
		input      = {cx + 10.0, cy + 50.0, POPUP_CARD_W - 72.0, 26.0},
		btn_dec    = {cx + POPUP_CARD_W - 58.0, cy + 50.0, 22.0, 26.0},
		btn_inc    = {cx + POPUP_CARD_W - 32.0, cy + 50.0, 22.0, 26.0},
		btn_apply  = {cx + 10.0, action_y, 82.0, 26.0},
		btn_reset  = {cx + 98.0, action_y, 80.0, 26.0},
		btn_cancel = {cx + 184.0, action_y, 82.0, 26.0},
	}
	if has_styles {
		cols :: 5
		btn_w: f32 = 48.0
		btn_h: f32 = style_only ? 34.0 : 30.0
		gap_x: f32 = 4.0
		gap_y: f32 = style_only ? 6.0 : 4.0
		grid_y0 := style_only ? (cy + 48.0) : (cy + 98.0)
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
popup_set_value_str :: proc(popup: ^Layout_Popup, val: f32) {
	buf: [32]u8
	s := format_popup_val(buf[:], val)
	layer.text_buf_set(&popup.input, s)
	popup.sel_anchor = 0
	popup.caret = popup.input.len
}

@(private = "file")
popup_sel_range :: proc(popup: ^Layout_Popup) -> (lo, hi: int, has_sel: bool) {
	a := clamp(popup.sel_anchor, 0, popup.input.len)
	b := clamp(popup.caret, 0, popup.input.len)
	if a == b {
		return a, b, false
	}
	return min(a, b), max(a, b), true
}

popup_open :: proc(
	popup: ^Layout_Popup,
	title: string,
	cur_val, default_val, min_val, max_val: f32,
	anchor_world: [2]f32,
	has_styles: bool = false,
	cur_style: theory.Barline_Style = .Single_Thin,
) {
	popup^ = Layout_Popup {
		active           = true,
		cur_val          = cur_val,
		default_val      = default_val,
		min_val          = min_val,
		max_val          = max_val,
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
	popup_set_value_str(popup, cur_val)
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

popup_close :: proc(popup: ^Layout_Popup) {
	popup^ = {}
}

@(private = "file")
popup_parse_value :: proc(popup: ^Layout_Popup) -> (f32, bool) {
	trimmed := strings.trim_space(layer.text_buf_str(&popup.input))
	return strconv.parse_f32(trimmed)
}

@(private = "file")
popup_step_value :: proc(popup: ^Layout_Popup, delta: f32) {
	base, ok := popup_parse_value(popup)
	if !ok {
		base = popup.cur_val
	}
	next := clamp(base + delta, popup.min_val, popup.max_val)
	popup_set_value_str(popup, next)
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
	changed := false
	if lo, hi, has_sel := popup_sel_range(popup); has_sel {
		changed = layer.text_buf_delete_range(&popup.input, lo, hi)
		popup.caret = lo
		popup.sel_anchor = lo
	}
	if layer.text_buf_insert_ascii(&popup.input, &popup.caret, filtered[:n]) {
		popup.sel_anchor = popup.caret
		changed = true
	}
	return changed
}

@(private = "file")
popup_copy_to_clipboard :: proc(popup: ^Layout_Popup) {
	if lo, hi, has_sel := popup_sel_range(popup); has_sel {
		win.set_clipboard_text(string(popup.input.buf[lo:hi]))
	}
	else if popup.input.len > 0 {
		win.set_clipboard_text(layer.text_buf_str(&popup.input))
	}
}

@(private = "file")
popup_cut_to_clipboard :: proc(popup: ^Layout_Popup) -> bool {
	if lo, hi, has_sel := popup_sel_range(popup); has_sel {
		win.set_clipboard_text(string(popup.input.buf[lo:hi]))
		layer.text_buf_delete_range(&popup.input, lo, hi)
		popup.caret = lo
		popup.sel_anchor = lo
		return true
	}
	if popup.input.len > 0 {
		win.set_clipboard_text(layer.text_buf_str(&popup.input))
		popup.input.len = 0
		popup.caret = 0
		popup.sel_anchor = 0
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
		if e.ctrl {
			#partial switch e.key {
			case .A:
				popup.sel_anchor = 0
				popup.caret = popup.input.len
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
		case .Enter:
			if val, ok := popup_parse_value(popup); ok {
				popup_close(popup)
				return {handled = true, action = .Apply, value = val}
			}
			return {handled = true}
		case .Up:
			popup_step_value(popup, e.shift ? 5.0 : 1.0)
			return {handled = true, action = .Redraw}
		case .Down:
			popup_step_value(popup, e.shift ? -5.0 : -1.0)
			return {handled = true, action = .Redraw}
		case .Backspace:
			if lo, hi, has_sel := popup_sel_range(popup); has_sel {
				layer.text_buf_delete_range(&popup.input, lo, hi)
				popup.caret = lo
				popup.sel_anchor = lo
				return {handled = true, action = .Redraw}
			}
			if layer.text_buf_backspace(&popup.input, &popup.caret, e.ctrl) {
				popup.sel_anchor = popup.caret
				return {handled = true, action = .Redraw}
			}
			return {handled = true}
		case .Delete:
			if lo, hi, has_sel := popup_sel_range(popup); has_sel {
				layer.text_buf_delete_range(&popup.input, lo, hi)
				popup.caret = lo
				popup.sel_anchor = lo
				return {handled = true, action = .Redraw}
			}
			if layer.text_buf_delete(&popup.input, &popup.caret) {
				popup.sel_anchor = popup.caret
				return {handled = true, action = .Redraw}
			}
			return {handled = true}
		case .Left:
			if e.shift {
				if popup.caret > 0 {
					popup.caret -= 1
					return {handled = true, action = .Redraw}
				}
				return {handled = true}
			}
			if lo, _, has_sel := popup_sel_range(popup); has_sel {
				popup.caret = lo
				popup.sel_anchor = lo
				return {handled = true, action = .Redraw}
			}
			if popup.caret > 0 {
				popup.caret -= 1
				popup.sel_anchor = popup.caret
				return {handled = true, action = .Redraw}
			}
			return {handled = true}
		case .Right:
			if e.shift {
				if popup.caret < popup.input.len {
					popup.caret += 1
					return {handled = true, action = .Redraw}
				}
				return {handled = true}
			}
			if _, hi, has_sel := popup_sel_range(popup); has_sel {
				popup.caret = hi
				popup.sel_anchor = hi
				return {handled = true, action = .Redraw}
			}
			if popup.caret < popup.input.len {
				popup.caret += 1
				popup.sel_anchor = popup.caret
				return {handled = true, action = .Redraw}
			}
			return {handled = true}
		case .Home:
			popup.caret = 0
			if !e.shift {
				popup.sel_anchor = 0
			}
			return {handled = true, action = .Redraw}
		case .End:
			popup.caret = popup.input.len
			if !e.shift {
				popup.sel_anchor = popup.caret
			}
			return {handled = true, action = .Redraw}
		}
		return {handled = true}

	case win.Event_Mouse_Down:
		mx := f32(e.x)
		my := f32(e.y)
		rects := compute_popup_rects(
			anchor_screen,
			win_w,
			win_h,
			popup.has_styles,
			popup.style_only,
			popup.anchor_in_screen,
		)
		if layer.rect_contains(rects.card, mx, my) {
			if e.button != .Left {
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
				popup_step_value(popup, win.shift_held() ? -5.0 : -1.0)
				return {handled = true, action = .Redraw}
			}
			if layer.rect_contains(rects.btn_inc, mx, my) {
				popup_step_value(popup, win.shift_held() ? 5.0 : 1.0)
				return {handled = true, action = .Redraw}
			}
			if layer.rect_contains(rects.btn_apply, mx, my) {
				if val, ok := popup_parse_value(popup); ok {
					popup_close(popup)
					return {handled = true, action = .Apply, value = val}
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
		rects := compute_popup_rects(
			anchor_screen,
			win_w,
			win_h,
			popup.has_styles,
			popup.style_only,
			popup.anchor_in_screen,
		)
		if popup.selecting_text && !popup.style_only {
			next_caret := layer.caret_from_click(
				text_atlas,
				layer.text_buf_str(&popup.input),
				rects.input.x + POPUP_PAD_X,
				f32(e.x),
				POPUP_INPUT_EM,
			)
			if next_caret != popup.caret {
				popup.caret = next_caret
				return {handled = true, action = .Redraw}
			}
			return {handled = true}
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
	text_atlas: ^layer.Glyph_Atlas,
	anchor_screen: [2]f32,
	win_w, win_h: f32,
) {
	if !popup.active {
		return
	}
	rects := compute_popup_rects(
		anchor_screen,
		win_w,
		win_h,
		popup.has_styles,
		popup.style_only,
		popup.anchor_in_screen,
	)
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
	delta := popup.cur_val - popup.default_val
	info_str := fmt.bprintf(
		info_buf[:],
		"X: %.1f (%+.1f) | %.1f..%.1f pt",
		popup.cur_val,
		delta,
		popup.min_val,
		popup.max_val,
	)
	layer.draw_text(
		l,
		text_atlas,
		info_str,
		c.x + 10.0,
		c.y + 39.0,
		10.5,
		{0.68, 0.73, 0.80, 1.0},
	)

	ir := rects.input
	layer.draw_rect(l, ir, {0.09, 0.10, 0.13, 1.0})
	layer.draw_rect_outline(l, ir, 1.4, {0.28, 0.56, 0.95, 1.0})

	val_str := layer.text_buf_str(&popup.input)
	max_x := ir.x + ir.w - POPUP_PAD_X
	if lo, hi, has_sel := popup_sel_range(popup); has_sel {
		x0 := min(
			max_x,
			ir.x + POPUP_PAD_X + layer.measure_text(text_atlas, string(popup.input.buf[:lo]), POPUP_INPUT_EM),
		)
		x1 := min(
			max_x,
			ir.x + POPUP_PAD_X + layer.measure_text(text_atlas, string(popup.input.buf[:hi]), POPUP_INPUT_EM),
		)
		if x1 > x0 {
			layer.draw_rect(l, x0, ir.y + 4.0, x1 - x0, ir.h - 8.0, {0.22, 0.46, 0.82, 0.65})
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
		{0.96, 0.97, 0.99, 1.0},
	)
	cur := clamp(popup.caret, 0, popup.input.len)
	prefix_w := layer.measure_text(text_atlas, string(popup.input.buf[:cur]), POPUP_INPUT_EM)
	caret_x := min(max_x, ir.x + POPUP_PAD_X + prefix_w)
	layer.draw_rect(l, caret_x, ir.y + 5.0, 1.5, ir.h - 10.0, {0.42, 0.72, 1.0, 0.95})

	draw_popup_btn(l, text_atlas, "-", rects.btn_dec, false)
	draw_popup_btn(l, text_atlas, "+", rects.btn_inc, false)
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
