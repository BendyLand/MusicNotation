package visuals

import "core:fmt"
import "core:strconv"
import "core:strings"
import "layer"
import "score"
import win "window"

@(private = "file")
POPUP_CARD_W   :: f32(232.0)
@(private = "file")
POPUP_CARD_H   :: f32(122.0)
@(private = "file")
POPUP_INPUT_EM :: f32(13.0)
@(private = "file")
POPUP_PAD_X    :: f32(8.0)

@(private = "file")
Popup_Rects :: struct {
	card:       layer.Rect,
	input:      layer.Rect,
	btn_dec:    layer.Rect,
	btn_inc:    layer.Rect,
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

@(private = "file")
compute_popup_rects :: proc(
	popup: Layout_Popup,
	cam: layer.Camera,
	win_w, win_h: f32,
) -> Popup_Rects {
	anchor_s := layer.world_to_screen(cam, win_w, win_h, popup.anchor_world)
	cx := anchor_s.x - POPUP_CARD_W * 0.5
	cy := anchor_s.y + 12.0
	max_y := max(layer.TOOLBAR_H + 6.0, win_h - layer.STATUS_H - POPUP_CARD_H - 6.0)
	if cy > max_y {
		cy = anchor_s.y - POPUP_CARD_H - 12.0
	}
	cx = clamp(cx, 8.0, max(8.0, win_w - POPUP_CARD_W - 8.0))
	cy = clamp(cy, layer.TOOLBAR_H + 6.0, max_y)

	return Popup_Rects {
		card       = {cx, cy, POPUP_CARD_W, POPUP_CARD_H},
		input      = {cx + 10.0, cy + 50.0, POPUP_CARD_W - 72.0, 26.0},
		btn_dec    = {cx + POPUP_CARD_W - 58.0, cy + 50.0, 22.0, 26.0},
		btn_inc    = {cx + POPUP_CARD_W - 32.0, cy + 50.0, 22.0, 26.0},
		btn_apply  = {cx + 10.0, cy + 84.0, 70.0, 26.0},
		btn_reset  = {cx + 86.0, cy + 84.0, 66.0, 26.0},
		btn_cancel = {cx + 158.0, cy + 84.0, 64.0, 26.0},
	}
}

open_layout_popup :: proc(
	popup: ^Layout_Popup,
	s: ^score.Score,
	atlas: ^layer.Glyph_Atlas,
	target: score.Layout_Target,
) -> bool {
	metrics, ok := score.layout_target_metrics(s, atlas, target)
	if !ok {
		return false
	}
	popup^ = Layout_Popup {
		active       = true,
		target       = target,
		cur_val      = metrics.cur_val,
		default_val  = metrics.default_val,
		min_val      = metrics.min_val,
		max_val      = metrics.max_val,
		anchor_world = metrics.world_pos,
	}
	popup_set_value_str(popup, metrics.cur_val)
	return true
}

close_layout_popup :: proc(popup: ^Layout_Popup) {
	popup^ = {}
}

@(private = "file")
popup_commit_value :: proc(
	popup: ^Layout_Popup,
	s: ^score.Score,
	atlas: ^layer.Glyph_Atlas,
) -> bool {
	trimmed := strings.trim_space(layer.text_buf_str(&popup.input))
	val, ok := strconv.parse_f32(trimmed)
	if !ok {
		return false
	}
	changed := score.apply_layout_target_value(s, atlas, popup.target, val)
	if changed {
		score.save_score(s)
	}
	close_layout_popup(popup)
	return true
}

@(private = "file")
popup_step_value :: proc(popup: ^Layout_Popup, delta: f32) {
	trimmed := strings.trim_space(layer.text_buf_str(&popup.input))
	base, ok := strconv.parse_f32(trimmed)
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

handle_layout_popup_event :: proc(
	event: win.Event,
	popup: ^Layout_Popup,
	s: ^score.Score,
	fonts: ^layer.Fonts,
	cam: layer.Camera,
	win_w, win_h: f32,
) -> (
	handled: bool,
	redraw: bool,
) {
	if !popup.active {
		return false, false
	}

	#partial switch e in event {
	case win.Event_Text_Input:
		if win.ctrl_held() {
			return true, false
		}
		text := e.text
		return true, popup_insert_numeric_bytes(popup, text[:e.len])

	case win.Event_Key_Down:
		if e.ctrl {
			#partial switch e.key {
			case .A:
				popup.sel_anchor = 0
				popup.caret = popup.input.len
				return true, true
			case .C, .Insert:
				popup_copy_to_clipboard(popup)
				return true, false
			case .X:
				return true, popup_cut_to_clipboard(popup)
			case .V:
				return true, popup_paste_from_clipboard(popup)
			}
		}
		if e.shift {
			if e.key == .Insert {
				return true, popup_paste_from_clipboard(popup)
			}
			if e.key == .Delete {
				return true, popup_cut_to_clipboard(popup)
			}
		}
		#partial switch e.key {
		case .Escape:
			close_layout_popup(popup)
			return true, true
		case .Enter:
			if popup_commit_value(popup, s, &fonts.music) {
				return true, true
			}
			return true, false
		case .Up:
			popup_step_value(popup, e.shift ? 5.0 : 1.0)
			return true, true
		case .Down:
			popup_step_value(popup, e.shift ? -5.0 : -1.0)
			return true, true
		case .Backspace:
			if lo, hi, has_sel := popup_sel_range(popup); has_sel {
				layer.text_buf_delete_range(&popup.input, lo, hi)
				popup.caret = lo
				popup.sel_anchor = lo
				return true, true
			}
			if layer.text_buf_backspace(&popup.input, &popup.caret, e.ctrl) {
				popup.sel_anchor = popup.caret
				return true, true
			}
			return true, false
		case .Delete:
			if lo, hi, has_sel := popup_sel_range(popup); has_sel {
				layer.text_buf_delete_range(&popup.input, lo, hi)
				popup.caret = lo
				popup.sel_anchor = lo
				return true, true
			}
			if layer.text_buf_delete(&popup.input, &popup.caret) {
				popup.sel_anchor = popup.caret
				return true, true
			}
			return true, false
		case .Left:
			if e.shift {
				if popup.caret > 0 {
					popup.caret -= 1
					return true, true
				}
				return true, false
			}
			if lo, _, has_sel := popup_sel_range(popup); has_sel {
				popup.caret = lo
				popup.sel_anchor = lo
				return true, true
			}
			if popup.caret > 0 {
				popup.caret -= 1
				popup.sel_anchor = popup.caret
				return true, true
			}
			return true, false
		case .Right:
			if e.shift {
				if popup.caret < popup.input.len {
					popup.caret += 1
					return true, true
				}
				return true, false
			}
			if _, hi, has_sel := popup_sel_range(popup); has_sel {
				popup.caret = hi
				popup.sel_anchor = hi
				return true, true
			}
			if popup.caret < popup.input.len {
				popup.caret += 1
				popup.sel_anchor = popup.caret
				return true, true
			}
			return true, false
		case .Home:
			popup.caret = 0
			if !e.shift {
				popup.sel_anchor = 0
			}
			return true, true
		case .End:
			popup.caret = popup.input.len
			if !e.shift {
				popup.sel_anchor = popup.caret
			}
			return true, true
		}
		return true, false

	case win.Event_Mouse_Down:
		mx := f32(e.x)
		my := f32(e.y)
		rects := compute_popup_rects(popup^, cam, win_w, win_h)
		if layer.rect_contains(rects.card, mx, my) {
			if e.button != .Left {
				return true, false
			}
			if layer.rect_contains(rects.input, mx, my) {
				if e.clicks >= 2 {
					popup.sel_anchor = 0
					popup.caret = popup.input.len
					popup.selecting_text = false
					return true, true
				}
				next_caret := layer.caret_from_click(
					&fonts.text,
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
				return true, true
			}
			if layer.rect_contains(rects.btn_dec, mx, my) {
				popup_step_value(popup, win.shift_held() ? -5.0 : -1.0)
				return true, true
			}
			if layer.rect_contains(rects.btn_inc, mx, my) {
				popup_step_value(popup, win.shift_held() ? 5.0 : 1.0)
				return true, true
			}
			if layer.rect_contains(rects.btn_apply, mx, my) {
				popup_commit_value(popup, s, &fonts.music)
				return true, true
			}
			if layer.rect_contains(rects.btn_reset, mx, my) {
				if score.reset_layout_target(s, &fonts.music, popup.target) {
					score.save_score(s)
				}
				close_layout_popup(popup)
				return true, true
			}
			if layer.rect_contains(rects.btn_cancel, mx, my) {
				close_layout_popup(popup)
				return true, true
			}
			return true, false
		}

		// Click outside closes the current popup; right-clicking another box opens it directly
		close_layout_popup(popup)
		if e.button == .Right && my > layer.TOOLBAR_H && my < win_h - layer.STATUS_H {
			world := layer.screen_to_world(cam, win_w, win_h, {mx, my})
			box_target := score.hit_test_layout_box(s, &fonts.music, world)
			if box_target.kind != .None {
				open_layout_popup(popup, s, &fonts.music, box_target)
			}
		}
		return true, true

	case win.Event_Mouse_Move:
		if popup.selecting_text {
			rects := compute_popup_rects(popup^, cam, win_w, win_h)
			next_caret := layer.caret_from_click(
				&fonts.text,
				layer.text_buf_str(&popup.input),
				rects.input.x + POPUP_PAD_X,
				f32(e.x),
				POPUP_INPUT_EM,
			)
			if next_caret != popup.caret {
				popup.caret = next_caret
				return true, true
			}
			return true, false
		}
		return false, false

	case win.Event_Mouse_Up:
		if e.button == .Left && popup.selecting_text {
			popup.selecting_text = false
			return true, false
		}
		return false, false
	}

	return false, false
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

draw_layout_popup :: proc(
	l: ^layer.Layer,
	popup: ^Layout_Popup,
	fonts: ^layer.Fonts,
	cam: layer.Camera,
	win_w, win_h: f32,
) {
	if !popup.active {
		return
	}
	text_atlas := &fonts.text
	rects := compute_popup_rects(popup^, cam, win_w, win_h)
	c := rects.card

	// Drop shadow + card container
	layer.draw_rect(l, c.x + 3.0, c.y + 4.0, c.w, c.h, {0.0, 0.0, 0.0, 0.44})
	layer.draw_rect(l, c, {0.14, 0.15, 0.18, 0.98})
	layer.draw_rect_outline(l, c, 1.2, {0.30, 0.58, 0.96, 0.95})

	title_buf: [64]u8
	title_str: string
	if popup.target.kind == .Note_Handle {
		title_str = fmt.bprintf(
			title_buf[:],
			"Note Position (Bar %d, #%d)",
			popup.target.measure_idx + 1,
			popup.target.entry_idx + 1,
		)
	}
	else {
		title_str = fmt.bprintf(
			title_buf[:],
			"Bar %d Barline / Width",
			popup.target.measure_idx + 1,
		)
	}
	layer.draw_text(
		l,
		text_atlas,
		title_str,
		c.x + 10.0,
		c.y + 20.0,
		12.0,
		{0.95, 0.97, 1.0, 1.0},
	)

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

	// Numeric input box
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
	draw_popup_btn(l, text_atlas, "Apply", rects.btn_apply, true)
	draw_popup_btn(l, text_atlas, "Reset", rects.btn_reset, false)
	draw_popup_btn(l, text_atlas, "Cancel", rects.btn_cancel, false)
}
