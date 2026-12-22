package score

import "../layer"
import "../theory"
import "core:fmt"
import "core:strings"

@(private)
draw_dynamic_mark_on_system :: proc(
	l: ^layer.Layer,
	s: ^Score,
	layout: ^Score_Layout,
	fonts: ^layer.Fonts,
	part_idx, staff_idx, sys_idx: int,
	staff_y: f32,
	dm: theory.Dynamic_Mark,
	all_marks: []theory.Dynamic_Mark,
	color: [4]f32,
) {
	music_atlas := &fonts.music
	italic_atlas := &fonts.italic
	dg := compute_dynamic_system_geometry(
		s,
		layout,
		music_atlas,
		part_idx,
		staff_idx,
		sys_idx,
		staff_y,
		dm,
		all_marks,
	)
	if !dg.visible {
		return
	}

	space := layout.space
	dyn_em := space * 3.55
	italic_em := space * 1.92
	sys := layout.systems[sys_idx]

	if !theory.dynamic_is_spanner(dm.kind) {
		if cp, ok := theory.dynamic_glyph(dm.kind); ok {
			gw := layer.glyph_advance(music_atlas, cp, dyn_em)
			layer.draw_glyph(l, music_atlas, cp, dg.x0 - gw * 0.5, dg.cy + space * 0.35, dyn_em, color)
		}
		return
	}

	if theory.dynamic_is_hairpin(dm.kind) {
		half_open := space * 0.66
		hair_thick := max(0.75, space * 0.145)
		if dm.kind == .Hairpin_Cresc {
			l_open := dg.starts_on_sys ? f32(0.0) : half_open * 0.36
			r_open := dg.ends_on_sys ? half_open : half_open * 0.72
			layer.draw_hairpin(l, false, dg.x0, dg.x1, dg.cy, l_open, r_open, hair_thick, color)
		}
		else {
			l_open := dg.ends_on_sys ? f32(0.0) : half_open * 0.36
			r_open := dg.starts_on_sys ? half_open : half_open * 0.72
			layer.draw_hairpin(l, true, dg.x0, dg.x1, dg.cy, l_open, r_open, hair_thick, color)
		}
		return
	}

	label := theory.dynamic_written_text(dm.kind)
	if len(label) > 0 {
		dash_start_x := dg.x0
		if dg.starts_on_sys {
			tw := layer.measure_text(italic_atlas, label, italic_em)
			tx := max(sys.x, min(dg.x0, sys.music_x0) == dg.x0 ? dg.x0 : (dg.x0 - space * 0.35))
			layer.draw_text(l, italic_atlas, label, tx, dg.cy + space * 0.35, italic_em, color)
			dash_start_x = tx + tw + space * 0.55
		}
		if dg.x1 > dash_start_x + space * 0.9 {
			layer.draw_dashed_hline(
				l,
				dash_start_x,
				dg.x1,
				dg.cy + space * 0.12,
				max(0.7, space * 0.13),
				space * 0.75,
				space * 0.65,
				color,
			)
		}
	}
}

@(private)
draw_phrase_mark_on_system :: proc(
	l: ^layer.Layer,
	s: ^Score,
	layout: ^Score_Layout,
	fonts: ^layer.Fonts,
	part_idx, staff_idx, sys_idx: int,
	staff_y: f32,
	pm: theory.Phrase_Mark,
	color: [4]f32,
) {
	pg := compute_phrase_system_geometry(
		s,
		layout,
		&fonts.music,
		part_idx,
		staff_idx,
		sys_idx,
		staff_y,
		pm,
	)
	if !pg.visible {
		return
	}
	space := layout.space
	if pg.is_portamento {
		thick := max(0.85, space * 0.16)
		for i in 0 ..< pg.port_seg_cnt {
			seg := pg.port_segs[i]
			layer.draw_line(l, seg.x0, seg.y0, seg.x1, seg.y1, thick, color)
		}
		return
	}
	layer.draw_curved_ribbon(
		l,
		pg.x0,
		pg.y0,
		pg.x1,
		pg.y1,
		pg.above,
		pg.arch_h,
		max(0.32, space * 0.065),
		max(0.95, space * 0.24),
		color,
	)
}

@(private = "file")
draw_voice_measure_ties :: proc(
	l: ^layer.Layer,
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	part_idx, staff_idx, sys_idx, m_idx, v_idx: int,
	mf: Staff_Measure_Frame,
	spans: []Entry_Span,
	beam_stems: []Entry_Beam_Stem,
	top_center_y: f32,
	color: [4]f32,
) {
	staff := &s.parts[part_idx].staves[staff_idx]
	entries := staff.measures[m_idx].voices[v_idx].entries[:]
	span_n := min(len(entries), len(spans), len(beam_stems))
	if span_n <= 0 {
		return
	}
	sys := layout.systems[sys_idx]
	sys_right_x := sys.x + sys.staff_w
	space := layout.space
	em_size := space * 4.0
	half_space := space * 0.5
	tip_thick := max(0.32, space * 0.065)
	mid_thick := max(0.92, space * 0.22)

	has_next_bar_spans := false
	next_mf: Staff_Measure_Frame
	next_spans: [MAX_VOICE_ENTRIES]Entry_Span
	next_span_n := 0

	for e_idx in 0 ..< span_n {
		entry := &entries[e_idx]
		note_cnt := len(entry.notes)
		if note_cnt == 0 {
			continue
		}
		any_tie := false
		for note in entry.notes {
			if note.tie_start || note.tie_end {
				any_tie = true
				break
			}
		}
		if !any_tie {
			continue
		}

		cx := spans[e_idx].cx
		kind, dots := theory.classify_duration(entry.duration)
		head_w := max(space * 1.1, layer.glyph_advance(atlas, theory.notehead_glyph(kind), em_size))
		dot_extra := dots > 0 ? (layer.augmentation_dots_span(dots, space) * 0.45) : 0.0

		min_step := max(int)
		max_step := min(int)
		for note in entry.notes {
			wp := theory.transpose_pitch(note.pitch, mf.d_to_written, mf.c_to_written)
			st := theory.pitch_to_staff_step(wp, staff.clef)
			min_step = min(min_step, st)
			max_step = max(max_step, st)
		}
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

		next_m, next_e, next_entry, has_next := next_voice_entry_coords(staff, v_idx, m_idx, e_idx)
		prev_m, _, prev_entry, has_prev := prev_voice_entry_coords(staff, v_idx, m_idx, e_idx)

		for note, n_idx in entry.notes {
			wp := theory.transpose_pitch(note.pitch, mf.d_to_written, mf.c_to_written)
			st := theory.pitch_to_staff_step(wp, staff.clef)
			cy := top_center_y + f32(st) * half_space
			above := note_cnt == 1 ? (!eff_stem_up) : (n_idx * 2 >= note_cnt)
			tie_y := cy + (above ? (-space * 0.48) : (space * 0.48))

			if note.tie_start {
				matched_next := false
				if has_next && len(next_entry.notes) > 0 {
					for nn in next_entry.notes {
						if nn.pitch == note.pitch && nn.tie_end {
							matched_next = true
							break
						}
					}
				}
				x0 := cx + head_w * 0.38 + dot_extra
				x1 := x0 + space * 2.0
				if matched_next && next_m < sys.end_measure {
					next_cx := x1
					next_hw := head_w
					if next_m == m_idx && next_e < span_n {
						next_cx = spans[next_e].cx
						nk, _ := theory.classify_duration(entries[next_e].duration)
						next_hw = max(
							space * 1.1,
							layer.glyph_advance(atlas, theory.notehead_glyph(nk), em_size),
						)
					}
					else if next_m == m_idx + 1 && next_m < len(staff.measures) {
						if !has_next_bar_spans {
							next_mf = compute_staff_measure_frame(
								s,
								layout,
								atlas,
								part_idx,
								staff_idx,
								sys_idx,
								next_m,
							)
							if v_idx < len(staff.measures[next_m].voices) {
								next_span_n = compute_voice_entry_spans(
									staff.measures[next_m].voices[v_idx].entries[:],
									next_mf.notes_x0,
									next_mf.usable_w,
									space,
									next_mf.cap,
									staff.clef,
									next_mf.written_key,
									next_mf.d_to_written,
									next_mf.c_to_written,
									atlas,
									next_spans[:],
								)
							}
							has_next_bar_spans = true
						}
						if next_e < next_span_n {
							next_cx = next_spans[next_e].cx
							nk, _ := theory.classify_duration(next_entry.duration)
							next_hw = max(
								space * 1.1,
								layer.glyph_advance(atlas, theory.notehead_glyph(nk), em_size),
							)
						}
					}
					x1 = next_cx - next_hw * 0.38
					if x1 <= x0 + space * 0.55 {
						x0 = cx + head_w * 0.18
						x1 = max(x0 + space * 0.65, next_cx - next_hw * 0.18)
					}
				}
				else if matched_next && next_m >= sys.end_measure {
					x1 = max(x0 + space * 1.35, sys_right_x - space * 0.42)
				}
				arch_h := clamp(space * 0.46 + (x1 - x0) * 0.045, space * 0.50, space * 1.65)
				layer.draw_curved_ribbon(
					l,
					x0,
					tie_y,
					x1,
					tie_y,
					above,
					arch_h,
					tip_thick,
					mid_thick,
					color,
				)
			}

			if note.tie_end {
				matched_prev := false
				if has_prev && len(prev_entry.notes) > 0 {
					for pn in prev_entry.notes {
						if pn.pitch == note.pitch && pn.tie_start {
							matched_prev = true
							break
						}
					}
				}
				// Draw incoming tie stub only if the tie originated on the previous system (or has no predecessor)
				if !matched_prev || prev_m < sys.start_measure {
					x1 := cx - head_w * 0.38
					x0 :=
						(matched_prev && prev_m < sys.start_measure) ? min(x1 - space * 1.4, mf.notes_x0 - space * 0.30) : (x1 - space * 1.8)
					arch_h := clamp(space * 0.46 + (x1 - x0) * 0.045, space * 0.50, space * 1.35)
					layer.draw_curved_ribbon(
						l,
						x0,
						tie_y,
						x1,
						tie_y,
						above,
						arch_h,
						tip_thick,
						mid_thick,
						color,
					)
				}
			}
		}
	}
}

@(private = "file")
draw_system_tempo_marks :: proc(
	l: ^layer.Layer,
	s: ^Score,
	layout: ^Score_Layout,
	fonts: ^layer.Fonts,
	sys_idx: int,
	color: [4]f32,
) {
	sys := layout.systems[sys_idx]
	space := layout.space
	music_atlas := &fonts.music
	text_atlas := &fonts.text
	mark_y := sys.y - space * 2.25
	text_em := max(8.5, space * 1.65)
	note_em := space * 2.75

	for m_idx in sys.start_measure ..< min(sys.end_measure, layout.total_measures) {
		meta := measure_meta_at(s, m_idx)
		if meta.tempo_bpm <= 0.0 {
			continue
		}
		show := m_idx == 0
		if m_idx > 0 {
			prev_meta := measure_meta_at(s, m_idx - 1)
			show = abs(meta.tempo_bpm - prev_meta.tempo_bpm) >= 0.05
		}
		if !show {
			continue
		}
		bx, _ := measure_x_and_w(layout, m_idx)
		tx := m_idx == sys.start_measure ? max(sys.x, sys.music_x0) : (bx + space * 0.45)
		bpm_int := int(theory.clamp_tempo_bpm(meta.tempo_bpm) + 0.5)
		lbl_buf: [24]u8
		lbl := fmt.bprintf(lbl_buf[:], " = %d", bpm_int)

		if _, has_met := music_atlas.glyphs[theory.SMUFL_METRONOME_QUARTER_UP]; has_met {
			nw := layer.glyph_advance(music_atlas, theory.SMUFL_METRONOME_QUARTER_UP, note_em)
			layer.draw_glyph(
				l,
				music_atlas,
				theory.SMUFL_METRONOME_QUARTER_UP,
				tx,
				mark_y,
				note_em,
				color,
			)
			layer.draw_text(l, text_atlas, lbl, tx + nw, mark_y, text_em, color)
		}
		else {
			mini_sp := space * 0.58
			layer.draw_note_symbol(l, music_atlas, .Quarter, true, tx + mini_sp * 0.7, mark_y - mini_sp * 0.35, mini_sp, color)
			layer.draw_text(l, text_atlas, lbl, tx + mini_sp * 1.45, mark_y, text_em, color)
		}
	}
}

@(private = "file")
draw_measure_barline_strokes :: proc(
	l: ^layer.Layer,
	style: theory.Barline_Style,
	boundary_x, sys_right_x, top_y, span_h, space: f32,
	is_sys_end: bool,
	is_opening: bool,
	color: [4]f32,
) {
	left_x, _, _ := barline_geometry(
		style,
		boundary_x,
		sys_right_x,
		space,
		is_sys_end,
		is_opening,
	)
	layer.draw_barline_strokes(l, style, left_x, top_y, span_h, space, color)
}

@(private = "file")
draw_measure_barline_dots :: proc(
	l: ^layer.Layer,
	atlas: ^layer.Glyph_Atlas,
	style: theory.Barline_Style,
	boundary_x, sys_right_x, top_center_y, space, em_size: f32,
	is_sys_end: bool,
	is_opening: bool,
	color: [4]f32,
) {
	left_x, _, _ := barline_geometry(
		style,
		boundary_x,
		sys_right_x,
		space,
		is_sys_end,
		is_opening,
	)
	layer.draw_barline_dots(l, atlas, style, left_x, top_center_y, space, em_size, color)
}

draw_score :: proc(
	l: ^layer.Layer,
	s: ^Score,
	layout: ^Score_Layout,
	fonts: ^layer.Fonts,
) {
	atlas := &fonts.music
	text_atlas := &fonts.text
	page := s.page
	space := layout.space
	em_size := space * 4.0
	line_thick := layout.line_thick
	staff_h := layout.staff_h
	ink := [4]f32{0.08, 0.08, 0.08, 1.0}
	muted_ink := [4]f32{0.22, 0.22, 0.24, 1.0}
	disp_transposed := !s.concert_pitch

	header_span_w := layout.sheet_w > 0.0 ? min(page.width_pt, layout.sheet_w) : page.width_pt
	if len(s.title) > 0 {
		title_em: f32 = 20.0
		tw := layer.measure_text(text_atlas, s.title, title_em)
		layer.draw_text(
			l,
			text_atlas,
			s.title,
			max(page.margin_left, (header_span_w - tw) * 0.5),
			page.margin_top * 0.65,
			title_em,
			ink,
		)
	}
	if len(s.subtitle) > 0 {
		sub_em: f32 = 11.5
		sw := layer.measure_text(text_atlas, s.subtitle, sub_em)
		layer.draw_text(
			l,
			text_atlas,
			s.subtitle,
			max(page.margin_left, (header_span_w - sw) * 0.5),
			page.margin_top * 0.65 + 16.0,
			sub_em,
			muted_ink,
		)
	}
	if len(s.composer) > 0 {
		comp_em: f32 = 10.5
		cw := layer.measure_text(text_atlas, s.composer, comp_em)
		layer.draw_text(
			l,
			text_atlas,
			s.composer,
			max(page.margin_left, header_span_w - page.margin_right - cw),
			layout.first_staff_y - space * 2.2,
			comp_em,
			ink,
		)
	}
	iso_idx, is_iso := isolated_part_index(s)
	if is_iso && len(s.parts[iso_idx].name) > 0 {
		part_hdr_em: f32 = 11.0
		layer.draw_text(
			l,
			text_atlas,
			s.parts[iso_idx].name,
			page.margin_left,
			layout.first_staff_y - space * 2.2,
			part_hdr_em,
			ink,
		)
	}

	p_lo, p_hi := visible_part_range(s)
	bar_thick := max(1.0, space * 0.18)
	spans: [MAX_VOICE_ENTRIES]Entry_Span
	for sys_idx in 0 ..< layout.system_count {
		sys := layout.systems[sys_idx]
		draw_system_tempo_marks(l, s, layout, fonts, sys_idx, ink)
		sys_right_x := sys.x + sys.staff_w
		open_style, has_open := system_opening_barline(s, sys.start_measure)
		open_x := sys.music_x0 + space * 0.25
		staff_y := sys.y
		for p_idx in p_lo ..< p_hi {
			part := &s.parts[p_idx]
			part_top_y := staff_y
			part_staff_count := len(part.staves)
			for &staff, st_idx in part.staves {
				top_center_y := staff_y + line_thick * 0.5
				for i in 0 ..< 5 {
					y := staff_y + f32(i) * space
					layer.draw_rect(l, sys.x, y, sys.staff_w, line_thick, ink)
				}
				if part_staff_count == 1 {
					layer.draw_rect(l, sys.x, staff_y, bar_thick, staff_h, ink)
				}
				if has_open {
					if part_staff_count == 1 {
						draw_measure_barline_strokes(
							l,
							open_style,
							open_x,
							sys_right_x,
							staff_y,
							staff_h,
							space,
							false,
							true,
							ink,
						)
					}
					draw_measure_barline_dots(
						l,
						atlas,
						open_style,
						open_x,
						sys_right_x,
						top_center_y,
						space,
						em_size,
						false,
						true,
						ink,
					)
				}
				for m_idx in sys.start_measure ..< sys.end_measure {
					bx, bw := measure_x_and_w(layout, m_idx)
					is_sys_end := m_idx == sys.end_measure - 1
					b_style := effective_right_barline(s, m_idx, is_sys_end)
					if part_staff_count == 1 {
						draw_measure_barline_strokes(
							l,
							b_style,
							bx + bw,
							sys_right_x,
							staff_y,
							staff_h,
							space,
							is_sys_end,
							false,
							ink,
						)
					}
					draw_measure_barline_dots(
						l,
						atlas,
						b_style,
						bx + bw,
						sys_right_x,
						top_center_y,
						space,
						em_size,
						is_sys_end,
						false,
						ink,
					)
				}
				cursor_x := sys.x + space * 0.8
				layer.draw_clef(l, atlas, staff.clef, cursor_x, top_center_y, space, em_size, ink)
				cursor_x +=
					layer.glyph_advance(atlas, theory.clef_glyph(staff.clef), em_size) +
					space * 0.9
				if sys.start_measure < len(staff.measures) {
					init_meta := staff.measures[sys.start_measure].meta
					_, _, init_key := theory.effective_transposition(
						part.transpose,
						init_meta.key_sig,
						disp_transposed,
					)
					if init_key != 0 {
						cursor_x = layer.draw_key_sig(
							l,
							atlas,
							staff.clef,
							init_key,
							cursor_x,
							top_center_y,
							space,
							em_size,
							ink,
						)
						cursor_x += space * 0.6
					}
					show_time :=
						sys.start_measure == 0 ||
						(sys.start_measure > 0 &&
								init_meta.time_sig !=
									staff.measures[sys.start_measure - 1].meta.time_sig)
					if show_time {
						layer.draw_time_sig(
							l,
							atlas,
							init_meta.time_sig,
							cursor_x,
							top_center_y,
							space,
							em_size,
							ink,
						)
					}
				}
				for m_idx in sys.start_measure ..< min(len(staff.measures), sys.end_measure) {
					bar_x, bar_w := measure_x_and_w(layout, m_idx)
					sm := &staff.measures[m_idx]
					d_to_written, c_to_written, cur_key := theory.effective_transposition(
						part.transpose,
						sm.meta.key_sig,
						disp_transposed,
					)
					left_inset, right_inset := measure_barline_insets(
						s,
						m_idx,
						sys.start_measure,
						sys.end_measure,
						space,
					)
					if m_idx > sys.start_measure {
						prev_meta := staff.measures[m_idx - 1].meta
						_, _, prev_key := theory.effective_transposition(
							part.transpose,
							prev_meta.key_sig,
							disp_transposed,
						)
						key_changed := cur_key != prev_key
						time_changed := sm.meta.time_sig != prev_meta.time_sig
						if key_changed || time_changed {
							sig_x := bar_x + left_inset + space * 0.6
							if key_changed && cur_key != 0 {
								sig_x = layer.draw_key_sig(
									l,
									atlas,
									staff.clef,
									cur_key,
									sig_x,
									top_center_y,
									space,
									em_size,
									ink,
								)
								sig_x += space * 0.5
							}
							if time_changed {
								layer.draw_time_sig(
									l,
									atlas,
									sm.meta.time_sig,
									sig_x,
									top_center_y,
									space,
									em_size,
									ink,
								)
							}
						}
					}
					notes_x0, usable_w := staff_measure_notes_bounds(
						&staff,
						m_idx,
						sys.start_measure,
						bar_x,
						bar_w,
						space,
						part.transpose.diatonic,
						part.transpose.chromatic,
						disp_transposed,
						atlas,
						right_inset,
						left_inset,
					)
					cap := theory.measure_capacity(sm.meta)
					mf := Staff_Measure_Frame {
						bar_x        = bar_x,
						bar_w        = bar_w,
						left_inset   = left_inset,
						right_inset  = right_inset,
						notes_x0     = notes_x0,
						usable_w     = usable_w,
						d_to_written = d_to_written,
						c_to_written = c_to_written,
						written_key  = cur_key,
						cap          = cap,
					}
					beam_stems: [MAX_VOICE_ENTRIES]Entry_Beam_Stem
					beam_segs: [MAX_BEAM_SEGMENTS]Beam_Segment
					for &voice, v_idx in sm.voices {
						if len(voice.entries) == 0 {
							continue
						}
						span_n := compute_voice_entry_spans(
							voice.entries[:],
							notes_x0,
							usable_w,
							space,
							cap,
							staff.clef,
							cur_key,
							d_to_written,
							c_to_written,
							atlas,
							spans[:],
						)
						beam_seg_n := compute_voice_beams(
							voice.entries[:span_n],
							spans[:span_n],
							sm.meta.time_sig,
							staff.clef,
							top_center_y,
							space,
							d_to_written,
							c_to_written,
							atlas,
							beam_stems[:span_n],
							beam_segs[:],
						)
						bar_acc := theory.bar_accidentals_init(cur_key)
						for e_idx in 0 ..< span_n {
							cx := spans[e_idx].cx
							bs := beam_stems[e_idx]
							layer.draw_entry(
								l,
								atlas,
								&voice.entries[e_idx],
								staff.clef,
								&bar_acc,
								cx,
								top_center_y,
								space,
								line_thick,
								em_size,
								ink,
								d_to_written,
								c_to_written,
								bs.beamed,
								bs.stem_x,
								bs.stem_top,
								bs.stem_bot,
								bs.stem_thick,
								bs.stem_up,
							)
						}
						for b_idx in 0 ..< beam_seg_n {
							seg := beam_segs[b_idx]
							layer.draw_beam_segment(
								l,
								seg.x0,
								seg.y0,
								seg.x1,
								seg.y1,
								seg.thick,
								ink,
							)
						}
						draw_voice_measure_ties(
							l,
							s,
							layout,
							atlas,
							p_idx,
							st_idx,
							sys_idx,
							m_idx,
							v_idx,
							mf,
							spans[:span_n],
							beam_stems[:span_n],
							top_center_y,
							ink,
						)
					}
				}
				for pm in staff.phrases {
					draw_phrase_mark_on_system(
						l,
						s,
						layout,
						fonts,
						p_idx,
						st_idx,
						sys_idx,
						staff_y,
						pm,
						ink,
					)
				}
				for dm in staff.dynamics {
					draw_dynamic_mark_on_system(
						l,
						s,
						layout,
						fonts,
						p_idx,
						st_idx,
						sys_idx,
						staff_y,
						dm,
						staff.dynamics[:],
						ink,
					)
				}
				staff_y += layout.staff_step_y
			}
			if part_staff_count > 0 {
				part_bot_y :=
					part_top_y + f32(part_staff_count - 1) * layout.staff_step_y + staff_h
				if part_staff_count > 1 {
					span_h := part_bot_y - part_top_y
					layer.draw_rect(l, sys.x, part_top_y, bar_thick, span_h, ink)
					layer.draw_rect(
						l,
						sys.x - space * 0.65,
						part_top_y,
						space * 0.32,
						span_h,
						ink,
					)
					if has_open {
						draw_measure_barline_strokes(
							l,
							open_style,
							open_x,
							sys_right_x,
							part_top_y,
							span_h,
							space,
							false,
							true,
							ink,
						)
					}
					for m_idx in sys.start_measure ..< sys.end_measure {
						bx, bw := measure_x_and_w(layout, m_idx)
						is_sys_end := m_idx == sys.end_measure - 1
						draw_measure_barline_strokes(
							l,
							effective_right_barline(s, m_idx, is_sys_end),
							bx + bw,
							sys_right_x,
							part_top_y,
							span_h,
							space,
							is_sys_end,
							false,
							ink,
						)
					}
				}
				if !is_iso && len(part.name) > 0 {
					abbr_buf: [32]u8
					label :=
						sys_idx == 0 ? part.name : theory.abbreviate_part_name(part.name, abbr_buf[:])
					name_em: f32 = sys_idx == 0 ? 8.5 : 8.0
					label_col := sys_idx == 0 ? ink : muted_ink
					nw := layer.measure_text(text_atlas, label, name_em)
					right_edge :=
						sys.x - (part_staff_count > 1 ? space * 1.2 : space * 0.8)
					min_label_x := sys.page_x + 6.0
					nx := max(min_label_x, right_edge - nw)
					ny := layer.text_baseline_in_rect(
						text_atlas,
						part_top_y,
						part_bot_y - part_top_y,
						name_em,
					)
					layer.draw_text_clipped(
						l,
						text_atlas,
						label,
						nx,
						ny,
						max(0.0, right_edge - min_label_x),
						name_em,
						label_col,
					)
				}
			}
		}
	}
}

export_pdf :: proc(s: ^Score, fonts: ^layer.Fonts, path: string) -> bool {
	if len(fonts.music.font_bytes) == 0 {
		return false
	}
	layout := compute_score_layout_mode(s, &fonts.music, .Page_Vertical)
	cmds: [dynamic]layer.Pdf_Cmd
	defer delete(cmds)

	export_layer := layer.Layer {
		space    = .World,
		visible  = true,
		pdf_cmds = &cmds,
	}
	draw_score(&export_layer, s, &layout, fonts)

	return layer.write_pdf_document(path, s.page, layout.page_count, cmds[:])
}

export_score_pdf :: proc(s: ^Score, fonts: ^layer.Fonts) {
	b := strings.builder_make()
	defer strings.builder_destroy(&b)

	path := score_pdf_filename(&b, s)
	if export_pdf(s, fonts, path) {
		fmt.printfln("Exported %s", path)
	}
	else {
		fmt.eprintfln("Failed to export %s", path)
	}
}
