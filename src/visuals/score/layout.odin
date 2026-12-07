package score

import "../layer"
import "../theory"

// ---------------------------------------------------------------------------
// Pure primitive-only engraving geometry helpers (zero custom struct params)
// ---------------------------------------------------------------------------

measure_u_to_x :: proc(notes_x0, usable_w, space, u: f32) -> f32 {
	left_pad := min(space * 1.8, usable_w * 0.20)
	right_pad := min(space * 0.5, usable_w * 0.08)
	span := max(space * 1.0, usable_w - left_pad - right_pad)
	x_b0 := notes_x0 + left_pad
	x_b1 := x_b0 + span
	x_hi := notes_x0 + usable_w
	if u < 0.0 {
		return x_b0 + clamp(u, -1.0, 0.0) * left_pad
	}
	if u <= 1.0 {
		return x_b0 + u * span
	}
	return x_b1 + clamp(u - 1.0, 0.0, 1.0) * max(0.0, x_hi - x_b1)
}

measure_x_to_u :: proc(notes_x0, usable_w, space, x: f32) -> f32 {
	left_pad := min(space * 1.8, usable_w * 0.20)
	right_pad := min(space * 0.5, usable_w * 0.08)
	span := max(space * 1.0, usable_w - left_pad - right_pad)
	x_b0 := notes_x0 + left_pad
	x_b1 := x_b0 + span
	x_hi := notes_x0 + usable_w
	if x < x_b0 {
		return left_pad > 0.001 ? clamp((x - x_b0) / left_pad, -1.0, 0.0) : 0.0
	}
	if x <= x_b1 {
		return span > 0.001 ? clamp((x - x_b0) / span, 0.0, 1.0) : 0.0
	}
	rem := x_hi - x_b1
	return rem > 0.001 ? 1.0 + clamp((x - x_b1) / rem, 0.0, 1.0) : 1.0
}

beat_frac_to_x :: proc(notes_x0, usable_w, space, off_f, cap_f: f32) -> f32 {
	safe_cap := max(f32(0.03125), cap_f)
	clamped_off := clamp(off_f, 0.0, safe_cap)
	return measure_u_to_x(notes_x0, usable_w, space, clamped_off / safe_cap)
}

neighbor_corridor_bounds :: proc(
	left_anchor, left_clear, right_anchor, right_clear: f32,
) -> (
	lo_x, hi_x: f32,
) {
	lo_x = left_anchor + left_clear
	hi_x = right_anchor - right_clear
	if lo_x > hi_x {
		avail := max(0.0, right_anchor - left_anchor)
		total_clear := left_clear + right_clear
		if avail > 0.5 && total_clear > 0.0 {
			scale := (avail * 0.85) / total_clear
			lo_x = left_anchor + left_clear * scale
			hi_x = right_anchor - right_clear * scale
		}
		if lo_x > hi_x {
			mid := (left_anchor + right_anchor) * 0.5
			lo_x = mid
			hi_x = mid
		}
	}
	return lo_x, hi_x
}

barline_handle_y :: proc(sys_y, space: f32) -> f32 {
	return sys_y - space * 1.55
}

barline_total_width :: proc(
	style: theory.Barline_Style,
	space: f32,
) -> (
	total_w: f32,
	dots_left, dots_right: bool,
) {
	w0, w1, w2, gap_w, dot_span, _, dl, dr := theory.barline_spec(style, space)
	strokes_w := w0 + (w1 > 0.0 ? (gap_w + w1) : 0.0) + (w2 > 0.0 ? (gap_w + w2) : 0.0)
	total_w = strokes_w + (dl ? dot_span : 0.0) + (dr ? dot_span : 0.0)
	return total_w, dl, dr
}

barline_geometry :: proc(
	style: theory.Barline_Style,
	boundary_x, sys_right_x, space: f32,
	is_sys_end: bool,
	is_opening: bool = false,
) -> (
	left_x, right_x, center_x: f32,
) {
	thin_w := max(1.0, space * 0.18)
	total_w, dots_left, dots_right := barline_total_width(style, space)
	return layer.barline_bounds(
		boundary_x,
		sys_right_x,
		thin_w,
		total_w,
		is_sys_end,
		is_opening,
		dots_left,
		dots_right,
	)
}

measure_barline_insets :: proc(
	s: ^Score,
	m_idx, sys_start_m, sys_end_m: int,
	space: f32,
) -> (
	left_inset, right_inset: f32,
) {
	if m_idx == sys_start_m {
		if open_style, has_open := system_opening_barline(s, sys_start_m); has_open {
			open_w, _, _ := barline_total_width(open_style, space)
			left_inset = space * 0.25 + open_w + space * 0.25
		}
	}
	else if m_idx > sys_start_m {
		prev_style := barline_style_at(s, m_idx - 1)
		_, prev_rx, _ := barline_geometry(prev_style, 0.0, 0.0, space, false, false)
		thin_w := max(1.0, space * 0.18)
		left_inset = max(0.0, prev_rx - thin_w)
	}

	is_sys_end := m_idx == sys_end_m - 1
	cur_style := effective_right_barline(s, m_idx, is_sys_end)
	if cur_style != .Single_Thin && cur_style != .Dashed && cur_style != .Invisible {
		cur_lx, _, _ := barline_geometry(cur_style, 0.0, 0.0, space, is_sys_end, false)
		right_inset = max(0.0, -cur_lx)
	}
	return left_inset, right_inset
}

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

// ---------------------------------------------------------------------------
// Single-type + primitive geometry queries
// ---------------------------------------------------------------------------

is_system_range_locked :: proc(
	breaks: []Measure_Break,
	start_measure, end_measure, total_measures: int,
) -> bool {
	if total_measures <= 1 || end_measure <= start_measure {
		return false
	}
	for m in start_measure + 1 ..< end_measure {
		if m >= len(breaks) || breaks[m] != .Lock_Prev {
			return false
		}
	}
	if start_measure > 0 {
		if start_measure >= len(breaks) || breaks[start_measure] != .Force_Next {
			return false
		}
	}
	if end_measure < total_measures {
		if end_measure >= len(breaks) || breaks[end_measure] != .Force_Next {
			return false
		}
	}
	return true
}

measure_x_and_w :: proc(layout: ^Score_Layout, m_idx: int) -> (bar_x, bar_w: f32) {
	if m_idx >= 0 && m_idx < MAX_MEASURES && m_idx < layout.total_measures {
		return layout.measure_x[m_idx], layout.measure_w[m_idx]
	}
	return 0.0, layout.space * 4.0
}

find_system_index_for_measure :: proc(layout: ^Score_Layout, m_idx: int) -> (sys_idx: int, ok: bool) {
	for i in 0 ..< layout.system_count {
		sys := layout.systems[i]
		if m_idx >= sys.start_measure && m_idx < sys.end_measure {
			return i, true
		}
	}
	return -1, false
}

beat_to_x :: proc(notes_x0, usable_w, space: f32, offset, cap: theory.Rational) -> f32 {
	return beat_frac_to_x(
		notes_x0,
		usable_w,
		space,
		theory.rational_to_f32(offset),
		theory.rational_to_f32(cap),
	)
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
	if kind != .Whole {
		stem_up, _, stem_top, _, _ := layer.stem_geometry(
			min_step,
			max_step,
			0.0,
			space,
			top_center_y,
			space,
		)
		if stem_up {
			note_top_y = min(note_top_y, stem_top)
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
) -> f32 {
	hy, _ := entry_handle_geometry(
		entry,
		clef,
		staff_y,
		line_thick,
		space,
		d_to_written,
		c_to_written,
	)
	return hy
}

// ---------------------------------------------------------------------------
// Read-only staff, voice, system & score layout computations
// ---------------------------------------------------------------------------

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
			if stem_up {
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

system_header_width :: proc(s: ^Score, atlas: ^layer.Glyph_Atlas, start_m: int) -> f32 {
	space := s.page.staff_space_pt
	em_size := space * 4.0
	fallback_w :=
		space * 0.8 + layer.glyph_advance(atlas, theory.SMUFL_G_CLEF, em_size) + space * 0.9
	max_w: f32 = 0.0
	for &part in s.parts {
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

compute_score_layout :: proc(s: ^Score, atlas: ^layer.Glyph_Atlas) -> Score_Layout {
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
	page_step_y := page.height_pt + layer.PAGE_GAP_PT

	total_measures := max(1, measure_count(s))
	has_headers := len(s.title) > 0 || len(s.subtitle) > 0 || len(s.composer) > 0
	top_offset: f32 = has_headers ? 60.0 : 48.0
	first_staff_y := page.margin_top + top_offset

	layout := Score_Layout {
		staff_w        = staff_w,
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
		page_step_y    = page_step_y,
	}

	sys_start := 0
	cur_page := 0
	cur_y := first_staff_y
	sys_on_page := 0

	for sys_start < total_measures && layout.system_count < MAX_SYSTEMS {
		sys_end := sys_start + 1
		for sys_end < total_measures {
			brk := sys_end < len(s.breaks) ? s.breaks[sys_end] : .Auto
			if brk == .Force_Next {
				break
			}
			if brk == .Auto && (sys_end - sys_start) >= DEFAULT_BARS_PER_SYSTEM {
				break
			}
			sys_end += 1
		}

		page_bottom := f32(cur_page) * page_step_y + page.height_pt - page.margin_bottom
		if sys_on_page > 0 && cur_y + system_h > page_bottom {
			cur_page += 1
			cur_y = f32(cur_page) * page_step_y + page.margin_top
			sys_on_page = 0
		}

		header_w := system_header_width(s, atlas, sys_start)
		music_x0 := page.margin_left + header_w
		bars_in_sys := max(1, sys_end - sys_start)
		sys_idx := layout.system_count
		sys_ratio: f32 = 1.0
		if sys_idx < len(s.sys_widths) && s.sys_widths[sys_idx] > 0.0 {
			sys_ratio = clamp(s.sys_widths[sys_idx], 0.05, 1.0)
		}
		min_sys_w := min(staff_w, header_w + f32(bars_in_sys) * space * 4.5)
		sys_staff_w := clamp(staff_w * sys_ratio, min_sys_w, staff_w)
		avail_music_w := max(f32(bars_in_sys) * space * 4.0, sys_staff_w - header_w)
		measure_w := avail_music_w / f32(bars_in_sys)

		weight_sum: f32 = 0.0
		for m in sys_start ..< sys_end {
			w_m := (m < len(s.measure_weights) && s.measure_weights[m] > 0.0) ? s.measure_weights[m] : 1.0
			weight_sum += w_m
		}
		if weight_sum <= 0.0 {
			weight_sum = f32(bars_in_sys)
		}

		min_bar_w := min(space * 4.0, avail_music_w / f32(bars_in_sys))
		clamped_sum: f32 = 0.0
		free_sum: f32 = 0.0
		for m in sys_start ..< min(sys_end, MAX_MEASURES) {
			w_m := (m < len(s.measure_weights) && s.measure_weights[m] > 0.0) ? s.measure_weights[m] : 1.0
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
	return layout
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
	for &part in s.parts {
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
	hi_x = max(right_bar_x, s.page.margin_left + layout.staff_w)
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
	for &part in s.parts {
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

staff_dynamic_y :: proc(
	staff: ^Staff,
	m_lo, m_hi: int,
	staff_y, staff_h, line_thick, space: f32,
	tr_diatonic, tr_chromatic: i8,
	display_transposed: bool,
) -> f32 {
	base_y := staff_y + staff_h + space * 2.05
	max_y := staff_y + staff_h + space * 3.75
	top_center_y := staff_y + line_thick * 0.5
	tr := theory.Transposition{diatonic = tr_diatonic, chromatic = tr_chromatic}
	lo := clamp(m_lo, 0, len(staff.measures))
	hi := clamp(m_hi + 1, lo, len(staff.measures))

	low_obstruction := staff_y + staff_h
	for m_idx in lo ..< hi {
		sm := &staff.measures[m_idx]
		d_to_w, c_to_w, _ := theory.effective_transposition(tr, sm.meta.key_sig, display_transposed)
		for &voice in sm.voices {
			for &entry in voice.entries {
				if len(entry.notes) == 0 {
					continue
				}
				min_step := max(int)
				max_step := min(int)
				for note in entry.notes {
					wp := theory.transpose_pitch(note.pitch, d_to_w, c_to_w)
					st := theory.pitch_to_staff_step(wp, staff.clef)
					min_step = min(min_step, st)
					max_step = max(max_step, st)
				}
				low_note_y := top_center_y + f32(max_step) * (space * 0.5) + space * 0.55
				low_obstruction = max(low_obstruction, low_note_y)
				kind, _ := theory.classify_duration(entry.duration)
				if kind != .Whole {
					stem_up, _, _, stem_bot, _ := layer.stem_geometry(
						min_step,
						max_step,
						0.0,
						space,
						top_center_y,
						space,
					)
					if !stem_up {
						low_obstruction = max(low_obstruction, stem_bot)
					}
				}
			}
		}
	}
	return clamp(max(base_y, low_obstruction + space * 1.15), base_y, max_y)
}

staff_beat_to_world_x :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	part_idx, staff_idx, sys_idx, m_idx: int,
	beat: theory.Rational,
	is_end_anchor: bool = false,
) -> f32 {
	if sys_idx < 0 ||
	   sys_idx >= layout.system_count ||
	   part_idx < 0 ||
	   part_idx >= len(s.parts) ||
	   staff_idx < 0 ||
	   staff_idx >= len(s.parts[part_idx].staves) {
		return 0.0
	}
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
	if m_idx < 0 || m_idx >= len(staff.measures) {
		return notes_x0 + layout.space * 1.5
	}
	sm := &staff.measures[m_idx]
	cap := theory.measure_capacity(sm.meta)
	if is_end_anchor && theory.rational_cmp(beat, cap) >= 0 {
		return max(notes_x0 + layout.space, (bar_x + bar_w - right_inset) - layout.space * 0.45)
	}

	if len(sm.voices) > 0 && len(sm.voices[0].entries) > 0 {
		entries := sm.voices[0].entries[:]
		d_to_w, c_to_w, written_key := theory.effective_transposition(
			part.transpose,
			sm.meta.key_sig,
			disp_transposed,
		)
		spans: [MAX_VOICE_ENTRIES]Entry_Span
		span_n := compute_voice_entry_spans(
			entries,
			notes_x0,
			usable_w,
			layout.space,
			cap,
			staff.clef,
			written_key,
			d_to_w,
			c_to_w,
			atlas,
			spans[:],
		)
		cur_off := theory.Rational{0, 1}
		for e_idx in 0 ..< span_n {
			if theory.rational_cmp(cur_off, beat) == 0 {
				return spans[e_idx].cx
			}
			cur_off = theory.rational_add(cur_off, entries[e_idx].duration)
		}
		used := theory.voice_duration_sum(entries)
		eff_cap := theory.rational_cmp(used, cap) > 0 ? used : cap
		return beat_to_x(notes_x0, usable_w, layout.space, beat, eff_cap)
	}

	return beat_to_x(notes_x0, usable_w, layout.space, beat, cap)
}

point_dynamic_half_width :: proc(
	atlas: ^layer.Glyph_Atlas,
	kind: theory.Dynamic_Kind,
	dyn_em, space: f32,
) -> f32 {
	if cp, ok := theory.dynamic_glyph(kind); ok {
		return max(space * 0.5, layer.glyph_advance(atlas, cp, dyn_em) * 0.5)
	}
	return 0.0
}

compute_dynamic_system_geometry :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	music_atlas: ^layer.Glyph_Atlas,
	part_idx, staff_idx, sys_idx: int,
	staff_y: f32,
	dm: theory.Dynamic_Mark,
	all_marks: []theory.Dynamic_Mark,
) -> Dynamic_Sys_Geometry {
	if dm.kind == .None ||
	   sys_idx < 0 ||
	   sys_idx >= layout.system_count ||
	   part_idx < 0 ||
	   part_idx >= len(s.parts) ||
	   staff_idx < 0 ||
	   staff_idx >= len(s.parts[part_idx].staves) {
		return {}
	}
	sys := layout.systems[sys_idx]
	if dm.end_measure < sys.start_measure || dm.start_measure >= sys.end_measure {
		return {}
	}

	space := layout.space
	dyn_em := space * 3.55
	part := &s.parts[part_idx]
	staff := &part.staves[staff_idx]
	disp_transposed := !s.concert_pitch

	seg_m0 := max(dm.start_measure, sys.start_measure)
	seg_m1 := min(dm.end_measure, sys.end_measure - 1)
	base_cy := staff_dynamic_y(
		staff,
		seg_m0,
		seg_m1,
		staff_y,
		layout.staff_h,
		layout.line_thick,
		space,
		part.transpose.diatonic,
		part.transpose.chromatic,
		disp_transposed,
	)
	min_y := staff_y - space * 6.5
	max_y := staff_y + layout.staff_h + space * 8.5
	cy := clamp(base_cy + dm.dy * space, min_y, max_y)

	if !theory.dynamic_is_spanner(dm.kind) {
		base_cx := staff_beat_to_world_x(
			s,
			layout,
			music_atlas,
			part_idx,
			staff_idx,
			sys_idx,
			dm.start_measure,
			dm.start_beat,
			false,
		)
		hw := point_dynamic_half_width(music_atlas, dm.kind, dyn_em, space)
		cx := base_cx + dm.start_dx * space
		return Dynamic_Sys_Geometry {
			visible       = true,
			starts_on_sys = true,
			ends_on_sys   = true,
			base_x0       = base_cx,
			base_x1       = base_cx,
			base_cy       = base_cy,
			x0            = cx,
			x1            = cx,
			cy            = cy,
			half_w        = hw,
			handle_y      = cy + space * 1.18,
			min_y         = min_y,
			max_y         = max_y,
		}
	}

	starts_on_sys := dm.start_measure >= sys.start_measure
	ends_on_sys := dm.end_measure < sys.end_measure
	sys_right_x := s.page.margin_left + sys.staff_w

	base_x0: f32
	if starts_on_sys {
		base_x0 = staff_beat_to_world_x(
			s,
			layout,
			music_atlas,
			part_idx,
			staff_idx,
			sys_idx,
			dm.start_measure,
			dm.start_beat,
			false,
		)
		for other in all_marks {
			if !theory.dynamic_is_spanner(other.kind) &&
			   other.start_measure == dm.start_measure &&
			   theory.rational_cmp(other.start_beat, dm.start_beat) == 0 &&
			   abs(other.dy - dm.dy) <= 1.25 {
				other_cx := base_x0 + other.start_dx * space
				base_x0 = max(
					base_x0,
					other_cx + point_dynamic_half_width(music_atlas, other.kind, dyn_em, space) + space * 0.55,
				)
				break
			}
		}
	}
	else {
		base_x0 = sys.music_x0 + space * 0.45
	}

	base_x1: f32
	if ends_on_sys {
		base_x1 = staff_beat_to_world_x(
			s,
			layout,
			music_atlas,
			part_idx,
			staff_idx,
			sys_idx,
			dm.end_measure,
			dm.end_beat,
			true,
		)
		end_cap :=
			dm.end_measure < len(staff.measures) ? theory.measure_capacity(staff.measures[dm.end_measure].meta) : theory.Rational{4, 4}
		at_bar_end := theory.rational_cmp(dm.end_beat, end_cap) >= 0
		for other in all_marks {
			if theory.dynamic_is_spanner(other.kind) || abs(other.dy - dm.dy) > 1.25 {
				continue
			}
			same_end :=
				other.start_measure == dm.end_measure &&
				theory.rational_cmp(other.start_beat, dm.end_beat) == 0
			next_bar_downbeat :=
				at_bar_end &&
				dm.end_measure + 1 < sys.end_measure &&
				other.start_measure == dm.end_measure + 1 &&
				other.start_beat.num == 0
			if same_end {
				other_base := staff_beat_to_world_x(
					s,
					layout,
					music_atlas,
					part_idx,
					staff_idx,
					sys_idx,
					other.start_measure,
					other.start_beat,
					false,
				)
				other_cx := other_base + other.start_dx * space
				base_x1 = min(
					base_x1,
					other_cx - point_dynamic_half_width(music_atlas, other.kind, dyn_em, space) - space * 0.55,
				)
				break
			}
			if next_bar_downbeat {
				next_base := staff_beat_to_world_x(
					s,
					layout,
					music_atlas,
					part_idx,
					staff_idx,
					sys_idx,
					other.start_measure,
					other.start_beat,
					false,
				)
				next_cx := next_base + other.start_dx * space
				base_x1 = min(
					base_x1,
					next_cx - point_dynamic_half_width(music_atlas, other.kind, dyn_em, space) - space * 0.65,
				)
				break
			}
		}
	}
	else {
		base_x1 = sys_right_x - space * 0.55
	}

	if base_x1 <= base_x0 + space * 0.8 {
		base_x1 = base_x0 + space * 1.4
	}

	x0 := starts_on_sys ? (base_x0 + dm.start_dx * space) : base_x0
	x1 := ends_on_sys ? (base_x1 + dm.end_dx * space) : base_x1
	if x1 < x0 + space * 1.1 {
		x1 = x0 + space * 1.1
	}

	return Dynamic_Sys_Geometry {
		visible       = true,
		starts_on_sys = starts_on_sys,
		ends_on_sys   = ends_on_sys,
		base_x0       = base_x0,
		base_x1       = base_x1,
		base_cy       = base_cy,
		x0            = x0,
		x1            = x1,
		cy            = cy,
		half_w        = (x1 - x0) * 0.5,
		handle_y      = cy,
		min_y         = min_y,
		max_y         = max_y,
	}
}
