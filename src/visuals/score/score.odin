package score

import "../layer"
import "../theory"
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

ensure_staff_measure :: proc(staff: ^Staff, bar_idx: int, ts_num, ts_den: i32, key: i8) {
	for len(staff.measures) <= bar_idx {
		append(&staff.measures, Staff_Measure{})
	}
	staff.measures[bar_idx].meta = theory.Measure_Meta {
		time_sig = {ts_num, ts_den},
		key_sig  = key,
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

staff_flat_index :: proc(s: ^Score, target_part, target_staff: int) -> (flat_idx: int, ok: bool) {
	if target_part < 0 || target_part >= len(s.parts) {
		return 0, false
	}
	if target_staff < 0 || target_staff >= len(s.parts[target_part].staves) {
		return 0, false
	}
	cur := 0
	for p_idx in 0 ..< target_part {
		cur += len(s.parts[p_idx].staves)
	}
	return cur + target_staff, true
}

ensure_breaks_len :: proc(s: ^Score, total: int) {
	for len(s.breaks) < total {
		append(&s.breaks, Measure_Break.Auto)
	}
}

barline_style_at :: proc(s: ^Score, m_idx: int) -> theory.Barline_Style {
	if m_idx == -1 {
		return s.start_barline
	}
	if m_idx >= 0 && m_idx < len(s.barlines) {
		return s.barlines[m_idx]
	}
	return .Single_Thin
}

system_opening_barline :: proc(s: ^Score, sys_start_m: int) -> (theory.Barline_Style, bool) {
	if sys_start_m == 0 {
		if s.start_barline != .Single_Thin && s.start_barline != .Invisible {
			return s.start_barline, true
		}
		return .Single_Thin, false
	}
	if sys_start_m > 0 {
		prev := barline_style_at(s, sys_start_m - 1)
		if prev == .Repeat_Start || prev == .Repeat_Both {
			return .Repeat_Start, true
		}
	}
	return .Single_Thin, false
}

effective_right_barline :: proc(
	s: ^Score,
	m_idx: int,
	is_sys_end: bool,
) -> theory.Barline_Style {
	raw := barline_style_at(s, m_idx)
	if is_sys_end && m_idx + 1 < measure_count(s) {
		if raw == .Repeat_Start {
			return .Single_Thin
		}
		if raw == .Repeat_Both {
			return .Repeat_End
		}
	}
	return raw
}

ensure_barlines_len :: proc(s: ^Score, total: int) {
	for len(s.barlines) < total {
		append(&s.barlines, theory.Barline_Style.Single_Thin)
	}
}

ensure_weights_len :: proc(s: ^Score, total: int) {
	for len(s.measure_weights) < total {
		append(&s.measure_weights, 1.0)
	}
}

lookup_entry :: proc(
	s: ^Score,
	part_idx, staff_idx, measure_idx, voice_idx, entry_idx: int,
) -> (
	^theory.Entry,
	bool,
) {
	if part_idx < 0 || part_idx >= len(s.parts) {
		return nil, false
	}
	part := &s.parts[part_idx]
	if staff_idx < 0 || staff_idx >= len(part.staves) {
		return nil, false
	}
	staff := &part.staves[staff_idx]
	if measure_idx < 0 || measure_idx >= len(staff.measures) {
		return nil, false
	}
	sm := &staff.measures[measure_idx]
	if voice_idx < 0 || voice_idx >= len(sm.voices) {
		return nil, false
	}
	voice := &sm.voices[voice_idx]
	if entry_idx < 0 || entry_idx >= len(voice.entries) {
		return nil, false
	}
	return &voice.entries[entry_idx], true
}

destroy_score :: proc(s: ^Score) {
	delete(s.file_path)
	delete(s.title)
	delete(s.subtitle)
	delete(s.composer)
	for &part in s.parts {
		delete(part.name)
		for &staff in part.staves {
			for &m in staff.measures {
				destroy_measure(&m)
			}
			delete(staff.measures)
		}
		delete(part.staves)
	}
	delete(s.parts)
	delete(s.breaks)
	delete(s.barlines)
	delete(s.measure_weights)
	delete(s.sys_widths)
}

destroy :: proc {
	destroy_score,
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
	flat_s := 0
	for &part in s.parts {
		for &staff in part.staves {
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
			}
			flat_s += 1
		}
	}
	return changed
}

insert_measure :: proc(s: ^Score, at_idx: int) -> bool {
	total := measure_count(s)
	if total >= 64 {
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
		}
	}

	ensure_breaks_len(s, total)
	inject_at(&s.breaks, idx, Measure_Break.Auto)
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
		}
	}

	if at_idx < len(s.breaks) {
		ordered_remove(&s.breaks, at_idx)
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
