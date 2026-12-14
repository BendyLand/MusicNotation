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

isolated_part_index :: proc(s: ^Score) -> (part_idx: int, ok: bool) {
	if s.isolate_part && len(s.parts) > 1 && s.active_part >= 0 && s.active_part < len(s.parts) {
		return s.active_part, true
	}
	return -1, false
}

view_mode_to_string :: proc(mode: View_Mode) -> string {
	switch mode {
	case .Page_Vertical:
		return "page_vertical"
	case .Page_Horizontal:
		return "page_horizontal"
	case .Scroll:
		return "scroll"
	}
	return "page_vertical"
}

string_to_view_mode :: proc(str: string) -> (View_Mode, bool) {
	switch str {
	case "page_vertical", "vertical":
		return .Page_Vertical, true
	case "page_horizontal", "horizontal":
		return .Page_Horizontal, true
	case "scroll", "continuous":
		return .Scroll, true
	}
	return .Page_Vertical, false
}

view_mode_label :: proc(mode: View_Mode) -> string {
	switch mode {
	case .Page_Vertical:
		return "Pages V"
	case .Page_Horizontal:
		return "Pages H"
	case .Scroll:
		return "Scroll"
	}
	return "Pages V"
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

visible_part_range :: proc(s: ^Score) -> (p_lo, p_hi: int) {
	if p_idx, ok := isolated_part_index(s); ok {
		return p_idx, p_idx + 1
	}
	return 0, len(s.parts)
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

active_breaks_ptr :: proc(s: ^Score) -> ^[dynamic]Measure_Break {
	if p_idx, ok := isolated_part_index(s); ok {
		return &s.parts[p_idx].breaks
	}
	return &s.breaks
}

active_breaks :: proc(s: ^Score) -> []Measure_Break {
	return active_breaks_ptr(s)[:]
}

active_measure_weights_ptr :: proc(s: ^Score) -> ^[dynamic]f32 {
	if p_idx, ok := isolated_part_index(s); ok {
		return &s.parts[p_idx].measure_weights
	}
	return &s.measure_weights
}

active_measure_weights :: proc(s: ^Score) -> []f32 {
	return active_measure_weights_ptr(s)[:]
}

active_sys_widths_ptr :: proc(s: ^Score) -> ^[dynamic]f32 {
	if p_idx, ok := isolated_part_index(s); ok {
		return &s.parts[p_idx].sys_widths
	}
	return &s.sys_widths
}

active_sys_widths :: proc(s: ^Score) -> []f32 {
	return active_sys_widths_ptr(s)[:]
}

total_staff_count :: proc(s: ^Score) -> int {
	p_lo, p_hi := visible_part_range(s)
	total := 0
	for p_idx in p_lo ..< p_hi {
		total += len(s.parts[p_idx].staves)
	}
	return total
}

staff_at_flat_index :: proc(s: ^Score, flat_idx: int) -> (part_idx, staff_idx: int, ok: bool) {
	if flat_idx < 0 {
		return 0, 0, false
	}
	p_lo, p_hi := visible_part_range(s)
	cur := 0
	for p_idx in p_lo ..< p_hi {
		for _, s_idx in s.parts[p_idx].staves {
			if cur == flat_idx {
				return p_idx, s_idx, true
			}
			cur += 1
		}
	}
	return 0, 0, false
}

staff_flat_index :: proc(s: ^Score, target_part, target_staff: int) -> (flat_idx: int, ok: bool) {
	p_lo, p_hi := visible_part_range(s)
	if target_part < p_lo || target_part >= p_hi {
		return 0, false
	}
	if target_staff < 0 || target_staff >= len(s.parts[target_part].staves) {
		return 0, false
	}
	cur := 0
	for p_idx in p_lo ..< target_part {
		cur += len(s.parts[p_idx].staves)
	}
	return cur + target_staff, true
}

ensure_breaks_slice_len :: proc(breaks: ^[dynamic]Measure_Break, total: int) {
	for len(breaks^) < total {
		append(breaks, Measure_Break.Auto)
	}
}

ensure_breaks_len :: proc(s: ^Score, total: int) {
	ensure_breaks_slice_len(&s.breaks, total)
}

ensure_active_breaks_len :: proc(s: ^Score, total: int) {
	ensure_breaks_slice_len(active_breaks_ptr(s), total)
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

ensure_weights_slice_len :: proc(weights: ^[dynamic]f32, total: int) {
	for len(weights^) < total {
		append(weights, 1.0)
	}
}

ensure_weights_len :: proc(s: ^Score, total: int) {
	ensure_weights_slice_len(&s.measure_weights, total)
}

ensure_active_weights_len :: proc(s: ^Score, total: int) {
	ensure_weights_slice_len(active_measure_weights_ptr(s), total)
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

lookup_note :: proc(
	s: ^Score,
	part_idx, staff_idx, measure_idx, voice_idx, entry_idx, note_idx: int,
) -> (
	^theory.Entry,
	^theory.Note,
	bool,
) {
	entry_ptr, ok := lookup_entry(s, part_idx, staff_idx, measure_idx, voice_idx, entry_idx)
	if !ok || note_idx < 0 || note_idx >= len(entry_ptr.notes) {
		return nil, nil, false
	}
	return entry_ptr, &entry_ptr.notes[note_idx], true
}

selected_note_info :: proc(
	s: ^Score,
	sn: Selected_Note,
) -> (
	concert_pitch: theory.Pitch,
	written_pitch: theory.Pitch,
	active_alter: i8,
	duration: theory.Rational,
	beat_offset: theory.Rational,
	ok: bool,
) {
	if !sn.active {
		return {}, {}, 0, {}, {}, false
	}
	entry_ptr, note_ptr, n_ok := lookup_note(
		s,
		sn.part_idx,
		sn.staff_idx,
		sn.measure_idx,
		sn.voice_idx,
		sn.entry_idx,
		sn.note_idx,
	)
	if !n_ok {
		return {}, {}, 0, {}, {}, false
	}
	part := &s.parts[sn.part_idx]
	sm := &part.staves[sn.staff_idx].measures[sn.measure_idx]
	entries := sm.voices[sn.voice_idx].entries[:]
	d_to_w, c_to_w, written_key := theory.effective_transposition(
		part.transpose,
		sm.meta.key_sig,
		!s.concert_pitch,
	)
	bar_acc := theory.accidental_state_before(
		written_key,
		entries,
		sn.entry_idx,
		d_to_w,
		c_to_w,
	)
	wp := theory.transpose_pitch(note_ptr.pitch, d_to_w, c_to_w)
	oct := clamp(int(wp.octave), 0, len(bar_acc.active) - 1)
	act := bar_acc.active[oct][wp.step]
	beat := theory.Rational{0, 1}
	for i in 0 ..< sn.entry_idx {
		beat = theory.rational_add(beat, entries[i].duration)
	}
	return note_ptr.pitch, wp, act, entry_ptr.duration, beat, true
}

selected_note_articulation :: proc(s: ^Score, sn: Selected_Note) -> theory.Articulation_Kind {
	if !sn.active {
		return .None
	}
	if entry_ptr, ok := lookup_entry(
		s,
		sn.part_idx,
		sn.staff_idx,
		sn.measure_idx,
		sn.voice_idx,
		sn.entry_idx,
	); ok && len(entry_ptr.notes) > 0 {
		return entry_ptr.articulation
	}
	return .None
}

compare_dynamic_pos :: proc(
	m0: int,
	b0: theory.Rational,
	m1: int,
	b1: theory.Rational,
) -> int {
	if m0 < m1 {
		return -1
	}
	if m0 > m1 {
		return 1
	}
	return theory.rational_cmp(b0, b1)
}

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

// Computes the sorted unique event boundary beats [0, ..., cap] for `m_idx` across staves
// `s_lo ..= s_hi`, splitting directly at voice entry onsets/ends and dynamic start/end beats.
// Returns the number of atomic sections (>= 1), writing `div_count + 1` boundaries to `out_beats`.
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
			}
			flat_s += 1
		}
	}
	return max(1, cnt - 1)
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

is_dynamic_layout_kind :: proc(kind: Layout_Target_Kind) -> bool {
	#partial switch kind {
	case .Dynamic_Point, .Dynamic_Start, .Dynamic_End, .Dynamic_Body:
		return true
	}
	return false
}

lookup_dynamic :: proc(
	s: ^Score,
	part_idx, staff_idx, dynamic_idx: int,
) -> (
	^theory.Dynamic_Mark,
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
	if dynamic_idx < 0 || dynamic_idx >= len(staff.dynamics) {
		return nil, false
	}
	return &staff.dynamics[dynamic_idx], true
}

resolve_dynamic_drag_mark :: proc(
	dd: Dynamic_Drag,
	kind: theory.Dynamic_Kind,
) -> (
	dm: theory.Dynamic_Mark,
	ok: bool,
) {
	if !dd.active || !dd.start.valid || kind == .None {
		return {}, false
	}
	if !theory.dynamic_is_spanner(kind) {
		return theory.Dynamic_Mark {
			kind          = kind,
			start_measure = dd.start.measure_idx,
			start_beat    = dd.start.beat,
			end_measure   = dd.start.measure_idx,
			end_beat      = dd.start.beat,
		}, true
	}

	a := dd.start
	b := dd.cur
	if compare_dynamic_pos(b.measure_idx, b.beat, a.measure_idx, a.beat) < 0 {
		a, b = b, a
	}
	end_m := b.measure_idx
	end_b := b.beat
	if end_m == a.measure_idx && theory.rational_cmp(end_b, a.beat) <= 0 {
		end_b = a.measure_cap
		if theory.rational_cmp(end_b, a.beat) <= 0 {
			end_m = a.measure_idx + 1
			end_b = a.measure_cap
		}
	}
	return theory.Dynamic_Mark {
		kind          = kind,
		start_measure = a.measure_idx,
		start_beat    = a.beat,
		end_measure   = end_m,
		end_beat      = end_b,
	}, true
}

sort_staff_dynamics :: proc(marks: []theory.Dynamic_Mark) {
	for i := 1; i < len(marks); i += 1 {
		cur := marks[i]
		j := i - 1
		for j >= 0 {
			prev := marks[j]
			cmp := compare_dynamic_pos(
				prev.start_measure,
				prev.start_beat,
				cur.start_measure,
				cur.start_beat,
			)
			if cmp < 0 ||
			   (cmp == 0 && !theory.dynamic_is_spanner(prev.kind) && theory.dynamic_is_spanner(cur.kind)) {
				break
			}
			if cmp == 0 && theory.dynamic_is_spanner(prev.kind) == theory.dynamic_is_spanner(cur.kind) {
				break
			}
			marks[j + 1] = marks[j]
			j -= 1
		}
		marks[j + 1] = cur
	}
}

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

destroy_part :: proc(part: ^Part) {
	delete(part.name)
	for &staff in part.staves {
		for &m in staff.measures {
			destroy_measure(&m)
		}
		delete(staff.measures)
		delete(staff.dynamics)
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
			for &dm in staff.dynamics {
				if dm.start_measure >= insert_at {
					dm.start_measure += 1
				}
				if dm.end_measure >= insert_at {
					dm.end_measure += 1
				}
			}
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

remap_moved_part_index :: proc(idx, src_idx, dst_idx: int) -> int {
	if idx == src_idx {
		return dst_idx
	}
	if src_idx < dst_idx && idx > src_idx && idx <= dst_idx {
		return idx - 1
	}
	if dst_idx < src_idx && idx >= dst_idx && idx < src_idx {
		return idx + 1
	}
	return idx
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
