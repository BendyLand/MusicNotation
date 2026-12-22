package score

import "../layer"
import "../theory"

locate_measure_at_world :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	world_pos: [2]f32,
	pad_y: f32,
) -> (
	sys_idx, part_idx, staff_idx, flat_staff, measure_idx: int,
	staff_y: f32,
	ok: bool,
) {
	for s_i in 0 ..< layout.system_count {
		sys := layout.systems[s_i]
		if world_pos.x < sys.music_x0 || world_pos.x > sys.x + sys.staff_w {
			continue
		}
		m_hit := -1
		for m in sys.start_measure ..< sys.end_measure {
			bx, bw := measure_x_and_w(layout, m)
			if world_pos.x >= bx && world_pos.x <= bx + bw {
				m_hit = m
				break
			}
		}
		if m_hit < 0 || m_hit >= sys.end_measure {
			continue
		}

		cur_y := sys.y
		flat_s := 0
		p_lo, p_hi := visible_part_range(s)
		for p_idx in p_lo ..< p_hi {
			part := &s.parts[p_idx]
			for &staff, st_idx in part.staves {
				if m_hit < len(staff.measures) &&
				   world_pos.y >= cur_y - pad_y &&
				   world_pos.y <= cur_y + layout.staff_h + pad_y {
					return s_i, p_idx, st_idx, flat_s, m_hit, cur_y, true
				}
				cur_y += layout.staff_step_y
				flat_s += 1
			}
		}
	}
	return -1, 0, 0, 0, 0, 0.0, false
}

hit_test_measure :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	world_pos: [2]f32,
	atlas: ^layer.Glyph_Atlas = nil,
) -> Selection {
	space := layout.space
	pad_above := space * 2.1
	pad_below := space * 3.35
	hit_sys := -1
	hit_flat_staff := -1
	hit_measure := -1
	for s_i in 0 ..< layout.system_count {
		sys := layout.systems[s_i]
		if world_pos.x < sys.music_x0 || world_pos.x > sys.x + sys.staff_w {
			continue
		}
		m_hit := -1
		for m in sys.start_measure ..< sys.end_measure {
			bx, bw := measure_x_and_w(layout, m)
			if world_pos.x >= bx && world_pos.x <= bx + bw {
				m_hit = m
				break
			}
		}
		if m_hit < 0 || m_hit >= sys.end_measure {
			continue
		}
		cur_y := sys.y
		flat_s := 0
		p_lo, p_hi := visible_part_range(s)
		for p_idx in p_lo ..< p_hi {
			part := &s.parts[p_idx]
			for &staff in part.staves {
				if m_hit < len(staff.measures) &&
				   world_pos.y >= cur_y - pad_above &&
				   world_pos.y <= cur_y + layout.staff_h + pad_below {
					hit_sys = s_i
					hit_flat_staff = flat_s
					hit_measure = m_hit
					break
				}
				cur_y += layout.staff_step_y
				flat_s += 1
			}
			if hit_sys >= 0 {
				break
			}
		}
		if hit_sys >= 0 {
			break
		}
	}
	if hit_sys < 0 {
		return {}
	}

	beats: [MAX_MEASURE_DIVISIONS]theory.Rational
	xs: [MAX_MEASURE_DIVISIONS]f32
	div_cnt := compute_measure_division_beats(
		s,
		hit_measure,
		hit_flat_staff,
		hit_flat_staff,
		beats[:],
	)
	compute_measure_division_xs(
		s,
		layout,
		atlas,
		hit_sys,
		hit_measure,
		hit_flat_staff,
		hit_flat_staff,
		beats[:div_cnt + 1],
		xs[:div_cnt + 1],
	)
	chosen := max(0, div_cnt - 1)
	for d in 0 ..< div_cnt {
		if world_pos.x <= xs[d + 1] {
			chosen = d
			break
		}
	}
	return Selection {
		active        = true,
		start_staff   = hit_flat_staff,
		end_staff     = hit_flat_staff,
		start_measure = hit_measure,
		end_measure   = hit_measure,
		start_beat    = beats[chosen],
		end_beat      = beats[chosen + 1],
	}
}

select_measures_in_rect :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	rx, ry, rw, rh: f32,
	atlas: ^layer.Glyph_Atlas = nil,
) -> Selection {
	world_r := layer.Rect {
		x = rx,
		y = ry,
		w = max(rw, 0.1),
		h = max(rh, 0.1),
	}
	space := layout.space
	pad_above := space * 0.4
	pad_below := space * 2.8

	// Pass 1: find all staves overlapped by the marquee rectangle
	found_staff := false
	min_s := max(int)
	max_s := -1
	for sys_idx in 0 ..< layout.system_count {
		sys := layout.systems[sys_idx]
		sys_rect := layer.Rect {
			x = sys.music_x0,
			y = sys.y - pad_above,
			w = max(0.0, (sys.x + sys.staff_w) - sys.music_x0),
			h = layout.system_h + pad_above + pad_below,
		}
		if !layer.rects_overlap(world_r, sys_rect) {
			continue
		}
		staff_y := sys.y
		flat_s := 0
		p_lo, p_hi := visible_part_range(s)
		for p_idx in p_lo ..< p_hi {
			part := &s.parts[p_idx]
			for &staff in part.staves {
				for m_idx in sys.start_measure ..< min(sys.end_measure, len(staff.measures)) {
					bx, bw := measure_x_and_w(layout, m_idx)
					bar_r := layer.Rect {
						x = bx,
						y = staff_y - pad_above,
						w = bw,
						h = layout.staff_h + pad_above + pad_below,
					}
					if layer.rects_overlap(world_r, bar_r) {
						found_staff = true
						min_s = min(min_s, flat_s)
						max_s = max(max_s, flat_s)
						break
					}
				}
				staff_y += layout.staff_step_y
				flat_s += 1
			}
		}
	}
	if !found_staff {
		return {}
	}

	// Pass 2: subdivide each overlapped measure using the finest union division across [min_s, max_s]
	found_div := false
	min_m := max(int)
	min_beat := theory.Rational{0, 1}
	max_m := -1
	max_beat := theory.Rational{0, 1}
	beats: [MAX_MEASURE_DIVISIONS]theory.Rational
	xs: [MAX_MEASURE_DIVISIONS]f32

	for sys_idx in 0 ..< layout.system_count {
		sys := layout.systems[sys_idx]
		band_y0 := sys.y + f32(min_s) * layout.staff_step_y - pad_above
		band_y1 := sys.y + f32(max_s) * layout.staff_step_y + layout.staff_h + pad_below
		if world_r.y + world_r.h <= band_y0 || world_r.y >= band_y1 {
			continue
		}
		for m_idx in sys.start_measure ..< sys.end_measure {
			bx, bw := measure_x_and_w(layout, m_idx)
			if world_r.x + world_r.w <= bx || world_r.x >= bx + bw {
				continue
			}
			div_cnt := compute_measure_division_beats(s, m_idx, min_s, max_s, beats[:])
			compute_measure_division_xs(
				s,
				layout,
				atlas,
				sys_idx,
				m_idx,
				min_s,
				max_s,
				beats[:div_cnt + 1],
				xs[:div_cnt + 1],
			)
			for d in 0 ..< div_cnt {
				if world_r.x + world_r.w > xs[d] && world_r.x < xs[d + 1] {
					if !found_div || compare_dynamic_pos(m_idx, beats[d], min_m, min_beat) < 0 {
						min_m = m_idx
						min_beat = beats[d]
					}
					if !found_div || compare_dynamic_pos(m_idx, beats[d + 1], max_m, max_beat) > 0 {
						max_m = m_idx
						max_beat = beats[d + 1]
					}
					found_div = true
				}
			}
		}
	}
	if !found_div {
		return {}
	}
	return Selection {
		active        = true,
		start_staff   = min_s,
		end_staff     = max_s,
		start_measure = min_m,
		end_measure   = max_m,
		start_beat    = min_beat,
		end_beat      = max_beat,
	}
}

resolve_note_target :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	tool_dur: theory.Note_Kind,
	is_dotted: bool,
	is_rest: bool,
	acc_override: theory.Accidental_Override,
	world_pos: [2]f32,
) -> Note_Target {
	sys_idx, part_idx, staff_idx, _, measure_idx, staff_y, hit_ok := locate_measure_at_world(
		s,
		layout,
		world_pos,
		layout.space * 4.5,
	)
	if !hit_ok {
		return {}
	}
	sys := layout.systems[sys_idx]
	if world_pos.x > sys.x + sys.staff_w {
		return {}
	}
	staff := &s.parts[part_idx].staves[staff_idx]
	sm := &staff.measures[measure_idx]
	top_center_y := staff_y + layout.line_thick * 0.5
	half_space := layout.space * 0.5
	rel := (world_pos.y - top_center_y) / half_space
	staff_step := clamp(int(rel >= 0.0 ? rel + 0.5 : rel - 0.5), -10, 18)
	mf := compute_staff_measure_frame(s, layout, atlas, part_idx, staff_idx, sys_idx, measure_idx)
	notes_x0, usable_w := mf.notes_x0, mf.usable_w
	d_to_written, c_to_written, written_key := mf.d_to_written, mf.c_to_written, mf.written_key
	cap := mf.cap
	entries: []theory.Entry
	if len(sm.voices) > 0 {
		entries = sm.voices[0].entries[:]
	}
	spans: [MAX_VOICE_ENTRIES]Entry_Span
	span_n := compute_voice_entry_spans(
		entries,
		notes_x0,
		usable_w,
		layout.space,
		cap,
		staff.clef,
		written_key,
		d_to_written,
		c_to_written,
		atlas,
		spans[:],
	)
	used := theory.voice_duration_sum(entries)
	effective_cap := theory.rational_cmp(used, cap) > 0 ? used : cap
	rem := theory.rational_sub(cap, used)
	has_room := theory.rational_cmp(rem, {0, 1}) > 0
	best_idx := -1
	best_cx: f32 = 0.0
	best_dist := max(f32)
	for e_idx in 0 ..< span_n {
		ecx := spans[e_idx].cx
		d := abs(world_pos.x - ecx)
		if d < best_dist {
			best_dist = d
			best_idx = e_idx
			best_cx = ecx
		}
	}
	target := Note_Target {
		part_idx       = part_idx,
		staff_idx      = staff_idx,
		measure_idx    = measure_idx,
		match_note_idx = -1,
		top_center_y   = top_center_y,
		staff_step     = staff_step,
		clef           = staff.clef,
	}
	req_dur := theory.note_kind_to_rational(tool_dur, is_dotted)
	stop_idx := len(entries)
	if best_idx >= 0 && (!has_room || best_dist <= layout.space * 1.35) {
		target.kind = .Existing_Entry
		target.entry_idx = best_idx
		target.cx = best_cx
		entry_dur := entries[best_idx].duration
		if len(entries[best_idx].notes) == 0 &&
		   theory.rational_cmp(req_dur, entry_dur) < 0 {
			target.effective_dur = req_dur
		}
		else {
			target.effective_dur = entry_dur
		}
		stop_idx = best_idx
	}
	else if has_room {
		fit_dur, fit_ok := req_dur, true
		if theory.rational_cmp(req_dur, rem) > 0 {
			fit_dur, fit_ok = theory.largest_standard_dur_le(rem, is_dotted)
		}
		if !fit_ok {
			return {}
		}
		target.kind = .Append_Entry
		target.entry_idx = len(entries)
		append_cx := beat_to_x(notes_x0, usable_w, layout.space, used, effective_cap)
		if span_n > 0 {
			append_cx = max(append_cx, spans[span_n - 1].cx + layout.space * 1.2)
			append_cx = min(append_cx, notes_x0 + usable_w - layout.space * 0.8)
		}
		target.cx = append_cx
		target.effective_dur = fit_dur
		stop_idx = len(entries)
	}
	else {
		return {}
	}
	bar_acc := theory.accidental_state_before(
		written_key,
		entries,
		stop_idx,
		d_to_written,
		c_to_written,
	)
	base_written := theory.staff_step_to_pitch(staff_step, staff.clef, 0)
	oct := clamp(int(base_written.octave), 0, len(bar_acc.active) - 1)
	active_alter := bar_acc.active[oct][base_written.step]
	acc_alters := [theory.Accidental_Override]i8 {
		.None    = active_alter,
		.Flat    = -1,
		.Natural = 0,
		.Sharp   = 1,
	}
	written_alter := acc_alters[acc_override]
	target.written_pitch = theory.Pitch {
		step   = base_written.step,
		octave = base_written.octave,
		alter  = written_alter,
	}
	target.pitch = theory.transpose_pitch(target.written_pitch, -d_to_written, -c_to_written)
	target.draw_acc = !is_rest && (written_alter != active_alter)
	if target.kind == .Existing_Entry && !is_rest {
		for n, n_idx in entries[target.entry_idx].notes {
			disp_p := theory.transpose_pitch(n.pitch, d_to_written, c_to_written)
			if disp_p.step == target.written_pitch.step &&
			   disp_p.octave == target.written_pitch.octave {
				target.match_note_idx = n_idx
				if acc_override == .None || disp_p.alter == target.written_pitch.alter {
					target.will_select = true
				}
				break
			}
		}
	}
	return target
}

resolve_erase_target :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	world_pos: [2]f32,
	include_rests: bool = true,
) -> Erase_Target {
	space := layout.space
	em_size := space * 4.0
	spans: [MAX_VOICE_ENTRIES]Entry_Span

	best_note := Erase_Target{}
	best_note_dist_sq := max(f32)
	best_rest := Erase_Target{}
	best_rest_dist_sq := max(f32)

	for sys_idx in 0 ..< layout.system_count {
		sys := layout.systems[sys_idx]
		if world_pos.y < sys.y - space * 5.5 ||
		   world_pos.y > sys.y + layout.system_h + space * 5.5 {
			continue
		}
		staff_y := sys.y
		p_lo, p_hi := visible_part_range(s)
		for p_idx in p_lo ..< p_hi {
			part := &s.parts[p_idx]
			for &staff, s_idx in part.staves {
				if world_pos.y >= staff_y - space * 5.5 &&
				   world_pos.y <= staff_y + layout.staff_h + space * 5.5 {
					top_center_y := staff_y + layout.line_thick * 0.5
					for m_idx in sys.start_measure ..< min(sys.end_measure, len(staff.measures)) {
						bx, bw := measure_x_and_w(layout, m_idx)
						if world_pos.x < bx - space * 1.2 || world_pos.x > bx + bw + space * 1.2 {
							continue
						}
						sm := &staff.measures[m_idx]
						mf := compute_staff_measure_frame(s, layout, atlas, p_idx, s_idx, sys_idx, m_idx)
						for &voice, v_idx in sm.voices {
							n := compute_voice_entry_spans(
								voice.entries[:],
								mf.notes_x0,
								mf.usable_w,
								space,
								mf.cap,
								staff.clef,
								mf.written_key,
								mf.d_to_written,
								mf.c_to_written,
								atlas,
								spans[:],
							)
							for e_idx in 0 ..< n {
								entry := &voice.entries[e_idx]
								cx := spans[e_idx].cx
								kind, _ := theory.classify_duration(entry.duration)
								if len(entry.notes) > 0 {
									head_w := layer.glyph_advance(
										atlas,
										theory.notehead_glyph(kind),
										em_size,
									)
									hit_rx := max(space * 1.0, head_w * 0.78)
									hit_ry := space * 0.72
									dx := abs(world_pos.x - cx)
									if dx > hit_rx {
										continue
									}
									for note, n_idx in entry.notes {
										wp := theory.transpose_pitch(
											note.pitch,
											mf.d_to_written,
											mf.c_to_written,
										)
										st := theory.pitch_to_staff_step(wp, staff.clef)
										ncy := top_center_y + f32(st) * (space * 0.5)
										dy := abs(world_pos.y - ncy)
										if dy <= hit_ry {
											dist_sq := dx * dx + dy * dy
											if dist_sq < best_note_dist_sq {
												best_note_dist_sq = dist_sq
												best_note = Erase_Target {
													valid        = true,
													is_rest      = false,
													part_idx     = p_idx,
													staff_idx    = s_idx,
													measure_idx  = m_idx,
													voice_idx    = v_idx,
													entry_idx    = e_idx,
													note_idx     = n_idx,
													cx           = cx,
													cy           = ncy,
													top_center_y = top_center_y,
													staff_step   = st,
												}
											}
										}
									}
								}
								else if include_rests {
									all_trailing_rests := true
									for tail_i in e_idx ..< len(voice.entries) {
										if len(voice.entries[tail_i].notes) > 0 {
											all_trailing_rests = false
											break
										}
									}
									if all_trailing_rests {
										rest_cy := top_center_y + 2.0 * space
										dx := abs(world_pos.x - cx)
										dy := abs(world_pos.y - rest_cy)
										if dx <= space * 1.15 && dy <= space * 1.75 {
											dist_sq := dx * dx + dy * dy
											if dist_sq < best_rest_dist_sq {
												best_rest_dist_sq = dist_sq
												best_rest = Erase_Target {
													valid        = true,
													is_rest      = true,
													part_idx     = p_idx,
													staff_idx    = s_idx,
													measure_idx  = m_idx,
													voice_idx    = v_idx,
													entry_idx    = e_idx,
													note_idx     = -1,
													cx           = cx,
													cy           = rest_cy,
													top_center_y = top_center_y,
													staff_step   = 4,
												}
											}
										}
									}
								}
							}
						}
					}
				}
				staff_y += layout.staff_step_y
			}
		}
	}
	if best_note.valid {
		return best_note
	}
	return best_rest
}

resolve_dynamic_target :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	world_pos: [2]f32,
	allow_bar_end: bool = false,
) -> Dynamic_Target {
	sys_idx, part_idx, staff_idx, flat_staff, measure_idx, staff_y, hit_ok :=
		locate_measure_at_world(s, layout, world_pos, layout.space * 4.5)
	if !hit_ok {
		return {}
	}
	part := &s.parts[part_idx]
	staff := &part.staves[staff_idx]
	sm := &staff.measures[measure_idx]
	disp_transposed := !s.concert_pitch
	mf := compute_staff_measure_frame(s, layout, atlas, part_idx, staff_idx, sys_idx, measure_idx)
	cap := mf.cap
	notes_x0, usable_w := mf.notes_x0, mf.usable_w

	best_beat := theory.Rational{0, 1}
	best_x := beat_to_x(notes_x0, usable_w, layout.space, best_beat, cap)
	best_dist := abs(world_pos.x - best_x)

	// Candidate 1: snap directly to existing voice entries in this measure
	if len(sm.voices) > 0 && len(sm.voices[0].entries) > 0 {
		entries := sm.voices[0].entries[:]
		spans: [MAX_VOICE_ENTRIES]Entry_Span
		span_n := compute_voice_entry_spans(
			entries,
			notes_x0,
			usable_w,
			layout.space,
			cap,
			staff.clef,
			mf.written_key,
			mf.d_to_written,
			mf.c_to_written,
			atlas,
			spans[:],
		)
		cur_off := theory.Rational{0, 1}
		for e_idx in 0 ..< span_n {
			cx := spans[e_idx].cx
			d := abs(world_pos.x - cx)
			if e_idx == 0 || d < best_dist {
				best_dist = d
				best_beat = cur_off
				best_x = cx
			}
			cur_off = theory.rational_add(cur_off, entries[e_idx].duration)
		}
	}

	// Candidate 2: snap to beat grid subdivisions (so empty or sparse measures remain Beat-addressable)
	beat_den := max(i32(1), cap.den)
	beat_cnt := clamp(int(cap.num), 1, 16)
	for b_i in 0 ..< beat_cnt {
		cand_beat := theory.rational_reduce({i32(b_i), beat_den})
		cand_x := staff_beat_to_world_x(
			s,
			layout,
			atlas,
			part_idx,
			staff_idx,
			sys_idx,
			measure_idx,
			cand_beat,
			false,
		)
		d := abs(world_pos.x - cand_x)
		if d + layout.space * 0.25 < best_dist {
			best_dist = d
			best_beat = cand_beat
			best_x = cand_x
		}
	}

	if allow_bar_end {
		end_x := max(
			notes_x0 + layout.space,
			(mf.bar_x + mf.bar_w - mf.right_inset) - layout.space * 0.45,
		)
		if abs(world_pos.x - end_x) < best_dist {
			best_beat = cap
			best_x = end_x
		}
	}

	dyn_y := staff_dynamic_y(
		staff,
		measure_idx,
		measure_idx,
		staff_y,
		layout.staff_h,
		layout.line_thick,
		layout.space,
		part.transpose.diatonic,
		part.transpose.chromatic,
		disp_transposed,
	)

	existing_idx := -1
	for dm, d_idx in staff.dynamics {
		if dm.start_measure == measure_idx && theory.rational_cmp(dm.start_beat, best_beat) == 0 {
			existing_idx = d_idx
			break
		}
	}

	return Dynamic_Target {
		valid        = true,
		part_idx     = part_idx,
		staff_idx    = staff_idx,
		flat_staff   = flat_staff,
		measure_idx  = measure_idx,
		beat         = best_beat,
		measure_cap  = cap,
		world_x      = best_x,
		dyn_y        = dyn_y,
		existing_idx = existing_idx,
	}
}

resolve_dynamic_at_world :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	world_pos: [2]f32,
) -> (
	part_idx, staff_idx, dynamic_idx: int,
	ok: bool,
) {
	sys_idx, p_idx, st_idx, _, measure_idx, _, hit_ok := locate_measure_at_world(
		s,
		layout,
		world_pos,
		layout.space * 5.0,
	)
	if !hit_ok {
		return 0, 0, 0, false
	}
	staff := &s.parts[p_idx].staves[st_idx]
	if len(staff.dynamics) == 0 {
		return 0, 0, 0, false
	}
	best_idx := -1
	best_dist := max(f32)
	for dm, i in staff.dynamics {
		if measure_idx < dm.start_measure || measure_idx > dm.end_measure {
			continue
		}
		x0 := staff_beat_to_world_x(
			s,
			layout,
			atlas,
			p_idx,
			st_idx,
			sys_idx,
			max(dm.start_measure, layout.systems[sys_idx].start_measure),
			dm.start_measure >= layout.systems[sys_idx].start_measure ? dm.start_beat : theory.Rational{0, 1},
			false,
		)
		d := abs(world_pos.x - x0)
		if theory.dynamic_is_spanner(dm.kind) {
			sys := layout.systems[sys_idx]
			em := min(dm.end_measure, sys.end_measure - 1)
			eb := dm.end_measure < sys.end_measure ? dm.end_beat : theory.measure_capacity(staff.measures[em].meta)
			x1 := staff_beat_to_world_x(s, layout, atlas, p_idx, st_idx, sys_idx, em, eb, true)
			if world_pos.x >= min(x0, x1) - layout.space && world_pos.x <= max(x0, x1) + layout.space {
				d = min(d, layout.space * 0.5)
			}
		}
		if d < best_dist {
			best_dist = d
			best_idx = i
		}
	}
	if best_idx >= 0 && best_dist <= layout.space * 3.0 {
		return p_idx, st_idx, best_idx, true
	}
	return 0, 0, 0, false
}

resolve_phrase_target :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	world_pos: [2]f32,
) -> Phrase_Target {
	dt := resolve_dynamic_target(s, layout, atlas, world_pos, false)
	if !dt.valid {
		return {}
	}
	sys_idx, sys_ok := find_system_index_for_measure(layout, dt.measure_idx)
	if !sys_ok {
		return {}
	}
	staff_y := layout.systems[sys_idx].y + f32(dt.flat_staff) * layout.staff_step_y
	return Phrase_Target {
		valid       = true,
		part_idx    = dt.part_idx,
		staff_idx   = dt.staff_idx,
		flat_staff  = dt.flat_staff,
		measure_idx = dt.measure_idx,
		beat        = dt.beat,
		measure_cap = dt.measure_cap,
		world_x     = dt.world_x,
		staff_y     = staff_y,
	}
}

resolve_phrase_at_world :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	world_pos: [2]f32,
) -> (
	part_idx, staff_idx, phrase_idx: int,
	ok: bool,
) {
	sys_idx, p_idx, st_idx, _, measure_idx, _, hit_ok := locate_measure_at_world(
		s,
		layout,
		world_pos,
		layout.space * 5.0,
	)
	if !hit_ok {
		return 0, 0, 0, false
	}
	staff := &s.parts[p_idx].staves[st_idx]
	if len(staff.phrases) == 0 {
		return 0, 0, 0, false
	}
	best_idx := -1
	best_dist := max(f32)
	sys := layout.systems[sys_idx]
	for pm, i in staff.phrases {
		if measure_idx < pm.start_measure || measure_idx > pm.end_measure {
			continue
		}
		sm := max(pm.start_measure, sys.start_measure)
		sb := pm.start_measure >= sys.start_measure ? pm.start_beat : theory.Rational{0, 1}
		em := min(pm.end_measure, sys.end_measure - 1)
		eb := pm.end_measure < sys.end_measure ? pm.end_beat : theory.measure_capacity(staff.measures[em].meta)
		x0 := staff_beat_to_world_x(s, layout, atlas, p_idx, st_idx, sys_idx, sm, sb, false)
		x1 := staff_beat_to_world_x(s, layout, atlas, p_idx, st_idx, sys_idx, em, eb, true)
		d := min(abs(world_pos.x - x0), abs(world_pos.x - x1))
		if world_pos.x >= min(x0, x1) - layout.space && world_pos.x <= max(x0, x1) + layout.space {
			d = min(d, layout.space * 0.5)
		}
		if d < best_dist {
			best_dist = d
			best_idx = i
		}
	}
	if best_idx >= 0 && best_dist <= layout.space * 3.0 {
		return p_idx, st_idx, best_idx, true
	}
	return 0, 0, 0, false
}

resolve_articulation_target :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	world_pos: [2]f32,
) -> Articulation_Target {
	space := layout.space
	spans: [MAX_VOICE_ENTRIES]Entry_Span
	beam_stems: [MAX_VOICE_ENTRIES]Entry_Beam_Stem
	beam_segs: [MAX_BEAM_SEGMENTS]Beam_Segment

	best := Articulation_Target{}
	best_dist_sq := max(f32)

	for sys_idx in 0 ..< layout.system_count {
		sys := layout.systems[sys_idx]
		if world_pos.y < sys.y - space * 5.5 ||
		   world_pos.y > sys.y + layout.system_h + space * 5.5 {
			continue
		}
		staff_y := sys.y
		p_lo, p_hi := visible_part_range(s)
		for p_idx in p_lo ..< p_hi {
			part := &s.parts[p_idx]
			for &staff, s_idx in part.staves {
				if world_pos.y >= staff_y - space * 5.5 &&
				   world_pos.y <= staff_y + layout.staff_h + space * 5.5 {
					top_center_y := staff_y + layout.line_thick * 0.5
					for m_idx in sys.start_measure ..< min(sys.end_measure, len(staff.measures)) {
						bx, bw := measure_x_and_w(layout, m_idx)
						if world_pos.x < bx - space * 1.4 || world_pos.x > bx + bw + space * 1.4 {
							continue
						}
						sm := &staff.measures[m_idx]
						mf := compute_staff_measure_frame(
							s,
							layout,
							atlas,
							p_idx,
							s_idx,
							sys_idx,
							m_idx,
						)
						for &voice, v_idx in sm.voices {
							n := compute_voice_entry_spans(
								voice.entries[:],
								mf.notes_x0,
								mf.usable_w,
								space,
								mf.cap,
								staff.clef,
								mf.written_key,
								mf.d_to_written,
								mf.c_to_written,
								atlas,
								spans[:],
							)
							compute_voice_beams(
								voice.entries[:n],
								spans[:n],
								sm.meta.time_sig,
								staff.clef,
								top_center_y,
								space,
								mf.d_to_written,
								mf.c_to_written,
								atlas,
								beam_stems[:n],
								beam_segs[:],
							)
							for e_idx in 0 ..< n {
								entry := &voice.entries[e_idx]
								if len(entry.notes) == 0 {
									continue
								}
								cx := spans[e_idx].cx
								dx := abs(world_pos.x - cx)
								if dx > space * 2.2 {
									continue
								}
								min_step := max(int)
								max_step := min(int)
								min_dy := max(f32)
								for note in entry.notes {
									wp := theory.transpose_pitch(
										note.pitch,
										mf.d_to_written,
										mf.c_to_written,
									)
									st := theory.pitch_to_staff_step(wp, staff.clef)
									if st < min_step {min_step = st}
									if st > max_step {max_step = st}
									ncy := top_center_y + f32(st) * (space * 0.5)
									min_dy = min(min_dy, abs(world_pos.y - ncy))
								}
								eff_stem_up := (max_step - 4) > (4 - min_step)
								kind, _ := theory.classify_duration(entry.duration)
								if kind != .Whole {
									if beam_stems[e_idx].beamed {
										eff_stem_up = beam_stems[e_idx].stem_up
									}
									else {
										eff_stem_up, _, _, _, _ = layer.stem_geometry(
											min_step,
											max_step,
											0.0,
											space,
											top_center_y,
											space,
										)
									}
								}
								// Allow clicking either near the notehead or near the staff/articulation zone
								staff_mid_y := top_center_y + space * 2.0
								vert_d := min(min_dy, abs(world_pos.y - staff_mid_y) * 0.75)
								dist_sq := dx * dx + vert_d * vert_d * 0.35
								if dist_sq < best_dist_sq {
									best_dist_sq = dist_sq
									best = Articulation_Target {
										valid        = true,
										part_idx     = p_idx,
										staff_idx    = s_idx,
										measure_idx  = m_idx,
										voice_idx    = v_idx,
										entry_idx    = e_idx,
										cx           = cx,
										top_center_y = top_center_y,
										min_step     = min_step,
										max_step     = max_step,
										stem_up      = eff_stem_up,
										existing     = entry.articulation,
									}
								}
							}
						}
					}
				}
				staff_y += layout.staff_step_y
			}
		}
	}
	return best
}
