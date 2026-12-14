package score

import "../layer"
import "../theory"

toggle_accidental :: proc(tool: ^Editor_Tool, target: theory.Accidental_Override) {
	tool.sel_note = {}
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

toggle_dot :: proc(tool: ^Editor_Tool) {
	tool.sel_note = {}
	if tool.mode != .Note_Entry {
		tool.mode = .Note_Entry
		tool.is_dotted = true
	}
	else {
		tool.is_dotted = !tool.is_dotted
	}
}

toggle_concert_pitch :: proc(s: ^Score) -> bool {
	s.concert_pitch = !s.concert_pitch
	return true
}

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

selection_barline_preview :: proc(s: ^Score, sel: Selection) -> theory.Barline_Style {
	if !sel.active {
		return .Final
	}
	total := measure_count(s)
	if total <= 0 {
		return .Single_Thin
	}
	m_start := clamp(sel.start_measure, 0, total - 1)
	m_end := clamp(sel.end_measure, m_start, total - 1)
	end_style := barline_style_at(s, m_end)
	if end_style != .Single_Thin {
		return end_style
	}
	if m_start == 0 && s.start_barline != .Single_Thin {
		return s.start_barline
	}
	if m_start > 0 {
		prev := barline_style_at(s, m_start - 1)
		if prev == .Repeat_Start || prev == .Repeat_Both {
			return .Repeat_Start
		}
	}
	return .Single_Thin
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

pop_entry_at_world :: proc(s: ^Score, layout: ^Score_Layout, world_pos: [2]f32) -> bool {
	_, part_idx, staff_idx, _, measure_idx, _, ok := locate_measure_at_world(
		s,
		layout,
		world_pos,
		layout.space * 3.0,
	)
	if !ok ||
	   measure_idx < 0 ||
	   measure_idx >= len(s.parts[part_idx].staves[staff_idx].measures) {
		return false
	}
	sm := &s.parts[part_idx].staves[staff_idx].measures[measure_idx]
	return pop_last_entry(sm)
}

@(private = "file")
find_note_pitch_index :: proc(notes: []theory.Note, target_pitch: theory.Pitch) -> int {
	for n, idx in notes {
		if n.pitch == target_pitch {
			return idx
		}
	}
	return 0
}

remove_note_at :: proc(
	s: ^Score,
	part_idx, staff_idx, measure_idx, voice_idx, entry_idx, note_idx: int,
) -> bool {
	_, _, ok := lookup_note(s, part_idx, staff_idx, measure_idx, voice_idx, entry_idx, note_idx)
	if !ok {
		return false
	}
	v := &s.parts[part_idx].staves[staff_idx].measures[measure_idx].voices[voice_idx]
	entry := &v.entries[entry_idx]
	ordered_remove(&entry.notes, note_idx)
	if len(entry.notes) == 0 {
		entry.x_offset = 0.0
		entry.articulation = .None
		all_tail_empty := true
		for tail_i in entry_idx ..< len(v.entries) {
			if len(v.entries[tail_i].notes) > 0 {
				all_tail_empty = false
				break
			}
		}
		if all_tail_empty {
			for len(v.entries) > 0 && len(v.entries[len(v.entries) - 1].notes) == 0 {
				last := pop(&v.entries)
				delete(last.notes)
			}
		}
	}
	return true
}

delete_selected_note :: proc(s: ^Score, sn: ^Selected_Note) -> bool {
	if !sn.active {
		return false
	}
	cur := sn^
	sn^ = {}
	return remove_note_at(
		s,
		cur.part_idx,
		cur.staff_idx,
		cur.measure_idx,
		cur.voice_idx,
		cur.entry_idx,
		cur.note_idx,
	)
}

apply_erase_target :: proc(s: ^Score, target: Erase_Target) -> bool {
	if !target.valid {
		return false
	}
	if !target.is_rest {
		return remove_note_at(
			s,
			target.part_idx,
			target.staff_idx,
			target.measure_idx,
			target.voice_idx,
			target.entry_idx,
			target.note_idx,
		)
	}
	_, ok := lookup_entry(
		s,
		target.part_idx,
		target.staff_idx,
		target.measure_idx,
		target.voice_idx,
		target.entry_idx,
	)
	if !ok {
		return false
	}
	v := &s.parts[target.part_idx].staves[target.staff_idx].measures[target.measure_idx].voices[target.voice_idx]
	for tail_i in target.entry_idx ..< len(v.entries) {
		if len(v.entries[tail_i].notes) > 0 {
			return false
		}
	}
	removed := false
	for len(v.entries) > target.entry_idx {
		last := pop(&v.entries)
		delete(last.notes)
		removed = true
	}
	return removed
}

step_selected_note_pitch :: proc(s: ^Score, sn: ^Selected_Note, delta_staff_step: int) -> bool {
	if !sn.active || delta_staff_step == 0 {
		return false
	}
	entry_ptr, note_ptr, ok := lookup_note(
		s,
		sn.part_idx,
		sn.staff_idx,
		sn.measure_idx,
		sn.voice_idx,
		sn.entry_idx,
		sn.note_idx,
	)
	if !ok {
		return false
	}
	part := &s.parts[sn.part_idx]
	staff := &part.staves[sn.staff_idx]
	sm := &staff.measures[sn.measure_idx]
	d_to_w, c_to_w, written_key := theory.effective_transposition(
		part.transpose,
		sm.meta.key_sig,
		!s.concert_pitch,
	)
	cur_wp := theory.transpose_pitch(note_ptr.pitch, d_to_w, c_to_w)
	cur_st := theory.pitch_to_staff_step(cur_wp, staff.clef)
	dir := delta_staff_step < 0 ? -1 : 1
	cand_st := clamp(cur_st + delta_staff_step, -12, 20)

	for {
		cand_base := theory.staff_step_to_pitch(cand_st, staff.clef, 0)
		occupied := false
		for other, o_idx in entry_ptr.notes {
			if o_idx == sn.note_idx {
				continue
			}
			other_wp := theory.transpose_pitch(other.pitch, d_to_w, c_to_w)
			if other_wp.step == cand_base.step && other_wp.octave == cand_base.octave {
				occupied = true
				break
			}
		}
		if !occupied {
			break
		}
		next_st := cand_st + dir
		if next_st < -12 || next_st > 20 {
			return false
		}
		cand_st = next_st
	}

	if cand_st == cur_st {
		return false
	}
	bar_acc := theory.accidental_state_before(
		written_key,
		sm.voices[sn.voice_idx].entries[:],
		sn.entry_idx,
		d_to_w,
		c_to_w,
	)
	base_wp := theory.staff_step_to_pitch(cand_st, staff.clef, 0)
	oct := clamp(int(base_wp.octave), 0, len(bar_acc.active) - 1)
	new_wp := theory.Pitch {
		step   = base_wp.step,
		octave = base_wp.octave,
		alter  = bar_acc.active[oct][base_wp.step],
	}
	new_concert := theory.transpose_pitch(new_wp, -d_to_w, -c_to_w)
	note_ptr.pitch = new_concert
	theory.sort_chord_notes(entry_ptr.notes[:])
	sn.note_idx = find_note_pitch_index(entry_ptr.notes[:], new_concert)
	return true
}

apply_selected_note_accidental :: proc(
	s: ^Score,
	sn: ^Selected_Note,
	acc: theory.Accidental_Override,
) -> bool {
	if !sn.active || acc == .None {
		return false
	}
	entry_ptr, note_ptr, ok := lookup_note(
		s,
		sn.part_idx,
		sn.staff_idx,
		sn.measure_idx,
		sn.voice_idx,
		sn.entry_idx,
		sn.note_idx,
	)
	if !ok {
		return false
	}
	part := &s.parts[sn.part_idx]
	staff := &part.staves[sn.staff_idx]
	sm := &staff.measures[sn.measure_idx]
	d_to_w, c_to_w, written_key := theory.effective_transposition(
		part.transpose,
		sm.meta.key_sig,
		!s.concert_pitch,
	)
	bar_acc := theory.accidental_state_before(
		written_key,
		sm.voices[sn.voice_idx].entries[:],
		sn.entry_idx,
		d_to_w,
		c_to_w,
	)
	cur_wp := theory.transpose_pitch(note_ptr.pitch, d_to_w, c_to_w)
	oct := clamp(int(cur_wp.octave), 0, len(bar_acc.active) - 1)
	active_alter := bar_acc.active[oct][cur_wp.step]

	want_alter: i8 = active_alter
	#partial switch acc {
	case .Flat:
		want_alter = -1
	case .Natural:
		want_alter = 0
	case .Sharp:
		want_alter = 1
	}
	if cur_wp.alter == want_alter {
		if want_alter != active_alter {
			want_alter = active_alter
		}
		else {
			return false
		}
	}
	new_wp := theory.Pitch {
		step   = cur_wp.step,
		octave = cur_wp.octave,
		alter  = want_alter,
	}
	new_concert := theory.transpose_pitch(new_wp, -d_to_w, -c_to_w)
	if new_concert == note_ptr.pitch {
		return false
	}
	note_ptr.pitch = new_concert
	theory.sort_chord_notes(entry_ptr.notes[:])
	sn.note_idx = find_note_pitch_index(entry_ptr.notes[:], new_concert)
	return true
}

step_selected_note_horizontal :: proc(s: ^Score, sn: ^Selected_Note, dir: int) -> bool {
	if !sn.active || dir == 0 {
		return false
	}
	if sn.part_idx < 0 || sn.part_idx >= len(s.parts) {
		return false
	}
	part := &s.parts[sn.part_idx]
	if sn.staff_idx < 0 || sn.staff_idx >= len(part.staves) {
		return false
	}
	staff := &part.staves[sn.staff_idx]
	m := sn.measure_idx
	e := sn.entry_idx
	step := dir > 0 ? 1 : -1

	if step > 0 {
		e += 1
		for m < len(staff.measures) {
			sm := &staff.measures[m]
			if sn.voice_idx >= 0 && sn.voice_idx < len(sm.voices) {
				entries := sm.voices[sn.voice_idx].entries[:]
				for e < len(entries) {
					if len(entries[e].notes) > 0 {
						sn.measure_idx = m
						sn.entry_idx = e
						sn.note_idx = len(entries[e].notes) - 1
						return true
					}
					e += 1
				}
			}
			m += 1
			e = 0
		}
	}
	else {
		e -= 1
		for m >= 0 {
			if m < len(staff.measures) {
				sm := &staff.measures[m]
				if sn.voice_idx >= 0 && sn.voice_idx < len(sm.voices) {
					entries := sm.voices[sn.voice_idx].entries[:]
					if e >= len(entries) {
						e = len(entries) - 1
					}
					for e >= 0 {
						if len(entries[e].notes) > 0 {
							sn.measure_idx = m
							sn.entry_idx = e
							sn.note_idx = len(entries[e].notes) - 1
							return true
						}
						e -= 1
					}
				}
			}
			m -= 1
			if m >= 0 && m < len(staff.measures) && sn.voice_idx < len(staff.measures[m].voices) {
				e = len(staff.measures[m].voices[sn.voice_idx].entries) - 1
			}
		}
	}
	return false
}

apply_note_target :: proc(
	s: ^Score,
	target: Note_Target,
	tool_dur: theory.Note_Kind,
	is_dotted: bool,
	is_rest: bool,
	acc_override: theory.Accidental_Override,
	artic: theory.Articulation_Kind = .None,
) -> (
	mutated: bool,
	selected: Selected_Note,
) {
	#partial switch target.kind {
	case .None:
		return false, {}
	case .Append_Entry:
		sm := &s.parts[target.part_idx].staves[target.staff_idx].measures[target.measure_idx]
		if len(sm.voices) == 0 {
			append(&sm.voices, theory.Voice{})
		}
		entry := theory.Entry {
			duration     = target.effective_dur,
			articulation = is_rest ? .None : artic,
		}
		if !is_rest {
			append(&entry.notes, theory.Note{pitch = target.pitch})
		}
		append(&sm.voices[0].entries, entry)
		return true, {}
	case .Existing_Entry:
		part := &s.parts[target.part_idx]
		sm := &part.staves[target.staff_idx].measures[target.measure_idx]
		if len(sm.voices) == 0 || target.entry_idx >= len(sm.voices[0].entries) {
			return false, {}
		}
		v := &sm.voices[0]
		entry := &v.entries[target.entry_idx]
		req_dur := theory.note_kind_to_rational(tool_dur, is_dotted)
		if is_rest {
			if len(entry.notes) == 0 {
				old_dur := entry.duration
				if theory.rational_cmp(req_dur, old_dur) < 0 {
					entry.duration = req_dur
					entry.x_offset = 0.0
					rem := theory.rational_sub(old_dur, req_dur)
					theory.inject_remainder_rests(&v.entries, target.entry_idx + 1, rem)
					return true, {}
				}
				return false, {}
			}
			clear(&entry.notes)
			entry.x_offset = 0.0
			entry.articulation = .None
			return true, {}
		}
		if len(entry.notes) == 0 {
			old_dur := entry.duration
			entry.x_offset = 0.0
			entry.articulation = artic
			if theory.rational_cmp(req_dur, old_dur) < 0 {
				entry.duration = req_dur
				append(&entry.notes, theory.Note{pitch = target.pitch})
				rem := theory.rational_sub(old_dur, req_dur)
				theory.inject_remainder_rests(&v.entries, target.entry_idx + 1, rem)
			}
			else {
				append(&entry.notes, theory.Note{pitch = target.pitch})
			}
			return true, {}
		}
		d_to_written, c_to_written, _ := theory.effective_transposition(
			part.transpose,
			sm.meta.key_sig,
			!s.concert_pitch,
		)
		for &n, n_idx in entry.notes {
			disp_p := theory.transpose_pitch(n.pitch, d_to_written, c_to_written)
			if disp_p.step == target.written_pitch.step &&
			   disp_p.octave == target.written_pitch.octave {
				mut := false
				sel_idx := n_idx
				if acc_override != .None && disp_p.alter != target.written_pitch.alter {
					n.pitch = target.pitch
					theory.sort_chord_notes(entry.notes[:])
					sel_idx = find_note_pitch_index(entry.notes[:], target.pitch)
					mut = true
				}
				if artic != .None && entry.articulation != artic {
					entry.articulation = artic
					mut = true
				}
				return mut, Selected_Note {
					active      = true,
					part_idx    = target.part_idx,
					staff_idx   = target.staff_idx,
					measure_idx = target.measure_idx,
					voice_idx   = 0,
					entry_idx   = target.entry_idx,
					note_idx    = sel_idx,
				}
			}
		}
		if artic != .None && entry.articulation == .None {
			entry.articulation = artic
		}
		append(&entry.notes, theory.Note{pitch = target.pitch})
		theory.sort_chord_notes(entry.notes[:])
		return true, {}
	}
	return false, {}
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
	case .Note_Handle, .Dynamic_Point, .Dynamic_Start, .Dynamic_End, .Dynamic_Body:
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

reset_layout_at_world :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	world_pos: [2]f32,
) -> bool {
	target := resolve_layout_target(s, layout, atlas, world_pos)
	return reset_layout_target(s, layout, target)
}

@(private = "file")
upsert_staff_dynamic :: proc(
	staff: ^Staff,
	raw_dm: theory.Dynamic_Mark,
	toggle_if_identical: bool,
) -> bool {
	if raw_dm.kind == .None {
		return false
	}
	dm := raw_dm
	dm.start_beat = theory.rational_reduce(dm.start_beat)
	dm.end_beat = theory.rational_reduce(dm.end_beat)
	is_span := theory.dynamic_is_spanner(dm.kind)
	for existing, i in staff.dynamics {
		if existing.start_measure == dm.start_measure &&
		   theory.rational_cmp(existing.start_beat, dm.start_beat) == 0 &&
		   theory.dynamic_is_spanner(existing.kind) == is_span {
			if toggle_if_identical &&
			   existing.kind == dm.kind &&
			   existing.end_measure == dm.end_measure &&
			   theory.rational_cmp(existing.end_beat, dm.end_beat) == 0 {
				ordered_remove(&staff.dynamics, i)
				return true
			}
			staff.dynamics[i] = dm
			sort_staff_dynamics(staff.dynamics[:])
			return true
		}
	}
	// If inserting a spanner, remove any overlapping spanner on this staff to prevent stacked double hairpins
	if is_span {
		for i := len(staff.dynamics) - 1; i >= 0; i -= 1 {
			ex := staff.dynamics[i]
			if !theory.dynamic_is_spanner(ex.kind) {
				continue
			}
			ends_before :=
				compare_dynamic_pos(ex.end_measure, ex.end_beat, dm.start_measure, dm.start_beat) <= 0
			starts_after :=
				compare_dynamic_pos(ex.start_measure, ex.start_beat, dm.end_measure, dm.end_beat) >= 0
			if !ends_before && !starts_after {
				ordered_remove(&staff.dynamics, i)
			}
		}
	}
	append(&staff.dynamics, dm)
	sort_staff_dynamics(staff.dynamics[:])
	return true
}

@(private = "file")
dynamic_overlaps_range :: proc(
	dm: theory.Dynamic_Mark,
	m_lo: int,
	start_b: theory.Rational,
	m_hi: int,
	end_b: theory.Rational,
) -> bool {
	if !theory.dynamic_is_spanner(dm.kind) {
		return(
			compare_dynamic_pos(dm.start_measure, dm.start_beat, m_lo, start_b) >= 0 &&
			compare_dynamic_pos(dm.start_measure, dm.start_beat, m_hi, end_b) < 0
		)
	}
	return(
		compare_dynamic_pos(dm.end_measure, dm.end_beat, m_lo, start_b) > 0 &&
		compare_dynamic_pos(dm.start_measure, dm.start_beat, m_hi, end_b) < 0
	)
}

clear_selection_dynamics :: proc(s: ^Score, sel: Selection) -> bool {
	if !sel.active {
		return false
	}
	total := measure_count(s)
	if total <= 0 {
		return false
	}
	m_lo := clamp(sel.start_measure, 0, total - 1)
	m_hi := clamp(sel.end_measure, m_lo, total - 1)
	start_b, end_b := selection_beat_bounds(s, sel)
	changed := false
	p_lo, p_hi := visible_part_range(s)
	flat_s := 0
	for p_idx in p_lo ..< p_hi {
		part := &s.parts[p_idx]
		for &staff in part.staves {
			if flat_s >= sel.start_staff && flat_s <= sel.end_staff {
				for i := len(staff.dynamics) - 1; i >= 0; i -= 1 {
					if dynamic_overlaps_range(staff.dynamics[i], m_lo, start_b, m_hi, end_b) {
						ordered_remove(&staff.dynamics, i)
						changed = true
					}
				}
			}
			flat_s += 1
		}
	}
	return changed
}

apply_selection_dynamic :: proc(
	s: ^Score,
	sel: Selection,
	kind: theory.Dynamic_Kind,
) -> bool {
	if !sel.active {
		return false
	}
	if kind == .None {
		return clear_selection_dynamics(s, sel)
	}
	total := measure_count(s)
	if total <= 0 {
		return false
	}
	m_lo := clamp(sel.start_measure, 0, total - 1)
	m_hi := clamp(sel.end_measure, m_lo, total - 1)
	start_b, end_b := selection_beat_bounds(s, sel)
	changed := false
	p_lo, p_hi := visible_part_range(s)
	flat_s := 0
	for p_idx in p_lo ..< p_hi {
		part := &s.parts[p_idx]
		part_first_flat := flat_s
		part_last_flat := flat_s + len(part.staves) - 1
		whole_grand_selected :=
			len(part.staves) > 1 &&
			sel.start_staff <= part_first_flat &&
			sel.end_staff >= part_last_flat
		for &staff, st_idx in part.staves {
			in_sel := flat_s >= sel.start_staff && flat_s <= sel.end_staff
			flat_s += 1
			if !in_sel || (whole_grand_selected && st_idx > 0) {
				continue
			}
			dm := theory.Dynamic_Mark {
				kind          = kind,
				start_measure = m_lo,
				start_beat    = start_b,
				end_measure   = theory.dynamic_is_spanner(kind) ? m_hi : m_lo,
				end_beat      = theory.dynamic_is_spanner(kind) ? end_b : start_b,
			}
			if upsert_staff_dynamic(&staff, dm, true) {
				changed = true
			}
		}
	}
	return changed
}

selection_dynamic_preview :: proc(s: ^Score, sel: Selection) -> theory.Dynamic_Kind {
	if !sel.active {
		return .None
	}
	total := measure_count(s)
	if total <= 0 {
		return .None
	}
	m_lo := clamp(sel.start_measure, 0, total - 1)
	m_hi := clamp(sel.end_measure, m_lo, total - 1)
	start_b, end_b := selection_beat_bounds(s, sel)
	p_lo, p_hi := visible_part_range(s)
	flat_s := 0
	for p_idx in p_lo ..< p_hi {
		for &staff in s.parts[p_idx].staves {
			if flat_s >= sel.start_staff && flat_s <= sel.end_staff {
				for dm in staff.dynamics {
					if dynamic_overlaps_range(dm, m_lo, start_b, m_hi, end_b) {
						return dm.kind
					}
				}
			}
			flat_s += 1
		}
	}
	return .None
}

begin_dynamic_drag :: proc(target: Dynamic_Target) -> Dynamic_Drag {
	if !target.valid {
		return {}
	}
	return Dynamic_Drag {
		active = true,
		start  = target,
		cur    = target,
		moved  = false,
	}
}

update_dynamic_drag :: proc(dd: ^Dynamic_Drag, target: Dynamic_Target) -> bool {
	if !dd.active || !target.valid {
		return false
	}
	if target.part_idx != dd.start.part_idx || target.staff_idx != dd.start.staff_idx {
		return false
	}
	if target.measure_idx != dd.cur.measure_idx ||
	   theory.rational_cmp(target.beat, dd.cur.beat) != 0 {
		dd.cur = target
		if target.measure_idx != dd.start.measure_idx ||
		   theory.rational_cmp(target.beat, dd.start.beat) != 0 {
			dd.moved = true
		}
		return true
	}
	return false
}

cancel_dynamic_drag :: proc(dd: ^Dynamic_Drag) -> bool {
	if !dd.active {
		return false
	}
	dd^ = {}
	return true
}

finish_dynamic_drag :: proc(
	s: ^Score,
	dd: ^Dynamic_Drag,
	kind: theory.Dynamic_Kind,
) -> bool {
	if !dd.active {
		return false
	}
	drag_copy := dd^
	dd^ = {}
	dm, ok := resolve_dynamic_drag_mark(drag_copy, kind)
	if !ok {
		return false
	}
	if drag_copy.start.part_idx < 0 || drag_copy.start.part_idx >= len(s.parts) {
		return false
	}
	part := &s.parts[drag_copy.start.part_idx]
	if drag_copy.start.staff_idx < 0 || drag_copy.start.staff_idx >= len(part.staves) {
		return false
	}
	staff := &part.staves[drag_copy.start.staff_idx]
	if dm.end_measure >= len(staff.measures) {
		dm.end_measure = max(0, len(staff.measures) - 1)
		if dm.end_measure < len(staff.measures) {
			dm.end_beat = theory.measure_capacity(staff.measures[dm.end_measure].meta)
		}
	}
	return upsert_staff_dynamic(staff, dm, !drag_copy.moved)
}

remove_dynamic_at_world :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	world_pos: [2]f32,
) -> bool {
	sys_idx, part_idx, staff_idx, _, measure_idx, _, hit_ok := locate_measure_at_world(
		s,
		layout,
		world_pos,
		layout.space * 5.0,
	)
	if !hit_ok {
		return false
	}
	staff := &s.parts[part_idx].staves[staff_idx]
	if len(staff.dynamics) == 0 {
		return false
	}
	best_idx := -1
	best_dist := max(f32)
	for dm, i in staff.dynamics {
		if measure_idx < dm.start_measure || measure_idx > dm.end_measure {
			continue
		}
		x0 := staff_beat_to_world_x(
			s,
			layout,
			atlas,
			part_idx,
			staff_idx,
			sys_idx,
			max(dm.start_measure, layout.systems[sys_idx].start_measure),
			dm.start_measure >= layout.systems[sys_idx].start_measure ? dm.start_beat : theory.Rational{0, 1},
			false,
		)
		d := abs(world_pos.x - x0)
		if theory.dynamic_is_spanner(dm.kind) {
			sys := layout.systems[sys_idx]
			em := min(dm.end_measure, sys.end_measure - 1)
			eb := dm.end_measure < sys.end_measure ? dm.end_beat : theory.measure_capacity(staff.measures[em].meta)
			x1 := staff_beat_to_world_x(s, layout, atlas, part_idx, staff_idx, sys_idx, em, eb, true)
			if world_pos.x >= min(x0, x1) - layout.space && world_pos.x <= max(x0, x1) + layout.space {
				d = min(d, layout.space * 0.5)
			}
		}
		if d < best_dist {
			best_dist = d
			best_idx = i
		}
	}
	if best_idx >= 0 && best_dist <= layout.space * 3.0 {
		ordered_remove(&staff.dynamics, best_idx)
		return true
	}
	return false
}

apply_selected_note_articulation :: proc(
	s: ^Score,
	sn: Selected_Note,
	kind: theory.Articulation_Kind,
) -> bool {
	if !sn.active {
		return false
	}
	entry_ptr, ok := lookup_entry(
		s,
		sn.part_idx,
		sn.staff_idx,
		sn.measure_idx,
		sn.voice_idx,
		sn.entry_idx,
	)
	if !ok || len(entry_ptr.notes) == 0 {
		return false
	}
	next_kind := kind
	if kind != .None && entry_ptr.articulation == kind {
		next_kind = .None
	}
	if entry_ptr.articulation == next_kind {
		return false
	}
	entry_ptr.articulation = next_kind
	return true
}

apply_articulation_target :: proc(
	s: ^Score,
	target: Articulation_Target,
	kind: theory.Articulation_Kind,
) -> (
	mutated: bool,
	applied_kind: theory.Articulation_Kind,
) {
	if !target.valid {
		return false, .None
	}
	entry_ptr, ok := lookup_entry(
		s,
		target.part_idx,
		target.staff_idx,
		target.measure_idx,
		target.voice_idx,
		target.entry_idx,
	)
	if !ok || len(entry_ptr.notes) == 0 {
		return false, .None
	}
	next_kind := kind
	if kind != .None && entry_ptr.articulation == kind {
		next_kind = .None
	}
	if entry_ptr.articulation == next_kind {
		return false, entry_ptr.articulation
	}
	entry_ptr.articulation = next_kind
	return true, next_kind
}

remove_articulation_at_world :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	world_pos: [2]f32,
) -> bool {
	target := resolve_articulation_target(s, layout, atlas, world_pos)
	if !target.valid {
		return false
	}
	mut, _ := apply_articulation_target(s, target, .None)
	return mut
}

clear_selection_articulations :: proc(s: ^Score, sel: Selection) -> bool {
	if !sel.active {
		return false
	}
	total := measure_count(s)
	if total <= 0 {
		return false
	}
	m_lo := clamp(sel.start_measure, 0, total - 1)
	m_hi := clamp(sel.end_measure, m_lo, total - 1)
	start_b, end_b := selection_beat_bounds(s, sel)
	changed := false
	p_lo, p_hi := visible_part_range(s)
	flat_s := 0
	for p_idx in p_lo ..< p_hi {
		for &staff in s.parts[p_idx].staves {
			if flat_s >= sel.start_staff && flat_s <= sel.end_staff {
				for m in m_lo ..= min(m_hi, len(staff.measures) - 1) {
					for &voice in staff.measures[m].voices {
						cur := theory.Rational{0, 1}
						for &entry in voice.entries {
							if compare_dynamic_pos(m, cur, m_lo, start_b) >= 0 &&
							   compare_dynamic_pos(m, cur, m_hi, end_b) < 0 &&
							   entry.articulation != .None {
								entry.articulation = .None
								changed = true
							}
							cur = theory.rational_add(cur, entry.duration)
						}
					}
				}
			}
			flat_s += 1
		}
	}
	return changed
}

apply_selection_articulation :: proc(
	s: ^Score,
	sel: Selection,
	kind: theory.Articulation_Kind,
) -> bool {
	if !sel.active {
		return false
	}
	if kind == .None {
		return clear_selection_articulations(s, sel)
	}
	total := measure_count(s)
	if total <= 0 {
		return false
	}
	m_lo := clamp(sel.start_measure, 0, total - 1)
	m_hi := clamp(sel.end_measure, m_lo, total - 1)
	start_b, end_b := selection_beat_bounds(s, sel)
	changed := false
	p_lo, p_hi := visible_part_range(s)
	flat_s := 0
	for p_idx in p_lo ..< p_hi {
		for &staff in s.parts[p_idx].staves {
			if flat_s >= sel.start_staff && flat_s <= sel.end_staff {
				for m in m_lo ..= min(m_hi, len(staff.measures) - 1) {
					for &voice in staff.measures[m].voices {
						cur := theory.Rational{0, 1}
						for &entry in voice.entries {
							if compare_dynamic_pos(m, cur, m_lo, start_b) >= 0 &&
							   compare_dynamic_pos(m, cur, m_hi, end_b) < 0 &&
							   len(entry.notes) > 0 &&
							   entry.articulation != kind {
								entry.articulation = kind
								changed = true
							}
							cur = theory.rational_add(cur, entry.duration)
						}
					}
				}
			}
			flat_s += 1
		}
	}
	return changed
}
