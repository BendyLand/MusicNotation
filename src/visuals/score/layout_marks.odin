package score

import "../layer"
import "../theory"

staff_dynamic_y :: proc(
	staff: ^Staff,
	m_lo, m_hi: int,
	staff_y, staff_h, line_thick, space: f32,
	tr_diatonic, tr_chromatic: i8,
	display_transposed: bool,
) -> f32 {
	base_y := staff_y + staff_h + space * 2.05
	max_y := staff_y + staff_h + space * 3.75
	top_center_y := staff_y + line_thick * 0.5
	tr := theory.Transposition{diatonic = tr_diatonic, chromatic = tr_chromatic}
	lo := clamp(m_lo, 0, len(staff.measures))
	hi := clamp(m_hi + 1, lo, len(staff.measures))

	low_obstruction := staff_y + staff_h
	for m_idx in lo ..< hi {
		sm := &staff.measures[m_idx]
		d_to_w, c_to_w, _ := theory.effective_transposition(tr, sm.meta.key_sig, display_transposed)
		for &voice in sm.voices {
			for &entry in voice.entries {
				if len(entry.notes) == 0 {
					continue
				}
				min_step := max(int)
				max_step := min(int)
				for note in entry.notes {
					wp := theory.transpose_pitch(note.pitch, d_to_w, c_to_w)
					st := theory.pitch_to_staff_step(wp, staff.clef)
					min_step = min(min_step, st)
					max_step = max(max_step, st)
				}
				low_note_y := top_center_y + f32(max_step) * (space * 0.5) + space * 0.55
				low_obstruction = max(low_obstruction, low_note_y)
				kind, _ := theory.classify_duration(entry.duration)
				stem_up := (max_step - 4) > (4 - min_step)
				if kind != .Whole {
					s_up, _, _, stem_bot, _ := layer.stem_geometry(
						min_step,
						max_step,
						0.0,
						space,
						top_center_y,
						space,
					)
					stem_up = s_up
					if !stem_up {
						low_obstruction = max(low_obstruction, stem_bot)
					}
				}
				if entry.articulation != .None && stem_up {
					if _, _, _, _, art_bot, ok := layer.articulation_placement(
						nil,
						entry.articulation,
						min_step,
						max_step,
						stem_up,
						0.0,
						top_center_y,
						space,
						space * 4.0,
					); ok {
						low_obstruction = max(low_obstruction, art_bot)
					}
				}
			}
		}
	}
	return clamp(max(base_y, low_obstruction + space * 1.15), base_y, max_y)
}

staff_beat_to_world_x :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	part_idx, staff_idx, sys_idx, m_idx: int,
	beat: theory.Rational,
	is_end_anchor: bool = false,
) -> f32 {
	if sys_idx < 0 ||
	   sys_idx >= layout.system_count ||
	   part_idx < 0 ||
	   part_idx >= len(s.parts) ||
	   staff_idx < 0 ||
	   staff_idx >= len(s.parts[part_idx].staves) {
		return 0.0
	}
	staff := &s.parts[part_idx].staves[staff_idx]
	mf := compute_staff_measure_frame(s, layout, atlas, part_idx, staff_idx, sys_idx, m_idx)
	if m_idx < 0 || m_idx >= len(staff.measures) {
		return mf.notes_x0 + layout.space * 1.5
	}
	sm := &staff.measures[m_idx]
	if is_end_anchor && theory.rational_cmp(beat, mf.cap) >= 0 {
		return max(
			mf.notes_x0 + layout.space,
			(mf.bar_x + mf.bar_w - mf.right_inset) - layout.space * 0.45,
		)
	}

	if len(sm.voices) > 0 && len(sm.voices[0].entries) > 0 {
		entries := sm.voices[0].entries[:]
		spans: [MAX_VOICE_ENTRIES]Entry_Span
		span_n := compute_voice_entry_spans(
			entries,
			mf.notes_x0,
			mf.usable_w,
			layout.space,
			mf.cap,
			staff.clef,
			mf.written_key,
			mf.d_to_written,
			mf.c_to_written,
			atlas,
			spans[:],
		)
		cur_off := theory.Rational{0, 1}
		for e_idx in 0 ..< span_n {
			if theory.rational_cmp(cur_off, beat) == 0 {
				return spans[e_idx].cx
			}
			cur_off = theory.rational_add(cur_off, entries[e_idx].duration)
		}
		used := theory.voice_duration_sum(entries)
		eff_cap := theory.rational_cmp(used, mf.cap) > 0 ? used : mf.cap
		return beat_to_x(mf.notes_x0, mf.usable_w, layout.space, beat, eff_cap)
	}

	return beat_to_x(mf.notes_x0, mf.usable_w, layout.space, beat, mf.cap)
}

point_dynamic_half_width :: proc(
	atlas: ^layer.Glyph_Atlas,
	kind: theory.Dynamic_Kind,
	dyn_em, space: f32,
) -> f32 {
	if cp, ok := theory.dynamic_glyph(kind); ok {
		return max(space * 0.5, layer.glyph_advance(atlas, cp, dyn_em) * 0.5)
	}
	return 0.0
}

compute_dynamic_system_geometry :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	music_atlas: ^layer.Glyph_Atlas,
	part_idx, staff_idx, sys_idx: int,
	staff_y: f32,
	dm: theory.Dynamic_Mark,
	all_marks: []theory.Dynamic_Mark,
) -> Dynamic_Sys_Geometry {
	if dm.kind == .None ||
	   sys_idx < 0 ||
	   sys_idx >= layout.system_count ||
	   part_idx < 0 ||
	   part_idx >= len(s.parts) ||
	   staff_idx < 0 ||
	   staff_idx >= len(s.parts[part_idx].staves) {
		return {}
	}
	sys := layout.systems[sys_idx]
	if dm.end_measure < sys.start_measure || dm.start_measure >= sys.end_measure {
		return {}
	}

	space := layout.space
	dyn_em := space * 3.55
	part := &s.parts[part_idx]
	staff := &part.staves[staff_idx]
	disp_transposed := !s.concert_pitch

	seg_m0 := max(dm.start_measure, sys.start_measure)
	seg_m1 := min(dm.end_measure, sys.end_measure - 1)
	base_cy := staff_dynamic_y(
		staff,
		seg_m0,
		seg_m1,
		staff_y,
		layout.staff_h,
		layout.line_thick,
		space,
		part.transpose.diatonic,
		part.transpose.chromatic,
		disp_transposed,
	)
	min_y := staff_y - space * 6.5
	max_y := staff_y + layout.staff_h + space * 8.5
	cy := clamp(base_cy + dm.dy * space, min_y, max_y)

	if !theory.dynamic_is_spanner(dm.kind) {
		base_cx := staff_beat_to_world_x(
			s,
			layout,
			music_atlas,
			part_idx,
			staff_idx,
			sys_idx,
			dm.start_measure,
			dm.start_beat,
			false,
		)
		hw := point_dynamic_half_width(music_atlas, dm.kind, dyn_em, space)
		cx := base_cx + dm.start_dx * space
		return Dynamic_Sys_Geometry {
			visible       = true,
			starts_on_sys = true,
			ends_on_sys   = true,
			base_x0       = base_cx,
			base_x1       = base_cx,
			base_cy       = base_cy,
			x0            = cx,
			x1            = cx,
			cy            = cy,
			half_w        = hw,
			handle_y      = cy + space * 1.18,
			min_y         = min_y,
			max_y         = max_y,
		}
	}

	starts_on_sys := dm.start_measure >= sys.start_measure
	ends_on_sys := dm.end_measure < sys.end_measure
	sys_right_x := sys.x + sys.staff_w

	base_x0: f32
	if starts_on_sys {
		base_x0 = staff_beat_to_world_x(
			s,
			layout,
			music_atlas,
			part_idx,
			staff_idx,
			sys_idx,
			dm.start_measure,
			dm.start_beat,
			false,
		)
		for other in all_marks {
			if !theory.dynamic_is_spanner(other.kind) &&
			   other.start_measure == dm.start_measure &&
			   theory.rational_cmp(other.start_beat, dm.start_beat) == 0 &&
			   abs(other.dy - dm.dy) <= 1.25 {
				other_cx := base_x0 + other.start_dx * space
				base_x0 = max(
					base_x0,
					other_cx + point_dynamic_half_width(music_atlas, other.kind, dyn_em, space) + space * 0.55,
				)
				break
			}
		}
	}
	else {
		base_x0 = sys.music_x0 + space * 0.45
	}

	base_x1: f32
	if ends_on_sys {
		base_x1 = staff_beat_to_world_x(
			s,
			layout,
			music_atlas,
			part_idx,
			staff_idx,
			sys_idx,
			dm.end_measure,
			dm.end_beat,
			true,
		)
		end_cap :=
			dm.end_measure < len(staff.measures) ? theory.measure_capacity(staff.measures[dm.end_measure].meta) : theory.Rational{4, 4}
		at_bar_end := theory.rational_cmp(dm.end_beat, end_cap) >= 0
		for other in all_marks {
			if theory.dynamic_is_spanner(other.kind) || abs(other.dy - dm.dy) > 1.25 {
				continue
			}
			same_end :=
				other.start_measure == dm.end_measure &&
				theory.rational_cmp(other.start_beat, dm.end_beat) == 0
			next_bar_downbeat :=
				at_bar_end &&
				dm.end_measure + 1 < sys.end_measure &&
				other.start_measure == dm.end_measure + 1 &&
				other.start_beat.num == 0
			if same_end {
				other_base := staff_beat_to_world_x(
					s,
					layout,
					music_atlas,
					part_idx,
					staff_idx,
					sys_idx,
					other.start_measure,
					other.start_beat,
					false,
				)
				other_cx := other_base + other.start_dx * space
				base_x1 = min(
					base_x1,
					other_cx - point_dynamic_half_width(music_atlas, other.kind, dyn_em, space) - space * 0.55,
				)
				break
			}
			if next_bar_downbeat {
				next_base := staff_beat_to_world_x(
					s,
					layout,
					music_atlas,
					part_idx,
					staff_idx,
					sys_idx,
					other.start_measure,
					other.start_beat,
					false,
				)
				next_cx := next_base + other.start_dx * space
				base_x1 = min(
					base_x1,
					next_cx - point_dynamic_half_width(music_atlas, other.kind, dyn_em, space) - space * 0.65,
				)
				break
			}
		}
	}
	else {
		base_x1 = sys_right_x - space * 0.55
	}

	if base_x1 <= base_x0 + space * 0.8 {
		base_x1 = base_x0 + space * 1.4
	}

	x0 := starts_on_sys ? (base_x0 + dm.start_dx * space) : base_x0
	x1 := ends_on_sys ? (base_x1 + dm.end_dx * space) : base_x1
	if x1 < x0 + space * 1.1 {
		x1 = x0 + space * 1.1
	}

	return Dynamic_Sys_Geometry {
		visible       = true,
		starts_on_sys = starts_on_sys,
		ends_on_sys   = ends_on_sys,
		base_x0       = base_x0,
		base_x1       = base_x1,
		base_cy       = base_cy,
		x0            = x0,
		x1            = x1,
		cy            = cy,
		half_w        = (x1 - x0) * 0.5,
		handle_y      = cy,
		min_y         = min_y,
		max_y         = max_y,
	}
}

compute_phrase_system_geometry :: proc(
	s: ^Score,
	layout: ^Score_Layout,
	music_atlas: ^layer.Glyph_Atlas,
	part_idx, staff_idx, sys_idx: int,
	staff_y: f32,
	pm: theory.Phrase_Mark,
) -> Phrase_Sys_Geometry {
	if pm.kind == .None ||
	   sys_idx < 0 ||
	   sys_idx >= layout.system_count ||
	   part_idx < 0 ||
	   part_idx >= len(s.parts) ||
	   staff_idx < 0 ||
	   staff_idx >= len(s.parts[part_idx].staves) {
		return {}
	}
	sys := layout.systems[sys_idx]
	if pm.end_measure < sys.start_measure || pm.start_measure >= sys.end_measure {
		return {}
	}

	space := layout.space
	em_size := space * 4.0
	staff := &s.parts[part_idx].staves[staff_idx]
	top_center_y := staff_y + layout.line_thick * 0.5
	half_space := space * 0.5
	starts_on_sys := pm.start_measure >= sys.start_measure
	ends_on_sys := pm.end_measure < sys.end_measure
	sys_right_x := sys.x + sys.staff_w

	anchors: [MAX_PHRASE_ANCHORS]Phrase_Note_Anchor
	anchor_cnt := 0
	stem_up_votes := 0
	stem_down_votes := 0
	highest_y := staff_y + layout.staff_h * 0.5
	lowest_y := staff_y + layout.staff_h * 0.5
	spans: [MAX_VOICE_ENTRIES]Entry_Span
	beam_stems: [MAX_VOICE_ENTRIES]Entry_Beam_Stem
	beam_segs: [MAX_BEAM_SEGMENTS]Beam_Segment

	m0 := max(sys.start_measure, pm.start_measure)
	m1 := min(sys.end_measure - 1, pm.end_measure, len(staff.measures) - 1)
	for m_idx in m0 ..= m1 {
		sm := &staff.measures[m_idx]
		if len(sm.voices) == 0 || len(sm.voices[0].entries) == 0 {
			continue
		}
		mf := compute_staff_measure_frame(s, layout, music_atlas, part_idx, staff_idx, sys_idx, m_idx)
		entries := sm.voices[0].entries[:]
		span_n := compute_voice_entry_spans(
			entries,
			mf.notes_x0,
			mf.usable_w,
			space,
			mf.cap,
			staff.clef,
			mf.written_key,
			mf.d_to_written,
			mf.c_to_written,
			music_atlas,
			spans[:],
		)
		compute_voice_beams(
			entries[:span_n],
			spans[:span_n],
			sm.meta.time_sig,
			staff.clef,
			top_center_y,
			space,
			mf.d_to_written,
			mf.c_to_written,
			music_atlas,
			beam_stems[:span_n],
			beam_segs[:],
		)
		cur_off := theory.Rational{0, 1}
		for e_idx in 0 ..< span_n {
			entry := &entries[e_idx]
			if len(entry.notes) > 0 &&
			   compare_dynamic_pos(m_idx, cur_off, pm.start_measure, pm.start_beat) >= 0 &&
			   compare_dynamic_pos(m_idx, cur_off, pm.end_measure, pm.end_beat) <= 0 {
				min_step := max(int)
				max_step := min(int)
				for note in entry.notes {
					wp := theory.transpose_pitch(note.pitch, mf.d_to_written, mf.c_to_written)
					st := theory.pitch_to_staff_step(wp, staff.clef)
					min_step = min(min_step, st)
					max_step = max(max_step, st)
				}
				kind, _ := theory.classify_duration(entry.duration)
				head_w := max(
					space * 1.1,
					layer.glyph_advance(music_atlas, theory.notehead_glyph(kind), em_size),
				)
				eff_stem_up := (max_step - 4) > (4 - min_step)
				if kind != .Whole {
					if beam_stems[e_idx].beamed {
						eff_stem_up = beam_stems[e_idx].stem_up
					}
					else {
						eff_stem_up, _, _, _, _ = layer.stem_geometry(
							min_step,
							max_step,
							0.0,
							head_w,
							top_center_y,
							space,
						)
					}
				}
				if eff_stem_up {
					stem_up_votes += 1
				}
				else {
					stem_down_votes += 1
				}
				ny_top := top_center_y + f32(min_step) * half_space
				ny_bot := top_center_y + f32(max_step) * half_space
				if anchor_cnt == 0 {
					highest_y = ny_top
					lowest_y = ny_bot
				}
				else {
					highest_y = min(highest_y, ny_top)
					lowest_y = max(lowest_y, ny_bot)
				}
				if anchor_cnt < MAX_PHRASE_ANCHORS {
					anchors[anchor_cnt] = Phrase_Note_Anchor {
						cx      = spans[e_idx].cx,
						head_w  = head_w,
						top_y   = ny_top,
						bot_y   = ny_bot,
						mid_y   = (ny_top + ny_bot) * 0.5,
						stem_up = eff_stem_up,
					}
					anchor_cnt += 1
				}
			}
			cur_off = theory.rational_add(cur_off, entry.duration)
		}
	}

	above := true
	switch pm.kind {
	case .None:
		return {}
	case .Slur_Above, .Portamento:
		above = true
	case .Slur_Below:
		above = false
	case .Slur:
		// Standard engraving: curve opposite uniform stems; curve above when stem directions mix
		if stem_up_votes > 0 && stem_down_votes == 0 {
			above = false
		}
		else {
			above = true
		}
	}

	base_x0: f32
	base_y0: f32
	if starts_on_sys {
		if anchor_cnt > 0 {
			a0 := anchors[0]
			base_x0 = a0.cx + space * 0.10
			if pm.kind == .Portamento {
				base_y0 = a0.mid_y
			}
			else if above {
				clear_y := a0.top_y - (a0.stem_up ? space * 1.35 : space * 0.85)
				base_y0 = min(staff_y - space * 0.35, clear_y)
			}
			else {
				clear_y := a0.bot_y + (!a0.stem_up ? space * 1.35 : space * 0.85)
				base_y0 = max(staff_y + layout.staff_h + space * 0.35, clear_y)
			}
		}
		else {
			base_x0 = staff_beat_to_world_x(
				s,
				layout,
				music_atlas,
				part_idx,
				staff_idx,
				sys_idx,
				pm.start_measure,
				pm.start_beat,
				false,
			)
			base_y0 = above ? (staff_y - space * 0.65) : (staff_y + layout.staff_h + space * 0.65)
		}
	}
	else {
		base_x0 = sys.music_x0 + space * 0.45
		base_y0 = above ? min(staff_y - space * 0.55, highest_y - space * 0.85) : max(staff_y + layout.staff_h + space * 0.55, lowest_y + space * 0.85)
	}

	base_x1: f32
	base_y1: f32
	if ends_on_sys {
		if anchor_cnt >= 2 || (!starts_on_sys && anchor_cnt >= 1) {
			a1 := anchors[anchor_cnt - 1]
			base_x1 = a1.cx - space * 0.08
			if pm.kind == .Portamento {
				base_y1 = a1.mid_y
			}
			else if above {
				clear_y := a1.top_y - (a1.stem_up ? space * 1.35 : space * 0.85)
				base_y1 = min(staff_y - space * 0.35, clear_y)
			}
			else {
				clear_y := a1.bot_y + (!a1.stem_up ? space * 1.35 : space * 0.85)
				base_y1 = max(staff_y + layout.staff_h + space * 0.35, clear_y)
			}
		}
		else {
			base_x1 = staff_beat_to_world_x(
				s,
				layout,
				music_atlas,
				part_idx,
				staff_idx,
				sys_idx,
				pm.end_measure,
				pm.end_beat,
				true,
			)
			base_y1 = base_y0
		}
	}
	else {
		base_x1 = sys_right_x - space * 0.55
		base_y1 = above ? min(staff_y - space * 0.55, highest_y - space * 0.85) : max(staff_y + layout.staff_h + space * 0.55, lowest_y + space * 0.85)
	}

	if base_x1 <= base_x0 + space * 0.9 {
		base_x1 = base_x0 + space * 1.6
	}

	min_y := staff_y - space * 7.5
	max_y := staff_y + layout.staff_h + space * 7.5
	dy_pt := pm.dy * space
	x0 := starts_on_sys ? (base_x0 + pm.start_dx * space) : base_x0
	x1 := ends_on_sys ? (base_x1 + pm.end_dx * space) : base_x1
	if x1 < x0 + space * 1.1 {
		x1 = x0 + space * 1.1
	}
	y0 := clamp(base_y0 + dy_pt, min_y, max_y)
	y1 := clamp(base_y1 + dy_pt, min_y, max_y)

	span_x := x1 - x0
	arch_h := clamp(space * 0.85 + span_x * 0.055, space * 0.90, space * 2.75)
	if anchor_cnt > 0 && pm.kind != .Portamento {
		mid_y := (y0 + y1) * 0.5
		if above {
			need := (mid_y - (highest_y + dy_pt - space * 0.75))
			if need > arch_h {
				arch_h = min(space * 3.8, need)
			}
		}
		else {
			need := ((lowest_y + dy_pt + space * 0.75) - mid_y)
			if need > arch_h {
				arch_h = min(space * 3.8, need)
			}
		}
	}

	pg := Phrase_Sys_Geometry {
		visible       = true,
		starts_on_sys = starts_on_sys,
		ends_on_sys   = ends_on_sys,
		above         = above,
		is_portamento = pm.kind == .Portamento,
		base_x0       = base_x0,
		base_x1       = base_x1,
		base_y0       = base_y0,
		base_y1       = base_y1,
		x0            = x0,
		y0            = y0,
		x1            = x1,
		y1            = y1,
		arch_h        = arch_h,
		min_y         = min_y,
		max_y         = max_y,
	}

	if pm.kind == .Portamento {
		if anchor_cnt >= 2 {
			for i in 0 ..< min(anchor_cnt - 1, MAX_PHRASE_PORT_SEGS) {
				a := anchors[i]
				b := anchors[i + 1]
				sx0 := a.cx + a.head_w * 0.5 + space * 0.25 + (i == 0 ? pm.start_dx * space : 0.0)
				sx1 := b.cx - b.head_w * 0.5 - space * 0.25 + (i == anchor_cnt - 2 ? pm.end_dx * space : 0.0)
				if sx1 > sx0 + space * 0.35 {
					pg.port_segs[pg.port_seg_cnt] = Phrase_Port_Seg {
						x0 = sx0,
						y0 = a.mid_y + dy_pt,
						x1 = sx1,
						y1 = b.mid_y + dy_pt,
					}
					pg.port_seg_cnt += 1
				}
			}
		}
		if pg.port_seg_cnt == 0 {
			pg.port_segs[0] = Phrase_Port_Seg {
				x0 = x0 + space * 0.35,
				y0 = y0,
				x1 = max(x0 + space * 0.95, x1 - space * 0.35),
				y1 = y1,
			}
			pg.port_seg_cnt = 1
		}
	}

	return pg
}
