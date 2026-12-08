package layer

import "../theory"
import "core:fmt"
import "core:math"
import "core:mem"
import "core:os"
import "core:strings"
import gl "vendor:OpenGL"
import stbtt "vendor:stb/truetype"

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

atlas_create :: proc(
	path: string,
	codepoints: []rune,
	em_px: f32 = ATLAS_EM_PX,
) -> (
	atlas: Glyph_Atlas,
	ok: bool,
) {
	font_bytes, read_err := os.read_entire_file(path, context.allocator)
	if read_err != nil {
		fmt.eprintfln("Failed to read font file %s: %v", path, read_err)
		return {}, false
	}
	font: stbtt.fontinfo
	if !stbtt.InitFont(&font, raw_data(font_bytes), 0) {
		fmt.eprintfln("Failed to initialize font: %s", path)
		delete(font_bytes)
		return {}, false
	}
	atlas.font_bytes = font_bytes
	pixels := make([]u8, ATLAS_SIZE * ATLAS_SIZE)
	defer delete(pixels)
	atlas.glyphs = make(map[rune]Glyph_Metrics)
	scale := stbtt.ScaleForMappingEmToPixels(&font, em_px)
	ascent_i, descent_i, line_gap_i: i32
	stbtt.GetFontVMetrics(&font, &ascent_i, &descent_i, &line_gap_i)
	atlas.ascent = (f32(ascent_i) * scale) / em_px
	atlas.descent = (f32(descent_i) * scale) / em_px
	atlas.line_gap = (f32(line_gap_i) * scale) / em_px
	gap := 6
	pen_x := gap
	pen_y := gap
	row_h := 0
	for cp in codepoints {
		if cp in atlas.glyphs {
			continue
		}
		glyph_idx := stbtt.FindGlyphIndex(&font, cp)
		if glyph_idx == 0 {
			continue
		}
		adv_i, lsb_i: i32
		stbtt.GetGlyphHMetrics(&font, glyph_idx, &adv_i, &lsb_i)
		advance_em := (f32(adv_i) * scale) / em_px
		bm_w, bm_h, xoff, yoff: i32
		bitmap := stbtt.GetGlyphBitmap(&font, scale, scale, glyph_idx, &bm_w, &bm_h, &xoff, &yoff)
		if bitmap == nil || bm_w <= 0 || bm_h <= 0 {
			if bitmap != nil {
				stbtt.FreeBitmap(bitmap, nil)
			}
			atlas.glyphs[cp] = Glyph_Metrics {
				advance = advance_em,
			}
			continue
		}
		defer stbtt.FreeBitmap(bitmap, nil)
		w := int(bm_w)
		h := int(bm_h)
		if pen_x + w + gap > ATLAS_SIZE {
			pen_x = gap
			pen_y += row_h + gap
			row_h = 0
		}
		if pen_y + h + gap > ATLAS_SIZE {
			fmt.eprintfln("Glyph atlas full while packing U+%04X", cp)
			break
		}
		for row in 0 ..< h {
			dst_off := (pen_y + row) * ATLAS_SIZE + pen_x
			src_off := row * w
			mem.copy(&pixels[dst_off], mem.ptr_offset(bitmap, src_off), w)
		}
		atlas.glyphs[cp] = Glyph_Metrics {
			u0      = f32(pen_x) / f32(ATLAS_SIZE),
			v0      = f32(pen_y) / f32(ATLAS_SIZE),
			u1      = f32(pen_x + w) / f32(ATLAS_SIZE),
			v1      = f32(pen_y + h) / f32(ATLAS_SIZE),
			x0      = f32(xoff) / em_px,
			y0      = f32(yoff) / em_px,
			x1      = f32(xoff + bm_w) / em_px,
			y1      = f32(yoff + bm_h) / em_px,
			advance = advance_em,
		}
		pen_x += w + gap
		if h > row_h {
			row_h = h
		}
	}
	gl.GenTextures(1, &atlas.tex)
	gl.BindTexture(gl.TEXTURE_2D, atlas.tex)
	gl.PixelStorei(gl.UNPACK_ALIGNMENT, 1)
	gl.TexImage2D(
		gl.TEXTURE_2D,
		0,
		gl.R8,
		ATLAS_SIZE,
		ATLAS_SIZE,
		0,
		gl.RED,
		gl.UNSIGNED_BYTE,
		raw_data(pixels),
	)
	gl.GenerateMipmap(gl.TEXTURE_2D)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE)
	gl.BindTexture(gl.TEXTURE_2D, 0)
	return atlas, true
}

atlas_destroy :: proc(atlas: ^Glyph_Atlas) {
	if atlas.tex != 0 {
		gl.DeleteTextures(1, &atlas.tex)
		atlas.tex = 0
	}
	delete(atlas.glyphs)
	delete(atlas.font_bytes)
	atlas.font_bytes = nil
}

@(private = "file")
write_pdf_glyph :: proc(
	b: ^strings.Builder,
	font: ^stbtt.fontinfo,
	unit_scale: f32,
	page_h: f32,
	cmd: Pdf_Glyph,
) {
	glyph_idx := stbtt.FindGlyphIndex(font, cmd.cp)
	if glyph_idx == 0 {
		return
	}

	raw_verts: [^]stbtt.vertex
	num_verts := stbtt.GetGlyphShape(font, glyph_idx, &raw_verts)
	if num_verts <= 0 || raw_verts == nil {
		return
	}
	defer stbtt.FreeShape(font, raw_verts)

	sc := unit_scale * cmd.em_size
	origin := [2]f32{cmd.origin_x, page_h - cmd.origin_y}
	cur := origin
	has_path := false

	for v in raw_verts[:num_verts] {
		p := origin + {f32(v.x), f32(v.y)} * sc

		switch stbtt.vmove(v.type) {
		case .none:
		case .vmove:
			fmt.sbprintf(b, "%.3f %.3f m\n", p.x, p.y)
			cur = p
			has_path = true
		case .vline:
			fmt.sbprintf(b, "%.3f %.3f l\n", p.x, p.y)
			cur = p
			has_path = true
		case .vcurve:
			q := origin + {f32(v.cx), f32(v.cy)} * sc
			c1 := (cur + 2.0 * q) / 3.0
			c2 := (p + 2.0 * q) / 3.0
			fmt.sbprintf(b, "%.3f %.3f %.3f %.3f %.3f %.3f c\n", c1.x, c1.y, c2.x, c2.y, p.x, p.y)
			cur = p
			has_path = true
		case .vcubic:
			c1 := origin + {f32(v.cx), f32(v.cy)} * sc
			c2 := origin + {f32(v.cx1), f32(v.cy1)} * sc
			fmt.sbprintf(b, "%.3f %.3f %.3f %.3f %.3f %.3f c\n", c1.x, c1.y, c2.x, c2.y, p.x, p.y)
			cur = p
			has_path = true
		}
	}

	if has_path {
		strings.write_string(b, "f\n")
	}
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

fonts_create :: proc() -> (fonts: Fonts, ok: bool) {
	music, music_ok := atlas_create(MUSIC_FONT_PATH, theory.SMUFL_GLYPHS[:], ATLAS_EM_PX)
	if !music_ok {
		return {}, false
	}

	ascii: [95]rune
	for i in 0 ..< 95 {
		ascii[i] = rune(0x20 + i)
	}
	text, text_ok := atlas_create(TEXT_FONT_PATH, ascii[:], TEXT_ATLAS_EM_PX)
	if !text_ok {
		atlas_destroy(&music)
		return {}, false
	}

	italic, italic_ok := atlas_create(ITALIC_FONT_PATH, ascii[:], TEXT_ATLAS_EM_PX)
	if !italic_ok {
		atlas_destroy(&text)
		atlas_destroy(&music)
		return {}, false
	}

	fonts.music = music
	fonts.text = text
	fonts.italic = italic
	return fonts, true
}

fonts_destroy :: proc(fonts: ^Fonts) {
	atlas_destroy(&fonts.music)
	atlas_destroy(&fonts.text)
	atlas_destroy(&fonts.italic)
}

write_pdf_document :: proc(
	path: string,
	page: Page_Setup,
	page_count: int,
	cmds: []Pdf_Cmd,
) -> bool {
	n_pages := max(1, page_count)
	page_w := page.width_pt
	page_h := page.height_pt
	page_step_y := page_h + PAGE_GAP_PT

	streams := make([]strings.Builder, n_pages)
	cur_rgbs := make([][3]f32, n_pages)
	for i in 0 ..< n_pages {
		streams[i] = strings.builder_make()
		cur_rgbs[i] = {-1.0, -1.0, -1.0}
	}
	defer {
		for &sb in streams {
			strings.builder_destroy(&sb)
		}
		delete(streams)
		delete(cur_rgbs)
	}

	cur_font: stbtt.fontinfo
	cur_font_ptr: rawptr = nil
	cur_unit_scale: f32 = 0.0

	set_page_rgb :: proc(b: ^strings.Builder, cur: ^[3]f32, rgb: [3]f32) {
		if rgb != cur^ {
			fmt.sbprintf(b, "%.4f %.4f %.4f rg\n", rgb.r, rgb.g, rgb.b)
			cur^ = rgb
		}
	}

	for cmd in cmds {
		switch c in cmd {
		case Pdf_Rect:
			if c.w <= 0.0 || c.h <= 0.0 || c.color.a <= 0.0 {
				continue
			}
			p_idx := clamp(int(c.y / page_step_y), 0, n_pages - 1)
			local_y := c.y - f32(p_idx) * page_step_y
			set_page_rgb(&streams[p_idx], &cur_rgbs[p_idx], c.color.rgb)
			pdf_x := c.x
			pdf_y := page_h - (local_y + c.h)
			fmt.sbprintf(&streams[p_idx], "%.3f %.3f %.3f %.3f re f\n", pdf_x, pdf_y, c.w, c.h)

		case Pdf_Line:
			if c.thick <= 0.0 || c.color.a <= 0.0 {
				continue
			}
			dx := c.x1 - c.x0
			dy := c.y1 - c.y0
			seg_len := math.sqrt_f32(dx * dx + dy * dy)
			if seg_len <= 0.0001 {
				continue
			}
			p_idx := clamp(int(c.y0 / page_step_y), 0, n_pages - 1)
			y0_loc := page_h - (c.y0 - f32(p_idx) * page_step_y)
			y1_loc := page_h - (c.y1 - f32(p_idx) * page_step_y)
			p_dx := c.x1 - c.x0
			p_dy := y1_loc - y0_loc
			p_len := math.sqrt_f32(p_dx * p_dx + p_dy * p_dy)
			if p_len <= 0.0001 {
				continue
			}
			nx := (-p_dy / p_len) * (c.thick * 0.5)
			ny := (p_dx / p_len) * (c.thick * 0.5)
			set_page_rgb(&streams[p_idx], &cur_rgbs[p_idx], c.color.rgb)
			fmt.sbprintf(
				&streams[p_idx],
				"%.3f %.3f m %.3f %.3f l %.3f %.3f l %.3f %.3f l h f\n",
				c.x0 + nx,
				y0_loc + ny,
				c.x1 + nx,
				y1_loc + ny,
				c.x1 - nx,
				y1_loc - ny,
				c.x0 - nx,
				y0_loc - ny,
			)

		case Pdf_Beam:
			if c.thick <= 0.0 || c.x1 <= c.x0 || c.color.a <= 0.0 {
				continue
			}
			p_idx := clamp(int(c.y0 / page_step_y), 0, n_pages - 1)
			y0_top := page_h - (c.y0 - f32(p_idx) * page_step_y)
			y1_top := page_h - (c.y1 - f32(p_idx) * page_step_y)
			y0_bot := y0_top - c.thick
			y1_bot := y1_top - c.thick
			set_page_rgb(&streams[p_idx], &cur_rgbs[p_idx], c.color.rgb)
			fmt.sbprintf(
				&streams[p_idx],
				"%.3f %.3f m %.3f %.3f l %.3f %.3f l %.3f %.3f l h f\n",
				c.x0,
				y0_top,
				c.x1,
				y1_top,
				c.x1,
				y1_bot,
				c.x0,
				y0_bot,
			)

		case Pdf_Glyph:
			if c.color.a <= 0.0 || c.em_size <= 0.0 || len(c.font_bytes) == 0 {
				continue
			}
			fptr := raw_data(c.font_bytes)
			if fptr != cur_font_ptr {
				if !stbtt.InitFont(&cur_font, fptr, 0) {
					continue
				}
				cur_font_ptr = fptr
				cur_unit_scale = stbtt.ScaleForMappingEmToPixels(&cur_font, 1.0)
			}
			p_idx := clamp(int(c.origin_y / page_step_y), 0, n_pages - 1)
			local_cmd := c
			local_cmd.origin_y = c.origin_y - f32(p_idx) * page_step_y
			set_page_rgb(&streams[p_idx], &cur_rgbs[p_idx], c.color.rgb)
			write_pdf_glyph(&streams[p_idx], &cur_font, cur_unit_scale, page_h, local_cmd)
		}
	}

	pdf := strings.builder_make()
	defer strings.builder_destroy(&pdf)

	total_objs := 2 + n_pages * 2
	offsets := make([]int, total_objs + 1)
	defer delete(offsets)

	strings.write_string(&pdf, "%PDF-1.4\n%\xE2\xE3\xCF\xD3\n")

	offsets[1] = len(pdf.buf)
	strings.write_string(&pdf, "1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n")

	offsets[2] = len(pdf.buf)
	strings.write_string(&pdf, "2 0 obj\n<< /Type /Pages /Kids [")
	for p in 0 ..< n_pages {
		if p > 0 {
			strings.write_byte(&pdf, ' ')
		}
		fmt.sbprintf(&pdf, "%d 0 R", 3 + p * 2)
	}
	fmt.sbprintf(&pdf, "] /Count %d >>\nendobj\n", n_pages)

	for p in 0 ..< n_pages {
		page_obj := 3 + p * 2
		content_obj := 4 + p * 2
		content := strings.to_string(streams[p])

		offsets[page_obj] = len(pdf.buf)
		fmt.sbprintf(
			&pdf,
			"%d 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 %.3f %.3f] /Contents %d 0 R >>\nendobj\n",
			page_obj,
			page_w,
			page_h,
			content_obj,
		)

		offsets[content_obj] = len(pdf.buf)
		fmt.sbprintf(&pdf, "%d 0 obj\n<< /Length %d >>\nstream\n", content_obj, len(content))
		strings.write_string(&pdf, content)
		strings.write_string(&pdf, "\nendstream\nendobj\n")
	}

	xref_offset := len(pdf.buf)
	fmt.sbprintf(&pdf, "xref\n0 %d\n0000000000 65535 f \n", total_objs + 1)
	for i in 1 ..= total_objs {
		fmt.sbprintf(&pdf, "%010d 00000 n \n", offsets[i])
	}
	fmt.sbprintf(&pdf, "trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n", total_objs + 1)
	fmt.sbprintf(&pdf, "%d\n", xref_offset)
	strings.write_string(&pdf, "%%EOF\n")

	return os.write_entire_file(path, pdf.buf[:]) == nil
}
