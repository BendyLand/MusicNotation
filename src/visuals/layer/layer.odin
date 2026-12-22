package layer

import "../theory"
import "core:math"

@(private = "file")
eval_cubic_bezier :: proc "contextless" (p0, c1, c2, p3: [2]f32, t: f32) -> [2]f32 {
	u := 1.0 - t
	uu := u * u
	tt := t * t
	return (uu * u) * p0 + (3.0 * uu * t) * c1 + (3.0 * u * tt) * c2 + (tt * t) * p3
}

draw_curved_ribbon :: proc(
	l: ^Layer,
	x0, y0, x1, y1: f32,
	above: bool,
	arch_h, tip_thick, mid_thick: f32,
	color: [4]f32,
) {
	if color.a <= 0.0 || mid_thick <= 0.0 {
		return
	}
	dx := x1 - x0
	dy := y1 - y0
	span := math.sqrt_f32(dx * dx + dy * dy)
	if span <= 0.5 {
		return
	}
	p0 := [2]f32{x0, y0}
	p3 := [2]f32{x1, y1}
	ut := [2]f32{dx / span, dy / span}
	// Outward normal: points upward (-Y) when `above`, downward (+Y) when `!above` for left-to-right chords.
	out_n := above ? [2]f32{ut.y, -ut.x} : [2]f32{-ut.y, ut.x}

	eff_tip := clamp(tip_thick, 0.2, mid_thick)
	eff_arch := max(mid_thick * 0.55, arch_h)
	shoulder := clamp(0.25 - span * 0.00035, 0.16, 0.25)
	b1 := p0 + ut * (span * shoulder)
	b2 := p0 + ut * (span * (1.0 - shoulder))

	h_outer := (4.0 / 3.0) * (eff_arch + mid_thick * 0.5)
	h_inner := (4.0 / 3.0) * max(eff_tip * 0.5, eff_arch - mid_thick * 0.5)
	tip_n := out_n * (eff_tip * 0.5)
	outer_c1 := b1 + out_n * h_outer
	outer_c2 := b2 + out_n * h_outer
	inner_c1 := b1 + out_n * h_inner
	inner_c2 := b2 + out_n * h_inner

	if l.pdf_cmds != nil {
		append(
			l.pdf_cmds,
			Pdf_Curve {
				p0       = p0,
				p3       = p3,
				outer_c1 = outer_c1,
				outer_c2 = outer_c2,
				inner_c1 = inner_c1,
				inner_c2 = inner_c2,
				tip_n    = tip_n,
				color    = color,
			},
		)
		return
	}

	p0_out := p0 + tip_n
	p3_out := p3 + tip_n
	p0_in := p0 - tip_n
	p3_in := p3 - tip_n
	prev_out := p0_out
	prev_in := p0_in
	for step in 1 ..= CURVE_RIBBON_STEPS {
		t := f32(step) / f32(CURVE_RIBBON_STEPS)
		cur_out := eval_cubic_bezier(p0_out, outer_c1, outer_c2, p3_out, t)
		cur_in := eval_cubic_bezier(p0_in, inner_c1, inner_c2, p3_in, t)
		append(
			&l.verts,
			Vertex{prev_out, {0, 0}, color, 0.0, 0},
			Vertex{cur_out, {0, 0}, color, 0.0, 0},
			Vertex{cur_in, {0, 0}, color, 0.0, 0},
			Vertex{prev_out, {0, 0}, color, 0.0, 0},
			Vertex{cur_in, {0, 0}, color, 0.0, 0},
			Vertex{prev_in, {0, 0}, color, 0.0, 0},
		)
		prev_out = cur_out
		prev_in = cur_in
	}
}

draw_beam_segment :: proc(l: ^Layer, x0, y0, x1, y1, thick: f32, color: [4]f32) {
	if thick <= 0.0 || x1 <= x0 || color.a <= 0.0 {
		return
	}
	if l.pdf_cmds != nil {
		append(
			l.pdf_cmds,
			Pdf_Beam{x0 = x0, y0 = y0, x1 = x1, y1 = y1, thick = thick, color = color},
		)
		return
	}
	p0 := [2]f32{x0, y0}
	p1 := [2]f32{x1, y1}
	p2 := [2]f32{x1, y1 + thick}
	p3 := [2]f32{x0, y0 + thick}
	append(
		&l.verts,
		Vertex{p0, {0, 0}, color, 0.0, 0},
		Vertex{p1, {0, 0}, color, 0.0, 0},
		Vertex{p2, {0, 0}, color, 0.0, 0},
		Vertex{p0, {0, 0}, color, 0.0, 0},
		Vertex{p2, {0, 0}, color, 0.0, 0},
		Vertex{p3, {0, 0}, color, 0.0, 0},
	)
}

draw_hairpin :: proc(
	l: ^Layer,
	is_dim: bool,
	x0, x1, cy, left_open, right_open, thick: f32,
	color: [4]f32,
) {
	if x1 <= x0 + 0.5 || thick <= 0.0 {
		return
	}
	l_off := is_dim ? right_open : left_open
	r_off := is_dim ? left_open : right_open
	draw_line(l, x0, cy - l_off, x1, cy - r_off, thick, color)
	draw_line(l, x0, cy + l_off, x1, cy + r_off, thick, color)
}

draw_clef :: proc(
	l: ^Layer,
	atlas: ^Glyph_Atlas,
	clef: theory.Clef,
	x, top_center_y, space, em_size: f32,
	color: [4]f32,
) {
	@(static, rodata)
	clef_offsets := [theory.Clef]f32 {
		.Treble     = 3.0,
		.Treble_8vb = 3.0,
		.Bass       = 1.0,
		.Alto       = 2.0,
		.Tenor      = 1.0,
	}
	y := top_center_y + clef_offsets[clef] * space
	draw_glyph(l, atlas, theory.clef_glyph(clef), x, y, em_size, color)
}

draw_key_sig :: proc(
	l: ^Layer,
	atlas: ^Glyph_Atlas,
	clef: theory.Clef,
	fifths: i8,
	start_x, top_center_y, space, em_size: f32,
	color: [4]f32,
) -> f32 {
	@(static, rodata)
	sharp_steps := [theory.Clef][7]int {
		.Treble     = {0, 3, -1, 2, 5, 1, 4},
		.Treble_8vb = {0, 3, -1, 2, 5, 1, 4},
		.Bass       = {2, 5, 1, 4, 7, 3, 6},
		.Alto       = {1, 4, 0, 3, 6, 2, 5},
		.Tenor      = {6, 2, 5, 1, 4, 0, 3},
	}
	@(static, rodata)
	flat_steps := [theory.Clef][7]int {
		.Treble     = {4, 1, 5, 2, 6, 3, 7},
		.Treble_8vb = {4, 1, 5, 2, 6, 3, 7},
		.Bass       = {6, 3, 7, 4, 8, 5, 9},
		.Alto       = {5, 2, 6, 3, 7, 4, 8},
		.Tenor      = {3, 0, 4, 1, 5, 2, 6},
	}
	x := start_x
	count := min(abs(int(fifths)), 7)
	cp := fifths > 0 ? theory.SMUFL_ACCIDENTAL_SHARP : theory.SMUFL_ACCIDENTAL_FLAT
	steps := fifths > 0 ? sharp_steps[clef] : flat_steps[clef]
	for i in 0 ..< count {
		y := top_center_y + f32(steps[i]) * (space * 0.5)
		draw_glyph(l, atlas, cp, x, y, em_size, color)
		x += space * 1.05
	}
	return x
}

draw_rest :: proc(
	l: ^Layer,
	atlas: ^Glyph_Atlas,
	kind: theory.Note_Kind,
	dots: int,
	cx, top_center_y, space, em_size: f32,
	color: [4]f32,
) {
	cp := theory.rest_glyph(kind)
	ry := top_center_y + (kind == .Whole ? f32(1.0) : f32(2.0)) * space
	rw := glyph_advance(atlas, cp, em_size)
	rx := cx - rw * 0.5
	draw_glyph(l, atlas, cp, rx, ry, em_size, color)
	if dots > 0 {
		dot_y := top_center_y + 1.5 * space
		for d in 0 ..< dots {
			dot_x := rx + rw + space * (0.35 + f32(d) * 0.55)
			draw_glyph(l, atlas, theory.SMUFL_AUGMENTATION_DOT, dot_x, dot_y, em_size, color)
		}
	}
}

draw_note_symbol :: proc(
	l: ^Layer,
	atlas: ^Glyph_Atlas,
	kind: theory.Note_Kind,
	stem_up: bool,
	cx, cy, space: f32,
	color: [4]f32,
	dots: int = 0,
	on_line: bool = false,
	artic: theory.Articulation_Kind = .None,
) {
	em_size := space * 4.0
	head_cp := theory.notehead_glyph(kind)
	head_w := glyph_advance(atlas, head_cp, em_size)
	head_x := cx - head_w * 0.5
	draw_glyph(l, atlas, head_cp, head_x, cy, em_size, color)
	if dots > 0 {
		dot_y := on_line ? cy - space * 0.5 : cy
		for d in 0 ..< dots {
			dot_x := head_x + head_w + space * (0.35 + f32(d) * 0.55)
			draw_glyph(l, atlas, theory.SMUFL_AUGMENTATION_DOT, dot_x, dot_y, em_size, color)
		}
	}
	if kind != .Whole {
		stem_thick := max(0.7, space * 0.12)
		stem_len := space * 3.5
		stem_x: f32
		stem_top, stem_bot: f32
		if stem_up {
			stem_x = head_x + head_w - stem_thick
			stem_bot = cy - space * 0.14
			stem_top = cy - stem_len
		}
		else {
			stem_x = head_x
			stem_top = cy + space * 0.14
			stem_bot = cy + stem_len
		}
		draw_rect(l, stem_x, stem_top, stem_thick, stem_bot - stem_top, color)
		if flag_cp, has_flag := theory.flag_glyph(kind, stem_up); has_flag {
			tip_y := stem_up ? stem_top : stem_bot
			draw_glyph(l, atlas, flag_cp, stem_x, tip_y, em_size, color)
		}
	}
	if cp, has_cp := theory.articulation_glyph(artic, !stem_up); has_cp {
		g, has_g := atlas.glyphs[cp]
		has_box := has_g && g.x1 > g.x0 && g.y1 > g.y0
		ox := has_box ? (cx - (g.x0 + g.x1) * 0.5 * em_size) : (cx - glyph_advance(atlas, cp, em_size) * 0.5)
		oy: f32
		if !stem_up {
			target_bot := cy - space * 0.90
			oy = has_box ? (target_bot - g.y1 * em_size) : (target_bot - space * 0.35)
		}
		else {
			target_top := cy + space * 0.90
			oy = has_box ? (target_top - g.y0 * em_size) : (target_top + space * 0.35)
		}
		draw_glyph(l, atlas, cp, ox, oy, em_size, color)
	}
}

draw_time_num :: proc(
	l: ^Layer,
	atlas: ^Glyph_Atlas,
	n: i32,
	cx, cy, em_size: f32,
	color: [4]f32,
) {
	digits: [8]i32
	count := 0
	v := n
	if v <= 0 {
		digits[0] = 0
		count = 1
	}
	else {
		for v > 0 && count < len(digits) {
			digits[count] = v % 10
			v /= 10
			count += 1
		}
	}
	total_w := measure_time_num(atlas, n, em_size)
	x := cx - total_w * 0.5
	for i := count - 1; i >= 0; i -= 1 {
		cp := theory.SMUFL_TIME_SIG_0 + rune(digits[i])
		draw_glyph(l, atlas, cp, x, cy, em_size, color)
		x += glyph_advance(atlas, cp, em_size)
	}
}

draw_time_sig :: proc(
	l: ^Layer,
	atlas: ^Glyph_Atlas,
	ts: theory.Rational,
	x, top_center_y, space, em_size: f32,
	color: [4]f32,
) {
	num_w := measure_time_num(atlas, ts.num, em_size)
	den_w := measure_time_num(atlas, ts.den, em_size)
	cx := x + max(num_w, den_w) * 0.5
	draw_time_num(l, atlas, ts.num, cx, top_center_y + 1.0 * space, em_size, color)
	draw_time_num(l, atlas, ts.den, cx, top_center_y + 3.0 * space, em_size, color)
}

draw_ledger_lines_range :: proc(
	l: ^Layer,
	cx, top_center_y: f32,
	min_step, max_step: int,
	head_w, space, line_thick: f32,
	color: [4]f32,
) {
	ledger_w := head_w + space * 0.75
	ledger_thick := line_thick * 1.15
	x := cx - ledger_w * 0.5
	for st := -2; st >= min_step; st -= 2 {
		ly := top_center_y + f32(st) * (space * 0.5) - ledger_thick * 0.5
		draw_rect(l, x, ly, ledger_w, ledger_thick, color)
	}
	for st := 10; st <= max_step; st += 2 {
		ly := top_center_y + f32(st) * (space * 0.5) - ledger_thick * 0.5
		draw_rect(l, x, ly, ledger_w, ledger_thick, color)
	}
}

draw_ledger_lines_step :: proc(
	l: ^Layer,
	cx, top_center_y: f32,
	staff_step: int,
	head_w, space, line_thick: f32,
	color: [4]f32,
) {
	draw_ledger_lines_range(l, cx, top_center_y, staff_step, staff_step, head_w, space, line_thick, color)
}

draw_ledger_lines :: proc {
	draw_ledger_lines_range,
	draw_ledger_lines_step,
}

draw_barline_strokes :: proc(
	l: ^Layer,
	style: theory.Barline_Style,
	left_x, top_y, span_h, space: f32,
	color: [4]f32,
) {
	w0, w1, w2, gap_w, dot_span, is_dashed, dots_left, _ := theory.barline_spec(style, space)
	if w0 <= 0.0 || span_h <= 0.0 {
		return
	}
	cur_x := left_x + (dots_left ? dot_span : 0.0)
	if is_dashed {
		draw_dashed_vline(
			l,
			cur_x,
			top_y,
			w0,
			span_h,
			max(1.6, space * 0.68),
			max(1.1, space * 0.44),
			color,
		)
	}
	else {
		draw_rect(l, cur_x, top_y, w0, span_h, color)
	}
	cur_x += w0
	if w1 > 0.0 {
		cur_x += gap_w
		draw_rect(l, cur_x, top_y, w1, span_h, color)
		cur_x += w1
	}
	if w2 > 0.0 {
		cur_x += gap_w
		draw_rect(l, cur_x, top_y, w2, span_h, color)
	}
}

draw_barline_dots :: proc(
	l: ^Layer,
	atlas: ^Glyph_Atlas,
	style: theory.Barline_Style,
	left_x, top_center_y, space, em_size: f32,
	color: [4]f32,
) {
	w0, w1, w2, gap_w, dot_span, _, dots_left, dots_right := theory.barline_spec(style, space)
	if (!dots_left && !dots_right) || atlas == nil || w0 <= 0.0 {
		return
	}
	strokes_x0 := left_x + (dots_left ? dot_span : 0.0)
	strokes_w := w0 + (w1 > 0.0 ? (gap_w + w1) : 0.0) + (w2 > 0.0 ? (gap_w + w2) : 0.0)
	dot_w := max(space * 0.36, glyph_advance(atlas, theory.SMUFL_AUGMENTATION_DOT, em_size))
	y1 := top_center_y + 1.5 * space
	y2 := top_center_y + 2.5 * space
	if dots_left {
		dx := strokes_x0 - space * 0.42 - dot_w
		draw_glyph(l, atlas, theory.SMUFL_AUGMENTATION_DOT, dx, y1, em_size, color)
		draw_glyph(l, atlas, theory.SMUFL_AUGMENTATION_DOT, dx, y2, em_size, color)
	}
	if dots_right {
		dx := strokes_x0 + strokes_w + space * 0.42
		draw_glyph(l, atlas, theory.SMUFL_AUGMENTATION_DOT, dx, y1, em_size, color)
		draw_glyph(l, atlas, theory.SMUFL_AUGMENTATION_DOT, dx, y2, em_size, color)
	}
}

draw_articulation :: proc(
	l: ^Layer,
	atlas: ^Glyph_Atlas,
	kind: theory.Articulation_Kind,
	min_step, max_step: int,
	stem_up: bool,
	cx, top_center_y, space, em_size: f32,
	color: [4]f32,
) {
	if cp, ox, oy, _, _, ok := articulation_placement(
		atlas,
		kind,
		min_step,
		max_step,
		stem_up,
		cx,
		top_center_y,
		space,
		em_size,
	); ok {
		draw_glyph(l, atlas, cp, ox, oy, em_size, color)
	}
}

draw_entry :: proc(
	l: ^Layer,
	atlas: ^Glyph_Atlas,
	entry: ^theory.Entry,
	clef: theory.Clef,
	bar_acc: ^theory.Bar_Accidental_State,
	cx, top_center_y, space, line_thick, em_size: f32,
	color: [4]f32,
	diatonic_delta: int = 0,
	chromatic_delta: int = 0,
	beamed: bool = false,
	beam_stem_x: f32 = 0.0,
	beam_stem_top: f32 = 0.0,
	beam_stem_bot: f32 = 0.0,
	beam_stem_thick: f32 = 0.0,
	beam_stem_up: bool = false,
) {
	kind, dots := theory.classify_duration(entry.duration)
	if len(entry.notes) == 0 {
		draw_rest(l, atlas, kind, dots, cx, top_center_y, space, em_size, color)
		return
	}
	min_step := max(int)
	max_step := min(int)
	for note in entry.notes {
		disp_p := theory.transpose_pitch(note.pitch, diatonic_delta, chromatic_delta)
		st := theory.pitch_to_staff_step(disp_p, clef)
		if st < min_step {min_step = st}
		if st > max_step {max_step = st}
	}
	head_cp := theory.notehead_glyph(kind)
	head_w := glyph_advance(atlas, head_cp, em_size)
	head_x := cx - head_w * 0.5
	stem_up, stem_x, stem_top, stem_bot, stem_thick := stem_geometry(
		min_step,
		max_step,
		head_x,
		head_w,
		top_center_y,
		space,
	)
	draw_ledger_lines(l, cx, top_center_y, min_step, max_step, head_w, space, line_thick, color)
	for note in entry.notes {
		disp_note := note
		disp_note.pitch = theory.transpose_pitch(note.pitch, diatonic_delta, chromatic_delta)
		st := theory.pitch_to_staff_step(disp_note.pitch, clef)
		cy := top_center_y + f32(st) * (space * 0.5)
		draw_glyph(l, atlas, head_cp, head_x, cy, em_size, color)
		if theory.should_draw_accidental(bar_acc, disp_note) {
			acc_cp := theory.accidental_glyph(disp_note.pitch.alter)
			acc_w := glyph_advance(atlas, acc_cp, em_size)
			draw_glyph(l, atlas, acc_cp, head_x - acc_w - space * 0.25, cy, em_size, color)
		}
		if dots > 0 {
			dot_y := (st % 2 == 0) ? cy - space * 0.5 : cy
			for d in 0 ..< dots {
				dot_x := head_x + head_w + space * (0.35 + f32(d) * 0.55)
				draw_glyph(l, atlas, theory.SMUFL_AUGMENTATION_DOT, dot_x, dot_y, em_size, color)
			}
		}
	}
	if kind != theory.Note_Kind.Whole {
		if beamed {
			if beam_stem_bot > beam_stem_top {
				draw_rect(
					l,
					beam_stem_x,
					beam_stem_top,
					beam_stem_thick,
					beam_stem_bot - beam_stem_top,
					color,
				)
			}
		}
		else {
			draw_rect(l, stem_x, stem_top, stem_thick, stem_bot - stem_top, color)
			if flag_cp, has_flag := theory.flag_glyph(kind, stem_up); has_flag {
				tip_y := stem_up ? stem_top : stem_bot
				draw_glyph(l, atlas, flag_cp, stem_x, tip_y, em_size, color)
			}
		}
	}
	if entry.articulation != .None {
		eff_stem_up := beamed ? beam_stem_up : stem_up
		draw_articulation(
			l,
			atlas,
			entry.articulation,
			min_step,
			max_step,
			eff_stem_up,
			cx,
			top_center_y,
			space,
			em_size,
			color,
		)
	}
}
