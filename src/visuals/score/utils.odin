package score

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

isolated_part_index :: proc(s: ^Score) -> (part_idx: int, ok: bool) {
	if s.isolate_part && len(s.parts) > 1 && s.active_part >= 0 && s.active_part < len(s.parts) {
		return s.active_part, true
	}
	return -1, false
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

ensure_staff_measure :: proc(
	staff: ^Staff,
	bar_idx: int,
	ts_num, ts_den: i32,
	key: i8,
	tempo_bpm: f32 = 0.0,
) {
	for len(staff.measures) <= bar_idx {
		append(&staff.measures, Staff_Measure{})
	}
	staff.measures[bar_idx].meta = theory.Measure_Meta {
		time_sig  = {ts_num, ts_den},
		key_sig   = key,
		tempo_bpm = tempo_bpm,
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

measure_effective_bpm :: proc(s: ^Score, m_idx: int) -> f32 {
	return theory.effective_tempo_bpm(measure_meta_at(s, m_idx))
}

measure_explicit_bpm :: proc(s: ^Score, m_idx: int) -> (bpm: f32, has_explicit: bool) {
	meta := measure_meta_at(s, m_idx)
	if meta.tempo_bpm > 0.0 {
		return theory.clamp_tempo_bpm(meta.tempo_bpm), true
	}
	return theory.effective_tempo_bpm(meta), false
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

selected_note_tie_state :: proc(
	s: ^Score,
	sn: Selected_Note,
) -> (
	tie_start, tie_end: bool,
) {
	if !sn.active {
		return false, false
	}
	if _, note_ptr, ok := lookup_note(
		s,
		sn.part_idx,
		sn.staff_idx,
		sn.measure_idx,
		sn.voice_idx,
		sn.entry_idx,
		sn.note_idx,
	); ok {
		return note_ptr.tie_start, note_ptr.tie_end
	}
	return false, false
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

is_dynamic_layout_kind :: proc(kind: Layout_Target_Kind) -> bool {
	#partial switch kind {
	case .Dynamic_Point, .Dynamic_Start, .Dynamic_End, .Dynamic_Body:
		return true
	}
	return false
}

is_phrase_layout_kind :: proc(kind: Layout_Target_Kind) -> bool {
	#partial switch kind {
	case .Phrase_Start, .Phrase_End, .Phrase_Body:
		return true
	}
	return false
}

lookup_phrase :: proc(
	s: ^Score,
	part_idx, staff_idx, phrase_idx: int,
) -> (
	^theory.Phrase_Mark,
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
	if phrase_idx < 0 || phrase_idx >= len(staff.phrases) {
		return nil, false
	}
	return &staff.phrases[phrase_idx], true
}

resolve_phrase_drag_mark :: proc(
	s: ^Score,
	pd: Phrase_Drag,
	kind: theory.Phrase_Kind,
) -> (
	pm: theory.Phrase_Mark,
	ok: bool,
) {
	if !pd.active || !pd.start.valid || kind == .None {
		return {}, false
	}
	a := pd.start
	b := pd.cur
	if compare_dynamic_pos(b.measure_idx, b.beat, a.measure_idx, a.beat) < 0 {
		a, b = b, a
	}
	end_m := b.measure_idx
	end_b := b.beat
	// If single-clicked without dragging, advance to the next pitched entry in voice 0 (even into the next measure)
	if end_m == a.measure_idx &&
	   theory.rational_cmp(end_b, a.beat) <= 0 &&
	   a.part_idx >= 0 &&
	   a.part_idx < len(s.parts) &&
	   a.staff_idx >= 0 &&
	   a.staff_idx < len(s.parts[a.part_idx].staves) {
		staff := &s.parts[a.part_idx].staves[a.staff_idx]
		found_next := false
		for m in a.measure_idx ..< min(len(staff.measures), a.measure_idx + 3) {
			sm := &staff.measures[m]
			if len(sm.voices) == 0 {
				continue
			}
			cur := theory.Rational{0, 1}
			for &entry in sm.voices[0].entries {
				if len(entry.notes) > 0 && compare_dynamic_pos(m, cur, a.measure_idx, a.beat) > 0 {
					end_m = m
					end_b = cur
					found_next = true
					break
				}
				cur = theory.rational_add(cur, entry.duration)
			}
			if found_next {
				break
			}
		}
		if !found_next {
			end_b = a.measure_cap
			if theory.rational_cmp(end_b, a.beat) <= 0 {
				end_m = a.measure_idx + 1
				end_b = {0, 1}
			}
		}
	}
	return theory.Phrase_Mark {
		kind          = kind,
		start_measure = a.measure_idx,
		start_beat    = a.beat,
		end_measure   = end_m,
		end_beat      = end_b,
	}, true
}

sort_staff_phrases :: proc(marks: []theory.Phrase_Mark) {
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
			   (cmp == 0 &&
				   compare_dynamic_pos(
					   prev.end_measure,
					   prev.end_beat,
					   cur.end_measure,
					   cur.end_beat,
				   ) <= 0) {
				break
			}
			marks[j + 1] = marks[j]
			j -= 1
		}
		marks[j + 1] = cur
	}
}

next_voice_entry_coords :: proc(
	staff: ^Staff,
	voice_idx, m_idx, e_idx: int,
) -> (
	next_m, next_e: int,
	entry_ptr: ^theory.Entry,
	ok: bool,
) {
	if staff == nil || m_idx < 0 || m_idx >= len(staff.measures) || voice_idx < 0 {
		return 0, 0, nil, false
	}
	sm := &staff.measures[m_idx]
	if voice_idx < len(sm.voices) && e_idx + 1 < len(sm.voices[voice_idx].entries) {
		return m_idx, e_idx + 1, &sm.voices[voice_idx].entries[e_idx + 1], true
	}
	// Only cross into m_idx + 1 if the current voice fills m_idx (no trailing implicit gap)
	if m_idx + 1 < len(staff.measures) {
		next_sm := &staff.measures[m_idx + 1]
		if voice_idx < len(next_sm.voices) && len(next_sm.voices[voice_idx].entries) > 0 {
			return m_idx + 1, 0, &next_sm.voices[voice_idx].entries[0], true
		}
	}
	return 0, 0, nil, false
}

prev_voice_entry_coords :: proc(
	staff: ^Staff,
	voice_idx, m_idx, e_idx: int,
) -> (
	prev_m, prev_e: int,
	entry_ptr: ^theory.Entry,
	ok: bool,
) {
	if staff == nil || m_idx < 0 || m_idx >= len(staff.measures) || voice_idx < 0 {
		return 0, 0, nil, false
	}
	sm := &staff.measures[m_idx]
	if e_idx > 0 && voice_idx < len(sm.voices) && e_idx - 1 < len(sm.voices[voice_idx].entries) {
		return m_idx, e_idx - 1, &sm.voices[voice_idx].entries[e_idx - 1], true
	}
	if e_idx == 0 && m_idx > 0 {
		prev_sm := &staff.measures[m_idx - 1]
		if voice_idx < len(prev_sm.voices) && len(prev_sm.voices[voice_idx].entries) > 0 {
			pe := len(prev_sm.voices[voice_idx].entries) - 1
			return m_idx - 1, pe, &prev_sm.voices[voice_idx].entries[pe], true
		}
	}
	return 0, 0, nil, false
}

sanitize_staff_ties :: proc(staff: ^Staff) -> bool {
	if staff == nil {
		return false
	}
	max_v := 0
	for &sm in staff.measures {
		max_v = max(max_v, len(sm.voices))
	}
	changed := false
	for v_idx in 0 ..< max_v {
		for m_idx in 0 ..< len(staff.measures) {
			sm := &staff.measures[m_idx]
			if v_idx >= len(sm.voices) {
				continue
			}
			entries := sm.voices[v_idx].entries[:]
			for &entry, e_idx in entries {
				if len(entry.notes) == 0 {
					continue
				}
				_, _, prev_e, has_prev := prev_voice_entry_coords(staff, v_idx, m_idx, e_idx)
				_, _, next_e, has_next := next_voice_entry_coords(staff, v_idx, m_idx, e_idx)
				for &note in entry.notes {
					if note.tie_end {
						matched_prev := false
						if has_prev && len(prev_e.notes) > 0 {
							for pn in prev_e.notes {
								if pn.pitch == note.pitch && pn.tie_start {
									matched_prev = true
									break
								}
							}
						}
						if !matched_prev {
							note.tie_end = false
							changed = true
						}
					}
					if note.tie_start {
						matched_next := false
						if has_next && len(next_e.notes) > 0 {
							for nn in next_e.notes {
								if nn.pitch == note.pitch && nn.tie_end {
									matched_next = true
									break
								}
							}
						}
						if !matched_next {
							note.tie_start = false
							changed = true
						}
					}
				}
			}
		}
	}
	return changed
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
