package score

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

toggle_tie :: proc(tool: ^Editor_Tool) {
	tool.sel_note = {}
	if tool.mode != .Note_Entry {
		tool.mode = .Note_Entry
		tool.is_tied = true
		tool.is_rest = false
	}
	else {
		tool.is_tied = !tool.is_tied
		if tool.is_tied {
			tool.is_rest = false
		}
	}
}

toggle_concert_pitch :: proc(s: ^Score) -> bool {
	s.concert_pitch = !s.concert_pitch
	return true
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
	sanitize_staff_ties(&s.parts[part_idx].staves[staff_idx])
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
	if removed {
		sanitize_staff_ties(&s.parts[target.part_idx].staves[target.staff_idx])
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
	note_ptr.tie_start = false
	note_ptr.tie_end = false
	theory.sort_chord_notes(entry_ptr.notes[:])
	sn.note_idx = find_note_pitch_index(entry_ptr.notes[:], new_concert)
	sanitize_staff_ties(staff)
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
	note_ptr.tie_start = false
	note_ptr.tie_end = false
	theory.sort_chord_notes(entry_ptr.notes[:])
	sn.note_idx = find_note_pitch_index(entry_ptr.notes[:], new_concert)
	sanitize_staff_ties(staff)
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

@(private = "file")
link_incoming_tie_if_matching :: proc(
	staff: ^Staff,
	voice_idx, m_idx, e_idx: int,
	pitch: theory.Pitch,
) -> bool {
	_, _, prev_e, has_prev := prev_voice_entry_coords(staff, voice_idx, m_idx, e_idx)
	if !has_prev || len(prev_e.notes) == 0 {
		return false
	}
	for &pn in prev_e.notes {
		if pn.pitch == pitch {
			pn.tie_start = true
			return true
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
	is_tied: bool = false,
) -> (
	mutated: bool,
	selected: Selected_Note,
) {
	#partial switch target.kind {
	case .None:
		return false, {}
	case .Append_Entry:
		staff := &s.parts[target.part_idx].staves[target.staff_idx]
		sm := &staff.measures[target.measure_idx]
		if len(sm.voices) == 0 {
			append(&sm.voices, theory.Voice{})
		}
		entry := theory.Entry {
			duration     = target.effective_dur,
			articulation = is_rest ? .None : artic,
		}
		if !is_rest {
			new_e_idx := len(sm.voices[0].entries)
			tied_in := is_tied && link_incoming_tie_if_matching(staff, 0, target.measure_idx, new_e_idx, target.pitch)
			append(&entry.notes, theory.Note{pitch = target.pitch, tie_end = tied_in})
		}
		append(&sm.voices[0].entries, entry)
		return true, {}
	case .Existing_Entry:
		part := &s.parts[target.part_idx]
		staff := &part.staves[target.staff_idx]
		sm := &staff.measures[target.measure_idx]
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
			sanitize_staff_ties(staff)
			return true, {}
		}
		if len(entry.notes) == 0 {
			old_dur := entry.duration
			entry.x_offset = 0.0
			entry.articulation = artic
			tied_in := is_tied && link_incoming_tie_if_matching(staff, 0, target.measure_idx, target.entry_idx, target.pitch)
			new_note := theory.Note{pitch = target.pitch, tie_end = tied_in}
			if theory.rational_cmp(req_dur, old_dur) < 0 {
				entry.duration = req_dur
				append(&entry.notes, new_note)
				rem := theory.rational_sub(old_dur, req_dur)
				theory.inject_remainder_rests(&v.entries, target.entry_idx + 1, rem)
			}
			else {
				append(&entry.notes, new_note)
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
					n.tie_start = false
					n.tie_end = false
					theory.sort_chord_notes(entry.notes[:])
					sel_idx = find_note_pitch_index(entry.notes[:], target.pitch)
					sanitize_staff_ties(staff)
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
		tied_in := is_tied && link_incoming_tie_if_matching(staff, 0, target.measure_idx, target.entry_idx, target.pitch)
		append(&entry.notes, theory.Note{pitch = target.pitch, tie_end = tied_in})
		theory.sort_chord_notes(entry.notes[:])
		return true, {}
	}
	return false, {}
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

// Toggles a tie on the currently selected note:
// 1. If the next rhythmic entry has the same pitch, toggles `tie_start` / `tie_end` between them.
// 2. If the next rhythmic entry is a rest, populates that rest with the tied pitch.
// 3. Otherwise, if the note has an incoming `tie_end` from the previous entry, unlinks that incoming tie,
//    or toggles `tie_start` (laissez-vibrer) when at the end of a phrase/measure.
toggle_selected_note_tie :: proc(s: ^Score, sn: Selected_Note) -> bool {
	if !sn.active {
		return false
	}
	_, note_ptr, ok := lookup_note(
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
	staff := &s.parts[sn.part_idx].staves[sn.staff_idx]
	pitch := note_ptr.pitch
	_, _, next_e, has_next := next_voice_entry_coords(
		staff,
		sn.voice_idx,
		sn.measure_idx,
		sn.entry_idx,
	)
	if has_next {
		for &nn in next_e.notes {
			if nn.pitch == pitch {
				want_tie := !(note_ptr.tie_start && nn.tie_end)
				note_ptr.tie_start = want_tie
				nn.tie_end = want_tie
				return true
			}
		}
		if len(next_e.notes) == 0 {
			note_ptr.tie_start = true
			append(&next_e.notes, theory.Note{pitch = pitch, tie_end = true})
			return true
		}
	}
	// If no forward pitch match exists, check if this note is the end of an incoming tie and untie it
	if note_ptr.tie_end {
		if _, _, prev_e, has_prev := prev_voice_entry_coords(
			staff,
			sn.voice_idx,
			sn.measure_idx,
			sn.entry_idx,
		); has_prev {
			for &pn in prev_e.notes {
				if pn.pitch == pitch {
					pn.tie_start = false
				}
			}
		}
		note_ptr.tie_end = false
		return true
	}
	note_ptr.tie_start = !note_ptr.tie_start
	return true
}

apply_selection_ties :: proc(s: ^Score, sel: Selection) -> bool {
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
	p_lo, p_hi := visible_part_range(s)

	// Pass 1: Check whether any tieable consecutive same-pitch pair in the selection is currently untied,
	// or whether any existing ties appear inside the selection.
	can_add_tie := false
	has_existing_tie := false
	flat_s := 0
	for p_idx in p_lo ..< p_hi {
		for &staff in s.parts[p_idx].staves {
			if flat_s >= sel.start_staff && flat_s <= sel.end_staff {
				for m in m_lo ..= min(m_hi, len(staff.measures) - 1) {
					for &voice, v_idx in staff.measures[m].voices {
						cur := theory.Rational{0, 1}
						for &entry, e_idx in voice.entries {
							in_range :=
								compare_dynamic_pos(m, cur, m_lo, start_b) >= 0 &&
								compare_dynamic_pos(m, cur, m_hi, end_b) < 0
							if in_range && len(entry.notes) > 0 {
								next_m, _, next_e, has_next := next_voice_entry_coords(
									&staff,
									v_idx,
									m,
									e_idx,
								)
								for n in entry.notes {
									if n.tie_start || n.tie_end {
										has_existing_tie = true
									}
									if has_next && next_m <= m_hi {
										for nn in next_e.notes {
											if nn.pitch == n.pitch && !(n.tie_start && nn.tie_end) {
												can_add_tie = true
											}
										}
									}
								}
							}
							cur = theory.rational_add(cur, entry.duration)
						}
					}
				}
			}
			flat_s += 1
		}
	}

	if !can_add_tie && !has_existing_tie {
		return false
	}

	changed := false
	flat_s = 0
	for p_idx in p_lo ..< p_hi {
		for &staff in s.parts[p_idx].staves {
			if flat_s >= sel.start_staff && flat_s <= sel.end_staff {
				for m in m_lo ..= min(m_hi, len(staff.measures) - 1) {
					for &voice, v_idx in staff.measures[m].voices {
						cur := theory.Rational{0, 1}
						for &entry, e_idx in voice.entries {
							in_range :=
								compare_dynamic_pos(m, cur, m_lo, start_b) >= 0 &&
								compare_dynamic_pos(m, cur, m_hi, end_b) < 0
							if in_range && len(entry.notes) > 0 {
								if can_add_tie {
									next_m, _, next_e, has_next := next_voice_entry_coords(
										&staff,
										v_idx,
										m,
										e_idx,
									)
									if has_next && next_m <= m_hi {
										for &n in entry.notes {
											for &nn in next_e.notes {
												if nn.pitch == n.pitch && !(n.tie_start && nn.tie_end) {
													n.tie_start = true
													nn.tie_end = true
													changed = true
												}
											}
										}
									}
								}
								else {
									for &n in entry.notes {
										if n.tie_start || n.tie_end {
											n.tie_start = false
											n.tie_end = false
											changed = true
										}
									}
								}
							}
							cur = theory.rational_add(cur, entry.duration)
						}
					}
				}
				if !can_add_tie {
					sanitize_staff_ties(&staff)
				}
			}
			flat_s += 1
		}
	}
	return changed
}
