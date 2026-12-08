package layer

import "../theory"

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

key_sig_width :: proc(fifths: int, space: f32) -> f32 {
	return f32(min(abs(fifths), 7)) * space * 1.05
}

augmentation_dots_span :: proc(dots: int, space: f32) -> f32 {
	if dots <= 0 {
		return 0.0
	}
	return space * (0.45 + f32(dots) * 0.55)
}

barline_bounds :: proc(
	boundary_x, sys_right_x, thin_w, total_w: f32,
	is_sys_end, is_opening, dots_left, dots_right: bool,
) -> (
	left_x, right_x, center_x: f32,
) {
	eff_w := max(thin_w, total_w)
	if is_opening {
		left_x = boundary_x
		right_x = left_x + eff_w
	}
	else if is_sys_end {
		right_x = sys_right_x
		left_x = right_x - eff_w
	}
	else if dots_left && dots_right {
		center_x = boundary_x + thin_w * 0.5
		left_x = center_x - eff_w * 0.5
		right_x = center_x + eff_w * 0.5
		return left_x, right_x, center_x
	}
	else if dots_right {
		left_x = boundary_x
		right_x = left_x + eff_w
	}
	else {
		right_x = boundary_x + thin_w
		left_x = right_x - eff_w
	}
	center_x = (left_x + right_x) * 0.5
	return left_x, right_x, center_x
}

stem_geometry :: proc(
	min_step, max_step: int,
	head_x, head_w, top_center_y, space: f32,
) -> (
	stem_up: bool,
	stem_x, stem_top, stem_bot, stem_thick: f32,
) {
	stem_up = (max_step - 4) > (4 - min_step)
	stem_thick = max(0.7, space * 0.12)
	stem_len := space * 3.5
	mid_y := top_center_y + 2.0 * space
	high_y := top_center_y + f32(min_step) * (space * 0.5)
	low_y := top_center_y + f32(max_step) * (space * 0.5)
	if stem_up {
		stem_x = head_x + head_w - stem_thick
		stem_bot = low_y - space * 0.14
		stem_top = min(high_y - stem_len, mid_y)
	}
	else {
		stem_x = head_x
		stem_top = high_y + space * 0.14
		stem_bot = max(low_y + stem_len, mid_y)
	}
	return stem_up, stem_x, stem_top, stem_bot, stem_thick
}

fit_camera_to_page :: proc(page: Page_Setup, win_w, win_h: f32) -> Camera {
	avail_w := max(f32(120.0), win_w - 48.0)
	avail_h := max(f32(120.0), win_h - TOOLBAR_H - STATUS_H - 48.0)
	zoom := clamp(min(avail_w / page.width_pt, avail_h / page.height_pt), 0.25, 2.0)
	return Camera{pos = {page.width_pt * 0.5, page.height_pt * 0.5}, zoom = zoom}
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

measure_time_num :: proc(atlas: ^Glyph_Atlas, n: i32, em_size: f32) -> f32 {
	if n <= 0 {
		return glyph_advance(atlas, theory.SMUFL_TIME_SIG_0, em_size)
	}
	w: f32 = 0
	v := n
	for v > 0 {
		d := v % 10
		w += glyph_advance(atlas, theory.SMUFL_TIME_SIG_0 + rune(d), em_size)
		v /= 10
	}
	return w
}
