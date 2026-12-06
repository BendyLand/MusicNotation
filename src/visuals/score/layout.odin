package score

import "../layer"
import "../theory"

toggle_accidental :: proc(tool: ^Editor_Tool, target: theory.Accidental_Override) {
	if tool.mode != .Note_Entry {
		tool.mode = .Note_Entry
		tool.accidental = target
	}
	else if tool.accidental == target {
		tool.accidental = .None
	}
	else {
		tool.accidental = target
	}
}

measure_x_and_w :: proc(
	layout: ^Score_Layout,
	sys: System_Layout,
	m_idx: int,
) -> (
	bar_x, bar_w: f32,
) {
	if m_idx >= 0 && m_idx < MAX_MEASURES && m_idx < layout.total_measures {
		return layout.measure_x[m_idx], layout.measure_w[m_idx]
	}
	return sys.music_x0 + f32(m_idx - sys.start_measure) * sys.measure_w, sys.measure_w
}

measure_count :: proc(s: ^Score) -> int {
	n := 0
	for &part in s.parts {
		for &staff in part.staves {
			n = max(n, len(staff.measures))
		}
	}
	return n
}

measure_meta_at :: proc(s: ^Score, m_idx: int) -> theory.Measure_Meta {
	if m_idx >= 0 {
		for &part in s.parts {
			for &staff in part.staves {
				if m_idx < len(staff.measures) {
					return staff.measures[m_idx].meta
				}
			}
		}
	}
	return theory.Measure_Meta{time_sig = {4, 4}, key_sig = 0}
}

playhead_world_geometry :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	ph: Playhead,
) -> (
	sys: System_Layout,
	x: f32,
	ok: bool,
) {
	if !ph.active || ph.measure_idx < 0 || ph.measure_idx >= layout.total_measures {
		return {}, 0.0, false
	}
	found_sys, sys_ok := find_system_for_measure(layout, ph.measure_idx)
	if !sys_ok {
		return {}, 0.0, false
	}

	bar_x, bar_w := measure_x_and_w(layout, found_sys, ph.measure_idx)
	notes_x0 := bar_x
	disp_transposed := !s.concert_pitch
	for &part in s.parts {
		for &staff in part.staves {
			nx, _ := measure_notes_bounds(
				layout,
				&staff,
				part.transpose,
				disp_transposed,
				ph.measure_idx,
				found_sys,
				atlas,
			)
			notes_x0 = max(notes_x0, nx)
		}
	}
	usable_w := max(layout.space * 2.0, (bar_x + bar_w) - notes_x0)
	left_pad := min(layout.space * 1.8, usable_w * 0.20)
	right_pad := min(layout.space * 0.5, usable_w * 0.08)
	span := max(layout.space * 1.0, usable_w - left_pad - right_pad)
	frac := clamp(ph.beat_frac, 0.0, 1.0)
	return found_sys, notes_x0 + left_pad + frac * span, true
}

total_staff_count :: proc(s: ^Score) -> int {
	total := 0
	for &part in s.parts {
		total += len(part.staves)
	}
	return total
}

staff_at_flat_index :: proc(s: ^Score, flat_idx: int) -> (part_idx, staff_idx: int, ok: bool) {
	if flat_idx < 0 {
		return 0, 0, false
	}
	cur := 0
	for &part, p_idx in s.parts {
		for _, s_idx in part.staves {
			if cur == flat_idx {
				return p_idx, s_idx, true
			}
			cur += 1
		}
	}
	return 0, 0, false
}

ensure_breaks_len :: proc(s: ^Score, total: int) {
	for len(s.breaks) < total {
		append(&s.breaks, Measure_Break.Auto)
	}
}

find_system_for_measure :: proc(
	layout: ^Score_Layout,
	m_idx: int,
) -> (
	sys: System_Layout,
	ok: bool,
) {
	for i in 0 ..< layout.system_count {
		s := layout.systems[i]
		if m_idx >= s.start_measure && m_idx < s.end_measure {
			return s, true
		}
	}
	return {}, false
}

is_system_locked :: proc(s: ^Score, sys: System_Layout, total_measures: int) -> bool {
	if total_measures <= 1 || sys.end_measure <= sys.start_measure {
		return false
	}
	for m in sys.start_measure + 1 ..< sys.end_measure {
		if m >= len(s.breaks) || s.breaks[m] != .Lock_Prev {
			return false
		}
	}
	if sys.start_measure > 0 {
		if sys.start_measure >= len(s.breaks) || s.breaks[sys.start_measure] != .Force_Next {
			return false
		}
	}
	if sys.end_measure < total_measures {
		if sys.end_measure >= len(s.breaks) || s.breaks[sys.end_measure] != .Force_Next {
			return false
		}
	}
	return true
}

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

beat_to_x :: proc(notes_x0, usable_w, space: f32, offset, cap: theory.Rational) -> f32 {
	cap_f := max(f32(0.03125), theory.rational_to_f32(cap))
	off_f := clamp(theory.rational_to_f32(offset), 0.0, cap_f)
	return measure_u_to_x(notes_x0, usable_w, space, off_f / cap_f)
}

barline_handle_y :: proc(sys: System_Layout, space: f32) -> f32 {
	return sys.y - space * 1.55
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
		stem_up := (max_step - 4) > (4 - min_step)
		if stem_up {
			stem_top := min(high_y - space * 3.5, top_center_y + 2.0 * space)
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
		l_ext: f32 = 0.0
		r_ext: f32 = 0.0
		if len(entry.notes) == 0 {
			rw := layer.glyph_advance(atlas, theory.rest_glyph(kind), em_size)
			l_ext = rw * 0.5
			r_ext = rw * 0.5 + (dots > 0 ? space * (0.45 + f32(dots) * 0.55) : 0.0)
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
			stem_up := (max_step - 4) > (4 - min_step)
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
				r_ext = max(r_ext, head_w * 0.5 + space * (0.45 + f32(dots) * 0.55))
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

select_all_measures :: proc(s: ^Score) -> Selection {
	staves := total_staff_count(s)
	bars := measure_count(s)
	if staves <= 0 || bars <= 0 {
		return {}
	}
	return Selection {
		active = true,
		start_staff = 0,
		end_staff = staves - 1,
		start_measure = 0,
		end_measure = bars - 1,
	}
}

compute_score_layout :: proc(s: ^Score, atlas: ^layer.Glyph_Atlas) -> Score_Layout {
	page := s.page
	staff_w := page.width_pt - page.margin_left - page.margin_right
	space := page.staff_space_pt
	line_thick: f32 = max(0.6, space * 0.12)
	staff_h := 4.0 * space + line_thick
	staff_step_y := staff_h + space * 5.5

	total_staves := 0
	for &part in s.parts {
		total_staves += len(part.staves)
	}
	total_staves = max(1, total_staves)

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
		for m in sys_start ..< sys_end {
			if m >= MAX_MEASURES {
				break
			}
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

@(private = "file")
Measure_Hit :: struct {
	sys:         System_Layout,
	part_idx:    int,
	staff_idx:   int,
	flat_staff:  int,
	measure_idx: int,
	staff_y:     f32,
}

@(private = "file")
locate_measure_at_world :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	world_pos: [2]f32,
	pad_y: f32,
) -> (
	hit: Measure_Hit,
	ok: bool,
) {
	for sys_idx in 0 ..< layout.system_count {
		sys := layout.systems[sys_idx]
		if world_pos.x < sys.music_x0 || world_pos.x > s.page.margin_left + sys.staff_w {
			continue
		}
		m_idx := -1
		for m in sys.start_measure ..< sys.end_measure {
			bx, bw := measure_x_and_w(layout, sys, m)
			if world_pos.x >= bx && world_pos.x <= bx + bw {
				m_idx = m
				break
			}
		}
		if m_idx < 0 || m_idx >= sys.end_measure {
			continue
		}

		staff_y := sys.y
		flat_s := 0
		for &part, p_idx in s.parts {
			for &staff, s_idx in part.staves {
				if m_idx < len(staff.measures) &&
				   world_pos.y >= staff_y - pad_y &&
				   world_pos.y <= staff_y + layout.staff_h + pad_y {
					return Measure_Hit {
						sys         = sys,
						part_idx    = p_idx,
						staff_idx   = s_idx,
						flat_staff  = flat_s,
						measure_idx = m_idx,
						staff_y     = staff_y,
					}, true
				}
				staff_y += layout.staff_step_y
				flat_s += 1
			}
		}
	}
	return {}, false
}

hit_test_measure :: proc(s: ^Score, atlas: ^layer.Glyph_Atlas, world_pos: [2]f32) -> Selection {
	layout := compute_score_layout(s, atlas)
	hit, ok := locate_measure_at_world(s, &layout, world_pos, layout.space * 3.0)
	if !ok {
		return {}
	}
	return Selection {
		active        = true,
		start_staff   = hit.flat_staff,
		end_staff     = hit.flat_staff,
		start_measure = hit.measure_idx,
		end_measure   = hit.measure_idx,
	}
}

select_measures_in_rect :: proc(
	s: ^Score,
	atlas: ^layer.Glyph_Atlas,
	world_r: layer.Rect,
) -> Selection {
	layout := compute_score_layout(s, atlas)
	found := false
	min_s := max(int)
	max_s := -1
	min_m := max(int)
	max_m := -1
	for sys_idx in 0 ..< layout.system_count {
		sys := layout.systems[sys_idx]
		sys_rect := layer.Rect {
			x = sys.music_x0,
			y = sys.y,
			w = max(0.0, (s.page.margin_left + sys.staff_w) - sys.music_x0),
			h = layout.system_h,
		}
		if !layer.rects_overlap(world_r, sys_rect) {
			continue
		}
		staff_y := sys.y
		flat_s := 0
		for &part in s.parts {
			for &staff in part.staves {
				for m_idx in sys.start_measure ..< min(sys.end_measure, len(staff.measures)) {
					bx, bw := measure_x_and_w(&layout, sys, m_idx)
					bar_r := layer.Rect {
						x = bx,
						y = staff_y,
						w = bw,
						h = layout.staff_h,
					}
					if layer.rects_overlap(world_r, bar_r) {
						found = true
						min_s = min(min_s, flat_s)
						max_s = max(max_s, flat_s)
						min_m = min(min_m, m_idx)
						max_m = max(max_m, m_idx)
					}
				}
				staff_y += layout.staff_step_y
				flat_s += 1
			}
		}
	}
	if !found {
		return {}
	}
	return Selection {
		active = true,
		start_staff = min_s,
		end_staff = max_s,
		start_measure = min_m,
		end_measure = max_m,
	}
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
				fifths := abs(int(disp_key))
				if fifths > 0 {
					w += f32(fifths) * space * 1.05 + space * 0.6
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

measure_notes_bounds :: proc(
	layout: ^Score_Layout,
	staff: ^Staff,
	transpose: theory.Transposition,
	display_transposed: bool,
	m_idx: int,
	sys: System_Layout,
	atlas: ^layer.Glyph_Atlas,
) -> (
	notes_x0, usable_w: f32,
) {
	space := layout.space
	bar_x, bar_w := measure_x_and_w(layout, sys, m_idx)
	notes_x0 = bar_x
	em_size := space * 4.0
	if m_idx > sys.start_measure && m_idx < len(staff.measures) {
		sm := &staff.measures[m_idx]
		prev_meta := staff.measures[m_idx - 1].meta
		_, _, cur_key := theory.effective_transposition(
			transpose,
			sm.meta.key_sig,
			display_transposed,
		)
		_, _, prev_key := theory.effective_transposition(
			transpose,
			prev_meta.key_sig,
			display_transposed,
		)
		key_changed := cur_key != prev_key
		time_changed := sm.meta.time_sig != prev_meta.time_sig
		if key_changed || time_changed {
			sig_x := bar_x + space * 0.6
			if key_changed && cur_key != 0 {
				sig_x += f32(min(abs(int(cur_key)), 7)) * space * 1.05 + space * 0.5
			}
			if time_changed {
				ts := sm.meta.time_sig
				ts_w := max(
					layer.measure_time_num(atlas, ts.num, em_size),
					layer.measure_time_num(atlas, ts.den, em_size),
				)
				sig_x += ts_w + space * 0.6
			}
			notes_x0 = sig_x
		}
	}
	usable_w = max(space * 2.0, (bar_x + bar_w) - notes_x0)
	return notes_x0, usable_w
}

min_measure_width :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	sys: System_Layout,
	m_idx: int,
) -> f32 {
	bar_x, _ := measure_x_and_w(layout, sys, m_idx)
	max_sig: f32 = 0.0
	disp_transposed := !s.concert_pitch
	for &part in s.parts {
		for &staff in part.staves {
			nx, _ := measure_notes_bounds(
				layout,
				&staff,
				part.transpose,
				disp_transposed,
				m_idx,
				sys,
				atlas,
			)
			max_sig = max(max_sig, nx - bar_x)
		}
	}
	return max(layout.space * 4.5, max_sig + layout.space * 4.0)
}

barline_drag_bounds :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	sys_idx: int,
	m_idx: int,
) -> (
	lo_x, hi_x: f32,
) {
	if sys_idx < 0 || sys_idx >= layout.system_count {
		return 0.0, 0.0
	}
	sys := layout.systems[sys_idx]
	bar_x, bar_w := measure_x_and_w(layout, sys, m_idx)
	right_bar_x := bar_x + bar_w
	min_cur := min_measure_width(s, layout, atlas, sys, m_idx)

	if m_idx + 1 < sys.end_measure {
		_, next_w := measure_x_and_w(layout, sys, m_idx + 1)
		pair_right_x := right_bar_x + next_w
		min_next := min_measure_width(s, layout, atlas, sys, m_idx + 1)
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

hit_test_layout_box :: proc(
	s: ^Score,
	atlas: ^layer.Glyph_Atlas,
	world_pos: [2]f32,
) -> Layout_Target {
	layout := compute_score_layout(s, atlas)
	space := layout.space
	bar_thick := max(1.0, space * 0.18)
	disp_transposed := !s.concert_pitch
	spans: [MAX_VOICE_ENTRIES]Entry_Span
	box_tol := space * 0.72

	best_target := Layout_Target{}
	best_dist_sq := max(f32)

	// Check floating note handle boxes across all staves
	for sys_idx in 0 ..< layout.system_count {
		sys := layout.systems[sys_idx]
		if world_pos.y < sys.y - space * 8.0 ||
		   world_pos.y > sys.y + layout.system_h + space * 2.0 {
			continue
		}
		staff_y := sys.y
		for &part, p_idx in s.parts {
			for &staff, s_idx in part.staves {
				if world_pos.y >= staff_y - space * 8.0 && world_pos.y <= staff_y + space * 1.0 {
					for m_idx in sys.start_measure ..< min(sys.end_measure, len(staff.measures)) {
						bx, bw := measure_x_and_w(&layout, sys, m_idx)
						if world_pos.x < bx - space * 1.5 || world_pos.x > bx + bw + space * 1.5 {
							continue
						}
						sm := &staff.measures[m_idx]
						notes_x0, usable_w := measure_notes_bounds(
							&layout,
							&staff,
							part.transpose,
							disp_transposed,
							m_idx,
							sys,
							atlas,
						)
						d_to_written, c_to_written, written_key := theory.effective_transposition(
							part.transpose,
							sm.meta.key_sig,
							disp_transposed,
						)
						cap := theory.measure_capacity(sm.meta)
						for &voice, v_idx in sm.voices {
							n := compute_voice_entry_spans(
								voice.entries[:],
								notes_x0,
								usable_w,
								space,
								cap,
								staff.clef,
								written_key,
								d_to_written,
								c_to_written,
								atlas,
								spans[:],
							)
							for e_idx in 0 ..< n {
								entry := &voice.entries[e_idx]
								if len(entry.notes) == 0 {
									continue
								}
								cx := spans[e_idx].cx
								hy := entry_handle_y(
									entry,
									staff.clef,
									staff_y,
									layout.line_thick,
									space,
									d_to_written,
									c_to_written,
								)
								dx := abs(world_pos.x - cx)
								dy := abs(world_pos.y - hy)
								if dx <= box_tol && dy <= box_tol {
									dist_sq := dx * dx + dy * dy
									if dist_sq < best_dist_sq {
										lo_x, hi_x := entry_drag_bounds(
											spans[:n],
											e_idx,
											notes_x0,
											usable_w,
											space,
										)
										best_dist_sq = dist_sq
										best_target = Layout_Target {
											kind        = .Note_Handle,
											sys_idx     = sys_idx,
											part_idx    = p_idx,
											staff_idx   = s_idx,
											measure_idx = m_idx,
											voice_idx   = v_idx,
											entry_idx   = e_idx,
											x           = cx,
											y           = hy,
											min_x       = lo_x,
											max_x       = hi_x,
										}
									}
								}
							}
						}
					}
				}
				staff_y += layout.staff_step_y
			}
		}

		// Check floating barline handle boxes on this system
		bhy := barline_handle_y(sys, space)
		if abs(world_pos.y - bhy) <= box_tol {
			for m_idx in sys.start_measure ..< sys.end_measure {
				bx, bw := measure_x_and_w(&layout, sys, m_idx)
				right_x := bx + bw
				line_cx :=
					m_idx == sys.end_measure - 1 ? (s.page.margin_left + sys.staff_w - bar_thick * 0.5) : (right_x + bar_thick * 0.5)
				dx := abs(world_pos.x - line_cx)
				dy := abs(world_pos.y - bhy)
				if dx <= box_tol && dy <= box_tol {
					dist_sq := dx * dx + dy * dy
					if dist_sq < best_dist_sq {
						lo_x, hi_x := barline_drag_bounds(s, &layout, atlas, sys_idx, m_idx)
						best_dist_sq = dist_sq
						best_target = Layout_Target {
							kind        = .Barline,
							sys_idx     = sys_idx,
							measure_idx = m_idx,
							x           = right_x,
							y           = bhy,
							min_x       = lo_x,
							max_x       = hi_x,
						}
					}
				}
			}
		}
	}

	return best_target
}

resolve_layout_target :: proc(
	s: ^Score,
	atlas: ^layer.Glyph_Atlas,
	world_pos: [2]f32,
) -> Layout_Target {
	// 1. Prioritize direct hits on any floating handle box (note or barline)
	if box_hit := hit_test_layout_box(s, atlas, world_pos); box_hit.kind != .None {
		return box_hit
	}

	layout := compute_score_layout(s, atlas)
	space := layout.space
	em_size := space * 4.0
	disp_transposed := !s.concert_pitch
	spans: [MAX_VOICE_ENTRIES]Entry_Span

	// 2. Also allow grabbing notes directly by their noteheads
	best_note := Layout_Target{}
	best_note_dist_sq := max(f32)
	for sys_idx in 0 ..< layout.system_count {
		sys := layout.systems[sys_idx]
		if world_pos.y < sys.y - space * 5.5 ||
		   world_pos.y > sys.y + layout.system_h + space * 5.5 {
			continue
		}
		staff_y := sys.y
		for &part, p_idx in s.parts {
			for &staff, s_idx in part.staves {
				if world_pos.y >= staff_y - space * 5.5 &&
				   world_pos.y <= staff_y + layout.staff_h + space * 5.5 {
					top_center_y := staff_y + layout.line_thick * 0.5
					for m_idx in sys.start_measure ..< min(sys.end_measure, len(staff.measures)) {
						bx, bw := measure_x_and_w(&layout, sys, m_idx)
						if world_pos.x < bx - space * 1.5 || world_pos.x > bx + bw + space * 1.5 {
							continue
						}
						sm := &staff.measures[m_idx]
						notes_x0, usable_w := measure_notes_bounds(
							&layout,
							&staff,
							part.transpose,
							disp_transposed,
							m_idx,
							sys,
							atlas,
						)
						d_to_written, c_to_written, written_key := theory.effective_transposition(
							part.transpose,
							sm.meta.key_sig,
							disp_transposed,
						)
						cap := theory.measure_capacity(sm.meta)
						for &voice, v_idx in sm.voices {
							n := compute_voice_entry_spans(
								voice.entries[:],
								notes_x0,
								usable_w,
								space,
								cap,
								staff.clef,
								written_key,
								d_to_written,
								c_to_written,
								atlas,
								spans[:],
							)
							for e_idx in 0 ..< n {
								entry := &voice.entries[e_idx]
								if len(entry.notes) == 0 {
									continue
								}
								cx := spans[e_idx].cx
								kind, _ := theory.classify_duration(entry.duration)
								head_w := layer.glyph_advance(
									atlas,
									theory.notehead_glyph(kind),
									em_size,
								)
								hit_rx := max(space * 0.85, head_w * 0.65)
								hit_ry := space * 0.85
								dx := abs(world_pos.x - cx)
								if dx > hit_rx {
									continue
								}
								hy := entry_handle_y(
									entry,
									staff.clef,
									staff_y,
									layout.line_thick,
									space,
									d_to_written,
									c_to_written,
								)
								min_dy := max(f32)
								for note in entry.notes {
									wp := theory.transpose_pitch(
										note.pitch,
										d_to_written,
										c_to_written,
									)
									st := theory.pitch_to_staff_step(wp, staff.clef)
									ncy := top_center_y + f32(st) * (space * 0.5)
									min_dy = min(min_dy, abs(world_pos.y - ncy))
								}
								if min_dy <= hit_ry {
									dist_sq := dx * dx + min_dy * min_dy
									if dist_sq < best_note_dist_sq {
										lo_x, hi_x := entry_drag_bounds(
											spans[:n],
											e_idx,
											notes_x0,
											usable_w,
											space,
										)
										best_note_dist_sq = dist_sq
										best_note = Layout_Target {
											kind        = .Note_Handle,
											sys_idx     = sys_idx,
											part_idx    = p_idx,
											staff_idx   = s_idx,
											measure_idx = m_idx,
											voice_idx   = v_idx,
											entry_idx   = e_idx,
											x           = cx,
											y           = hy,
											min_x       = lo_x,
											max_x       = hi_x,
										}
									}
								}
							}
						}
					}
				}
				staff_y += layout.staff_step_y
			}
		}
	}
	if best_note.kind != .None {
		return best_note
	}

	// 3. Hit-test vertical barline shafts across each system
	bar_tol := space * 1.15
	for sys_idx in 0 ..< layout.system_count {
		sys := layout.systems[sys_idx]
		bhy := barline_handle_y(sys, space)
		if world_pos.y < bhy - space * 0.6 ||
		   world_pos.y > sys.y + layout.system_h + space * 1.0 {
			continue
		}
		best_m := -1
		best_dx := max(f32)
		best_bx: f32 = 0.0
		for m_idx in sys.start_measure ..< sys.end_measure {
			bx, bw := measure_x_and_w(&layout, sys, m_idx)
			right_x := bx + bw
			dx := abs(world_pos.x - right_x)
			if dx <= bar_tol && dx < best_dx {
				best_dx = dx
				best_m = m_idx
				best_bx = right_x
			}
		}
		if best_m >= 0 {
			lo_x, hi_x := barline_drag_bounds(s, &layout, atlas, sys_idx, best_m)
			return Layout_Target {
				kind        = .Barline,
				sys_idx     = sys_idx,
				measure_idx = best_m,
				x           = best_bx,
				y           = bhy,
				min_x       = lo_x,
				max_x       = hi_x,
			}
		}
	}

	return {}
}

layout_target_metrics :: proc(
	s: ^Score,
	atlas: ^layer.Glyph_Atlas,
	target: Layout_Target,
) -> (
	m: Layout_Target_Metrics,
	ok: bool,
) {
	layout := compute_score_layout(s, atlas)
	space := layout.space
	switch target.kind {
	case .None:
		return {}, false
	case .Barline:
		if target.sys_idx < 0 || target.sys_idx >= layout.system_count {
			return {}, false
		}
		sys := layout.systems[target.sys_idx]
		if target.measure_idx < sys.start_measure || target.measure_idx >= sys.end_measure {
			return {}, false
		}
		bar_x, bar_w := measure_x_and_w(&layout, sys, target.measure_idx)
		lo_x, hi_x := barline_drag_bounds(s, &layout, atlas, target.sys_idx, target.measure_idx)
		bars_in_sys := f32(max(1, sys.end_measure - sys.start_measure))
		def_w := max(space * 4.0, (layout.staff_w - sys.header_w) / bars_in_sys)
		bhy := barline_handle_y(sys, space)
		return Layout_Target_Metrics {
			cur_val     = bar_w,
			default_val = def_w,
			min_val     = max(0.0, lo_x - bar_x),
			max_val     = max(0.0, hi_x - bar_x),
			world_pos   = {bar_x + bar_w, bhy},
		}, true
	case .Note_Handle:
		if target.part_idx < 0 || target.part_idx >= len(s.parts) {
			return {}, false
		}
		part := &s.parts[target.part_idx]
		if target.staff_idx < 0 || target.staff_idx >= len(part.staves) {
			return {}, false
		}
		staff := &part.staves[target.staff_idx]
		if target.measure_idx < 0 || target.measure_idx >= len(staff.measures) {
			return {}, false
		}
		sm := &staff.measures[target.measure_idx]
		if target.voice_idx < 0 || target.voice_idx >= len(sm.voices) {
			return {}, false
		}
		voice := &sm.voices[target.voice_idx]
		if target.entry_idx < 0 || target.entry_idx >= len(voice.entries) {
			return {}, false
		}
		sys, sys_ok := find_system_for_measure(&layout, target.measure_idx)
		if !sys_ok {
			return {}, false
		}
		flat_s := 0
		for p_i in 0 ..< target.part_idx {
			flat_s += len(s.parts[p_i].staves)
		}
		flat_s += target.staff_idx
		staff_y := sys.y + f32(flat_s) * layout.staff_step_y

		bar_x, _ := measure_x_and_w(&layout, sys, target.measure_idx)
		disp_transposed := !s.concert_pitch
		notes_x0, usable_w := measure_notes_bounds(
			&layout,
			staff,
			part.transpose,
			disp_transposed,
			target.measure_idx,
			sys,
			atlas,
		)
		d_to_written, c_to_written, written_key := theory.effective_transposition(
			part.transpose,
			sm.meta.key_sig,
			disp_transposed,
		)
		cap := theory.measure_capacity(sm.meta)
		spans: [MAX_VOICE_ENTRIES]Entry_Span
		span_n := compute_voice_entry_spans(
			voice.entries[:],
			notes_x0,
			usable_w,
			space,
			cap,
			staff.clef,
			written_key,
			d_to_written,
			c_to_written,
			atlas,
			spans[:],
		)
		if target.entry_idx >= span_n {
			return {}, false
		}
		lo_x, hi_x := entry_drag_bounds(spans[:span_n], target.entry_idx, notes_x0, usable_w, space)
		used := theory.voice_duration_sum(voice.entries[:span_n])
		effective_cap := theory.rational_cmp(used, cap) > 0 ? used : cap
		cur_off := theory.Rational{0, 1}
		for i in 0 ..< target.entry_idx {
			cur_off = theory.rational_add(cur_off, voice.entries[i].duration)
		}
		def_x := beat_to_x(notes_x0, usable_w, space, cur_off, effective_cap)
		cx := spans[target.entry_idx].cx
		hy := entry_handle_y(
			&voice.entries[target.entry_idx],
			staff.clef,
			staff_y,
			layout.line_thick,
			space,
			d_to_written,
			c_to_written,
		)
		return Layout_Target_Metrics {
			cur_val     = cx - bar_x,
			default_val = def_x - bar_x,
			min_val     = lo_x - bar_x,
			max_val     = hi_x - bar_x,
			world_pos   = {cx, hy},
		}, true
	}
	return {}, false
}

resolve_note_target :: proc(
	s: ^Score,
	atlas: ^layer.Glyph_Atlas,
	tool: Editor_Tool,
	world_pos: [2]f32,
) -> Note_Target {
	layout := compute_score_layout(s, atlas)
	hit, hit_ok := locate_measure_at_world(s, &layout, world_pos, layout.space * 4.5)
	if !hit_ok {
		return {}
	}
	if world_pos.x > s.page.margin_left + hit.sys.staff_w {
		return {}
	}
	part := &s.parts[hit.part_idx]
	staff := &part.staves[hit.staff_idx]
	sm := &staff.measures[hit.measure_idx]
	top_center_y := hit.staff_y + layout.line_thick * 0.5
	half_space := layout.space * 0.5
	rel := (world_pos.y - top_center_y) / half_space
	staff_step := clamp(int(rel >= 0.0 ? rel + 0.5 : rel - 0.5), -10, 18)
	notes_x0, usable_w := measure_notes_bounds(
		&layout,
		staff,
		part.transpose,
		!s.concert_pitch,
		hit.measure_idx,
		hit.sys,
		atlas,
	)
	d_to_written, c_to_written, written_key := theory.effective_transposition(
		part.transpose,
		sm.meta.key_sig,
		!s.concert_pitch,
	)
	cap := theory.measure_capacity(sm.meta)
	entries: []theory.Entry
	if len(sm.voices) > 0 {
		entries = sm.voices[0].entries[:]
	}
	spans: [MAX_VOICE_ENTRIES]Entry_Span
	span_n := compute_voice_entry_spans(
		entries,
		notes_x0,
		usable_w,
		layout.space,
		cap,
		staff.clef,
		written_key,
		d_to_written,
		c_to_written,
		atlas,
		spans[:],
	)
	used := theory.voice_duration_sum(entries)
	effective_cap := theory.rational_cmp(used, cap) > 0 ? used : cap
	rem := theory.rational_sub(cap, used)
	has_room := theory.rational_cmp(rem, {0, 1}) > 0
	best_idx := -1
	best_cx: f32 = 0.0
	best_dist := max(f32)
	for e_idx in 0 ..< span_n {
		ecx := spans[e_idx].cx
		d := abs(world_pos.x - ecx)
		if d < best_dist {
			best_dist = d
			best_idx = e_idx
			best_cx = ecx
		}
	}
	target := Note_Target {
		part_idx     = hit.part_idx,
		staff_idx    = hit.staff_idx,
		measure_idx  = hit.measure_idx,
		top_center_y = top_center_y,
		staff_step   = staff_step,
		clef         = staff.clef,
	}
	req_dur := theory.note_kind_to_rational(tool.duration)
	stop_idx := len(entries)
	if best_idx >= 0 && (!has_room || best_dist <= layout.space * 1.35) {
		target.kind = .Existing_Entry
		target.entry_idx = best_idx
		target.cx = best_cx
		entry_dur := entries[best_idx].duration
		if len(entries[best_idx].notes) == 0 &&
		   !tool.is_rest &&
		   theory.rational_cmp(req_dur, entry_dur) < 0 {
			target.effective_dur = req_dur
		}
		else {
			target.effective_dur = entry_dur
		}
		stop_idx = best_idx
	}
	else if has_room {
		fit_dur, fit_ok := req_dur, true
		if theory.rational_cmp(req_dur, rem) > 0 {
			fit_dur, fit_ok = theory.largest_standard_dur_le(rem)
		}
		if !fit_ok {
			return {}
		}
		target.kind = .Append_Entry
		target.entry_idx = len(entries)
		append_cx := beat_to_x(notes_x0, usable_w, layout.space, used, effective_cap)
		if span_n > 0 {
			append_cx = max(append_cx, spans[span_n - 1].cx + layout.space * 1.2)
			append_cx = min(append_cx, notes_x0 + usable_w - layout.space * 0.8)
		}
		target.cx = append_cx
		target.effective_dur = fit_dur
		stop_idx = len(entries)
	}
	else {
		return {}
	}
	bar_acc := theory.accidental_state_before(
		written_key,
		entries,
		stop_idx,
		d_to_written,
		c_to_written,
	)
	base_written := theory.staff_step_to_pitch(staff_step, staff.clef, 0)
	oct := clamp(int(base_written.octave), 0, len(bar_acc.active) - 1)
	active_alter := bar_acc.active[oct][base_written.step]
	acc_alters := [theory.Accidental_Override]i8 {
		.None    = active_alter,
		.Flat    = -1,
		.Natural = 0,
		.Sharp   = 1,
	}
	written_alter := acc_alters[tool.accidental]
	target.written_pitch = theory.Pitch {
		step   = base_written.step,
		octave = base_written.octave,
		alter  = written_alter,
	}
	target.pitch = theory.transpose_pitch(target.written_pitch, -d_to_written, -c_to_written)
	target.draw_acc = !tool.is_rest && (written_alter != active_alter)
	if target.kind == .Existing_Entry && !tool.is_rest {
		for n in entries[target.entry_idx].notes {
			disp_p := theory.transpose_pitch(n.pitch, d_to_written, c_to_written)
			if disp_p.step == target.written_pitch.step &&
			   disp_p.octave == target.written_pitch.octave {
				if tool.accidental == .None || disp_p.alter == target.written_pitch.alter {
					target.will_delete = true
				}
				break
			}
		}
	}
	return target
}
