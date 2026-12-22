package score

import "../theory"

staff_pos_to_whole :: proc(staff: ^Staff, target_m: int, beat: theory.Rational) -> f64 {
	sum: f64 = 0.0
	limit := clamp(target_m, 0, len(staff.measures))
	for m in 0 ..< limit {
		cap := theory.measure_capacity(staff.measures[m].meta)
		if cap.den > 0 {
			sum += f64(cap.num) / f64(cap.den)
		}
	}
	if target_m > len(staff.measures) {
		sum += f64(target_m - len(staff.measures))
	}
	if beat.den > 0 {
		sum += f64(beat.num) / f64(beat.den)
	}
	return sum
}

evaluate_staff_note_dynamics :: proc(
	s: ^Score,
	part_idx, staff_idx: int,
	abs_start_whole, abs_end_whole: f64,
) -> (
	onset_mul: f32,
	has_ramp: bool,
	ramp_delay_whole: f64,
	ramp_dur_whole: f64,
	ramp_target_expr: f32,
	is_fp: bool,
	is_sfz: bool,
) {
	onset_mul = 1.0
	if part_idx < 0 || part_idx >= len(s.parts) {
		return
	}
	part := &s.parts[part_idx]
	if staff_idx < 0 || staff_idx >= len(part.staves) {
		return
	}
	dyn_staff := &part.staves[staff_idx]
	if len(dyn_staff.dynamics) == 0 && len(part.staves) > 1 {
		for &st in part.staves {
			if len(st.dynamics) > 0 {
				dyn_staff = &st
				break
			}
		}
	}
	if len(dyn_staff.dynamics) == 0 {
		return
	}

	cur_mul: f32 = 1.0
	marks := dyn_staff.dynamics[:]
	for dm, i in marks {
		t0 := staff_pos_to_whole(dyn_staff, dm.start_measure, dm.start_beat)
		if theory.dynamic_is_level(dm.kind) {
			if t0 <= abs_start_whole + 0.001 {
				cur_mul = theory.dynamic_gain_mul(dm.kind)
			}
			continue
		}
		if dm.kind == .FP {
			if abs(t0 - abs_start_whole) <= 0.005 {
				is_fp = true
				cur_mul = theory.dynamic_gain_mul(.P)
			}
			else if t0 < abs_start_whole - 0.005 {
				cur_mul = theory.dynamic_gain_mul(.P)
			}
			continue
		}
		if dm.kind == .SFZ {
			if abs(t0 - abs_start_whole) <= 0.005 {
				is_sfz = true
			}
			continue
		}
		if theory.dynamic_is_spanner(dm.kind) {
			t1 := staff_pos_to_whole(dyn_staff, dm.end_measure, dm.end_beat)
			if t1 <= t0 + 0.001 {
				continue
			}
			g0 := cur_mul
			is_cresc := theory.dynamic_is_cresc(dm.kind)
			g1: f32 = is_cresc ? clamp(g0 * 1.65, 0.36, 2.05) : clamp(g0 * 0.56, 0.22, 2.05)

			for j in i + 1 ..< len(marks) {
				next_dm := marks[j]
				nt := staff_pos_to_whole(dyn_staff, next_dm.start_measure, next_dm.start_beat)
				if nt > t1 + 0.08 {
					break
				}
				if nt >= t1 - 0.01 &&
				   (theory.dynamic_is_level(next_dm.kind) ||
				    (is_cresc && (next_dm.kind == .FP || next_dm.kind == .SFZ))) {
					cand := theory.dynamic_gain_mul(next_dm.kind)
					if (is_cresc && cand > g0) || (!is_cresc && cand < g0) {
						g1 = cand
					}
					break
				}
			}

			if t1 <= abs_start_whole + 0.001 {
				cur_mul = g1
			}
			else if t0 < abs_end_whole - 0.001 {
				note_onset_g := g0
				if abs_start_whole > t0 {
					u0 := clamp(f32((abs_start_whole - t0) / (t1 - t0)), 0.0, 1.0)
					note_onset_g = g0 + (g1 - g0) * u0
					cur_mul = note_onset_g
				}
				ov_start := max(abs_start_whole, t0)
				ov_end := min(abs_end_whole, t1)
				if ov_end > ov_start + 0.005 {
					u1 := clamp(f32((ov_end - t0) / (t1 - t0)), 0.0, 1.0)
					g_end := g0 + (g1 - g0) * u1
					has_ramp = true
					ramp_delay_whole = max(0.0, ov_start - abs_start_whole)
					ramp_dur_whole = ov_end - ov_start
					ramp_target_expr = clamp(g_end / max(0.05, cur_mul), 0.15, 2.5)
				}
			}
		}
	}

	onset_mul = cur_mul
	if is_fp {
		onset_mul = theory.dynamic_gain_mul(.FP)
	}
	else if is_sfz {
		onset_mul = max(cur_mul * 1.45, theory.dynamic_gain_mul(.SFZ))
	}
	return
}

// Evaluates whether a note transition from `prev_m@prev_beat` into `cur_m@cur_beat` on `staff`
// is covered by a slur or portamento mark.
evaluate_staff_phrase_transition :: proc(
	staff: ^Staff,
	prev_m: int,
	prev_beat: theory.Rational,
	cur_m: int,
	cur_beat: theory.Rational,
) -> theory.Phrase_Kind {
	if staff == nil || len(staff.phrases) == 0 {
		return .None
	}
	best := theory.Phrase_Kind.None
	for pm in staff.phrases {
		if pm.kind == .None {
			continue
		}
		if compare_dynamic_pos(prev_m, prev_beat, pm.start_measure, pm.start_beat) >= 0 &&
		   compare_dynamic_pos(cur_m, cur_beat, pm.end_measure, pm.end_beat) <= 0 &&
		   compare_dynamic_pos(prev_m, prev_beat, pm.end_measure, pm.end_beat) < 0 {
			if pm.kind == .Portamento {
				return .Portamento
			}
			best = pm.kind
		}
	}
	return best
}
