package score

import "../layer"
import "../theory"

toggle_accidental :: proc(tool: ^Editor_Tool, target: theory.Accidental_Override) {
	if tool.mode == .Select {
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

	bar_x := found_sys.music_x0 + f32(ph.measure_idx - found_sys.start_measure) * found_sys.measure_w
	notes_x0 := bar_x
	disp_transposed := !s.concert_pitch
	for &part in s.parts {
		for &staff in part.staves {
			nx, _ := measure_notes_bounds(
				&staff,
				part.transpose,
				disp_transposed,
				ph.measure_idx,
				found_sys,
				layout.space,
				atlas,
			)
			notes_x0 = max(notes_x0, nx)
		}
	}
	usable_w := max(layout.space * 2.0, (bar_x + found_sys.measure_w) - notes_x0)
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

beat_to_x :: proc(notes_x0, usable_w, space: f32, offset, cap: theory.Rational) -> f32 {
	left_pad := min(space * 1.8, usable_w * 0.20)
	right_pad := min(space * 0.5, usable_w * 0.08)
	span := max(space * 1.0, usable_w - left_pad - right_pad)
	cap_f := max(f32(0.03125), theory.rational_to_f32(cap))
	off_f := clamp(theory.rational_to_f32(offset), 0.0, cap_f)
	return notes_x0 + left_pad + (off_f / cap_f) * span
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
		measure_w := max(space * 4.0, (staff_w - header_w) / f32(bars_in_sys))

		layout.systems[layout.system_count] = System_Layout {
			page_idx      = cur_page,
			start_measure = sys_start,
			end_measure   = sys_end,
			y             = cur_y,
			header_w      = header_w,
			music_x0      = music_x0,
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
		if world_pos.x < sys.music_x0 {
			continue
		}
		local_m := int((world_pos.x - sys.music_x0) / sys.measure_w)
		m_idx := sys.start_measure + local_m
		if local_m < 0 || m_idx >= sys.end_measure {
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
			w = f32(sys.end_measure - sys.start_measure) * sys.measure_w,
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
					bar_r := layer.Rect {
						x = sys.music_x0 + f32(m_idx - sys.start_measure) * sys.measure_w,
						y = staff_y,
						w = sys.measure_w,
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
	staff: ^Staff,
	transpose: theory.Transposition,
	display_transposed: bool,
	m_idx: int,
	sys: System_Layout,
	space: f32,
	atlas: ^layer.Glyph_Atlas,
) -> (
	notes_x0, usable_w: f32,
) {
	bar_x := sys.music_x0 + f32(m_idx - sys.start_measure) * sys.measure_w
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
	usable_w = max(space * 2.0, (bar_x + sys.measure_w) - notes_x0)
	return notes_x0, usable_w
}

resolve_note_target :: proc(
	s: ^Score,
	atlas: ^layer.Glyph_Atlas,
	tool: Editor_Tool,
	world_pos: [2]f32,
) -> Note_Target {
	layout := compute_score_layout(s, atlas)
	if world_pos.x > s.page.margin_left + layout.staff_w {
		return {}
	}
	hit, hit_ok := locate_measure_at_world(s, &layout, world_pos, layout.space * 4.5)
	if !hit_ok {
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
		staff,
		part.transpose,
		!s.concert_pitch,
		hit.measure_idx,
		hit.sys,
		layout.space,
		atlas,
	)
	cap := theory.measure_capacity(sm.meta)
	entries: []theory.Entry
	if len(sm.voices) > 0 {
		entries = sm.voices[0].entries[:]
	}
	used := theory.voice_duration_sum(entries)
	effective_cap := theory.rational_cmp(used, cap) > 0 ? used : cap
	rem := theory.rational_sub(cap, used)
	has_room := theory.rational_cmp(rem, {0, 1}) > 0
	best_idx := -1
	best_cx: f32 = 0.0
	best_dist := max(f32)
	cur_off := theory.Rational{0, 1}
	for &e, e_idx in entries {
		ecx := beat_to_x(notes_x0, usable_w, layout.space, cur_off, effective_cap)
		d := abs(world_pos.x - ecx)
		if d < best_dist {
			best_dist = d
			best_idx = e_idx
			best_cx = ecx
		}
		cur_off = theory.rational_add(cur_off, e.duration)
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
		target.cx = beat_to_x(notes_x0, usable_w, layout.space, used, effective_cap)
		target.effective_dur = fit_dur
		stop_idx = len(entries)
	}
	else {
		return {}
	}
	d_to_written, c_to_written, written_key := theory.effective_transposition(
		part.transpose,
		sm.meta.key_sig,
		!s.concert_pitch,
	)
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
