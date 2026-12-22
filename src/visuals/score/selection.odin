package score

import "../theory"

measure_effective_capacity :: proc(
	s: ^Score,
	m_idx: int,
	s_lo: int = 0,
	s_hi: int = max(int) - 1,
) -> theory.Rational {
	cap := theory.measure_capacity(measure_meta_at(s, m_idx))
	p_lo, p_hi := visible_part_range(s)
	flat_s := 0
	for p_idx in p_lo ..< p_hi {
		for &staff in s.parts[p_idx].staves {
			if flat_s >= s_lo && flat_s <= s_hi && m_idx >= 0 && m_idx < len(staff.measures) {
				sm := &staff.measures[m_idx]
				m_cap := theory.measure_capacity(sm.meta)
				if theory.rational_cmp(m_cap, cap) > 0 {
					cap = m_cap
				}
				for &voice in sm.voices {
					used := theory.voice_duration_sum(voice.entries[:])
					if theory.rational_cmp(used, cap) > 0 {
						cap = used
					}
				}
			}
			flat_s += 1
		}
	}
	return theory.rational_reduce(cap)
}

selection_beat_bounds :: proc(
	s: ^Score,
	sel: Selection,
) -> (
	start_beat, end_beat: theory.Rational,
) {
	start_beat =
		(sel.start_beat.den > 0 && sel.start_beat.num > 0) ? theory.rational_reduce(sel.start_beat) : theory.Rational{0, 1}
	end_cap := measure_effective_capacity(s, sel.end_measure, sel.start_staff, sel.end_staff)
	if sel.end_beat.den <= 0 || sel.end_beat.num <= 0 {
		end_beat = end_cap
	}
	else {
		end_beat = theory.rational_reduce(sel.end_beat)
		if theory.rational_cmp(end_beat, end_cap) > 0 {
			end_beat = end_cap
		}
	}
	if sel.start_measure == sel.end_measure && theory.rational_cmp(end_beat, start_beat) <= 0 {
		start_beat = {0, 1}
		end_beat = end_cap
	}
	return start_beat, end_beat
}

selection_is_submeasure :: proc(s: ^Score, sel: Selection) -> bool {
	if !sel.active {
		return false
	}
	sb, eb := selection_beat_bounds(s, sel)
	end_cap := measure_effective_capacity(s, sel.end_measure, sel.start_staff, sel.end_staff)
	return sb.num > 0 || theory.rational_cmp(eb, end_cap) < 0
}

@(private = "file")
insert_division_beat :: proc(
	beats: []theory.Rational,
	cnt: ^int,
	raw_b, cap: theory.Rational,
) {
	b := theory.rational_reduce(raw_b)
	if b.num < 0 || b.den <= 0 || theory.rational_cmp(b, cap) > 0 {
		return
	}
	pos := 0
	for pos < cnt^ {
		cmp := theory.rational_cmp(beats[pos], b)
		if cmp == 0 {
			return
		}
		if cmp > 0 {
			break
		}
		pos += 1
	}
	if cnt^ >= len(beats) {
		return
	}
	for j := cnt^; j > pos; j -= 1 {
		beats[j] = beats[j - 1]
	}
	beats[pos] = b
	cnt^ += 1
}

compute_measure_division_beats :: proc(
	s: ^Score,
	m_idx, s_lo, s_hi: int,
	out_beats: []theory.Rational,
) -> int {
	if len(out_beats) < 2 {
		return 0
	}
	total_staves := max(1, total_staff_count(s))
	lo_s := clamp(s_lo, 0, total_staves - 1)
	hi_s := clamp(s_hi, lo_s, total_staves - 1)
	cap := measure_effective_capacity(s, m_idx, lo_s, hi_s)

	cnt := 0
	insert_division_beat(out_beats, &cnt, {0, 1}, cap)
	insert_division_beat(out_beats, &cnt, cap, cap)

	p_lo, p_hi := visible_part_range(s)
	flat_s := 0
	for p_idx in p_lo ..< p_hi {
		for &staff in s.parts[p_idx].staves {
			if flat_s >= lo_s && flat_s <= hi_s {
				if m_idx >= 0 && m_idx < len(staff.measures) {
					for &voice in staff.measures[m_idx].voices {
						cur := theory.Rational{0, 1}
						for &entry in voice.entries {
							insert_division_beat(out_beats, &cnt, cur, cap)
							cur = theory.rational_add(cur, entry.duration)
							insert_division_beat(out_beats, &cnt, cur, cap)
						}
					}
				}
				for dm in staff.dynamics {
					if dm.start_measure == m_idx {
						insert_division_beat(out_beats, &cnt, dm.start_beat, cap)
					}
					if theory.dynamic_is_spanner(dm.kind) && dm.end_measure == m_idx {
						insert_division_beat(out_beats, &cnt, dm.end_beat, cap)
					}
				}
				for pm in staff.phrases {
					if pm.start_measure == m_idx {
						insert_division_beat(out_beats, &cnt, pm.start_beat, cap)
					}
					if pm.end_measure == m_idx {
						insert_division_beat(out_beats, &cnt, pm.end_beat, cap)
					}
				}
			}
			flat_s += 1
		}
	}
	return max(1, cnt - 1)
}

select_all_measures :: proc(s: ^Score) -> Selection {
	staves := total_staff_count(s)
	bars := measure_count(s)
	if staves <= 0 || bars <= 0 {
		return {}
	}
	return Selection {
		active        = true,
		start_staff   = 0,
		end_staff     = staves - 1,
		start_measure = 0,
		end_measure   = bars - 1,
		start_beat    = {0, 1},
		end_beat      = measure_effective_capacity(s, bars - 1, 0, staves - 1),
	}
}

union_selections :: proc(s: ^Score, a, b: Selection) -> Selection {
	if !a.active {
		return b
	}
	if !b.active {
		return a
	}
	a_sb, a_eb := selection_beat_bounds(s, a)
	b_sb, b_eb := selection_beat_bounds(s, b)
	start_m := a.start_measure
	start_b := a_sb
	if compare_dynamic_pos(b.start_measure, b_sb, start_m, start_b) < 0 {
		start_m = b.start_measure
		start_b = b_sb
	}
	end_m := a.end_measure
	end_b := a_eb
	if compare_dynamic_pos(b.end_measure, b_eb, end_m, end_b) > 0 {
		end_m = b.end_measure
		end_b = b_eb
	}
	return Selection {
		active        = true,
		start_staff   = min(a.start_staff, b.start_staff),
		end_staff     = max(a.end_staff, b.end_staff),
		start_measure = start_m,
		end_measure   = end_m,
		start_beat    = start_b,
		end_beat      = end_b,
	}
}

selection_articulation_preview :: proc(s: ^Score, sel: Selection) -> theory.Articulation_Kind {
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
				for m in m_lo ..= min(m_hi, len(staff.measures) - 1) {
					for &voice in staff.measures[m].voices {
						cur := theory.Rational{0, 1}
						for &entry in voice.entries {
							if compare_dynamic_pos(m, cur, m_lo, start_b) >= 0 &&
							   compare_dynamic_pos(m, cur, m_hi, end_b) < 0 &&
							   len(entry.notes) > 0 &&
							   entry.articulation != .None {
								return entry.articulation
							}
							cur = theory.rational_add(cur, entry.duration)
						}
					}
				}
			}
			flat_s += 1
		}
	}
	return .None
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

@(private)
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

@(private)
phrase_overlaps_range :: proc(
	pm: theory.Phrase_Mark,
	m_lo: int,
	start_b: theory.Rational,
	m_hi: int,
	end_b: theory.Rational,
) -> bool {
	return(
		compare_dynamic_pos(pm.end_measure, pm.end_beat, m_lo, start_b) >= 0 &&
		compare_dynamic_pos(pm.start_measure, pm.start_beat, m_hi, end_b) < 0
	)
}

selection_phrase_preview :: proc(s: ^Score, sel: Selection) -> theory.Phrase_Kind {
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
				for pm in staff.phrases {
					if phrase_overlaps_range(pm, m_lo, start_b, m_hi, end_b) {
						return pm.kind
					}
				}
			}
			flat_s += 1
		}
	}
	return .None
}

selection_tie_preview :: proc(s: ^Score, sel: Selection) -> bool {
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
	flat_s := 0
	for p_idx in p_lo ..< p_hi {
		for &staff in s.parts[p_idx].staves {
			if flat_s >= sel.start_staff && flat_s <= sel.end_staff {
				for m in m_lo ..= min(m_hi, len(staff.measures) - 1) {
					for &voice in staff.measures[m].voices {
						cur := theory.Rational{0, 1}
						for &entry in voice.entries {
							if compare_dynamic_pos(m, cur, m_lo, start_b) >= 0 &&
							   compare_dynamic_pos(m, cur, m_hi, end_b) < 0 {
								for n in entry.notes {
									if n.tie_start || n.tie_end {
										return true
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
	return false
}

selection_tempo_bpm :: proc(s: ^Score, sel: Selection) -> (bpm: f32, has_explicit: bool) {
	m_idx := sel.active ? clamp(sel.start_measure, 0, max(0, measure_count(s) - 1)) : 0
	return measure_explicit_bpm(s, m_idx)
}
