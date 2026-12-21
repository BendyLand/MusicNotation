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
