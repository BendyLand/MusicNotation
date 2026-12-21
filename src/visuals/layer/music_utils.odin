package layer

import "../theory"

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

// Computes SMuFL articulation glyph placement opposite the stem/beam direction,
// ensuring marks inside the 5-line staff center inside a staff space (never on a staff line)
// while accents, marcatos, and two-part combined marks sit cleanly outside the staff.
articulation_placement :: proc(
	atlas: ^Glyph_Atlas,
	kind: theory.Articulation_Kind,
	min_step, max_step: int,
	stem_up: bool,
	cx, top_center_y, space, em_size: f32,
) -> (
	cp: rune,
	ox, oy, top_y, bot_y: f32,
	ok: bool,
) {
	above := !stem_up
	cp_val, has_cp := theory.articulation_glyph(kind, above)
	if !has_cp {
		return 0, 0.0, 0.0, 0.0, 0.0, false
	}

	has_metrics := false
	g: Glyph_Metrics
	if atlas != nil {
		g, has_metrics = atlas.glyphs[cp_val]
	}
	has_box := has_metrics && g.x1 > g.x0 && g.y1 > g.y0
	est_h := has_box ? ((g.y1 - g.y0) * em_size) : (theory.articulation_always_outside_staff(kind) ? space * 1.15 : space * 0.45)

	if has_box {
		ox = cx - (g.x0 + g.x1) * 0.5 * em_size
	}
	else {
		adv := atlas != nil ? glyph_advance(atlas, cp_val, em_size) : space * 0.8
		ox = cx - adv * 0.5
	}

	outside := theory.articulation_always_outside_staff(kind)
	adj_step := above ? (min_step - 2) : (max_step + 2)
	if !outside && adj_step >= 0 && adj_step <= 8 && adj_step % 2 == 0 {
		adj_step += above ? -1 : 1
	}

	if !outside && adj_step >= 1 && adj_step <= 7 {
		space_cy := top_center_y + f32(adj_step) * (space * 0.5)
		oy = has_box ? (space_cy - (g.y0 + g.y1) * 0.5 * em_size) : space_cy
		top_y = space_cy - est_h * 0.5
		bot_y = space_cy + est_h * 0.5
		return cp_val, ox, oy, top_y, bot_y, true
	}

	if above {
		note_top := top_center_y + f32(min_step) * (space * 0.5) - space * 0.55
		staff_top_clear := top_center_y - space * 0.42
		target_bot := min(staff_top_clear, note_top - space * 0.34)
		oy = has_box ? (target_bot - g.y1 * em_size) : (target_bot - est_h * 0.5)
		bot_y = target_bot
		top_y = target_bot - est_h
	}
	else {
		note_bot := top_center_y + f32(max_step) * (space * 0.5) + space * 0.55
		staff_bot_clear := top_center_y + 4.0 * space + space * 0.42
		target_top := max(staff_bot_clear, note_bot + space * 0.34)
		oy = has_box ? (target_top - g.y0 * em_size) : (target_top + est_h * 0.5)
		top_y = target_top
		bot_y = target_top + est_h
	}
	return cp_val, ox, oy, top_y, bot_y, true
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
