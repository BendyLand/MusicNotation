package layer

import "../theory"

draw_barline_icon :: proc(
	l: ^Layer,
	style: theory.Barline_Style,
	cx, top_y, h: f32,
	color: [4]f32,
) {
	if h <= 0.0 {
		return
	}
	if style == .Invisible {
		faint := [4]f32{color.r, color.g, color.b, color.a * 0.42}
		draw_dashed_vline(l, cx - 0.6, top_y, 1.2, h, max(1.6, h * 0.16), max(1.6, h * 0.18), faint)
		return
	}
	unit := max(2.8, h * 0.24)
	w0, w1, w2, gap_w, _, is_dashed, dots_left, dots_right := theory.barline_spec(style, unit)
	dot_sz := max(1.9, unit * 0.44)
	dot_pad := unit * 0.38
	dot_extra := dot_pad + dot_sz
	strokes_w := w0 + (w1 > 0.0 ? (gap_w + w1) : 0.0) + (w2 > 0.0 ? (gap_w + w2) : 0.0)
	total_w := strokes_w + (dots_left ? dot_extra : 0.0) + (dots_right ? dot_extra : 0.0)
	left_x := cx - total_w * 0.5
	strokes_x0 := left_x + (dots_left ? dot_extra : 0.0)

	cur_x := strokes_x0
	if is_dashed {
		draw_dashed_vline(l, cur_x, top_y, w0, h, max(2.0, h * 0.22), max(1.5, h * 0.16), color)
	}
	else {
		draw_rect(l, cur_x, top_y, w0, h, color)
	}
	cur_x += w0
	if w1 > 0.0 {
		cur_x += gap_w
		draw_rect(l, cur_x, top_y, w1, h, color)
		cur_x += w1
	}
	if w2 > 0.0 {
		cur_x += gap_w
		draw_rect(l, cur_x, top_y, w2, h, color)
	}

	y1 := top_y + h * 0.375 - dot_sz * 0.5
	y2 := top_y + h * 0.625 - dot_sz * 0.5
	if dots_left {
		dx := strokes_x0 - dot_pad - dot_sz
		draw_rect(l, dx, y1, dot_sz, dot_sz, color)
		draw_rect(l, dx, y2, dot_sz, dot_sz, color)
	}
	if dots_right {
		dx := cur_x + dot_pad
		draw_rect(l, dx, y1, dot_sz, dot_sz, color)
		draw_rect(l, dx, y2, dot_sz, dot_sz, color)
	}
}

draw_dynamic_icon :: proc(
	l: ^Layer,
	music_atlas: ^Glyph_Atlas,
	italic_atlas: ^Glyph_Atlas,
	kind: theory.Dynamic_Kind,
	r: Rect,
	color: [4]f32,
) {
	cx := r.x + r.w * 0.5
	cy := r.y + r.h * 0.5
	if cp, has_cp := theory.dynamic_glyph(kind); has_cp {
		em: f32 = (kind == .PPP || kind == .FFF) ? 24.0 : 28.0
		draw_glyph_centered(l, music_atlas, cp, cx, cy, em, color)
		return
	}
	if theory.dynamic_is_hairpin(kind) {
		pad_x: f32 = 8.0
		draw_hairpin(
			l,
			kind == .Hairpin_Dim,
			r.x + pad_x,
			r.x + r.w - pad_x,
			cy,
			0.0,
			5.5,
			1.5,
			color,
		)
		return
	}
	label := theory.dynamic_written_text(kind)
	if len(label) > 0 && italic_atlas != nil {
		em: f32 = kind == .Written_Decresc ? 10.5 : 12.0
		draw_text_centered(l, italic_atlas, label, r, em, color)
	}
}

draw_articulation_icon :: proc(
	l: ^Layer,
	music_atlas: ^Glyph_Atlas,
	kind: theory.Articulation_Kind,
	r: Rect,
	color: [4]f32,
	compact: bool = false,
) {
	cx := r.x + r.w * 0.5
	if compact {
		// Toolbar button icon: prominent centered articulation mark over a subtle notehead
		cp, has_cp := theory.articulation_glyph(kind, true)
		if !has_cp {
			cp = theory.SMUFL_ARTIC_ACCENT_ABOVE
		}
		art_em: f32 = theory.articulation_always_outside_staff(kind) ? 18.5 : 22.0
		draw_glyph_centered(l, music_atlas, cp, cx - 1.2, r.y + r.h * 0.34, art_em, color)
		head_em: f32 = 12.5
		note_col := [4]f32{color.r, color.g, color.b, color.a * 0.80}
		draw_glyph_centered(
			l,
			music_atlas,
			theory.SMUFL_NOTEHEAD_BLACK,
			cx - 1.2,
			r.y + r.h * 0.72,
			head_em,
			note_col,
		)
		return
	}

	// Picker grid tile icon: miniature stem-down notehead at bottom with SMuFL articulation above
	cp, has_cp := theory.articulation_glyph(kind, true)
	if !has_cp {
		return
	}
	art_em: f32 = 24.0
	is_two_part :=
		kind == .Tenuto_Staccato ||
		kind == .Accent_Staccato ||
		kind == .Marcato_Staccato ||
		kind == .Tenuto_Accent ||
		kind == .Marcato_Tenuto
	art_cy := is_two_part ? (r.y + r.h * 0.31) : (r.y + r.h * 0.34)
	draw_glyph_centered(l, music_atlas, cp, cx, art_cy, art_em, color)

	note_col := [4]f32{color.r, color.g, color.b, color.a * 0.62}
	note_cy := r.y + r.h * 0.70
	head_em: f32 = 14.5
	head_w := max(4.2, glyph_advance(music_atlas, theory.SMUFL_NOTEHEAD_BLACK, head_em))
	draw_glyph_centered(l, music_atlas, theory.SMUFL_NOTEHEAD_BLACK, cx, note_cy, head_em, note_col)
	draw_rect(l, cx - head_w * 0.5, note_cy, 1.1, r.y + r.h - 3.5 - note_cy, note_col)
}
