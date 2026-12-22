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

draw_tie_icon :: proc(
	l: ^Layer,
	music_atlas: ^Glyph_Atlas,
	r: Rect,
	color: [4]f32,
) {
	cx := r.x + r.w * 0.5
	note_y := r.y + r.h * 0.44
	head_em: f32 = 12.0
	note_col := [4]f32{color.r, color.g, color.b, color.a * 0.88}
	dx: f32 = 6.2
	draw_glyph_centered(l, music_atlas, theory.SMUFL_NOTEHEAD_BLACK, cx - dx, note_y, head_em, note_col)
	draw_glyph_centered(l, music_atlas, theory.SMUFL_NOTEHEAD_BLACK, cx + dx, note_y, head_em, note_col)
	draw_curved_ribbon(
		l,
		cx - dx + 0.8,
		note_y + 3.0,
		cx + dx - 0.8,
		note_y + 3.0,
		false,
		3.8,
		0.45,
		1.55,
		color,
	)
}

draw_phrase_icon :: proc(
	l: ^Layer,
	music_atlas: ^Glyph_Atlas,
	italic_atlas: ^Glyph_Atlas,
	kind: theory.Phrase_Kind,
	r: Rect,
	color: [4]f32,
	compact: bool = false,
) {
	cx := r.x + r.w * 0.5
	note_col := [4]f32{color.r, color.g, color.b, color.a * 0.78}
	if kind == .Portamento {
		x0 := cx - (compact ? f32(6.5) : f32(10.5))
		x1 := cx + (compact ? f32(5.5) : f32(10.5))
		y0 := r.y + r.h * (compact ? f32(0.66) : f32(0.70))
		y1 := r.y + r.h * (compact ? f32(0.32) : f32(0.34))
		head_em: f32 = compact ? 11.0 : 13.5
		draw_glyph_centered(l, music_atlas, theory.SMUFL_NOTEHEAD_BLACK, x0, y0, head_em, note_col)
		draw_glyph_centered(l, music_atlas, theory.SMUFL_NOTEHEAD_BLACK, x1, y1, head_em, note_col)
		draw_line(l, x0 + 2.8, y0 - 1.6, x1 - 2.8, y1 + 1.6, compact ? 1.35 : 1.6, color)
		if !compact && italic_atlas != nil {
			draw_text(l, italic_atlas, "port.", cx - 12.0, r.y + r.h * 0.42, 8.8, color)
		}
		return
	}

	below := kind == .Slur_Below
	dx := compact ? f32(6.6) : f32(11.0)
	y_left := r.y + r.h * (below ? f32(0.42) : f32(0.64))
	y_right := r.y + r.h * (below ? f32(0.36) : f32(0.56))
	head_em: f32 = compact ? 11.0 : 13.5
	draw_glyph_centered(
		l,
		music_atlas,
		theory.SMUFL_NOTEHEAD_BLACK,
		cx - dx + (compact ? -0.8 : 0.0),
		y_left,
		head_em,
		note_col,
	)
	draw_glyph_centered(
		l,
		music_atlas,
		theory.SMUFL_NOTEHEAD_BLACK,
		cx + dx + (compact ? -0.8 : 0.0),
		y_right,
		head_em,
		note_col,
	)
	arc_off: f32 = below ? 3.2 : -3.2
	draw_curved_ribbon(
		l,
		cx - dx + (compact ? -0.8 : 0.0),
		y_left + arc_off,
		cx + dx + (compact ? -0.8 : 0.0),
		y_right + arc_off,
		!below,
		compact ? 4.2 : 5.6,
		0.45,
		compact ? 1.55 : 1.85,
		color,
	)
}
