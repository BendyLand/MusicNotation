package score

import "../layer"
import "../theory"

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
		if world_pos.x < sys.music_x0 || world_pos.x > s.page.margin_left + sys.staff_w {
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
		if world_pos.x < sys.music_x0 || world_pos.x > s.page.margin_left + sys.staff_w {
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
			w = max(0.0, (s.page.margin_left + sys.staff_w) - sys.music_x0),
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
	if world_pos.x > s.page.margin_left + sys.staff_w {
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

hit_test_layout_box :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	world_pos: [2]f32,
) -> Layout_Target {
	space := layout.space
	disp_transposed := !s.concert_pitch
	spans: [MAX_VOICE_ENTRIES]Entry_Span
	box_tol := space * 0.72

	best_target := Layout_Target{}
	best_dist_sq := max(f32)

	for sys_idx in 0 ..< layout.system_count {
		sys := layout.systems[sys_idx]
		if world_pos.y < sys.y - space * 8.0 ||
		   world_pos.y > sys.y + layout.system_h + space * 10.5 {
			continue
		}
		sys_right_x := s.page.margin_left + sys.staff_w
		staff_y := sys.y
		p_lo, p_hi := visible_part_range(s)
		for p_idx in p_lo ..< p_hi {
			part := &s.parts[p_idx]
			for &staff, s_idx in part.staves {
				// Dynamic handle boxes on this staff
				for dm, d_idx in staff.dynamics {
					dg := compute_dynamic_system_geometry(
						s,
						layout,
						atlas,
						p_idx,
						s_idx,
						sys_idx,
						staff_y,
						dm,
						staff.dynamics[:],
					)
					if !dg.visible {
						continue
					}
					if !theory.dynamic_is_spanner(dm.kind) {
						dx := abs(world_pos.x - dg.x0)
						dy := abs(world_pos.y - dg.handle_y)
						if dx <= box_tol && dy <= box_tol {
							dist_sq := dx * dx + dy * dy
							if dist_sq < best_dist_sq {
								best_dist_sq = dist_sq
								best_target = Layout_Target {
									kind        = .Dynamic_Point,
									sys_idx     = sys_idx,
									part_idx    = p_idx,
									staff_idx   = s_idx,
									measure_idx = dm.start_measure,
									dynamic_idx = d_idx,
									x           = dg.x0,
									y           = dg.handle_y,
									min_x       = s.page.margin_left,
									max_x       = sys_right_x,
									min_y       = dg.min_y + space * 1.18,
									max_y       = dg.max_y + space * 1.18,
								}
							}
						}
					}
					else {
						if dg.starts_on_sys {
							dx := abs(world_pos.x - dg.x0)
							dy := abs(world_pos.y - dg.handle_y)
							if dx <= box_tol && dy <= box_tol {
								dist_sq := dx * dx + dy * dy
								if dist_sq < best_dist_sq {
									best_dist_sq = dist_sq
									hi_x := dg.ends_on_sys ? max(s.page.margin_left, dg.x1 - space * 1.4) : (sys_right_x - space * 1.4)
									best_target = Layout_Target {
										kind        = .Dynamic_Start,
										sys_idx     = sys_idx,
										part_idx    = p_idx,
										staff_idx   = s_idx,
										measure_idx = dm.start_measure,
										dynamic_idx = d_idx,
										x           = dg.x0,
										y           = dg.handle_y,
										min_x       = s.page.margin_left,
										max_x       = max(s.page.margin_left, hi_x),
										min_y       = dg.min_y,
										max_y       = dg.max_y,
									}
								}
							}
						}
						if dg.ends_on_sys {
							dx := abs(world_pos.x - dg.x1)
							dy := abs(world_pos.y - dg.handle_y)
							if dx <= box_tol && dy <= box_tol {
								dist_sq := dx * dx + dy * dy
								if dist_sq < best_dist_sq {
									best_dist_sq = dist_sq
									lo_x := dg.starts_on_sys ? min(sys_right_x, dg.x0 + space * 1.4) : (sys.music_x0 + space * 1.4)
									best_target = Layout_Target {
										kind        = .Dynamic_End,
										sys_idx     = sys_idx,
										part_idx    = p_idx,
										staff_idx   = s_idx,
										measure_idx = dm.end_measure,
										dynamic_idx = d_idx,
										x           = dg.x1,
										y           = dg.handle_y,
										min_x       = lo_x,
										max_x       = max(lo_x, sys_right_x + space * 0.5),
										min_y       = dg.min_y,
										max_y       = dg.max_y,
									}
								}
							}
						}
					}
				}
				if world_pos.y >= staff_y - space * 8.0 && world_pos.y <= staff_y + space * 1.0 {
					for m_idx in sys.start_measure ..< min(sys.end_measure, len(staff.measures)) {
						bx, bw := measure_x_and_w(layout, m_idx)
						if world_pos.x < bx - space * 1.5 || world_pos.x > bx + bw + space * 1.5 {
							continue
						}
						sm := &staff.measures[m_idx]
						mf := compute_staff_measure_frame(s, layout, atlas, p_idx, s_idx, sys_idx, m_idx)
						beam_stems: [MAX_VOICE_ENTRIES]Entry_Beam_Stem
						beam_segs: [MAX_BEAM_SEGMENTS]Beam_Segment
						top_center_y := staff_y + layout.line_thick * 0.5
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
								hy := entry_handle_y(
									entry,
									staff.clef,
									staff_y,
									layout.line_thick,
									space,
									mf.d_to_written,
									mf.c_to_written,
									beam_stems[e_idx],
								)
								dx := abs(world_pos.x - cx)
								dy := abs(world_pos.y - hy)
								if dx <= box_tol && dy <= box_tol {
									dist_sq := dx * dx + dy * dy
									if dist_sq < best_dist_sq {
										lo_x, hi_x := entry_drag_bounds(
											spans[:n],
											e_idx,
											mf.notes_x0,
											mf.usable_w,
											space,
										)
										best_dist_sq = dist_sq
										best_target = Layout_Target {
											kind        = .Note_Handle,
											sys_idx     = sys_idx,
											part_idx    = p_idx,
											staff_idx   = s_idx,
											measure_idx = m_idx,
											voice_idx   = v_idx,
											entry_idx   = e_idx,
											x           = cx,
											y           = hy,
											min_x       = lo_x,
											max_x       = hi_x,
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

		bhy := barline_handle_y(sys.y, space)
		if abs(world_pos.y - bhy) <= box_tol {
			sys_right_x := s.page.margin_left + sys.staff_w
			if sys_idx == 0 {
				open_style, has_open := system_opening_barline(s, 0)
				_, _, open_cx := barline_geometry(
					has_open ? open_style : .Single_Thin,
					sys.music_x0 + space * 0.25,
					sys_right_x,
					space,
					false,
					true,
				)
				dx := abs(world_pos.x - open_cx)
				dy := abs(world_pos.y - bhy)
				if dx <= box_tol && dy <= box_tol {
					dist_sq := dx * dx + dy * dy
					if dist_sq < best_dist_sq {
						best_dist_sq = dist_sq
						best_target = Layout_Target {
							kind        = .Barline,
							sys_idx     = 0,
							measure_idx = -1,
							x           = open_cx,
							y           = bhy,
							min_x       = open_cx,
							max_x       = open_cx,
						}
					}
				}
			}
			for m_idx in sys.start_measure ..< sys.end_measure {
				bx, bw := measure_x_and_w(layout, m_idx)
				is_sys_end := m_idx == sys.end_measure - 1
				_, _, line_cx := barline_geometry(
					effective_right_barline(s, m_idx, is_sys_end),
					bx + bw,
					sys_right_x,
					space,
					is_sys_end,
				)
				dx := abs(world_pos.x - line_cx)
				dy := abs(world_pos.y - bhy)
				if dx <= box_tol && dy <= box_tol {
					dist_sq := dx * dx + dy * dy
					if dist_sq < best_dist_sq {
						lo_x, hi_x := barline_drag_bounds(s, layout, atlas, sys_idx, m_idx)
						best_dist_sq = dist_sq
						best_target = Layout_Target {
							kind        = .Barline,
							sys_idx     = sys_idx,
							measure_idx = m_idx,
							x           = bx + bw,
							y           = bhy,
							min_x       = lo_x,
							max_x       = hi_x,
						}
					}
				}
			}
		}
	}

	return best_target
}

resolve_layout_target :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	world_pos: [2]f32,
) -> Layout_Target {
	if box_hit := hit_test_layout_box(s, layout, atlas, world_pos); box_hit.kind != .None {
		return box_hit
	}

	space := layout.space
	em_size := space * 4.0
	spans: [MAX_VOICE_ENTRIES]Entry_Span

	best_note := Layout_Target{}
	best_note_dist_sq := max(f32)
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
						if world_pos.x < bx - space * 1.5 || world_pos.x > bx + bw + space * 1.5 {
							continue
						}
						sm := &staff.measures[m_idx]
						mf := compute_staff_measure_frame(s, layout, atlas, p_idx, s_idx, sys_idx, m_idx)
						beam_stems: [MAX_VOICE_ENTRIES]Entry_Beam_Stem
						beam_segs: [MAX_BEAM_SEGMENTS]Beam_Segment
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
								kind, _ := theory.classify_duration(entry.duration)
								head_w := layer.glyph_advance(
									atlas,
									theory.notehead_glyph(kind),
									em_size,
								)
								hit_rx := max(space * 0.85, head_w * 0.65)
								hit_ry := space * 0.85
								dx := abs(world_pos.x - cx)
								if dx > hit_rx {
									continue
								}
								hy := entry_handle_y(
									entry,
									staff.clef,
									staff_y,
									layout.line_thick,
									space,
									mf.d_to_written,
									mf.c_to_written,
									beam_stems[e_idx],
								)
								min_dy := max(f32)
								for note in entry.notes {
									wp := theory.transpose_pitch(
										note.pitch,
										mf.d_to_written,
										mf.c_to_written,
									)
									st := theory.pitch_to_staff_step(wp, staff.clef)
									ncy := top_center_y + f32(st) * (space * 0.5)
									min_dy = min(min_dy, abs(world_pos.y - ncy))
								}
								if min_dy <= hit_ry {
									dist_sq := dx * dx + min_dy * min_dy
									if dist_sq < best_note_dist_sq {
										lo_x, hi_x := entry_drag_bounds(
											spans[:n],
											e_idx,
											mf.notes_x0,
											mf.usable_w,
											space,
										)
										best_note_dist_sq = dist_sq
										best_note = Layout_Target {
											kind        = .Note_Handle,
											sys_idx     = sys_idx,
											part_idx    = p_idx,
											staff_idx   = s_idx,
											measure_idx = m_idx,
											voice_idx   = v_idx,
											entry_idx   = e_idx,
											x           = cx,
											y           = hy,
											min_x       = lo_x,
											max_x       = hi_x,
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
	if best_note.kind != .None {
		return best_note
	}

	// Hit-test dynamic glyph bodies and hairpin/spanner bodies directly for easy 2D dragging
	best_dyn := Layout_Target{}
	best_dyn_dist_sq := max(f32)
	for sys_idx in 0 ..< layout.system_count {
		sys := layout.systems[sys_idx]
		if world_pos.y < sys.y - space * 7.5 ||
		   world_pos.y > sys.y + layout.system_h + space * 10.5 {
			continue
		}
		sys_right_x := s.page.margin_left + sys.staff_w
		staff_y := sys.y
		p_lo, p_hi := visible_part_range(s)
		for p_idx in p_lo ..< p_hi {
			part := &s.parts[p_idx]
			for &staff, s_idx in part.staves {
				for dm, d_idx in staff.dynamics {
					dg := compute_dynamic_system_geometry(
						s,
						layout,
						atlas,
						p_idx,
						s_idx,
						sys_idx,
						staff_y,
						dm,
						staff.dynamics[:],
					)
					if !dg.visible {
						continue
					}
					if !theory.dynamic_is_spanner(dm.kind) {
						dx := abs(world_pos.x - dg.x0)
						dy := abs(world_pos.y - dg.cy)
						if dx <= max(space * 0.9, dg.half_w + space * 0.35) && dy <= space * 1.05 {
							dist_sq := dx * dx + dy * dy
							if dist_sq < best_dyn_dist_sq {
								best_dyn_dist_sq = dist_sq
								best_dyn = Layout_Target {
									kind        = .Dynamic_Point,
									sys_idx     = sys_idx,
									part_idx    = p_idx,
									staff_idx   = s_idx,
									measure_idx = dm.start_measure,
									dynamic_idx = d_idx,
									x           = world_pos.x,
									y           = world_pos.y,
									min_x       = s.page.margin_left + (world_pos.x - dg.x0),
									max_x       = sys_right_x + (world_pos.x - dg.x0),
									min_y       = dg.min_y + (world_pos.y - dg.cy),
									max_y       = dg.max_y + (world_pos.y - dg.cy),
								}
							}
						}
					}
					else {
						dy := abs(world_pos.y - dg.cy)
						if world_pos.x >= dg.x0 + space * 0.4 &&
						   world_pos.x <= dg.x1 - space * 0.4 &&
						   dy <= space * 0.95 {
							dist_sq := dy * dy
							if dist_sq < best_dyn_dist_sq {
								best_dyn_dist_sq = dist_sq
								left_room := dg.x0 - s.page.margin_left
								right_room := (sys_right_x + space * 0.5) - dg.x1
								best_dyn = Layout_Target {
									kind        = .Dynamic_Body,
									sys_idx     = sys_idx,
									part_idx    = p_idx,
									staff_idx   = s_idx,
									measure_idx = dm.start_measure,
									dynamic_idx = d_idx,
									x           = world_pos.x,
									y           = world_pos.y,
									min_x       = world_pos.x - max(0.0, left_room),
									max_x       = world_pos.x + max(0.0, right_room),
									min_y       = dg.min_y + (world_pos.y - dg.cy),
									max_y       = dg.max_y + (world_pos.y - dg.cy),
								}
							}
						}
					}
				}
				staff_y += layout.staff_step_y
			}
		}
	}
	if best_dyn.kind != .None {
		return best_dyn
	}

	bar_tol := space * 1.15
	for sys_idx in 0 ..< layout.system_count {
		sys := layout.systems[sys_idx]
		bhy := barline_handle_y(sys.y, space)
		if world_pos.y < bhy - space * 0.6 ||
		   world_pos.y > sys.y + layout.system_h + space * 1.0 {
			continue
		}
		sys_right_x := s.page.margin_left + sys.staff_w
		best_m := -1
		best_dx := max(f32)
		best_bx: f32 = 0.0
		for m_idx in sys.start_measure ..< sys.end_measure {
			bx, bw := measure_x_and_w(layout, m_idx)
			right_x := bx + bw
			is_sys_end := m_idx == sys.end_measure - 1
			_, _, line_cx := barline_geometry(
				effective_right_barline(s, m_idx, is_sys_end),
				right_x,
				sys_right_x,
				space,
				is_sys_end,
			)
			dx := abs(world_pos.x - line_cx)
			if dx <= bar_tol && dx < best_dx {
				best_dx = dx
				best_m = m_idx
				best_bx = right_x
			}
		}
		if best_m >= 0 {
			lo_x, hi_x := barline_drag_bounds(s, layout, atlas, sys_idx, best_m)
			return Layout_Target {
				kind        = .Barline,
				sys_idx     = sys_idx,
				measure_idx = best_m,
				x           = best_bx,
				y           = bhy,
				min_x       = lo_x,
				max_x       = hi_x,
			}
		}
	}

	return {}
}

layout_target_metrics :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	target: Layout_Target,
) -> (
	m: Layout_Target_Metrics,
	ok: bool,
) {
	space := layout.space
	switch target.kind {
	case .None:
		return {}, false
	case .Barline:
		if target.sys_idx < 0 || target.sys_idx >= layout.system_count {
			return {}, false
		}
		sys := layout.systems[target.sys_idx]
		bhy := barline_handle_y(sys.y, space)
		if target.measure_idx == -1 {
			if target.sys_idx != 0 {
				return {}, false
			}
			open_style, has_open := system_opening_barline(s, 0)
			_, _, open_cx := barline_geometry(
				has_open ? open_style : .Single_Thin,
				sys.music_x0 + space * 0.25,
				s.page.margin_left + sys.staff_w,
				space,
				false,
				true,
			)
			return Layout_Target_Metrics {
				cur_val     = 0.0,
				default_val = 0.0,
				min_val     = 0.0,
				max_val     = 0.0,
				world_pos   = {open_cx, bhy},
			}, true
		}
		if target.measure_idx < sys.start_measure || target.measure_idx >= sys.end_measure {
			return {}, false
		}
		bar_x, bar_w := measure_x_and_w(layout, target.measure_idx)
		lo_x, hi_x := barline_drag_bounds(s, layout, atlas, target.sys_idx, target.measure_idx)
		bars_in_sys := f32(max(1, sys.end_measure - sys.start_measure))
		def_w := max(space * 4.0, (layout.staff_w - sys.header_w) / bars_in_sys)
		return Layout_Target_Metrics {
			cur_val     = bar_w,
			default_val = def_w,
			min_val     = max(0.0, lo_x - bar_x),
			max_val     = max(0.0, hi_x - bar_x),
			world_pos   = {bar_x + bar_w, bhy},
		}, true
	case .Note_Handle:
		_, entry_ok := lookup_entry(
			s,
			target.part_idx,
			target.staff_idx,
			target.measure_idx,
			target.voice_idx,
			target.entry_idx,
		)
		if !entry_ok {
			return {}, false
		}
		sys_idx, sys_ok := find_system_index_for_measure(layout, target.measure_idx)
		if !sys_ok {
			return {}, false
		}
		flat_s, flat_ok := staff_flat_index(s, target.part_idx, target.staff_idx)
		if !flat_ok {
			return {}, false
		}
		sys := layout.systems[sys_idx]
		staff_y := sys.y + f32(flat_s) * layout.staff_step_y
		staff := &s.parts[target.part_idx].staves[target.staff_idx]
		sm := &staff.measures[target.measure_idx]
		voice := &sm.voices[target.voice_idx]

		mf := compute_staff_measure_frame(
			s,
			layout,
			atlas,
			target.part_idx,
			target.staff_idx,
			sys_idx,
			target.measure_idx,
		)
		spans: [MAX_VOICE_ENTRIES]Entry_Span
		span_n := compute_voice_entry_spans(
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
		if target.entry_idx >= span_n {
			return {}, false
		}
		beam_stems: [MAX_VOICE_ENTRIES]Entry_Beam_Stem
		beam_segs: [MAX_BEAM_SEGMENTS]Beam_Segment
		compute_voice_beams(
			voice.entries[:span_n],
			spans[:span_n],
			sm.meta.time_sig,
			staff.clef,
			staff_y + layout.line_thick * 0.5,
			space,
			mf.d_to_written,
			mf.c_to_written,
			atlas,
			beam_stems[:span_n],
			beam_segs[:],
		)
		lo_x, hi_x := entry_drag_bounds(spans[:span_n], target.entry_idx, mf.notes_x0, mf.usable_w, space)
		used := theory.voice_duration_sum(voice.entries[:span_n])
		effective_cap := theory.rational_cmp(used, mf.cap) > 0 ? used : mf.cap
		cur_off := theory.Rational{0, 1}
		for i in 0 ..< target.entry_idx {
			cur_off = theory.rational_add(cur_off, voice.entries[i].duration)
		}
		def_x := beat_to_x(mf.notes_x0, mf.usable_w, space, cur_off, effective_cap)
		cx := spans[target.entry_idx].cx
		hy := entry_handle_y(
			&voice.entries[target.entry_idx],
			staff.clef,
			staff_y,
			layout.line_thick,
			space,
			mf.d_to_written,
			mf.c_to_written,
			beam_stems[target.entry_idx],
		)
		return Layout_Target_Metrics {
			cur_val     = cx - mf.bar_x,
			default_val = def_x - mf.bar_x,
			min_val     = lo_x - mf.bar_x,
			max_val     = hi_x - mf.bar_x,
			world_pos   = {cx, hy},
		}, true
	case .Dynamic_Point, .Dynamic_Start, .Dynamic_End, .Dynamic_Body:
		dm_ptr, dm_ok := lookup_dynamic(s, target.part_idx, target.staff_idx, target.dynamic_idx)
		if !dm_ok || target.sys_idx < 0 || target.sys_idx >= layout.system_count {
			return {}, false
		}
		flat_s, flat_ok := staff_flat_index(s, target.part_idx, target.staff_idx)
		if !flat_ok {
			return {}, false
		}
		sys := layout.systems[target.sys_idx]
		staff_y := sys.y + f32(flat_s) * layout.staff_step_y
		staff := &s.parts[target.part_idx].staves[target.staff_idx]
		dg := compute_dynamic_system_geometry(
			s,
			layout,
			atlas,
			target.part_idx,
			target.staff_idx,
			target.sys_idx,
			staff_y,
			dm_ptr^,
			staff.dynamics[:],
		)
		if !dg.visible {
			return {}, false
		}
		sys_right_x := s.page.margin_left + sys.staff_w
		is_end := target.kind == .Dynamic_End
		cur_dx_pt := (is_end ? dm_ptr.end_dx : dm_ptr.start_dx) * space
		cur_dy_pt := dm_ptr.dy * space
		base_x := is_end ? dg.base_x1 : dg.base_x0
		min_dx := s.page.margin_left - base_x
		max_dx := (sys_right_x + space * 0.5) - base_x
		if target.kind == .Dynamic_Start && dg.ends_on_sys {
			max_dx = max(min_dx, (dg.x1 - space * 1.4) - base_x)
		}
		else if target.kind == .Dynamic_End && dg.starts_on_sys {
			min_dx = min(max_dx, (dg.x0 + space * 1.4) - base_x)
		}
		anchor_x := is_end ? dg.x1 : dg.x0
		return Layout_Target_Metrics {
			cur_val       = cur_dx_pt,
			default_val   = 0.0,
			min_val       = min_dx,
			max_val       = max_dx,
			has_y         = true,
			cur_val_y     = cur_dy_pt,
			default_val_y = 0.0,
			min_val_y     = dg.min_y - dg.base_cy,
			max_val_y     = dg.max_y - dg.base_cy,
			world_pos     = {anchor_x, dg.handle_y},
		}, true
	}
	return {}, false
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
