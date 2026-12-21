package score

import "../layer"
import "../theory"

@(private = "file")
mid_measure_sig_width :: proc(
	space, ts_w: f32,
	key_changed: bool,
	cur_fifths: int,
	time_changed: bool,
) -> f32 {
	if !key_changed && !time_changed {
		return 0.0
	}
	w := space * 0.6
	if key_changed && cur_fifths != 0 {
		w += layer.key_sig_width(cur_fifths, space) + space * 0.5
	}
	if time_changed {
		w += ts_w + space * 0.6
	}
	return w
}

entry_drag_bounds :: proc(
	spans: []Entry_Span,
	target_idx: int,
	notes_x0, usable_w, space: f32,
) -> (
	lo_x, hi_x: f32,
) {
	n := len(spans)
	if target_idx < 0 || target_idx >= n {
		return notes_x0, notes_x0 + usable_w
	}
	left_anchor := notes_x0
	left_clear := space * 0.55 + spans[target_idx].left_ext
	if target_idx > 0 {
		left_anchor = spans[target_idx - 1].cx
		left_clear = spans[target_idx - 1].right_ext + space * 0.35 + spans[target_idx].left_ext
	}

	right_anchor := notes_x0 + usable_w
	right_clear := space * 0.55 + spans[target_idx].right_ext
	if target_idx + 1 < n {
		right_anchor = spans[target_idx + 1].cx
		right_clear = spans[target_idx + 1].left_ext + space * 0.35 + spans[target_idx].right_ext
	}

	return neighbor_corridor_bounds(left_anchor, left_clear, right_anchor, right_clear)
}

entry_handle_geometry :: proc(
	entry: ^theory.Entry,
	clef: theory.Clef,
	staff_y, line_thick, space: f32,
	d_to_written, c_to_written: int,
	beam_stem: Entry_Beam_Stem = {},
) -> (
	handle_y, note_top_y: f32,
) {
	top_center_y := staff_y + line_thick * 0.5
	if len(entry.notes) == 0 {
		return staff_y - space * 1.25, staff_y
	}
	min_step := max(int)
	max_step := min(int)
	for note in entry.notes {
		disp_p := theory.transpose_pitch(note.pitch, d_to_written, c_to_written)
		st := theory.pitch_to_staff_step(disp_p, clef)
		if st < min_step {min_step = st}
		if st > max_step {max_step = st}
	}
	high_y := top_center_y + f32(min_step) * (space * 0.5)
	note_top_y = high_y - space * 0.55
	kind, _ := theory.classify_duration(entry.duration)
	eff_stem_up := (max_step - 4) > (4 - min_step)
	if kind != .Whole {
		if beam_stem.beamed {
			eff_stem_up = beam_stem.stem_up
			if beam_stem.stem_up {
				note_top_y = min(note_top_y, beam_stem.overhead_y)
			}
		}
		else {
			stem_up, _, stem_top, _, _ := layer.stem_geometry(
				min_step,
				max_step,
				0.0,
				space,
				top_center_y,
				space,
			)
			eff_stem_up = stem_up
			if stem_up {
				note_top_y = min(note_top_y, stem_top)
			}
		}
	}
	if entry.articulation != .None && !eff_stem_up {
		if _, _, _, art_top, _, ok := layer.articulation_placement(
			nil,
			entry.articulation,
			min_step,
			max_step,
			eff_stem_up,
			0.0,
			top_center_y,
			space,
			space * 4.0,
		); ok {
			note_top_y = min(note_top_y, art_top)
		}
	}
	handle_y = min(staff_y - space * 1.25, note_top_y - space * 0.90)
	return handle_y, note_top_y
}

entry_handle_y :: proc(
	entry: ^theory.Entry,
	clef: theory.Clef,
	staff_y, line_thick, space: f32,
	d_to_written, c_to_written: int,
	beam_stem: Entry_Beam_Stem = {},
) -> f32 {
	hy, _ := entry_handle_geometry(
		entry,
		clef,
		staff_y,
		line_thick,
		space,
		d_to_written,
		c_to_written,
		beam_stem,
	)
	return hy
}

// ---------------------------------------------------------------------------
// Read-only staff, voice, system & score layout computations

staff_measure_notes_bounds :: proc(
	staff: ^Staff,
	m_idx, sys_start_m: int,
	bar_x, bar_w, space: f32,
	tr_diatonic, tr_chromatic: i8,
	display_transposed: bool,
	atlas: ^layer.Glyph_Atlas,
	right_inset: f32 = 0.0,
	left_inset: f32 = 0.0,
) -> (
	notes_x0, usable_w: f32,
) {
	notes_x0 = bar_x + left_inset
	if m_idx > sys_start_m && m_idx < len(staff.measures) {
		sm := &staff.measures[m_idx]
		prev_meta := staff.measures[m_idx - 1].meta
		tr := theory.Transposition{diatonic = tr_diatonic, chromatic = tr_chromatic}
		_, _, cur_key := theory.effective_transposition(tr, sm.meta.key_sig, display_transposed)
		_, _, prev_key := theory.effective_transposition(tr, prev_meta.key_sig, display_transposed)
		key_changed := cur_key != prev_key
		time_changed := sm.meta.time_sig != prev_meta.time_sig
		ts_w: f32 = 0.0
		if time_changed {
			em_size := space * 4.0
			ts := sm.meta.time_sig
			ts_w = max(
				layer.measure_time_num(atlas, ts.num, em_size),
				layer.measure_time_num(atlas, ts.den, em_size),
			)
		}
		notes_x0 = (bar_x + left_inset) + mid_measure_sig_width(
			space,
			ts_w,
			key_changed,
			int(cur_key),
			time_changed,
		)
	}
	usable_w = max(space * 2.0, (bar_x + bar_w - right_inset) - notes_x0)
	return notes_x0, usable_w
}

compute_voice_entry_spans :: proc(
	entries: []theory.Entry,
	notes_x0, usable_w, space: f32,
	cap: theory.Rational,
	clef: theory.Clef,
	written_key: i8,
	d_to_written, c_to_written: int,
	atlas: ^layer.Glyph_Atlas,
	out: []Entry_Span,
) -> int {
	n := min(len(entries), len(out))
	if n <= 0 {
		return 0
	}
	em_size := space * 4.0
	bar_acc := theory.bar_accidentals_init(written_key)
	used := theory.voice_duration_sum(entries[:n])
	effective_cap := theory.rational_cmp(used, cap) > 0 ? used : cap
	cap_f := max(f32(0.03125), theory.rational_to_f32(effective_cap))
	cur_off := theory.Rational{0, 1}
	any_custom := false
	beam_groups: [MAX_VOICE_ENTRIES]int
	theory.compute_entry_beam_groups(entries[:n], cap, beam_groups[:n])

	for i in 0 ..< n {
		entry := &entries[i]
		kind, dots := theory.classify_duration(entry.duration)
		dot_span := layer.augmentation_dots_span(dots, space)
		l_ext: f32 = 0.0
		r_ext: f32 = 0.0
		if len(entry.notes) == 0 {
			rw := layer.glyph_advance(atlas, theory.rest_glyph(kind), em_size)
			l_ext = rw * 0.5
			r_ext = rw * 0.5 + dot_span
		}
		else {
			head_w := layer.glyph_advance(atlas, theory.notehead_glyph(kind), em_size)
			l_ext = head_w * 0.5
			r_ext = head_w * 0.5
			min_step := max(int)
			max_step := min(int)
			for note in entry.notes {
				disp_p := theory.transpose_pitch(note.pitch, d_to_written, c_to_written)
				st := theory.pitch_to_staff_step(disp_p, clef)
				if st < min_step {min_step = st}
				if st > max_step {max_step = st}
			}
			stem_up, _, _, _, _ := layer.stem_geometry(
				min_step,
				max_step,
				0.0,
				head_w,
				0.0,
				space,
			)
			if stem_up && beam_groups[i] < 0 {
				if _, has_flag := theory.flag_glyph(kind, true); has_flag {
					r_ext = max(r_ext, head_w * 0.5 + space * 0.75)
				}
			}
			for note in entry.notes {
				disp_note := note
				disp_note.pitch = theory.transpose_pitch(note.pitch, d_to_written, c_to_written)
				if theory.should_draw_accidental(&bar_acc, disp_note) {
					acc_cp := theory.accidental_glyph(disp_note.pitch.alter)
					acc_w := layer.glyph_advance(atlas, acc_cp, em_size)
					l_ext = max(l_ext, head_w * 0.5 + acc_w + space * 0.25)
				}
			}
			if dots > 0 {
				r_ext = max(r_ext, head_w * 0.5 + dot_span)
			}
		}

		off_f := clamp(theory.rational_to_f32(cur_off), 0.0, cap_f)
		beat_u := off_f / cap_f
		if abs(entry.x_offset) >= 0.0005 {
			any_custom = true
		}
		out[i] = Entry_Span {
			cx        = measure_u_to_x(notes_x0, usable_w, space, beat_u + entry.x_offset),
			left_ext  = l_ext,
			right_ext = r_ext,
		}
		cur_off = theory.rational_add(cur_off, entry.duration)
	}

	if any_custom {
		for i in 0 ..< n {
			if abs(entries[i].x_offset) >= 0.0005 {
				lo_x, hi_x := entry_drag_bounds(out[:n], i, notes_x0, usable_w, space)
				out[i].cx = clamp(out[i].cx, lo_x, hi_x)
			}
		}
		for i := n - 1; i >= 0; i -= 1 {
			if abs(entries[i].x_offset) >= 0.0005 {
				lo_x, hi_x := entry_drag_bounds(out[:n], i, notes_x0, usable_w, space)
				out[i].cx = clamp(out[i].cx, lo_x, hi_x)
			}
		}
	}

	return n
}

compute_voice_beams :: proc(
	entries: []theory.Entry,
	spans: []Entry_Span,
	time_sig: theory.Rational,
	clef: theory.Clef,
	top_center_y, space: f32,
	d_to_written, c_to_written: int,
	atlas: ^layer.Glyph_Atlas,
	out_stems: []Entry_Beam_Stem,
	out_segments: []Beam_Segment,
) -> int {
	n := min(len(entries), len(spans), len(out_stems), MAX_VOICE_ENTRIES)
	for i in 0 ..< n {
		out_stems[i] = {}
	}
	if n < 2 {
		return 0
	}

	group_ids: [MAX_VOICE_ENTRIES]int
	group_cnt := theory.compute_entry_beam_groups(entries[:n], time_sig, group_ids[:n])
	if group_cnt <= 0 {
		return 0
	}

	onsets: [MAX_VOICE_ENTRIES]theory.Rational
	cur_off := theory.Rational{0, 1}
	for i in 0 ..< n {
		onsets[i] = cur_off
		cur_off = theory.rational_add(cur_off, entries[i].duration)
	}

	em_size := space * 4.0
	stem_thick := max(0.7, space * 0.12)
	beam_thick := space * 0.50
	beam_gap := space * 0.25
	beam_stride := beam_thick + beam_gap
	mid_y := top_center_y + 2.0 * space

	lvl: [MAX_VOICE_ENTRIES]int
	stem_x: [MAX_VOICE_ENTRIES]f32
	high_y: [MAX_VOICE_ENTRIES]f32
	low_y: [MAX_VOICE_ENTRIES]f32

	seg_cnt := 0
	idx := 0
	for idx < n {
		gid := group_ids[idx]
		if gid < 0 {
			idx += 1
			continue
		}
		g0 := idx
		g1 := idx + 1
		for g1 < n && group_ids[g1] == gid {
			g1 += 1
		}
		idx = g1
		m := g1 - g0
		if m < 2 {
			continue
		}

		max_lvl := 1
		up_dist := min(int)
		down_dist := min(int)
		step_sum := 0

		for k in 0 ..< m {
			e := &entries[g0 + k]
			kind, _ := theory.classify_duration(e.duration)
			lk := max(1, theory.beam_level(kind))
			lvl[k] = lk
			max_lvl = max(max_lvl, lk)

			min_st := max(int)
			max_st := min(int)
			for note in e.notes {
				wp := theory.transpose_pitch(note.pitch, d_to_written, c_to_written)
				st := theory.pitch_to_staff_step(wp, clef)
				min_st = min(min_st, st)
				max_st = max(max_st, st)
				step_sum += (st - 4)
			}
			up_dist = max(up_dist, 4 - min_st)
			down_dist = max(down_dist, max_st - 4)
			high_y[k] = top_center_y + f32(min_st) * (space * 0.5)
			low_y[k] = top_center_y + f32(max_st) * (space * 0.5)
		}

		stem_up := (down_dist != up_dist) ? (down_dist > up_dist) : (step_sum > 0)

		for k in 0 ..< m {
			i := g0 + k
			kind, _ := theory.classify_duration(entries[i].duration)
			head_w := layer.glyph_advance(atlas, theory.notehead_glyph(kind), em_size)
			head_x := spans[i].cx - head_w * 0.5
			stem_x[k] = stem_up ? (head_x + head_w - stem_thick) : head_x
		}

		span_dx := max(0.001, stem_x[m - 1] - stem_x[0])
		anchor_0 := stem_up ? high_y[0] : low_y[0]
		anchor_last := stem_up ? high_y[m - 1] : low_y[m - 1]
		raw_dy := (anchor_last - anchor_0) * 0.5

		if m >= 3 {
			lo_end := min(anchor_0, anchor_last)
			hi_end := max(anchor_0, anchor_last)
			for k in 1 ..< m - 1 {
				ak := stem_up ? high_y[k] : low_y[k]
				if ak < lo_end - 0.01 || ak > hi_end + 0.01 {
					raw_dy = 0.0
					break
				}
			}
		}

		max_dy := min(m == 2 ? space * 1.15 : space * 1.45, span_dx * 0.20)
		slope_dy := clamp(raw_dy, -max_dy, max_dy)
		slope_per_pt := slope_dy / span_dx

		stack_h := beam_thick + f32(max_lvl - 1) * beam_stride
		min_outer_len := max(space * 3.35, stack_h + space * 1.85)

		y0_outer: f32
		if stem_up {
			y0_outer = max(f32)
			for k in 0 ..< m {
				req_top := min(high_y[k] - min_outer_len, mid_y)
				y0_outer = min(y0_outer, req_top - (stem_x[k] - stem_x[0]) * slope_per_pt)
			}
		}
		else {
			y0_outer = -max(f32)
			for k in 0 ..< m {
				req_bot := max(low_y[k] + min_outer_len, mid_y)
				y0_outer = max(y0_outer, req_bot - (stem_x[k] - stem_x[0]) * slope_per_pt)
			}
		}

		for k in 0 ..< m {
			i := g0 + k
			sx := stem_x[k]
			yo_edge := y0_outer + (sx - stem_x[0]) * slope_per_pt
			yo_mid := y0_outer + ((sx + stem_thick * 0.5) - stem_x[0]) * slope_per_pt
			s_top, s_bot: f32
			if stem_up {
				s_top = yo_mid + beam_thick * 0.5
				s_bot = low_y[k] - space * 0.14
			}
			else {
				s_top = high_y[k] + space * 0.14
				s_bot = yo_mid - beam_thick * 0.5
			}
			out_stems[i] = Entry_Beam_Stem {
				beamed     = true,
				stem_up    = stem_up,
				stem_x     = sx,
				stem_top   = s_top,
				stem_bot   = s_bot,
				stem_thick = stem_thick,
				overhead_y = yo_edge,
			}
		}

		level_top_y :: proc(
			x, x0, y0_out, slope: f32,
			is_up: bool,
			level: int,
			b_thick, b_stride: f32,
		) -> f32 {
			yo := y0_out + (x - x0) * slope
			if is_up {
				return yo + f32(level - 1) * b_stride
			}
			return (yo - b_thick) - f32(level - 1) * b_stride
		}

		// Primary beam (Level 1) spans outer left edge of first stem to outer right edge of last stem
		p_x0 := stem_x[0]
		p_x1 := stem_x[m - 1] + stem_thick
		if p_x1 > p_x0 + 0.1 && seg_cnt < len(out_segments) {
			out_segments[seg_cnt] = Beam_Segment {
				x0    = p_x0,
				y0    = level_top_y(p_x0, stem_x[0], y0_outer, slope_per_pt, stem_up, 1, beam_thick, beam_stride),
				x1    = p_x1,
				y1    = level_top_y(p_x1, stem_x[0], y0_outer, slope_per_pt, stem_up, 1, beam_thick, beam_stride),
				thick = beam_thick,
			}
			seg_cnt += 1
		}

		// Secondary (16th) & tertiary (32nd) beams and isolated fractional stubs
		for level in 2 ..= max_lvl {
			k := 0
			for k < m {
				if lvl[k] < level {
					k += 1
					continue
				}
				r_end := k
				for r_end + 1 < m &&
				    lvl[r_end + 1] >= level &&
				    !theory.beam_breaks_sublevel(level, onsets[g0 + r_end + 1]) {
					r_end += 1
				}
				if r_end > k {
					bx0 := stem_x[k]
					bx1 := stem_x[r_end] + stem_thick
					if bx1 > bx0 + 0.1 && seg_cnt < len(out_segments) {
						out_segments[seg_cnt] = Beam_Segment {
							x0    = bx0,
							y0    = level_top_y(bx0, stem_x[0], y0_outer, slope_per_pt, stem_up, level, beam_thick, beam_stride),
							x1    = bx1,
							y1    = level_top_y(bx1, stem_x[0], y0_outer, slope_per_pt, stem_up, level, beam_thick, beam_stride),
							thick = beam_thick,
						}
						seg_cnt += 1
					}
					k = r_end + 1
				}
				else {
					points_right := theory.isolated_beamlet_points_right(
						k,
						m,
						onsets[g0 + k],
						level,
					)
					bx0, bx1: f32
					if points_right {
						gap := (k + 1 < m) ? max(space * 0.5, stem_x[k + 1] - stem_x[k]) : space * 2.4
						stub_w := min(space * 1.15, gap * 0.46)
						bx0 = stem_x[k]
						bx1 = stem_x[k] + stem_thick + stub_w
					}
					else {
						gap := (k > 0) ? max(space * 0.5, stem_x[k] - (stem_x[k - 1] + stem_thick)) : space * 2.4
						stub_w := min(space * 1.15, gap * 0.46)
						bx0 = stem_x[k] - stub_w
						bx1 = stem_x[k] + stem_thick
					}
					if bx1 > bx0 + 0.1 && seg_cnt < len(out_segments) {
						out_segments[seg_cnt] = Beam_Segment {
							x0    = bx0,
							y0    = level_top_y(bx0, stem_x[0], y0_outer, slope_per_pt, stem_up, level, beam_thick, beam_stride),
							x1    = bx1,
							y1    = level_top_y(bx1, stem_x[0], y0_outer, slope_per_pt, stem_up, level, beam_thick, beam_stride),
							thick = beam_thick,
						}
						seg_cnt += 1
					}
					k += 1
				}
			}
		}
	}

	return seg_cnt
}

system_header_width :: proc(s: ^Score, atlas: ^layer.Glyph_Atlas, start_m: int) -> f32 {
	space := s.page.staff_space_pt
	em_size := space * 4.0
	fallback_w :=
		space * 0.8 + layer.glyph_advance(atlas, theory.SMUFL_G_CLEF, em_size) + space * 0.9
	max_w: f32 = 0.0
	p_lo, p_hi := visible_part_range(s)
	for p_idx in p_lo ..< p_hi {
		part := &s.parts[p_idx]
		for &staff in part.staves {
			w :=
				space * 0.8 +
				layer.glyph_advance(atlas, theory.clef_glyph(staff.clef), em_size) +
				space * 0.9
			if start_m < len(staff.measures) {
				meta := staff.measures[start_m].meta
				_, _, disp_key := theory.effective_transposition(
					part.transpose,
					meta.key_sig,
					!s.concert_pitch,
				)
				if disp_key != 0 {
					w += layer.key_sig_width(int(disp_key), space) + space * 0.6
				}
				show_time :=
					start_m == 0 ||
					(start_m > 0 && meta.time_sig != staff.measures[start_m - 1].meta.time_sig)
				if show_time {
					ts := meta.time_sig
					ts_w := max(
						layer.measure_time_num(atlas, ts.num, em_size),
						layer.measure_time_num(atlas, ts.den, em_size),
					)
					w += ts_w + space * 1.4
				}
			}
			max_w = max(max_w, w)
		}
	}
	return max_w > 0.0 ? max_w : fallback_w
}

min_measure_width :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	sys_idx, m_idx: int,
) -> f32 {
	if sys_idx < 0 || sys_idx >= layout.system_count {
		return layout.space * 4.5
	}
	sys := layout.systems[sys_idx]
	bar_x, bar_w := measure_x_and_w(layout, m_idx)
	left_inset, right_inset := measure_barline_insets(
		s,
		m_idx,
		sys.start_measure,
		sys.end_measure,
		layout.space,
	)
	max_sig: f32 = 0.0
	disp_transposed := !s.concert_pitch
	p_lo, p_hi := visible_part_range(s)
	for p_idx in p_lo ..< p_hi {
		part := &s.parts[p_idx]
		for &staff in part.staves {
			nx, _ := staff_measure_notes_bounds(
				&staff,
				m_idx,
				sys.start_measure,
				bar_x,
				bar_w,
				layout.space,
				part.transpose.diatonic,
				part.transpose.chromatic,
				disp_transposed,
				atlas,
				right_inset,
				left_inset,
			)
			max_sig = max(max_sig, nx - bar_x)
		}
	}
	return max(layout.space * 4.5, max_sig + right_inset + layout.space * 4.0)
}

compute_score_layout_mode :: proc(
	s: ^Score,
	atlas: ^layer.Glyph_Atlas,
	view_mode: View_Mode,
) -> Score_Layout {
	page := s.page
	staff_w := page.width_pt - page.margin_left - page.margin_right
	space := page.staff_space_pt
	line_thick: f32 = max(0.6, space * 0.12)
	staff_h := 4.0 * space + line_thick
	staff_step_y := staff_h + space * 5.5

	total_staves := max(1, total_staff_count(s))
	system_h := f32(total_staves - 1) * staff_step_y + staff_h
	system_gap := space * 8.5
	system_step_y := system_h + system_gap

	total_measures := max(1, measure_count(s))
	_, is_iso := isolated_part_index(s)
	has_headers := len(s.title) > 0 || len(s.subtitle) > 0 || len(s.composer) > 0 || is_iso
	top_offset: f32 = has_headers ? 60.0 : 48.0
	first_staff_y := page.margin_top + top_offset

	open_header_w := system_header_width(s, atlas, 0)
	base_bar_w := max(
		space * 10.0,
		(staff_w - open_header_w) / f32(DEFAULT_BARS_PER_SYSTEM),
	)

	is_horiz := view_mode == .Page_Horizontal
	page_step_x: f32 = is_horiz ? (page.width_pt + layer.PAGE_GAP_PT) : 0.0
	page_step_y: f32 = (view_mode == .Page_Vertical) ? (page.height_pt + layer.PAGE_GAP_PT) : 0.0

	layout := Score_Layout {
		view_mode      = view_mode,
		staff_w        = staff_w,
		base_bar_w     = base_bar_w,
		space          = space,
		line_thick     = line_thick,
		staff_h        = staff_h,
		staff_step_y   = staff_step_y,
		system_h       = system_h,
		system_step_y  = system_step_y,
		first_staff_y  = first_staff_y,
		total_staves   = total_staves,
		total_measures = total_measures,
		page_count     = 1,
		sheet_w        = page.width_pt,
		sheet_h        = page.height_pt,
		page_step_x    = page_step_x,
		page_step_y    = page_step_y,
		canvas_w       = page.width_pt,
		canvas_h       = page.height_pt,
	}

	m_weights := active_measure_weights(s)

	if view_mode == .Scroll {
		sys_x := page.margin_left
		music_x0 := sys_x + open_header_w
		m_limit := min(total_measures, MAX_MEASURES)
		cur_bar_x := music_x0
		for m in 0 ..< m_limit {
			w_m := (m < len(m_weights) && m_weights[m] > 0.0) ? m_weights[m] : 1.0
			bw := max(space * 4.5, base_bar_w * w_m)
			layout.measure_x[m] = cur_bar_x
			layout.measure_w[m] = bw
			cur_bar_x += bw
		}
		total_music_w := max(space * 4.5, cur_bar_x - music_x0)
		sys_staff_w := open_header_w + total_music_w
		layout.systems[0] = System_Layout {
			page_idx      = 0,
			start_measure = 0,
			end_measure   = total_measures,
			page_x        = 0.0,
			x             = sys_x,
			y             = first_staff_y,
			header_w      = open_header_w,
			music_x0      = music_x0,
			staff_w       = sys_staff_w,
			measure_w     = total_music_w / f32(max(1, total_measures)),
		}
		layout.system_count = 1

		cur_bar_x = music_x0
		for m in 0 ..< m_limit {
			min_m := min_measure_width(s, &layout, atlas, 0, m)
			if layout.measure_w[m] < min_m {
				layout.measure_w[m] = min_m
			}
			layout.measure_x[m] = cur_bar_x
			cur_bar_x += layout.measure_w[m]
		}
		total_music_w = max(space * 4.5, cur_bar_x - music_x0)
		sys_staff_w = open_header_w + total_music_w
		layout.systems[0].staff_w = sys_staff_w
		layout.systems[0].measure_w = total_music_w / f32(max(1, total_measures))

		layout.sheet_w = page.margin_left + sys_staff_w + page.margin_right
		layout.sheet_h = max(
			space * 32.0,
			first_staff_y + system_h + max(page.margin_bottom, space * 6.0),
		)
		layout.canvas_w = layout.sheet_w
		layout.canvas_h = layout.sheet_h
		return layout
	}

	breaks := active_breaks(s)
	sys_widths := active_sys_widths(s)

	sys_start := 0
	cur_page := 0
	cur_y := first_staff_y
	sys_on_page := 0

	for sys_start < total_measures && layout.system_count < MAX_SYSTEMS {
		sys_end := sys_start + 1
		for sys_end < total_measures {
			brk := sys_end < len(breaks) ? breaks[sys_end] : .Auto
			if brk == .Force_Next {
				break
			}
			if brk == .Auto && (sys_end - sys_start) >= DEFAULT_BARS_PER_SYSTEM {
				break
			}
			sys_end += 1
		}

		page_y := f32(cur_page) * page_step_y
		page_bottom := page_y + page.height_pt - page.margin_bottom
		if sys_on_page > 0 && cur_y + system_h > page_bottom {
			cur_page += 1
			page_y = f32(cur_page) * page_step_y
			cur_y = page_y + page.margin_top
			sys_on_page = 0
		}

		page_x := f32(cur_page) * page_step_x
		sys_x := page_x + page.margin_left
		header_w := system_header_width(s, atlas, sys_start)
		music_x0 := sys_x + header_w
		bars_in_sys := max(1, sys_end - sys_start)
		sys_idx := layout.system_count
		sys_ratio: f32 = 1.0
		if sys_idx < len(sys_widths) && sys_widths[sys_idx] > 0.0 {
			sys_ratio = clamp(sys_widths[sys_idx], 0.05, 1.0)
		}
		min_sys_w := min(staff_w, header_w + f32(bars_in_sys) * space * 4.5)
		sys_staff_w := clamp(staff_w * sys_ratio, min_sys_w, staff_w)
		avail_music_w := max(f32(bars_in_sys) * space * 4.0, sys_staff_w - header_w)
		measure_w := avail_music_w / f32(bars_in_sys)

		weight_sum: f32 = 0.0
		for m in sys_start ..< sys_end {
			w_m := (m < len(m_weights) && m_weights[m] > 0.0) ? m_weights[m] : 1.0
			weight_sum += w_m
		}
		if weight_sum <= 0.0 {
			weight_sum = f32(bars_in_sys)
		}

		min_bar_w := min(space * 4.0, avail_music_w / f32(bars_in_sys))
		clamped_sum: f32 = 0.0
		free_sum: f32 = 0.0
		for m in sys_start ..< min(sys_end, MAX_MEASURES) {
			w_m := (m < len(m_weights) && m_weights[m] > 0.0) ? m_weights[m] : 1.0
			raw_w := avail_music_w * (w_m / weight_sum)
			if raw_w < min_bar_w {
				layout.measure_w[m] = min_bar_w
				clamped_sum += min_bar_w
			}
			else {
				layout.measure_w[m] = raw_w
				free_sum += raw_w
			}
		}
		if clamped_sum > 0.0 && free_sum > 0.001 {
			rem_w := max(0.0, avail_music_w - clamped_sum)
			scale := rem_w / free_sum
			for m in sys_start ..< min(sys_end, MAX_MEASURES) {
				if layout.measure_w[m] > min_bar_w {
					layout.measure_w[m] *= scale
				}
			}
		}

		cur_bar_x := music_x0
		for m in sys_start ..< min(sys_end, MAX_MEASURES) {
			layout.measure_x[m] = cur_bar_x
			cur_bar_x += layout.measure_w[m]
		}

		layout.systems[layout.system_count] = System_Layout {
			page_idx      = cur_page,
			start_measure = sys_start,
			end_measure   = sys_end,
			page_x        = page_x,
			x             = sys_x,
			y             = cur_y,
			header_w      = header_w,
			music_x0      = music_x0,
			staff_w       = sys_staff_w,
			measure_w     = measure_w,
		}
		layout.system_count += 1
		cur_y += system_step_y
		sys_on_page += 1
		sys_start = sys_end
	}

	layout.page_count = max(1, cur_page + 1)
	layout.canvas_w = page.width_pt + f32(layout.page_count - 1) * page_step_x
	layout.canvas_h = page.height_pt + f32(layout.page_count - 1) * page_step_y
	return layout
}

compute_score_layout :: proc(s: ^Score, atlas: ^layer.Glyph_Atlas) -> Score_Layout {
	return compute_score_layout_mode(s, atlas, s.view_mode)
}

fit_score_camera :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	win_w, win_h: f32,
) -> layer.Camera {
	focus_w := s.page.width_pt
	focus_h := layout.view_mode == .Scroll ? layout.sheet_h : s.page.height_pt
	return layer.fit_camera_to_canvas(
		focus_w,
		focus_h,
		layout.canvas_w,
		layout.canvas_h,
		win_w,
		win_h,
	)
}

barline_drag_bounds :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	sys_idx, m_idx: int,
) -> (
	lo_x, hi_x: f32,
) {
	if sys_idx < 0 || sys_idx >= layout.system_count {
		return 0.0, 0.0
	}
	sys := layout.systems[sys_idx]
	bar_x, bar_w := measure_x_and_w(layout, m_idx)
	right_bar_x := bar_x + bar_w
	min_cur := min_measure_width(s, layout, atlas, sys_idx, m_idx)

	if layout.view_mode == .Scroll {
		lo_x = min(right_bar_x, bar_x + min_cur)
		hi_x = max(right_bar_x, bar_x + max(min_cur, layout.base_bar_w * 6.0))
		return lo_x, hi_x
	}

	if m_idx + 1 < sys.end_measure {
		_, next_w := measure_x_and_w(layout, m_idx + 1)
		pair_right_x := right_bar_x + next_w
		min_next := min_measure_width(s, layout, atlas, sys_idx, m_idx + 1)
		lo_x = min(right_bar_x, bar_x + min_cur)
		hi_x = max(right_bar_x, pair_right_x - min_next)
		if lo_x > hi_x {
			lo_x = right_bar_x
			hi_x = right_bar_x
		}
		return lo_x, hi_x
	}

	lo_x = min(right_bar_x, bar_x + min_cur)
	hi_x = max(right_bar_x, sys.x + layout.staff_w)
	return lo_x, hi_x
}

playhead_world_geometry :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	measure_idx: int,
	beat_frac: f32,
) -> (
	sys_idx: int,
	x: f32,
	ok: bool,
) {
	if measure_idx < 0 || measure_idx >= layout.total_measures {
		return -1, 0.0, false
	}
	found_idx, sys_ok := find_system_index_for_measure(layout, measure_idx)
	if !sys_ok {
		return -1, 0.0, false
	}
	found_sys := layout.systems[found_idx]
	bar_x, bar_w := measure_x_and_w(layout, measure_idx)
	left_inset, right_inset := measure_barline_insets(
		s,
		measure_idx,
		found_sys.start_measure,
		found_sys.end_measure,
		layout.space,
	)
	notes_x0 := bar_x + left_inset
	disp_transposed := !s.concert_pitch
	p_lo, p_hi := visible_part_range(s)
	for p_idx in p_lo ..< p_hi {
		part := &s.parts[p_idx]
		for &staff in part.staves {
			nx, _ := staff_measure_notes_bounds(
				&staff,
				measure_idx,
				found_sys.start_measure,
				bar_x,
				bar_w,
				layout.space,
				part.transpose.diatonic,
				part.transpose.chromatic,
				disp_transposed,
				atlas,
				right_inset,
				left_inset,
			)
			notes_x0 = max(notes_x0, nx)
		}
	}
	usable_w := max(layout.space * 2.0, (bar_x + bar_w - right_inset) - notes_x0)
	frac := clamp(beat_frac, 0.0, 1.0)
	return found_idx, beat_frac_to_x(notes_x0, usable_w, layout.space, frac, 1.0), true
}

compute_staff_measure_frame :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	part_idx, staff_idx, sys_idx, m_idx: int,
) -> Staff_Measure_Frame {
	sys := layout.systems[sys_idx]
	part := &s.parts[part_idx]
	staff := &part.staves[staff_idx]
	bar_x, bar_w := measure_x_and_w(layout, m_idx)
	left_inset, right_inset := measure_barline_insets(
		s,
		m_idx,
		sys.start_measure,
		sys.end_measure,
		layout.space,
	)
	disp_transposed := !s.concert_pitch
	notes_x0, usable_w := staff_measure_notes_bounds(
		staff,
		m_idx,
		sys.start_measure,
		bar_x,
		bar_w,
		layout.space,
		part.transpose.diatonic,
		part.transpose.chromatic,
		disp_transposed,
		atlas,
		right_inset,
		left_inset,
	)
	key_sig: i8 = 0
	cap := theory.Rational{4, 4}
	if m_idx >= 0 && m_idx < len(staff.measures) {
		meta := staff.measures[m_idx].meta
		key_sig = meta.key_sig
		cap = theory.measure_capacity(meta)
	}
	d_to_written, c_to_written, written_key := theory.effective_transposition(
		part.transpose,
		key_sig,
		disp_transposed,
	)
	return Staff_Measure_Frame {
		bar_x        = bar_x,
		bar_w        = bar_w,
		left_inset   = left_inset,
		right_inset  = right_inset,
		notes_x0     = notes_x0,
		usable_w     = usable_w,
		d_to_written = d_to_written,
		c_to_written = c_to_written,
		written_key  = written_key,
		cap          = cap,
	}
}
