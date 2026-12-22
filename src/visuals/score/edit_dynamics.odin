package score

import "../theory"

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

remove_dynamic_at :: proc(s: ^Score, part_idx, staff_idx, dynamic_idx: int) -> bool {
	if _, ok := lookup_dynamic(s, part_idx, staff_idx, dynamic_idx); !ok {
		return false
	}
	ordered_remove(&s.parts[part_idx].staves[staff_idx].dynamics, dynamic_idx)
	return true
}

@(private = "file")
upsert_staff_phrase :: proc(
	staff: ^Staff,
	raw_pm: theory.Phrase_Mark,
	toggle_if_identical: bool,
) -> bool {
	if raw_pm.kind == .None {
		return false
	}
	pm := raw_pm
	pm.start_beat = theory.rational_reduce(pm.start_beat)
	pm.end_beat = theory.rational_reduce(pm.end_beat)
	if compare_dynamic_pos(pm.end_measure, pm.end_beat, pm.start_measure, pm.start_beat) <= 0 {
		return false
	}
	for existing, i in staff.phrases {
		if existing.start_measure == pm.start_measure &&
		   theory.rational_cmp(existing.start_beat, pm.start_beat) == 0 &&
		   existing.end_measure == pm.end_measure &&
		   theory.rational_cmp(existing.end_beat, pm.end_beat) == 0 {
			if toggle_if_identical && existing.kind == pm.kind {
				ordered_remove(&staff.phrases, i)
				return true
			}
			staff.phrases[i] = pm
			sort_staff_phrases(staff.phrases[:])
			return true
		}
	}
	// Replace overlapping phrase marks on the same staff so phrases don't double-stack unintentionally
	for i := len(staff.phrases) - 1; i >= 0; i -= 1 {
		ex := staff.phrases[i]
		ends_before :=
			compare_dynamic_pos(ex.end_measure, ex.end_beat, pm.start_measure, pm.start_beat) <= 0
		starts_after :=
			compare_dynamic_pos(ex.start_measure, ex.start_beat, pm.end_measure, pm.end_beat) >= 0
		if !ends_before && !starts_after {
			ordered_remove(&staff.phrases, i)
		}
	}
	append(&staff.phrases, pm)
	sort_staff_phrases(staff.phrases[:])
	return true
}

clear_selection_phrases :: proc(s: ^Score, sel: Selection) -> bool {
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
				for i := len(staff.phrases) - 1; i >= 0; i -= 1 {
					if phrase_overlaps_range(staff.phrases[i], m_lo, start_b, m_hi, end_b) {
						ordered_remove(&staff.phrases, i)
						changed = true
					}
				}
			}
			flat_s += 1
		}
	}
	return changed
}

apply_selection_phrase :: proc(
	s: ^Score,
	sel: Selection,
	kind: theory.Phrase_Kind,
) -> bool {
	if !sel.active {
		return false
	}
	if kind == .None {
		return clear_selection_phrases(s, sel)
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
				// Snap phrase start/end to the first and last pitched note onsets inside the selection
				has_first := false
				first_m := m_lo
				first_b := start_b
				last_m := m_hi
				last_b := end_b
				note_cnt := 0
				for m in m_lo ..= min(m_hi, len(staff.measures) - 1) {
					sm := &staff.measures[m]
					if len(sm.voices) == 0 {
						continue
					}
					cur := theory.Rational{0, 1}
					for &entry in sm.voices[0].entries {
						if len(entry.notes) > 0 &&
						   compare_dynamic_pos(m, cur, m_lo, start_b) >= 0 &&
						   compare_dynamic_pos(m, cur, m_hi, end_b) < 0 {
							if !has_first {
								first_m = m
								first_b = cur
								has_first = true
							}
							last_m = m
							last_b = cur
							note_cnt += 1
						}
						cur = theory.rational_add(cur, entry.duration)
					}
				}
				pm := theory.Phrase_Mark {
					kind          = kind,
					start_measure = has_first ? first_m : m_lo,
					start_beat    = has_first ? first_b : start_b,
					end_measure   = note_cnt >= 2 ? last_m : m_hi,
					end_beat      = note_cnt >= 2 ? last_b : end_b,
				}
				if upsert_staff_phrase(&staff, pm, true) {
					changed = true
				}
			}
			flat_s += 1
		}
	}
	return changed
}

begin_phrase_drag :: proc(target: Phrase_Target) -> Phrase_Drag {
	if !target.valid {
		return {}
	}
	return Phrase_Drag {
		active = true,
		start  = target,
		cur    = target,
		moved  = false,
	}
}

update_phrase_drag :: proc(pd: ^Phrase_Drag, target: Phrase_Target) -> bool {
	if !pd.active || !target.valid {
		return false
	}
	if target.part_idx != pd.start.part_idx || target.staff_idx != pd.start.staff_idx {
		return false
	}
	if target.measure_idx != pd.cur.measure_idx ||
	   theory.rational_cmp(target.beat, pd.cur.beat) != 0 {
		pd.cur = target
		if target.measure_idx != pd.start.measure_idx ||
		   theory.rational_cmp(target.beat, pd.start.beat) != 0 {
			pd.moved = true
		}
		return true
	}
	return false
}

cancel_phrase_drag :: proc(pd: ^Phrase_Drag) -> bool {
	if !pd.active {
		return false
	}
	pd^ = {}
	return true
}

finish_phrase_drag :: proc(
	s: ^Score,
	pd: ^Phrase_Drag,
	kind: theory.Phrase_Kind,
) -> bool {
	if !pd.active {
		return false
	}
	drag_copy := pd^
	pd^ = {}
	pm, ok := resolve_phrase_drag_mark(s, drag_copy, kind)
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
	if pm.end_measure >= len(staff.measures) {
		pm.end_measure = max(0, len(staff.measures) - 1)
		if pm.end_measure < len(staff.measures) {
			pm.end_beat = theory.measure_capacity(staff.measures[pm.end_measure].meta)
		}
	}
	return upsert_staff_phrase(staff, pm, !drag_copy.moved)
}

remove_phrase_at :: proc(s: ^Score, part_idx, staff_idx, phrase_idx: int) -> bool {
	if _, ok := lookup_phrase(s, part_idx, staff_idx, phrase_idx); !ok {
		return false
	}
	ordered_remove(&s.parts[part_idx].staves[staff_idx].phrases, phrase_idx)
	return true
}

// Applies an explicit quarter-note tempo (BPM) across all staves:
// - Without selection (or single-measure selection at `m_lo`): carries forward from `m_lo`
//   until a subsequent measure already defines a different explicit tempo (or to end of score).
// - With a multi-measure selection `m_lo ..= m_hi`: sets `m_lo ..= m_hi` to `bpm` (preserving
//   any pre-existing active tempo at `m_hi + 1`).
apply_score_tempo :: proc(s: ^Score, sel: Selection, raw_bpm: f32) -> bool {
	total := measure_count(s)
	if total <= 0 {
		return false
	}
	target_bpm := theory.clamp_tempo_bpm(raw_bpm)
	m_lo := sel.active ? clamp(sel.start_measure, 0, total - 1) : 0
	m_hi := total - 1
	restore_after := false
	prior_after_bpm: f32 = 0.0

	if sel.active && sel.end_measure > sel.start_measure {
		m_hi = clamp(sel.end_measure, m_lo, total - 1)
		if m_hi + 1 < total {
			after_meta := measure_meta_at(s, m_hi + 1)
			prev_meta := measure_meta_at(s, m_hi)
			// If m_hi + 1 previously inherited from m_hi without its own tempo change, preserve its effective BPM
			if abs(after_meta.tempo_bpm - prev_meta.tempo_bpm) < 0.05 {
				restore_after = true
				prior_after_bpm =
					prev_meta.tempo_bpm > 0.0 ? prev_meta.tempo_bpm : theory.effective_tempo_bpm(prev_meta)
			}
		}
	}
	else {
		orig_bpm := measure_meta_at(s, m_lo).tempo_bpm
		for m in m_lo + 1 ..< total {
			cur := measure_meta_at(s, m).tempo_bpm
			if abs(cur - orig_bpm) >= 0.05 {
				m_hi = m - 1
				break
			}
		}
	}

	changed := false
	for &part in s.parts {
		for &staff in part.staves {
			for m in m_lo ..= min(m_hi, len(staff.measures) - 1) {
				if abs(staff.measures[m].meta.tempo_bpm - target_bpm) >= 0.05 {
					staff.measures[m].meta.tempo_bpm = target_bpm
					changed = true
				}
			}
			if restore_after && m_hi + 1 < len(staff.measures) {
				for m in m_hi + 1 ..< len(staff.measures) {
					if staff.measures[m].meta.tempo_bpm > 0.0 &&
					   abs(staff.measures[m].meta.tempo_bpm - prior_after_bpm) >= 0.05 {
						break
					}
					if abs(staff.measures[m].meta.tempo_bpm - prior_after_bpm) >= 0.05 {
						staff.measures[m].meta.tempo_bpm = prior_after_bpm
						changed = true
					}
				}
			}
		}
	}
	return changed
}

reset_score_tempo :: proc(s: ^Score, sel: Selection) -> bool {
	total := measure_count(s)
	if total <= 0 {
		return false
	}
	m_lo := sel.active ? clamp(sel.start_measure, 0, total - 1) : 0
	inherit_bpm: f32 = m_lo > 0 ? measure_meta_at(s, m_lo - 1).tempo_bpm : 0.0
	m_hi := total - 1
	if sel.active && sel.end_measure > sel.start_measure {
		m_hi = clamp(sel.end_measure, m_lo, total - 1)
	}
	else if sel.active {
		orig_bpm := measure_meta_at(s, m_lo).tempo_bpm
		for m in m_lo + 1 ..< total {
			if abs(measure_meta_at(s, m).tempo_bpm - orig_bpm) >= 0.05 {
				m_hi = m - 1
				break
			}
		}
	}

	changed := false
	for &part in s.parts {
		for &staff in part.staves {
			for m in m_lo ..= min(m_hi, len(staff.measures) - 1) {
				if abs(staff.measures[m].meta.tempo_bpm - inherit_bpm) >= 0.05 {
					staff.measures[m].meta.tempo_bpm = inherit_bpm
					changed = true
				}
			}
		}
	}
	return changed
}
