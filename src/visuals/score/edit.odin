package score

import "../layer"
import "../theory"

clear_selection :: proc(s: ^Score, sel: Selection) -> bool {
	return clear_selection_range(s, sel)
}

step_selection_horizontal :: proc(
	s: ^Score,
	sel: ^Selection,
	dir: int,
	extend: bool = false,
) -> bool {
	if !sel.active || dir == 0 {
		return false
	}
	total_bars := measure_count(s)
	total_staves := total_staff_count(s)
	if total_bars <= 0 || total_staves <= 0 {
		return false
	}
	s_lo := clamp(sel.start_staff, 0, total_staves - 1)
	s_hi := clamp(sel.end_staff, s_lo, total_staves - 1)
	m_lo := clamp(sel.start_measure, 0, total_bars - 1)
	m_hi := clamp(sel.end_measure, m_lo, total_bars - 1)
	start_b, end_b := selection_beat_bounds(s, sel^)
	beats: [MAX_MEASURE_DIVISIONS]theory.Rational

	if dir > 0 {
		div_cnt := compute_measure_division_beats(s, m_hi, s_lo, s_hi, beats[:])
		found_idx := -1
		for i in 1 ..= div_cnt {
			if theory.rational_cmp(beats[i], end_b) > 0 {
				found_idx = i
				break
			}
		}
		next_m := m_hi
		seg_b0 := theory.Rational{0, 1}
		seg_b1 := theory.Rational{0, 1}
		if found_idx > 0 {
			seg_b0 = beats[found_idx - 1]
			seg_b1 = beats[found_idx]
		}
		else {
			if m_hi + 1 >= total_bars {
				return false
			}
			next_m = m_hi + 1
			next_cnt := compute_measure_division_beats(s, next_m, s_lo, s_hi, beats[:])
			seg_b0 = beats[0]
			seg_b1 = beats[min(1, next_cnt)]
		}
		if extend {
			sel.start_measure = m_lo
			sel.start_beat = start_b
			sel.end_measure = next_m
			sel.end_beat = seg_b1
		}
		else {
			sel.start_measure = next_m
			sel.end_measure = next_m
			sel.start_beat = seg_b0
			sel.end_beat = seg_b1
		}
		return true
	}

	div_cnt := compute_measure_division_beats(s, m_lo, s_lo, s_hi, beats[:])
	found_idx := -1
	for i := div_cnt - 1; i >= 0; i -= 1 {
		if theory.rational_cmp(beats[i], start_b) < 0 {
			found_idx = i
			break
		}
	}
	prev_m := m_lo
	seg_b0 := theory.Rational{0, 1}
	seg_b1 := theory.Rational{0, 1}
	if found_idx >= 0 {
		seg_b0 = beats[found_idx]
		seg_b1 = beats[min(found_idx + 1, div_cnt)]
	}
	else {
		if m_lo <= 0 {
			return false
		}
		prev_m = m_lo - 1
		prev_cnt := compute_measure_division_beats(s, prev_m, s_lo, s_hi, beats[:])
		seg_b0 = beats[max(0, prev_cnt - 1)]
		seg_b1 = beats[prev_cnt]
	}
	if extend {
		sel.start_measure = prev_m
		sel.start_beat = seg_b0
		sel.end_measure = m_hi
		sel.end_beat = end_b
	}
	else {
		sel.start_measure = prev_m
		sel.end_measure = prev_m
		sel.start_beat = seg_b0
		sel.end_beat = seg_b1
	}
	return true
}

add_measure_at_selection :: proc(s: ^Score, sel: ^Selection) -> bool {
	target_idx := sel.active ? sel.end_measure + 1 : measure_count(s)
	if !insert_measure(s, target_idx) {
		return false
	}
	if sel.active {
		sel.start_measure = target_idx
		sel.end_measure = target_idx
		sel.start_beat = {0, 1}
		sel.end_beat = measure_effective_capacity(s, target_idx, sel.start_staff, sel.end_staff)
	}
	return true
}

remove_measures_at_selection :: proc(s: ^Score, sel: ^Selection) -> bool {
	total := measure_count(s)
	if total <= 1 {
		return false
	}
	if !sel.active {
		return remove_measure(s, total - 1)
	}
	m_lo := clamp(sel.start_measure, 0, total - 1)
	m_hi := clamp(sel.end_measure, m_lo, total - 1)
	removed_any := false
	for m := m_hi; m >= m_lo; m -= 1 {
		if measure_count(s) <= 1 {
			break
		}
		if remove_measure(s, m) {
			removed_any = true
		}
	}
	if !removed_any {
		return false
	}
	new_total := measure_count(s)
	clamped := clamp(m_lo, 0, max(0, new_total - 1))
	sel.start_measure = clamped
	sel.end_measure = clamped
	sel.start_beat = {0, 1}
	sel.end_beat = measure_effective_capacity(s, clamped, sel.start_staff, sel.end_staff)
	return true
}

toggle_measure_break :: proc(s: ^Score, m_idx: int, target: Measure_Break) -> bool {
	total := measure_count(s)
	if m_idx <= 0 || m_idx >= total {
		return false
	}
	ensure_active_breaks_len(s, total)
	breaks := active_breaks_ptr(s)
	breaks[m_idx] = (breaks[m_idx] == target) ? .Auto : target
	return true
}

set_measure_barline :: proc(s: ^Score, m_idx: int, style: theory.Barline_Style) -> bool {
	if m_idx == -1 {
		if s.start_barline == style {
			return false
		}
		s.start_barline = style
		return true
	}
	total := measure_count(s)
	if m_idx < 0 || m_idx >= total {
		return false
	}
	if barline_style_at(s, m_idx) == style {
		return false
	}
	ensure_barlines_len(s, total)
	s.barlines[m_idx] = style
	return true
}

apply_selection_barline :: proc(
	s: ^Score,
	sel: Selection,
	style: theory.Barline_Style,
) -> bool {
	if !sel.active {
		return false
	}
	total := measure_count(s)
	if total <= 0 {
		return false
	}
	m_start := clamp(sel.start_measure, 0, total - 1)
	m_end := clamp(sel.end_measure, m_start, total - 1)

	if style == .Repeat_Start {
		if m_start == 0 {
			return set_measure_barline(s, -1, .Repeat_Start)
		}
		prev := barline_style_at(s, m_start - 1)
		combined: theory.Barline_Style =
			(prev == .Repeat_End || prev == .Repeat_Both) ? .Repeat_Both : .Repeat_Start
		return set_measure_barline(s, m_start - 1, combined)
	}

	if style == .Repeat_End {
		cur := barline_style_at(s, m_end)
		combined: theory.Barline_Style =
			(cur == .Repeat_Start || cur == .Repeat_Both) ? .Repeat_Both : .Repeat_End
		return set_measure_barline(s, m_end, combined)
	}

	if style == .Single_Thin {
		changed := false
		cur_end := barline_style_at(s, m_end)
		if cur_end == .Repeat_Both {
			changed = set_measure_barline(s, m_end, .Repeat_Start) || changed
		}
		else if cur_end != .Single_Thin {
			changed = set_measure_barline(s, m_end, .Single_Thin) || changed
		}
		if m_start == 0 && s.start_barline != .Single_Thin {
			changed = set_measure_barline(s, -1, .Single_Thin) || changed
		}
		else if m_start > 0 {
			prev := barline_style_at(s, m_start - 1)
			if prev == .Repeat_Start {
				changed = set_measure_barline(s, m_start - 1, .Single_Thin) || changed
			}
			else if prev == .Repeat_Both {
				changed = set_measure_barline(s, m_start - 1, .Repeat_End) || changed
			}
		}
		return changed
	}

	return set_measure_barline(s, m_end, style)
}

push_measure_next_line :: proc(s: ^Score, layout: ^Score_Layout, m_idx: int) -> bool {
	if layout.view_mode == .Scroll {
		return false
	}
	total := measure_count(s)
	sys_idx, ok := find_system_index_for_measure(layout, m_idx)
	if !ok {
		return false
	}
	sys := layout.systems[sys_idx]
	if m_idx <= sys.start_measure || m_idx >= total {
		return false
	}
	ensure_active_breaks_len(s, total)
	breaks := active_breaks_ptr(s)
	breaks[m_idx] = .Force_Next
	return true
}

pull_measure_prev_line :: proc(s: ^Score, layout: ^Score_Layout, m_idx: int) -> bool {
	if layout.view_mode == .Scroll {
		return false
	}
	total := measure_count(s)
	sys_idx, ok := find_system_index_for_measure(layout, m_idx)
	if !ok {
		return false
	}
	sys := layout.systems[sys_idx]
	if m_idx <= 0 || m_idx != sys.start_measure || m_idx >= total {
		return false
	}
	ensure_active_breaks_len(s, total)
	breaks := active_breaks_ptr(s)
	breaks[m_idx] = .Lock_Prev
	return true
}

lock_system :: proc(s: ^Score, layout: ^Score_Layout, m_idx: int) -> bool {
	if layout.view_mode == .Scroll {
		return false
	}
	total := measure_count(s)
	sys_idx, ok := find_system_index_for_measure(layout, m_idx)
	if !ok || total <= 1 {
		return false
	}
	sys := layout.systems[sys_idx]
	ensure_active_breaks_len(s, total)
	breaks := active_breaks_ptr(s)
	for m in sys.start_measure + 1 ..< sys.end_measure {
		breaks[m] = .Lock_Prev
	}
	if sys.start_measure > 0 {
		breaks[sys.start_measure] = .Force_Next
	}
	if sys.end_measure < total {
		breaks[sys.end_measure] = .Force_Next
	}
	return true
}

unlock_system :: proc(s: ^Score, layout: ^Score_Layout, m_idx: int) -> bool {
	if layout.view_mode == .Scroll {
		return false
	}
	sys_idx, ok := find_system_index_for_measure(layout, m_idx)
	if !ok {
		return false
	}
	sys := layout.systems[sys_idx]
	breaks := active_breaks_ptr(s)
	changed := false
	end_clamped := min(sys.end_measure + 1, len(breaks^))
	for m in sys.start_measure ..< end_clamped {
		if breaks[m] != .Auto {
			breaks[m] = .Auto
			changed = true
		}
	}
	return changed
}

toggle_system_lock :: proc(s: ^Score, layout: ^Score_Layout, m_idx: int) -> bool {
	if layout.view_mode == .Scroll {
		return false
	}
	total := measure_count(s)
	sys_idx, ok := find_system_index_for_measure(layout, m_idx)
	if !ok {
		return false
	}
	sys := layout.systems[sys_idx]
	if is_system_range_locked(active_breaks(s), sys.start_measure, sys.end_measure, total) {
		return unlock_system(s, layout, m_idx)
	}
	return lock_system(s, layout, m_idx)
}

@(private = "file")
set_voice_entry_world_x :: proc(
	voice: ^theory.Voice,
	entry_idx: int,
	cap: theory.Rational,
	notes_x0, usable_w, space, clamped_x: f32,
) -> bool {
	if entry_idx < 0 || entry_idx >= len(voice.entries) {
		return false
	}
	used := theory.voice_duration_sum(voice.entries[:])
	effective_cap := theory.rational_cmp(used, cap) > 0 ? used : cap
	cap_f := max(f32(0.03125), theory.rational_to_f32(effective_cap))
	cur_off := theory.Rational{0, 1}
	for i in 0 ..< entry_idx {
		cur_off = theory.rational_add(cur_off, voice.entries[i].duration)
	}
	beat_u := clamp(theory.rational_to_f32(cur_off), 0.0, cap_f) / cap_f
	target_u := measure_x_to_u(notes_x0, usable_w, space, clamped_x)
	voice.entries[entry_idx].x_offset = target_u - beat_u
	return true
}

set_entry_world_x :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	part_idx, staff_idx, measure_idx, voice_idx, entry_idx: int,
	clamped_x: f32,
) -> bool {
	_, entry_ok := lookup_entry(s, part_idx, staff_idx, measure_idx, voice_idx, entry_idx)
	if !entry_ok {
		return false
	}
	sys_idx, sys_ok := find_system_index_for_measure(layout, measure_idx)
	if !sys_ok {
		return false
	}
	sm := &s.parts[part_idx].staves[staff_idx].measures[measure_idx]
	mf := compute_staff_measure_frame(s, layout, atlas, part_idx, staff_idx, sys_idx, measure_idx)
	return set_voice_entry_world_x(
		&sm.voices[voice_idx],
		entry_idx,
		mf.cap,
		mf.notes_x0,
		mf.usable_w,
		layout.space,
		clamped_x,
	)
}

apply_barline_drag :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	sys_idx, measure_idx: int,
	clamped_x: f32,
) -> bool {
	if sys_idx < 0 || sys_idx >= layout.system_count {
		return false
	}
	sys := layout.systems[sys_idx]
	if measure_idx < sys.start_measure || measure_idx >= sys.end_measure {
		return false
	}
	ensure_active_weights_len(s, layout.total_measures)
	m_weights := active_measure_weights_ptr(s)
	if layout.view_mode == .Scroll {
		if measure_idx < 0 || measure_idx >= len(m_weights^) {
			return false
		}
		bx, _ := measure_x_and_w(layout, measure_idx)
		new_w := max(layout.space * 2.0, clamped_x - bx)
		m_weights[measure_idx] = clamp(new_w / max(1.0, layout.base_bar_w), 0.05, 16.0)
		return true
	}
	sys_widths := active_sys_widths_ptr(s)

	cur_w: [MAX_MEASURES]f32
	for m in sys.start_measure ..< min(sys.end_measure, MAX_MEASURES) {
		_, bw := measure_x_and_w(layout, m)
		cur_w[m] = bw
	}

	if measure_idx + 1 < sys.end_measure {
		bx, bw := measure_x_and_w(layout, measure_idx)
		_, next_w := measure_x_and_w(layout, measure_idx + 1)
		pair_right_x := bx + bw + next_w
		cur_w[measure_idx] = max(layout.space * 2.0, clamped_x - bx)
		cur_w[measure_idx + 1] = max(layout.space * 2.0, pair_right_x - clamped_x)
	}
	else {
		bx, _ := measure_x_and_w(layout, measure_idx)
		cur_w[measure_idx] = max(layout.space * 2.0, clamped_x - bx)
		new_sys_w := clamp(
			clamped_x - sys.x,
			sys.header_w + f32(sys.end_measure - sys.start_measure) * layout.space * 4.0,
			layout.staff_w,
		)
		for len(sys_widths^) <= sys_idx {
			append(sys_widths, 1.0)
		}
		sys_widths[sys_idx] = new_sys_w / layout.staff_w
	}

	total_w: f32 = 0.0
	for m in sys.start_measure ..< min(sys.end_measure, MAX_MEASURES) {
		total_w += cur_w[m]
	}
	bars_in_sys := f32(max(1, sys.end_measure - sys.start_measure))
	avg_w := total_w > 0.0 ? (total_w / bars_in_sys) : 1.0
	for m in sys.start_measure ..< min(sys.end_measure, MAX_MEASURES) {
		m_weights[m] = cur_w[m] / avg_w
	}
	return true
}

begin_layout_drag :: proc(s: ^Score, target: Layout_Target) -> Layout_Drag {
	if target.kind == .None {
		return {}
	}
	ld := Layout_Drag {
		active = true,
		target = target,
		cur_x  = target.x,
		cur_y  = target.y,
	}
	if target.kind == .Note_Handle {
		if entry_ptr, ok := lookup_entry(
			s,
			target.part_idx,
			target.staff_idx,
			target.measure_idx,
			target.voice_idx,
			target.entry_idx,
		); ok {
			ld.orig_x_offset = entry_ptr.x_offset
		}
	}
	else if is_dynamic_layout_kind(target.kind) {
		if dm_ptr, ok := lookup_dynamic(s, target.part_idx, target.staff_idx, target.dynamic_idx); ok {
			ld.orig_start_dx = dm_ptr.start_dx
			ld.orig_end_dx = dm_ptr.end_dx
			ld.orig_dy = dm_ptr.dy
		}
	}
	else if is_phrase_layout_kind(target.kind) {
		if pm_ptr, ok := lookup_phrase(s, target.part_idx, target.staff_idx, target.phrase_idx); ok {
			ld.orig_start_dx = pm_ptr.start_dx
			ld.orig_end_dx = pm_ptr.end_dx
			ld.orig_dy = pm_ptr.dy
		}
	}
	return ld
}

update_layout_drag :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	ld: ^Layout_Drag,
	world_pos: [2]f32,
) -> bool {
	if !ld.active {
		return false
	}
	t := ld.target
	clamped_x := clamp(world_pos.x, t.min_x, t.max_x)
	if abs(clamped_x - t.x) > 0.05 {
		ld.moved = true
	}
	ld.cur_x = clamped_x

	if is_dynamic_layout_kind(t.kind) {
		clamped_y := clamp(world_pos.y, t.min_y, t.max_y)
		if abs(clamped_y - t.y) > 0.05 {
			ld.moved = true
		}
		ld.cur_y = clamped_y
		dm_ptr, ok := lookup_dynamic(s, t.part_idx, t.staff_idx, t.dynamic_idx)
		if !ok {
			return false
		}
		inv_space := 1.0 / max(1.0, layout.space)
		dx_sp := (clamped_x - t.x) * inv_space
		dy_sp := (clamped_y - t.y) * inv_space
		#partial switch t.kind {
		case .Dynamic_Point, .Dynamic_Start:
			dm_ptr.start_dx = ld.orig_start_dx + dx_sp
			dm_ptr.dy = ld.orig_dy + dy_sp
		case .Dynamic_End:
			dm_ptr.end_dx = ld.orig_end_dx + dx_sp
			dm_ptr.dy = ld.orig_dy + dy_sp
		case .Dynamic_Body:
			dm_ptr.start_dx = ld.orig_start_dx + dx_sp
			dm_ptr.end_dx = ld.orig_end_dx + dx_sp
			dm_ptr.dy = ld.orig_dy + dy_sp
		}
		return true
	}

	if is_phrase_layout_kind(t.kind) {
		clamped_y := clamp(world_pos.y, t.min_y, t.max_y)
		if abs(clamped_y - t.y) > 0.05 {
			ld.moved = true
		}
		ld.cur_y = clamped_y
		pm_ptr, ok := lookup_phrase(s, t.part_idx, t.staff_idx, t.phrase_idx)
		if !ok {
			return false
		}
		inv_space := 1.0 / max(1.0, layout.space)
		dx_sp := (clamped_x - t.x) * inv_space
		dy_sp := (clamped_y - t.y) * inv_space
		#partial switch t.kind {
		case .Phrase_Start:
			pm_ptr.start_dx = ld.orig_start_dx + dx_sp
			pm_ptr.dy = ld.orig_dy + dy_sp
		case .Phrase_End:
			pm_ptr.end_dx = ld.orig_end_dx + dx_sp
			pm_ptr.dy = ld.orig_dy + dy_sp
		case .Phrase_Body:
			pm_ptr.start_dx = ld.orig_start_dx + dx_sp
			pm_ptr.end_dx = ld.orig_end_dx + dx_sp
			pm_ptr.dy = ld.orig_dy + dy_sp
		}
		return true
	}

	if t.kind == .Note_Handle {
		return set_entry_world_x(
			s,
			layout,
			atlas,
			t.part_idx,
			t.staff_idx,
			t.measure_idx,
			t.voice_idx,
			t.entry_idx,
			clamped_x,
		)
	}
	return true
}

finish_layout_drag :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	ld: ^Layout_Drag,
) -> bool {
	if !ld.active {
		return false
	}
	moved := ld.moved
	target := ld.target
	cur_x := ld.cur_x
	ld^ = {}
	if !moved {
		return false
	}
	switch target.kind {
	case .None:
		return false
	case .Note_Handle,
	     .Dynamic_Point,
	     .Dynamic_Start,
	     .Dynamic_End,
	     .Dynamic_Body,
	     .Phrase_Start,
	     .Phrase_End,
	     .Phrase_Body:
		return true
	case .Barline:
		return apply_barline_drag(s, layout, target.sys_idx, target.measure_idx, cur_x)
	}
	return false
}

cancel_layout_drag :: proc(s: ^Score, ld: ^Layout_Drag) -> bool {
	if !ld.active {
		return false
	}
	t := ld.target
	if t.kind == .Note_Handle {
		if entry_ptr, ok := lookup_entry(
			s,
			t.part_idx,
			t.staff_idx,
			t.measure_idx,
			t.voice_idx,
			t.entry_idx,
		); ok {
			entry_ptr.x_offset = ld.orig_x_offset
		}
	}
	else if is_dynamic_layout_kind(t.kind) {
		if dm_ptr, ok := lookup_dynamic(s, t.part_idx, t.staff_idx, t.dynamic_idx); ok {
			dm_ptr.start_dx = ld.orig_start_dx
			dm_ptr.end_dx = ld.orig_end_dx
			dm_ptr.dy = ld.orig_dy
		}
	}
	else if is_phrase_layout_kind(t.kind) {
		if pm_ptr, ok := lookup_phrase(s, t.part_idx, t.staff_idx, t.phrase_idx); ok {
			pm_ptr.start_dx = ld.orig_start_dx
			pm_ptr.end_dx = ld.orig_end_dx
			pm_ptr.dy = ld.orig_dy
		}
	}
	ld^ = {}
	return true
}

apply_layout_target_value :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	target: Layout_Target,
	local_val: f32,
	local_val_y: f32 = 0.0,
) -> bool {
	metrics, ok := layout_target_metrics(s, layout, atlas, target)
	if !ok {
		return false
	}
	clamped_local := clamp(local_val, metrics.min_val, metrics.max_val)
	if is_dynamic_layout_kind(target.kind) {
		dm_ptr, dm_ok := lookup_dynamic(s, target.part_idx, target.staff_idx, target.dynamic_idx)
		if !dm_ok {
			return false
		}
		inv_space := 1.0 / max(1.0, layout.space)
		clamped_y := clamp(local_val_y, metrics.min_val_y, metrics.max_val_y)
		if target.kind == .Dynamic_End {
			dm_ptr.end_dx = clamped_local * inv_space
		}
		else if target.kind == .Dynamic_Body {
			delta_dx := clamped_local * inv_space - dm_ptr.start_dx
			dm_ptr.start_dx += delta_dx
			dm_ptr.end_dx += delta_dx
		}
		else {
			dm_ptr.start_dx = clamped_local * inv_space
		}
		dm_ptr.dy = clamped_y * inv_space
		return true
	}
	if is_phrase_layout_kind(target.kind) {
		pm_ptr, pm_ok := lookup_phrase(s, target.part_idx, target.staff_idx, target.phrase_idx)
		if !pm_ok {
			return false
		}
		inv_space := 1.0 / max(1.0, layout.space)
		clamped_y := clamp(local_val_y, metrics.min_val_y, metrics.max_val_y)
		if target.kind == .Phrase_End {
			pm_ptr.end_dx = clamped_local * inv_space
		}
		else if target.kind == .Phrase_Body {
			delta_dx := clamped_local * inv_space - pm_ptr.start_dx
			pm_ptr.start_dx += delta_dx
			pm_ptr.end_dx += delta_dx
		}
		else {
			pm_ptr.start_dx = clamped_local * inv_space
		}
		pm_ptr.dy = clamped_y * inv_space
		return true
	}
	bar_x, _ := measure_x_and_w(layout, target.measure_idx)
	clamped_world_x := bar_x + clamped_local
	#partial switch target.kind {
	case .Note_Handle:
		return set_entry_world_x(
			s,
			layout,
			atlas,
			target.part_idx,
			target.staff_idx,
			target.measure_idx,
			target.voice_idx,
			target.entry_idx,
			clamped_world_x,
		)
	case .Barline:
		return apply_barline_drag(
			s,
			layout,
			target.sys_idx,
			target.measure_idx,
			clamped_world_x,
		)
	}
	return false
}

reset_layout_target :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	target: Layout_Target,
) -> bool {
	switch target.kind {
	case .None:
		return false
	case .Dynamic_Point, .Dynamic_Start, .Dynamic_End, .Dynamic_Body:
		dm_ptr, ok := lookup_dynamic(s, target.part_idx, target.staff_idx, target.dynamic_idx)
		if !ok || !theory.dynamic_has_custom_offset(dm_ptr^) {
			return false
		}
		dm_ptr.start_dx = 0.0
		dm_ptr.end_dx = 0.0
		dm_ptr.dy = 0.0
		return true
	case .Phrase_Start, .Phrase_End, .Phrase_Body:
		pm_ptr, ok := lookup_phrase(s, target.part_idx, target.staff_idx, target.phrase_idx)
		if !ok || !theory.phrase_has_custom_offset(pm_ptr^) {
			return false
		}
		pm_ptr.start_dx = 0.0
		pm_ptr.end_dx = 0.0
		pm_ptr.dy = 0.0
		return true
	case .Note_Handle:
		entry_ptr, ok := lookup_entry(
			s,
			target.part_idx,
			target.staff_idx,
			target.measure_idx,
			target.voice_idx,
			target.entry_idx,
		)
		if !ok || abs(entry_ptr.x_offset) < 0.0005 {
			return false
		}
		entry_ptr.x_offset = 0.0
		return true
	case .Barline:
		if target.measure_idx == -1 {
			return set_measure_barline(s, -1, .Single_Thin)
		}
		if target.sys_idx < 0 || target.sys_idx >= layout.system_count {
			return false
		}
		sys := layout.systems[target.sys_idx]
		changed := false
		def_style: theory.Barline_Style =
			target.measure_idx == layout.total_measures - 1 ? .Final : .Single_Thin
		if set_measure_barline(s, target.measure_idx, def_style) {
			changed = true
		}
		m_weights := active_measure_weights_ptr(s)
		if layout.view_mode == .Scroll {
			if target.measure_idx >= 0 &&
			   target.measure_idx < len(m_weights^) &&
			   abs(m_weights[target.measure_idx] - 1.0) >= 0.0005 {
				m_weights[target.measure_idx] = 1.0
				changed = true
			}
			return changed
		}
		sys_widths := active_sys_widths_ptr(s)
		for m in sys.start_measure ..< min(sys.end_measure, len(m_weights^)) {
			if abs(m_weights[m] - 1.0) >= 0.0005 {
				m_weights[m] = 1.0
				changed = true
			}
		}
		if target.sys_idx < len(sys_widths^) && abs(sys_widths[target.sys_idx] - 1.0) >= 0.0005 {
			sys_widths[target.sys_idx] = 1.0
			changed = true
		}
		return changed
	}
	return false
}
