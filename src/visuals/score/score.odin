package score

import "../layer"
import "../theory"
import "core:fmt"
import "core:strings"

clear_measure :: proc(sm: ^Staff_Measure) {
	for &v in sm.voices {
		for &entry in v.entries {
			delete(entry.notes)
		}
		delete(v.entries)
	}
	clear(&sm.voices)
}

destroy_measure :: proc(sm: ^Staff_Measure) {
	clear_measure(sm)
	delete(sm.voices)
	sm.voices = nil
}

pop_last_entry :: proc(sm: ^Staff_Measure) -> bool {
	if len(sm.voices) == 0 || len(sm.voices[0].entries) == 0 {
		return false
	}
	v := &sm.voices[0]
	last := pop(&v.entries)
	delete(last.notes)
	return true
}

pop_measure_last_entry :: proc(s: ^Score, part_idx, staff_idx, measure_idx: int) -> bool {
	if part_idx < 0 ||
	   part_idx >= len(s.parts) ||
	   staff_idx < 0 ||
	   staff_idx >= len(s.parts[part_idx].staves) ||
	   measure_idx < 0 ||
	   measure_idx >= len(s.parts[part_idx].staves[staff_idx].measures) {
		return false
	}
	return pop_last_entry(&s.parts[part_idx].staves[staff_idx].measures[measure_idx])
}

set_view_mode :: proc(s: ^Score, mode: View_Mode) -> bool {
	if s.view_mode == mode {
		return false
	}
	s.view_mode = mode
	return true
}

cycle_view_mode :: proc(s: ^Score) -> View_Mode {
	switch s.view_mode {
	case .Page_Vertical:
		s.view_mode = .Page_Horizontal
	case .Page_Horizontal:
		s.view_mode = .Scroll
	case .Scroll:
		s.view_mode = .Page_Vertical
	}
	return s.view_mode
}

set_active_part_view :: proc(s: ^Score, part_idx: int) -> bool {
	if part_idx < 0 || len(s.parts) <= 1 || part_idx >= len(s.parts) {
		changed := s.isolate_part || s.active_part != 0
		s.isolate_part = false
		s.active_part = 0
		return changed
	}
	changed := !s.isolate_part || s.active_part != part_idx
	s.isolate_part = true
	s.active_part = part_idx
	return changed
}

destroy_part :: proc(part: ^Part) {
	delete(part.name)
	for &staff in part.staves {
		for &m in staff.measures {
			destroy_measure(&m)
		}
		delete(staff.measures)
		delete(staff.dynamics)
		delete(staff.phrases)
	}
	delete(part.staves)
	delete(part.breaks)
	delete(part.measure_weights)
	delete(part.sys_widths)
	part^ = {}
}

destroy_score :: proc(s: ^Score) {
	delete(s.file_path)
	delete(s.title)
	delete(s.subtitle)
	delete(s.composer)
	for &part in s.parts {
		destroy_part(&part)
	}
	delete(s.parts)
	delete(s.breaks)
	delete(s.barlines)
	delete(s.measure_weights)
	delete(s.sys_widths)
}

destroy :: proc {
	destroy_score,
	destroy_part,
	destroy_measure,
}

make_demo :: proc() -> Score {
	s := Score {
		version  = FORMAT_VERSION,
		title    = strings.clone("Demo Score"),
		subtitle = strings.clone(""),
		composer = strings.clone("Anonymous"),
		page     = layer.default_page_setup(),
	}
	part := Part {
		name = strings.clone("Piano"),
	}
	treble := Staff {
		clef = .Treble,
	}
	for _ in 0 ..< 4 {
		append(
			&treble.measures,
			Staff_Measure{meta = theory.Measure_Meta{time_sig = {4, 4}, key_sig = 0}},
		)
	}
	append(&part.staves, treble)
	append(&s.parts, part)
	ensure_barlines_len(&s, 4)
	s.barlines[3] = .Final
	return s
}

clear_measures_range :: proc(
	s: ^Score,
	start_staff, end_staff, start_measure, end_measure: int,
) -> bool {
	changed := false
	p_lo, p_hi := visible_part_range(s)
	flat_s := 0
	for p_idx in p_lo ..< p_hi {
		for &staff in s.parts[p_idx].staves {
			if flat_s >= start_staff && flat_s <= end_staff {
				m_lo := clamp(start_measure, 0, len(staff.measures))
				m_hi := clamp(end_measure + 1, m_lo, len(staff.measures))
				for m_idx in m_lo ..< m_hi {
					sm := &staff.measures[m_idx]
					if len(sm.voices) > 0 {
						clear_measure(sm)
						changed = true
					}
				}
				for d_i := len(staff.dynamics) - 1; d_i >= 0; d_i -= 1 {
					dm := staff.dynamics[d_i]
					if dm.start_measure >= start_measure && dm.start_measure <= end_measure {
						ordered_remove(&staff.dynamics, d_i)
						changed = true
					}
				}
				for p_i := len(staff.phrases) - 1; p_i >= 0; p_i -= 1 {
					pm := staff.phrases[p_i]
					if pm.start_measure >= start_measure && pm.start_measure <= end_measure {
						ordered_remove(&staff.phrases, p_i)
						changed = true
					}
				}
				if sanitize_staff_ties(&staff) {
					changed = true
				}
			}
			flat_s += 1
		}
	}
	return changed
}

clear_selection_range :: proc(s: ^Score, sel: Selection) -> bool {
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
	end_cap := measure_effective_capacity(s, m_hi, sel.start_staff, sel.end_staff)
	full_range := start_b.num <= 0 && theory.rational_cmp(end_b, end_cap) >= 0

	changed := false
	p_lo, p_hi := visible_part_range(s)
	flat_s := 0
	for p_idx in p_lo ..< p_hi {
		for &staff in s.parts[p_idx].staves {
			if flat_s >= sel.start_staff && flat_s <= sel.end_staff {
				bar_lo := clamp(m_lo, 0, len(staff.measures))
				bar_hi := clamp(m_hi + 1, bar_lo, len(staff.measures))
				for m_idx in bar_lo ..< bar_hi {
					sm := &staff.measures[m_idx]
					cap := theory.measure_capacity(sm.meta)
					lo_b := (m_idx == m_lo) ? start_b : theory.Rational{0, 1}
					hi_b := (m_idx == m_hi) ? end_b : cap
					if lo_b.num <= 0 && theory.rational_cmp(hi_b, cap) >= 0 {
						if len(sm.voices) > 0 {
							clear_measure(sm)
							changed = true
						}
					}
					else if len(sm.voices) > 0 {
						all_empty := true
						for &v in sm.voices {
							cur := theory.Rational{0, 1}
							v_changed := false
							for &entry in v.entries {
								next := theory.rational_add(cur, entry.duration)
								if theory.rational_cmp(cur, lo_b) >= 0 &&
								   theory.rational_cmp(next, hi_b) <= 0 {
									if len(entry.notes) > 0 ||
									   entry.articulation != .None ||
									   abs(entry.x_offset) >= 0.0005 {
										clear(&entry.notes)
										entry.articulation = .None
										entry.x_offset = 0.0
										v_changed = true
									}
								}
								cur = next
							}
							if v_changed {
								for len(v.entries) > 0 && len(v.entries[len(v.entries) - 1].notes) == 0 {
									last := pop(&v.entries)
									delete(last.notes)
								}
								changed = true
							}
							if len(v.entries) > 0 {
								all_empty = false
							}
						}
						if all_empty {
							clear_measure(sm)
						}
					}
				}

				for d_i := len(staff.dynamics) - 1; d_i >= 0; d_i -= 1 {
					dm := staff.dynamics[d_i]
					if !theory.dynamic_is_spanner(dm.kind) {
						if compare_dynamic_pos(dm.start_measure, dm.start_beat, m_lo, start_b) >= 0 &&
						   compare_dynamic_pos(dm.start_measure, dm.start_beat, m_hi, end_b) < 0 {
							ordered_remove(&staff.dynamics, d_i)
							changed = true
						}
					}
					else {
						contained :=
							compare_dynamic_pos(dm.start_measure, dm.start_beat, m_lo, start_b) >= 0 &&
							compare_dynamic_pos(dm.end_measure, dm.end_beat, m_hi, end_b) <= 0
						full_bar_start := full_range && dm.start_measure >= m_lo && dm.start_measure <= m_hi
						if contained || full_bar_start {
							ordered_remove(&staff.dynamics, d_i)
							changed = true
						}
					}
				}
				for p_i := len(staff.phrases) - 1; p_i >= 0; p_i -= 1 {
					pm := staff.phrases[p_i]
					contained :=
						compare_dynamic_pos(pm.start_measure, pm.start_beat, m_lo, start_b) >= 0 &&
						compare_dynamic_pos(pm.end_measure, pm.end_beat, m_hi, end_b) <= 0
					full_bar_start := full_range && pm.start_measure >= m_lo && pm.start_measure <= m_hi
					if contained || full_bar_start {
						ordered_remove(&staff.phrases, p_i)
						changed = true
					}
				}
				if sanitize_staff_ties(&staff) {
					changed = true
				}
			}
			flat_s += 1
		}
	}
	return changed
}

insert_measure :: proc(s: ^Score, at_idx: int) -> bool {
	total := measure_count(s)
	if total >= MAX_MEASURES {
		return false
	}
	idx := clamp(at_idx, 0, total)

	for &part in s.parts {
		for &staff in part.staves {
			meta := theory.Measure_Meta {
				time_sig = {4, 4},
				key_sig  = 0,
			}
			if len(staff.measures) > 0 {
				ref_idx := idx > 0 ? min(idx - 1, len(staff.measures) - 1) : 0
				meta = staff.measures[ref_idx].meta
			}
			new_sm := Staff_Measure {
				meta = meta,
			}
			insert_at := clamp(idx, 0, len(staff.measures))
			inject_at(&staff.measures, insert_at, new_sm)
			for &dm in staff.dynamics {
				if dm.start_measure >= insert_at {
					dm.start_measure += 1
				}
				if dm.end_measure >= insert_at {
					dm.end_measure += 1
				}
			}
			for &pm in staff.phrases {
				if pm.start_measure >= insert_at {
					pm.start_measure += 1
				}
				if pm.end_measure >= insert_at {
					pm.end_measure += 1
				}
			}
			sanitize_staff_ties(&staff)
		}
	}

	ensure_breaks_len(s, total)
	inject_at(&s.breaks, idx, Measure_Break.Auto)
	for &part in s.parts {
		if len(part.breaks) > 0 {
			ensure_breaks_slice_len(&part.breaks, total)
			inject_at(&part.breaks, idx, Measure_Break.Auto)
		}
		if len(part.measure_weights) > 0 {
			ensure_weights_slice_len(&part.measure_weights, total)
			inject_at(&part.measure_weights, idx, 1.0)
		}
	}
	if len(s.barlines) > 0 {
		ensure_barlines_len(s, total)
		if idx == total && total > 0 && s.barlines[total - 1] == .Final {
			s.barlines[total - 1] = .Single_Thin
			append(&s.barlines, theory.Barline_Style.Final)
		}
		else {
			inject_at(&s.barlines, idx, theory.Barline_Style.Single_Thin)
		}
	}
	if len(s.measure_weights) > 0 {
		ensure_weights_len(s, total)
		inject_at(&s.measure_weights, idx, 1.0)
	}
	return true
}

remove_measure :: proc(s: ^Score, at_idx: int) -> bool {
	total := measure_count(s)
	if total <= 1 || at_idx < 0 || at_idx >= total {
		return false
	}

	for &part in s.parts {
		for &staff in part.staves {
			if at_idx < len(staff.measures) {
				destroy_measure(&staff.measures[at_idx])
				ordered_remove(&staff.measures, at_idx)
			}
			for d_i := len(staff.dynamics) - 1; d_i >= 0; d_i -= 1 {
				dm := &staff.dynamics[d_i]
				if dm.start_measure == at_idx && dm.end_measure == at_idx {
					ordered_remove(&staff.dynamics, d_i)
					continue
				}
				if !theory.dynamic_is_spanner(dm.kind) {
					if dm.start_measure > at_idx {
						dm.start_measure -= 1
						dm.end_measure = dm.start_measure
					}
					continue
				}
				if dm.start_measure == at_idx {
					dm.start_beat = {0, 1}
					dm.end_measure -= 1
				}
				else if dm.start_measure > at_idx {
					dm.start_measure -= 1
					dm.end_measure -= 1
				}
				else if dm.end_measure == at_idx {
					dm.end_measure = max(dm.start_measure, at_idx - 1)
					if dm.end_measure < len(staff.measures) {
						dm.end_beat = theory.measure_capacity(staff.measures[dm.end_measure].meta)
					}
				}
				else if dm.end_measure > at_idx {
					dm.end_measure -= 1
				}
			}
			for p_i := len(staff.phrases) - 1; p_i >= 0; p_i -= 1 {
				pm := &staff.phrases[p_i]
				if pm.start_measure == at_idx && pm.end_measure == at_idx {
					ordered_remove(&staff.phrases, p_i)
					continue
				}
				if pm.start_measure == at_idx {
					pm.start_beat = {0, 1}
					pm.end_measure -= 1
				}
				else if pm.start_measure > at_idx {
					pm.start_measure -= 1
					pm.end_measure -= 1
				}
				else if pm.end_measure == at_idx {
					pm.end_measure = max(pm.start_measure, at_idx - 1)
					if pm.end_measure < len(staff.measures) {
						pm.end_beat = theory.measure_capacity(staff.measures[pm.end_measure].meta)
					}
				}
				else if pm.end_measure > at_idx {
					pm.end_measure -= 1
				}
			}
			sanitize_staff_ties(&staff)
		}
	}

	if at_idx < len(s.breaks) {
		ordered_remove(&s.breaks, at_idx)
	}
	for &part in s.parts {
		if at_idx < len(part.breaks) {
			ordered_remove(&part.breaks, at_idx)
		}
		if at_idx < len(part.measure_weights) {
			ordered_remove(&part.measure_weights, at_idx)
		}
	}
	if at_idx < len(s.barlines) {
		removed_style := s.barlines[at_idx]
		ordered_remove(&s.barlines, at_idx)
		if at_idx == total - 1 &&
		   removed_style == .Final &&
		   len(s.barlines) > 0 &&
		   s.barlines[len(s.barlines) - 1] == .Single_Thin {
			s.barlines[len(s.barlines) - 1] = .Final
		}
	}
	if at_idx < len(s.measure_weights) {
		ordered_remove(&s.measure_weights, at_idx)
	}
	return true
}

@(private = "file")
make_synced_staff :: proc(s: ^Score, clef: theory.Clef) -> Staff {
	staff := Staff {
		clef = clef,
	}
	bars := max(1, measure_count(s))
	for m_idx in 0 ..< bars {
		append(&staff.measures, Staff_Measure{meta = measure_meta_at(s, m_idx)})
	}
	return staff
}

add_part :: proc(
	s: ^Score,
	name: string,
	clef: theory.Clef,
	is_grand: bool,
	transpose: theory.Transposition,
	sound: theory.Sound_Kind,
) -> (
	new_idx: int,
	ok: bool,
) {
	if len(s.parts) >= MAX_PARTS {
		return -1, false
	}
	part := Part {
		name      = strings.clone(len(name) > 0 ? name : "Part"),
		sound     = sound,
		transpose = transpose,
	}
	if is_grand {
		append(&part.staves, make_synced_staff(s, .Treble))
		append(&part.staves, make_synced_staff(s, .Bass))
	}
	else {
		append(&part.staves, make_synced_staff(s, clef))
	}
	append(&s.parts, part)
	return len(s.parts) - 1, true
}

add_part_from_preset :: proc(
	s: ^Score,
	preset: theory.Instrument_Preset,
	custom_name: string = "",
) -> (
	new_idx: int,
	ok: bool,
) {
	if len(s.parts) >= MAX_PARTS {
		return -1, false
	}
	spec := theory.instrument_preset_spec(preset)
	name_buf: [64]u8
	chosen_name := len(custom_name) > 0 ? custom_name : spec.name
	if len(custom_name) == 0 {
		exists := false
		for &p in s.parts {
			if strings.equal_fold(p.name, spec.name) {
				exists = true
				break
			}
		}
		if exists {
			@(static, rodata)
			romans := [15]string{
				"II", "III", "IV", "V", "VI", "VII", "VIII",
				"IX", "X", "XI", "XII", "XIII", "XIV", "XV", "XVI",
			}
			for rom in romans {
				cand := fmt.bprintf(name_buf[:], "%s %s", spec.name, rom)
				taken := false
				for &p in s.parts {
					if strings.equal_fold(p.name, cand) {
						taken = true
						break
					}
				}
				if !taken {
					chosen_name = cand
					break
				}
			}
		}
	}
	return add_part(
		s,
		chosen_name,
		spec.clef,
		spec.is_grand,
		theory.transposition_from_preset(spec.transpose),
		spec.sound,
	)
}

remove_part :: proc(s: ^Score, part_idx: int) -> bool {
	if len(s.parts) <= 1 || part_idx < 0 || part_idx >= len(s.parts) {
		return false
	}
	destroy_part(&s.parts[part_idx])
	ordered_remove(&s.parts, part_idx)
	if len(s.parts) <= 1 {
		s.isolate_part = false
		s.active_part = 0
	}
	else if s.isolate_part {
		if s.active_part == part_idx {
			s.isolate_part = false
			s.active_part = 0
		}
		else if s.active_part > part_idx {
			s.active_part -= 1
		}
	}
	return true
}

move_part :: proc(s: ^Score, src_idx, dst_idx: int) -> bool {
	if src_idx < 0 ||
	   src_idx >= len(s.parts) ||
	   dst_idx < 0 ||
	   dst_idx >= len(s.parts) ||
	   src_idx == dst_idx {
		return false
	}
	moved := s.parts[src_idx]
	if src_idx < dst_idx {
		for i in src_idx ..< dst_idx {
			s.parts[i] = s.parts[i + 1]
		}
	}
	else {
		for i := src_idx; i > dst_idx; i -= 1 {
			s.parts[i] = s.parts[i - 1]
		}
	}
	s.parts[dst_idx] = moved
	if s.isolate_part {
		s.active_part = remap_moved_part_index(s.active_part, src_idx, dst_idx)
	}
	return true
}
