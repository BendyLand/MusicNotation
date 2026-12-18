package score

import "../layer"
import "../theory"
import "core:strings"

build_score_filename :: proc(b: ^strings.Builder, title: string, ext: string) -> string {
	for i in 0 ..< len(title) {
		c := title[i]
		is_alnum := (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
		if is_alnum || c == '-' || c == '_' {
			strings.write_byte(b, c)
		}
		else if c == ' ' || c == '\t' {
			if len(b.buf) > 0 && b.buf[len(b.buf) - 1] != '_' {
				strings.write_byte(b, '_')
			}
		}
	}

	for len(b.buf) > 0 {
		last := b.buf[len(b.buf) - 1]
		if last == '_' || last == '-' {
			pop(&b.buf)
		}
		else {
			break
		}
	}

	if len(b.buf) == 0 {
		strings.write_string(b, "score")
	}
	strings.write_string(b, ext)
	return strings.to_string(b^)
}

score_pdf_filename :: proc(b: ^strings.Builder, s: ^Score) -> string {
	strings.builder_reset(b)
	build_score_filename(b, s.title, "")
	if iso_idx, is_iso := isolated_part_index(s); is_iso {
		part_b := strings.builder_make()
		defer strings.builder_destroy(&part_b)
		part_name := s.parts[iso_idx].name
		part_stem := len(part_name) > 0 ? build_score_filename(&part_b, part_name, "") : "part"
		strings.write_byte(b, '_')
		strings.write_string(b, part_stem)
	}
	strings.write_string(b, ".pdf")
	return strings.to_string(b^)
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

visible_part_range :: proc(s: ^Score) -> (p_lo, p_hi: int) {
	if p_idx, ok := isolated_part_index(s); ok {
		return p_idx, p_idx + 1
	}
	return 0, len(s.parts)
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

// ---------------------------------------------------------------------------
// Pure coordinate & barline geometry helpers
// ---------------------------------------------------------------------------

measure_u_to_x :: proc(notes_x0, usable_w, space, u: f32) -> f32 {
	left_pad := min(space * 1.8, usable_w * 0.20)
	right_pad := min(space * 0.5, usable_w * 0.08)
	span := max(space * 1.0, usable_w - left_pad - right_pad)
	x_b0 := notes_x0 + left_pad
	x_b1 := x_b0 + span
	x_hi := notes_x0 + usable_w
	if u < 0.0 {
		return x_b0 + clamp(u, -1.0, 0.0) * left_pad
	}
	if u <= 1.0 {
		return x_b0 + u * span
	}
	return x_b1 + clamp(u - 1.0, 0.0, 1.0) * max(0.0, x_hi - x_b1)
}

measure_x_to_u :: proc(notes_x0, usable_w, space, x: f32) -> f32 {
	left_pad := min(space * 1.8, usable_w * 0.20)
	right_pad := min(space * 0.5, usable_w * 0.08)
	span := max(space * 1.0, usable_w - left_pad - right_pad)
	x_b0 := notes_x0 + left_pad
	x_b1 := x_b0 + span
	x_hi := notes_x0 + usable_w
	if x < x_b0 {
		return left_pad > 0.001 ? clamp((x - x_b0) / left_pad, -1.0, 0.0) : 0.0
	}
	if x <= x_b1 {
		return span > 0.001 ? clamp((x - x_b0) / span, 0.0, 1.0) : 0.0
	}
	rem := x_hi - x_b1
	return rem > 0.001 ? 1.0 + clamp((x - x_b1) / rem, 0.0, 1.0) : 1.0
}

beat_frac_to_x :: proc(notes_x0, usable_w, space, off_f, cap_f: f32) -> f32 {
	safe_cap := max(f32(0.03125), cap_f)
	clamped_off := clamp(off_f, 0.0, safe_cap)
	return measure_u_to_x(notes_x0, usable_w, space, clamped_off / safe_cap)
}

neighbor_corridor_bounds :: proc(
	left_anchor, left_clear, right_anchor, right_clear: f32,
) -> (
	lo_x, hi_x: f32,
) {
	lo_x = left_anchor + left_clear
	hi_x = right_anchor - right_clear
	if lo_x > hi_x {
		avail := max(0.0, right_anchor - left_anchor)
		total_clear := left_clear + right_clear
		if avail > 0.5 && total_clear > 0.0 {
			scale := (avail * 0.85) / total_clear
			lo_x = left_anchor + left_clear * scale
			hi_x = right_anchor - right_clear * scale
		}
		if lo_x > hi_x {
			mid := (left_anchor + right_anchor) * 0.5
			lo_x = mid
			hi_x = mid
		}
	}
	return lo_x, hi_x
}

barline_handle_y :: proc(sys_y, space: f32) -> f32 {
	return sys_y - space * 1.55
}

barline_total_width :: proc(
	style: theory.Barline_Style,
	space: f32,
) -> (
	total_w: f32,
	dots_left, dots_right: bool,
) {
	w0, w1, w2, gap_w, dot_span, _, dl, dr := theory.barline_spec(style, space)
	strokes_w := w0 + (w1 > 0.0 ? (gap_w + w1) : 0.0) + (w2 > 0.0 ? (gap_w + w2) : 0.0)
	total_w = strokes_w + (dl ? dot_span : 0.0) + (dr ? dot_span : 0.0)
	return total_w, dl, dr
}

barline_geometry :: proc(
	style: theory.Barline_Style,
	boundary_x, sys_right_x, space: f32,
	is_sys_end: bool,
	is_opening: bool = false,
) -> (
	left_x, right_x, center_x: f32,
) {
	thin_w := max(1.0, space * 0.18)
	total_w, dots_left, dots_right := barline_total_width(style, space)
	return layer.barline_bounds(
		boundary_x,
		sys_right_x,
		thin_w,
		total_w,
		is_sys_end,
		is_opening,
		dots_left,
		dots_right,
	)
}

measure_barline_insets :: proc(
	s: ^Score,
	m_idx, sys_start_m, sys_end_m: int,
	space: f32,
) -> (
	left_inset, right_inset: f32,
) {
	if m_idx == sys_start_m {
		if open_style, has_open := system_opening_barline(s, sys_start_m); has_open {
			open_w, _, _ := barline_total_width(open_style, space)
			left_inset = space * 0.25 + open_w + space * 0.25
		}
	}
	else if m_idx > sys_start_m {
		prev_style := barline_style_at(s, m_idx - 1)
		_, prev_rx, _ := barline_geometry(prev_style, 0.0, 0.0, space, false, false)
		thin_w := max(1.0, space * 0.18)
		left_inset = max(0.0, prev_rx - thin_w)
	}

	is_sys_end := m_idx == sys_end_m - 1
	cur_style := effective_right_barline(s, m_idx, is_sys_end)
	if cur_style != .Single_Thin && cur_style != .Dashed && cur_style != .Invisible {
		cur_lx, _, _ := barline_geometry(cur_style, 0.0, 0.0, space, is_sys_end, false)
		right_inset = max(0.0, -cur_lx)
	}
	return left_inset, right_inset
}

is_system_range_locked :: proc(
	breaks: []Measure_Break,
	start_measure, end_measure, total_measures: int,
) -> bool {
	if total_measures <= 1 || end_measure <= start_measure {
		return false
	}
	for m in start_measure + 1 ..< end_measure {
		if m >= len(breaks) || breaks[m] != .Lock_Prev {
			return false
		}
	}
	if start_measure > 0 {
		if start_measure >= len(breaks) || breaks[start_measure] != .Force_Next {
			return false
		}
	}
	if end_measure < total_measures {
		if end_measure >= len(breaks) || breaks[end_measure] != .Force_Next {
			return false
		}
	}
	return true
}

measure_x_and_w :: proc(layout: ^Score_Layout, m_idx: int) -> (bar_x, bar_w: f32) {
	if m_idx >= 0 && m_idx < MAX_MEASURES && m_idx < layout.total_measures {
		return layout.measure_x[m_idx], layout.measure_w[m_idx]
	}
	return 0.0, layout.space * 4.0
}

find_system_index_for_measure :: proc(layout: ^Score_Layout, m_idx: int) -> (sys_idx: int, ok: bool) {
	for i in 0 ..< layout.system_count {
		sys := layout.systems[i]
		if m_idx >= sys.start_measure && m_idx < sys.end_measure {
			return i, true
		}
	}
	return -1, false
}

beat_to_x :: proc(notes_x0, usable_w, space: f32, offset, cap: theory.Rational) -> f32 {
	return beat_frac_to_x(
		notes_x0,
		usable_w,
		space,
		theory.rational_to_f32(offset),
		theory.rational_to_f32(cap),
	)
}
