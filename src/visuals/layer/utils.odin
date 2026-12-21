package layer

rect_contains_xy :: proc(r: Rect, mx, my: f32) -> bool {
	return mx >= r.x && mx <= r.x + r.w && my >= r.y && my <= r.y + r.h
}

rect_contains_pt :: proc(r: Rect, pt: [2]f32) -> bool {
	return rect_contains_xy(r, pt.x, pt.y)
}

rect_contains :: proc {
	rect_contains_xy,
	rect_contains_pt,
}

rects_overlap :: proc(a, b: Rect) -> bool {
	return a.x <= b.x + b.w && a.x + a.w >= b.x && a.y <= b.y + b.h && a.y + a.h >= b.y
}

point_in_triangle :: proc(p, a, b, c: [2]f32) -> bool {
	cross :: proc(o, u, v: [2]f32) -> f32 {
		du := u - o
		dv := v - o
		return du.x * dv.y - du.y * dv.x
	}
	d1 := cross(p, a, b)
	d2 := cross(p, b, c)
	d3 := cross(p, c, a)
	has_neg := (d1 < 0) || (d2 < 0) || (d3 < 0)
	has_pos := (d1 > 0) || (d2 > 0) || (d3 > 0)
	return !(has_neg && has_pos)
}

screen_to_world :: proc(cam: Camera, win_w, win_h: f32, screen_pos: [2]f32) -> [2]f32 {
	return cam.pos + (screen_pos - {win_w, win_h} * 0.5) / cam.zoom
}

world_to_screen :: proc(cam: Camera, win_w, win_h: f32, world_pos: [2]f32) -> [2]f32 {
	return (world_pos - cam.pos) * cam.zoom + {win_w, win_h} * 0.5
}

canvas_axis_scroll_bounds :: proc(
	canvas_span, view_start, view_end, win_span, pad_px, zoom: f32,
) -> (
	lo, hi: f32,
	scrollable: bool,
) {
	safe_zoom := max(f32(0.05), zoom)
	inner_start := view_start + pad_px
	inner_end := max(inner_start, view_end - pad_px)
	inner_span := inner_end - inner_start
	content_px := canvas_span * safe_zoom
	if content_px <= inner_span + 0.5 {
		inner_mid := (view_start + view_end) * 0.5
		center := canvas_span * 0.5 - (inner_mid - win_span * 0.5) / safe_zoom
		return center, center, false
	}
	lo = (win_span * 0.5 - inner_start) / safe_zoom
	hi = canvas_span + (win_span * 0.5 - inner_end) / safe_zoom
	if hi < lo {
		mid := (lo + hi) * 0.5
		return mid, mid, false
	}
	return lo, hi, hi > lo + 0.001
}

fit_camera_to_canvas :: proc(
	focus_w, focus_h, canvas_w, canvas_h, win_w, win_h: f32,
) -> Camera {
	pad: f32 = 24.0
	avail_w := max(f32(120.0), win_w - pad * 2.0)
	avail_h := max(f32(120.0), win_h - TOOLBAR_H - STATUS_H - pad * 2.0)
	safe_fw := max(f32(1.0), focus_w)
	safe_fh := max(f32(1.0), focus_h)
	zoom := clamp(min(avail_w / safe_fw, avail_h / safe_fh), 0.25, 2.0)
	x_lo, _, _ := canvas_axis_scroll_bounds(canvas_w, 0.0, win_w, win_w, pad, zoom)
	y_lo, _, _ := canvas_axis_scroll_bounds(
		canvas_h,
		TOOLBAR_H,
		win_h - STATUS_H,
		win_h,
		pad,
		zoom,
	)
	return Camera{pos = {x_lo, y_lo}, zoom = zoom}
}

fit_camera_to_page :: proc(page: Page_Setup, win_w, win_h: f32) -> Camera {
	return fit_camera_to_canvas(
		page.width_pt,
		page.height_pt,
		page.width_pt,
		page.height_pt,
		win_w,
		win_h,
	)
}

step_scroll_clamped :: proc(cur, delta, lo, hi: f32) -> f32 {
	if delta < 0.0 {
		return max(min(lo, cur), cur + delta)
	}
	if delta > 0.0 {
		return min(max(hi, cur), cur + delta)
	}
	return cur
}

compute_scrollbar_thumb :: proc(
	track_pos, track_span, cam_val, lo, hi, view_px, total_px: f32,
) -> (
	thumb_pos, thumb_span: f32,
) {
	ratio := clamp(view_px / max(1.0, total_px), 0.03, 1.0)
	min_thumb := min(f32(28.0), track_span)
	thumb_span = clamp(track_span * ratio, min_thumb, track_span)
	t: f32 = hi > lo + 0.0001 ? clamp((cam_val - lo) / (hi - lo), 0.0, 1.0) : 0.0
	thumb_pos = track_pos + t * max(0.0, track_span - thumb_span)
	return thumb_pos, thumb_span
}

scrollbar_pos_to_cam :: proc(
	mouse_coord, grab_offset, track_pos, track_span, thumb_span, lo, hi: f32,
) -> f32 {
	travel := track_span - thumb_span
	if travel <= 0.5 || hi <= lo {
		return lo
	}
	t := clamp((mouse_coord - grab_offset - track_pos) / travel, 0.0, 1.0)
	return lo + t * (hi - lo)
}

default_page_setup :: proc() -> Page_Setup {
	return Page_Setup {
		width_pt = 612.0,
		height_pt = 792.0,
		margin_top = 72.0,
		margin_bottom = 72.0,
		margin_left = 72.0,
		margin_right = 54.0,
		staff_space_pt = 6.0,
	}
}

text_buf_set :: proc(tb: ^Text_Buf, s: string) {
	n := min(len(s), TEXT_BUF_MAX)
	for i in 0 ..< n {
		tb.buf[i] = s[i]
	}
	tb.len = n
}

text_buf_str :: proc(tb: ^Text_Buf) -> string {
	return string(tb.buf[:tb.len])
}

text_buf_insert_ascii :: proc(tb: ^Text_Buf, caret: ^int, bytes: []u8) -> bool {
	changed := false
	pos := clamp(caret^, 0, tb.len)
	for b in bytes {
		if b < 0x20 || b > 0x7E || tb.len >= TEXT_BUF_MAX {
			continue
		}
		for i := tb.len; i > pos; i -= 1 {
			tb.buf[i] = tb.buf[i - 1]
		}
		tb.buf[pos] = b
		tb.len += 1
		pos += 1
		changed = true
	}
	caret^ = pos
	return changed
}

text_buf_backspace :: proc(tb: ^Text_Buf, caret: ^int, delete_word: bool) -> bool {
	pos := clamp(caret^, 0, tb.len)
	if pos <= 0 {
		return false
	}
	start := pos - 1
	if delete_word {
		for start > 0 && tb.buf[start - 1] == ' ' {
			start -= 1
		}
		for start > 0 && tb.buf[start - 1] != ' ' {
			start -= 1
		}
	}
	removed := pos - start
	for i in start ..< tb.len - removed {
		tb.buf[i] = tb.buf[i + removed]
	}
	tb.len -= removed
	caret^ = start
	return true
}

text_buf_delete :: proc(tb: ^Text_Buf, caret: ^int) -> bool {
	pos := clamp(caret^, 0, tb.len)
	if pos >= tb.len {
		return false
	}
	for i in pos ..< tb.len - 1 {
		tb.buf[i] = tb.buf[i + 1]
	}
	tb.len -= 1
	return true
}

text_buf_delete_range :: proc(tb: ^Text_Buf, lo, hi: int) -> bool {
	start := clamp(lo, 0, tb.len)
	end := clamp(hi, start, tb.len)
	removed := end - start
	if removed <= 0 {
		return false
	}
	for i in start ..< tb.len - removed {
		tb.buf[i] = tb.buf[i + removed]
	}
	tb.len -= removed
	return true
}

format_int_glyphs :: proc(value: int, buf: ^[16]int) -> int {
	n := 0
	v := value
	if v == 0 {
		buf[0] = 0
		return 1
	}
	if v < 0 {
		buf[0] = 10 // '-'
		n = 1
		v = -v
	}
	start := n
	for v > 0 && n < len(buf) {
		buf[n] = v % 10
		v /= 10
		n += 1
	}
	for lo, hi := start, n - 1; lo < hi; lo, hi = lo + 1, hi - 1 {
		buf[lo], buf[hi] = buf[hi], buf[lo]
	}
	return n
}

glyph_advance :: proc(atlas: ^Glyph_Atlas, cp: rune, em_size: f32) -> f32 {
	if atlas == nil {
		return 0
	}
	if g, ok := atlas.glyphs[cp]; ok {
		return g.advance * em_size
	}
	return 0
}

text_baseline_yh :: proc(atlas: ^Glyph_Atlas, y, h, em_size: f32) -> f32 {
	return y + h * 0.5 + (atlas.ascent + atlas.descent) * 0.5 * em_size
}

text_baseline_bounds :: proc(atlas: ^Glyph_Atlas, r: Rect, em_size: f32) -> f32 {
	return text_baseline_yh(atlas, r.y, r.h, em_size)
}

text_baseline_in_rect :: proc {
	text_baseline_yh,
	text_baseline_bounds,
}

measure_int :: proc(value: int, pixel_size: f32) -> (w, h: f32) {
	buf: [16]int
	count := format_int_glyphs(value, &buf)
	return f32(count * 4 - 1) * pixel_size, 5.0 * pixel_size
}

measure_text :: proc(atlas: ^Glyph_Atlas, text: string, em_size: f32) -> f32 {
	w: f32 = 0.0
	for cp in text {
		w += glyph_advance(atlas, cp, em_size)
	}
	return w
}

caret_from_click :: proc(atlas: ^Glyph_Atlas, text: string, text_x, mx, em_size: f32) -> int {
	if mx <= text_x {
		return 0
	}
	cur_x := text_x
	for i in 0 ..< len(text) {
		adv := glyph_advance(atlas, rune(text[i]), em_size)
		if mx < cur_x + adv * 0.5 {
			return i
		}
		cur_x += adv
	}
	return len(text)
}
