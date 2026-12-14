package score

import "../layer"
import "../theory"
import "core:fmt"
import "core:strings"

@(private = "file")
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

@(private = "file")
draw_handle_box :: proc(
	l: ^layer.Layer,
	cx, cy, half_sz, border_thick: f32,
	fill_col, border_col: [4]f32,
) {
	r := layer.Rect {
		x = cx - half_sz,
		y = cy - half_sz,
		w = half_sz * 2.0,
		h = half_sz * 2.0,
	}
	layer.draw_rect(l, r, fill_col)
	layer.draw_rect_outline(l, r, border_thick, border_col)
}

draw_overlay :: proc(
	l: ^layer.Layer,
	s: ^Score,
	layout: ^Score_Layout,
	sel: Selection,
	atlas: ^layer.Glyph_Atlas = nil,
) {
	if layout.view_mode != .Scroll {
		breaks := active_breaks(s)
		locked_sys: [MAX_SYSTEMS]bool
		for sys_idx in 0 ..< layout.system_count {
			sys := layout.systems[sys_idx]
			if is_system_range_locked(breaks, sys.start_measure, sys.end_measure, layout.total_measures) {
				locked_sys[sys_idx] = true
				lx := sys.x + sys.staff_w + 8.0
				ly := sys.y + 2.0
				col := [4]f32{0.92, 0.66, 0.20, 0.92}
				layer.draw_rect_outline(l, lx + 1.5, ly, 6.0, 4.5, 1.4, col)
				layer.draw_rect(l, lx, ly + 3.5, 9.0, 5.5, col)
			}
		}
		for sys_idx in 0 ..< layout.system_count {
			sys := layout.systems[sys_idx]
			for m_idx in sys.start_measure ..< min(len(breaks), sys.end_measure) {
				if m_idx <= 0 {
					continue
				}
				brk := breaks[m_idx]
				if brk == .Auto {
					continue
				}
				if locked_sys[sys_idx] {
					continue
				}
				if brk == .Force_Next && sys_idx > 0 && locked_sys[sys_idx - 1] {
					continue
				}
				bx, _ := measure_x_and_w(layout, m_idx)
				by := sys.y - layout.space * 2.2
				if brk == .Force_Next {
					col := [4]f32{0.22, 0.54, 0.96, 0.90}
					layer.draw_rect(l, bx, by, 8.0, 2.0, col)
					layer.draw_rect(l, bx + 6.0, by, 2.0, 6.5, col)
					layer.draw_rect(l, bx + 4.0, by + 4.5, 6.0, 1.5, col)
				}
				else if brk == .Lock_Prev {
					col := [4]f32{0.92, 0.66, 0.20, 0.92}
					layer.draw_rect(l, bx - 4.5, by + 2.5, 9.0, 4.5, col)
					layer.draw_rect_outline(l, bx - 3.0, by - 1.0, 6.0, 4.5, 1.4, col)
				}
			}
		}
	}
	if !sel.active {
		return
	}
	staves := total_staff_count(s)
	if staves <= 0 || layout.total_measures <= 0 {
		return
	}
	s_lo := clamp(sel.start_staff, 0, staves - 1)
	s_hi := clamp(sel.end_staff, s_lo, staves - 1)
	for sys_idx in 0 ..< layout.system_count {
		x0, x1, ok := selection_system_x_span(s, layout, atlas, sys_idx, sel)
		if !ok {
			continue
		}
		sys := layout.systems[sys_idx]
		y0 := sys.y + f32(s_lo) * layout.staff_step_y - 4.0
		y1 := sys.y + f32(s_hi) * layout.staff_step_y + layout.staff_h + 4.0
		layer.draw_rect(l, x0, y0, max(1.0, x1 - x0), y1 - y0, {0.20, 0.50, 0.95, 0.22})
	}
}

draw_playhead :: proc(
	l: ^layer.Layer,
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	ph: Playhead,
) {
	if !ph.active {
		return
	}
	sys_idx, ph_x, ok := playhead_world_geometry(s, layout, atlas, ph.measure_idx, ph.beat_frac)
	if !ok {
		return
	}
	sys := layout.systems[sys_idx]
	space := layout.space
	em_size := space * 4.0
	disp_transposed := !s.concert_pitch
	bar_x, bar_w := measure_x_and_w(layout, ph.measure_idx)
	top_y := sys.y - space * 1.4
	bot_y := sys.y + layout.system_h + space * 1.4

	layer.draw_rect(
		l,
		bar_x,
		sys.y - space * 0.6,
		bar_w,
		layout.system_h + space * 1.2,
		{0.15, 0.76, 0.45, 0.06},
	)

	note_glow := [4]f32{0.14, 0.78, 0.46, 0.28}
	spans: [MAX_VOICE_ENTRIES]Entry_Span
	staff_y := sys.y
	p_lo, p_hi := visible_part_range(s)
	for p_idx in p_lo ..< p_hi {
		part := &s.parts[p_idx]
		for &staff in part.staves {
			if ph.measure_idx < len(staff.measures) {
				sm := &staff.measures[ph.measure_idx]
				cap := theory.measure_capacity(sm.meta)
				cap_f := max(f32(0.03125), theory.rational_to_f32(cap))
				left_inset, right_inset := measure_barline_insets(
					s,
					ph.measure_idx,
					sys.start_measure,
					sys.end_measure,
					space,
				)
				notes_x0, usable_w := staff_measure_notes_bounds(
					&staff,
					ph.measure_idx,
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
				d_to_written, c_to_written, written_key := theory.effective_transposition(
					part.transpose,
					sm.meta.key_sig,
					disp_transposed,
				)
				top_center_y := staff_y + layout.line_thick * 0.5
				half_space := space * 0.5

				for &voice in sm.voices {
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
						written_key,
						d_to_written,
						c_to_written,
						atlas,
						spans[:],
					)
					cur_off := theory.Rational{0, 1}
					for e_idx in 0 ..< span_n {
						entry := &voice.entries[e_idx]
						next_off := theory.rational_add(cur_off, entry.duration)
						f0 := theory.rational_to_f32(cur_off) / cap_f
						f1 := theory.rational_to_f32(next_off) / cap_f
						if len(entry.notes) > 0 && ph.beat_frac >= f0 && ph.beat_frac < f1 {
							cx := spans[e_idx].cx
							kind, _ := theory.classify_duration(entry.duration)
							head_w := layer.glyph_advance(atlas, theory.notehead_glyph(kind), em_size)
							pad_x := head_w * 0.72
							pad_y := space * 0.72
							for note in entry.notes {
								wp := theory.transpose_pitch(note.pitch, d_to_written, c_to_written)
								step := theory.pitch_to_staff_step(wp, staff.clef)
								cy := top_center_y + f32(step) * half_space
								layer.draw_rect(
									l,
									cx - pad_x,
									cy - pad_y,
									pad_x * 2.0,
									pad_y * 2.0,
									note_glow,
								)
							}
						}
						cur_off = next_off
					}
				}
			}
			staff_y += layout.staff_step_y
		}
	}

	line_w := max(1.4, space * 0.26)
	ph_col := [4]f32{0.12, 0.74, 0.43, 0.92}
	layer.draw_rect(l, ph_x - line_w * 0.5, top_y, line_w, bot_y - top_y, ph_col)
	cap_r := max(2.8, space * 0.55)
	layer.draw_rect(l, ph_x - cap_r, top_y - cap_r * 0.9, cap_r * 2.0, cap_r * 0.9, ph_col)
	layer.draw_rect(l, ph_x - cap_r * 0.55, top_y, cap_r * 1.1, cap_r * 0.55, ph_col)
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
					beam_stems: [MAX_VOICE_ENTRIES]Entry_Beam_Stem
					beam_segs: [MAX_BEAM_SEGMENTS]Beam_Segment
					for &voice in sm.voices {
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
					}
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

draw_note_cursor :: proc(
	l: ^layer.Layer,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	tool: Editor_Tool,
	target: Note_Target,
	world_pos: [2]f32,
) {
	space := layout.space
	em_size := space * 4.0
	if target.kind == .None {
		idle_ghost := [4]f32{0.18, 0.48, 0.92, 0.45}
		idle_dots := tool.is_dotted ? 1 : 0
		if tool.is_rest {
			layer.draw_rest(
				l,
				atlas,
				tool.duration,
				idle_dots,
				world_pos.x,
				world_pos.y - 2.0 * space,
				space,
				em_size,
				idle_ghost,
			)
		}
		else {
			layer.draw_note_symbol(
				l,
				atlas,
				tool.duration,
				true,
				world_pos.x,
				world_pos.y,
				space,
				idle_ghost,
				idle_dots,
				false,
				tool.articulation,
			)
		}
		return
	}
	preview_kind, preview_dots := theory.classify_duration(target.effective_dur)
	if target.will_select {
		half_space := space * 0.5
		cy := target.top_center_y + f32(target.staff_step) * half_space
		head_cp := theory.notehead_glyph(preview_kind)
		head_w := layer.glyph_advance(atlas, head_cp, em_size)
		pad_x := max(space * 0.48, head_w * 0.35)
		pad_y := space * 0.68
		box := layer.Rect {
			x = target.cx - head_w * 0.5 - pad_x,
			y = cy - pad_y,
			w = head_w + pad_x * 2.0,
			h = pad_y * 2.0,
		}
		layer.draw_rect(l, box, {0.98, 0.76, 0.20, 0.20})
		layer.draw_rect_outline(l, box, max(1.1, space * 0.18), {0.96, 0.68, 0.12, 0.92})
		return
	}
	ghost_color := [4]f32{0.18, 0.48, 0.92, 0.78}
	if tool.is_rest {
		layer.draw_rest(
			l,
			atlas,
			preview_kind,
			preview_dots,
			target.cx,
			target.top_center_y,
			space,
			em_size,
			ghost_color,
		)
		return
	}
	half_space := space * 0.5
	cy := target.top_center_y + f32(target.staff_step) * half_space
	stem_up := target.staff_step > 4
	head_cp := theory.notehead_glyph(preview_kind)
	head_w := layer.glyph_advance(atlas, head_cp, em_size)
	head_x := target.cx - head_w * 0.5
	layer.draw_ledger_lines(
		l,
		target.cx,
		target.top_center_y,
		target.staff_step,
		head_w,
		space,
		layout.line_thick,
		ghost_color,
	)
	if target.draw_acc {
		acc_cp := theory.accidental_glyph(target.written_pitch.alter)
		acc_w := layer.glyph_advance(atlas, acc_cp, em_size)
		layer.draw_glyph(l, atlas, acc_cp, head_x - acc_w - space * 0.25, cy, em_size, ghost_color)
	}
	layer.draw_note_symbol(
		l,
		atlas,
		preview_kind,
		stem_up,
		target.cx,
		cy,
		space,
		ghost_color,
		preview_dots,
		target.staff_step % 2 == 0,
	)
	if tool.articulation != .None {
		layer.draw_articulation(
			l,
			atlas,
			tool.articulation,
			target.staff_step,
			target.staff_step,
			stem_up,
			target.cx,
			target.top_center_y,
			space,
			em_size,
			ghost_color,
		)
	}
}

draw_selected_note_overlay :: proc(
	l: ^layer.Layer,
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	sn: Selected_Note,
) {
	if !sn.active {
		return
	}
	entry_ptr, note_ptr, ok := lookup_note(
		s,
		sn.part_idx,
		sn.staff_idx,
		sn.measure_idx,
		sn.voice_idx,
		sn.entry_idx,
		sn.note_idx,
	)
	if !ok {
		return
	}
	sys_idx, sys_ok := find_system_index_for_measure(layout, sn.measure_idx)
	if !sys_ok {
		return
	}
	flat_s, flat_ok := staff_flat_index(s, sn.part_idx, sn.staff_idx)
	if !flat_ok {
		return
	}

	space := layout.space
	em_size := space * 4.0
	sys := layout.systems[sys_idx]
	staff_y := sys.y + f32(flat_s) * layout.staff_step_y
	top_center_y := staff_y + layout.line_thick * 0.5
	staff := &s.parts[sn.part_idx].staves[sn.staff_idx]
	voice := &staff.measures[sn.measure_idx].voices[sn.voice_idx]
	mf := compute_staff_measure_frame(
		s,
		layout,
		atlas,
		sn.part_idx,
		sn.staff_idx,
		sys_idx,
		sn.measure_idx,
	)
	d_to_w, c_to_w, written_key := mf.d_to_written, mf.c_to_written, mf.written_key
	spans: [MAX_VOICE_ENTRIES]Entry_Span
	span_n := compute_voice_entry_spans(
		voice.entries[:],
		mf.notes_x0,
		mf.usable_w,
		space,
		mf.cap,
		staff.clef,
		written_key,
		d_to_w,
		c_to_w,
		atlas,
		spans[:],
	)
	if sn.entry_idx >= span_n {
		return
	}

	cx := spans[sn.entry_idx].cx
	wp := theory.transpose_pitch(note_ptr.pitch, d_to_w, c_to_w)
	st := theory.pitch_to_staff_step(wp, staff.clef)
	cy := top_center_y + f32(st) * (space * 0.5)
	kind, _ := theory.classify_duration(entry_ptr.duration)
	head_cp := theory.notehead_glyph(kind)
	head_w := layer.glyph_advance(atlas, head_cp, em_size)

	// Subtle vertical beat lane highlight
	lane_w := max(space * 2.0, head_w + space * 1.1)
	layer.draw_rect(
		l,
		cx - lane_w * 0.5,
		staff_y - space * 0.6,
		lane_w,
		layout.staff_h + space * 1.2,
		{0.16, 0.54, 0.98, 0.08},
	)

	// Highlight box around the selected notehead (and accidental if displayed)
	bar_acc := theory.accidental_state_before(
		written_key,
		voice.entries[:],
		sn.entry_idx,
		d_to_w,
		c_to_w,
	)
	oct := clamp(int(wp.octave), 0, len(bar_acc.active) - 1)
	shows_acc := !note_ptr.tie_end && wp.alter != bar_acc.active[oct][wp.step]
	left_pad := space * 0.52
	if shows_acc {
		acc_cp := theory.accidental_glyph(wp.alter)
		acc_w := layer.glyph_advance(atlas, acc_cp, em_size)
		left_pad += acc_w + space * 0.25
	}
	right_pad := space * 0.52
	pad_y := space * 0.74
	box := layer.Rect {
		x = cx - head_w * 0.5 - left_pad,
		y = cy - pad_y,
		w = head_w + left_pad + right_pad,
		h = pad_y * 2.0,
	}
	layer.draw_rect(l, box, {0.16, 0.56, 0.98, 0.22})
	layer.draw_rect_outline(l, box, max(1.2, space * 0.20), {0.16, 0.58, 1.0, 0.96})

	// Tint selected notehead (and accidental) so chord selection is unmistakable
	sel_ink := [4]f32{0.08, 0.44, 0.92, 0.95}
	head_x := cx - head_w * 0.5
	layer.draw_glyph(l, atlas, head_cp, head_x, cy, em_size, sel_ink)
	if shows_acc {
		acc_cp := theory.accidental_glyph(wp.alter)
		acc_w := layer.glyph_advance(atlas, acc_cp, em_size)
		layer.draw_glyph(l, atlas, acc_cp, head_x - acc_w - space * 0.25, cy, em_size, sel_ink)
	}

	// Small Up / Down pitch-step chevron indicators above and below the notehead
	chev_col := [4]f32{0.16, 0.58, 1.0, 0.85}
	up_y := box.y - space * 0.52
	dn_y := box.y + box.h + space * 0.30
	th := max(0.8, space * 0.15)
	layer.draw_rect(l, cx - space * 0.12, up_y, space * 0.24, th, chev_col)
	layer.draw_rect(l, cx - space * 0.28, up_y + th, space * 0.56, th, chev_col)
	layer.draw_rect(l, cx - space * 0.28, dn_y, space * 0.56, th, chev_col)
	layer.draw_rect(l, cx - space * 0.12, dn_y + th, space * 0.24, th, chev_col)
}

draw_erase_cursor :: proc(
	l: ^layer.Layer,
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	target: Erase_Target,
) {
	if !target.valid {
		return
	}
	space := layout.space
	em_size := space * 4.0
	entry_ptr, ok := lookup_entry(
		s,
		target.part_idx,
		target.staff_idx,
		target.measure_idx,
		target.voice_idx,
		target.entry_idx,
	)
	if !ok {
		return
	}
	kind, dots := theory.classify_duration(entry_ptr.duration)
	err_fill := [4]f32{0.92, 0.24, 0.22, 0.22}
	err_border := [4]f32{0.90, 0.22, 0.20, 0.94}
	err_ink := [4]f32{0.88, 0.18, 0.18, 0.90}

	if target.is_rest {
		box := layer.Rect {
			x = target.cx - space * 1.1,
			y = target.top_center_y + space * 0.4,
			w = space * 2.2,
			h = space * 3.2,
		}
		layer.draw_rect(l, box, err_fill)
		layer.draw_rect_outline(l, box, max(1.1, space * 0.18), err_border)
		layer.draw_rest(
			l,
			atlas,
			kind,
			dots,
			target.cx,
			target.top_center_y,
			space,
			em_size,
			err_ink,
		)
		return
	}

	head_cp := theory.notehead_glyph(kind)
	head_w := layer.glyph_advance(atlas, head_cp, em_size)
	pad_x := max(space * 0.50, head_w * 0.36)
	pad_y := space * 0.72
	box := layer.Rect {
		x = target.cx - head_w * 0.5 - pad_x,
		y = target.cy - pad_y,
		w = head_w + pad_x * 2.0,
		h = pad_y * 2.0,
	}
	layer.draw_rect(l, box, err_fill)
	layer.draw_rect_outline(l, box, max(1.2, space * 0.19), err_border)
	layer.draw_glyph(l, atlas, head_cp, target.cx - head_w * 0.5, target.cy, em_size, err_ink)
	layer.draw_line(
		l,
		box.x + space * 0.22,
		box.y + space * 0.22,
		box.x + box.w - space * 0.22,
		box.y + box.h - space * 0.22,
		max(1.0, space * 0.18),
		err_border,
	)
}

draw_dynamic_cursor :: proc(
	l: ^layer.Layer,
	s: ^Score,
	layout: ^Score_Layout,
	fonts: ^layer.Fonts,
	kind: theory.Dynamic_Kind,
	target: Dynamic_Target,
	drag: Dynamic_Drag,
	world_pos: [2]f32,
) {
	if kind == .None {
		return
	}
	space := layout.space
	ghost_col := [4]f32{0.18, 0.48, 0.92, 0.80}

	if drag.active {
		if dm, ok := resolve_dynamic_drag_mark(drag, kind); ok {
			p_idx := drag.start.part_idx
			st_idx := drag.start.staff_idx
			flat_s := drag.start.flat_staff
			for sys_i in 0 ..< layout.system_count {
				staff_y := layout.systems[sys_i].y + f32(flat_s) * layout.staff_step_y
				draw_dynamic_mark_on_system(
					l,
					s,
					layout,
					fonts,
					p_idx,
					st_idx,
					sys_i,
					staff_y,
					dm,
					s.parts[p_idx].staves[st_idx].dynamics[:],
					ghost_col,
				)
			}
			return
		}
	}

	if target.valid {
		preview_dd := Dynamic_Drag {
			active = true,
			start  = target,
			cur    = target,
		}
		if dm, ok := resolve_dynamic_drag_mark(preview_dd, kind); ok {
			for sys_i in 0 ..< layout.system_count {
				staff_y := layout.systems[sys_i].y + f32(target.flat_staff) * layout.staff_step_y
				draw_dynamic_mark_on_system(
					l,
					s,
					layout,
					fonts,
					target.part_idx,
					target.staff_idx,
					sys_i,
					staff_y,
					dm,
					s.parts[target.part_idx].staves[target.staff_idx].dynamics[:],
					ghost_col,
				)
			}
			return
		}
	}

	idle_col := [4]f32{0.18, 0.48, 0.92, 0.45}
	box := layer.Rect{world_pos.x - space * 2.2, world_pos.y - space * 1.4, space * 4.4, space * 2.8}
	layer.draw_dynamic_icon(l, &fonts.music, &fonts.italic, kind, box, idle_col)
}

draw_articulation_cursor :: proc(
	l: ^layer.Layer,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	kind: theory.Articulation_Kind,
	target: Articulation_Target,
	world_pos: [2]f32,
) {
	if kind == .None {
		return
	}
	space := layout.space
	em_size := space * 4.0
	if target.valid {
		lane_w := space * 2.2
		will_remove := target.existing == kind
		lane_col :=
			will_remove ? [4]f32{0.92, 0.34, 0.24, 0.12} : [4]f32{0.18, 0.52, 0.96, 0.10}
		layer.draw_rect(
			l,
			target.cx - lane_w * 0.5,
			target.top_center_y - space * 0.8,
			lane_w,
			layout.staff_h + space * 1.6,
			lane_col,
		)
		ghost_col :=
			will_remove ? [4]f32{0.92, 0.28, 0.22, 0.88} : [4]f32{0.16, 0.50, 0.94, 0.86}
		layer.draw_articulation(
			l,
			atlas,
			kind,
			target.min_step,
			target.max_step,
			target.stem_up,
			target.cx,
			target.top_center_y,
			space,
			em_size,
			ghost_col,
		)
		return
	}
	if cp, ok := theory.articulation_glyph(kind, true); ok {
		layer.draw_glyph_centered(
			l,
			atlas,
			cp,
			world_pos.x,
			world_pos.y,
			em_size,
			{0.18, 0.48, 0.92, 0.48},
		)
	}
}

draw_layout_overlay :: proc(
	l: ^layer.Layer,
	s: ^Score,
	layout: ^Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	drag: Layout_Drag,
	hovered: Layout_Target,
	popup_target: Layout_Target = {},
) {
	space := layout.space
	spans: [MAX_VOICE_ENTRIES]Entry_Span

	border_thick := max(0.85, space * 0.16)
	idle_fill := [4]f32{0.96, 0.98, 1.0, 0.94}
	idle_border := [4]f32{0.18, 0.50, 0.94, 0.94}
	custom_fill := [4]f32{0.86, 0.97, 1.0, 0.96}
	custom_border := [4]f32{0.10, 0.62, 0.78, 0.96}
	hot_fill := [4]f32{0.99, 0.74, 0.18, 1.0}
	hot_border := [4]f32{0.52, 0.30, 0.04, 1.0}

	if drag.active &&
	   drag.target.kind == .Note_Handle &&
	   drag.target.sys_idx >= 0 &&
	   drag.target.sys_idx < layout.system_count {
		if flat_s, found_staff := staff_flat_index(s, drag.target.part_idx, drag.target.staff_idx); found_staff {
			d_sys := layout.systems[drag.target.sys_idx]
			sy := d_sys.y + f32(flat_s) * layout.staff_step_y
			lo_x := drag.target.min_x
			hi_x := drag.target.max_x
			if hi_x >= lo_x {
				layer.draw_rect(
					l,
					lo_x,
					sy - space * 0.4,
					max(0.5, hi_x - lo_x),
					layout.staff_h + space * 0.8,
					{0.20, 0.54, 0.96, 0.09},
				)
				tick_w := max(0.9, space * 0.16)
				tick_col := [4]f32{0.20, 0.54, 0.96, 0.55}
				layer.draw_rect(
					l,
					lo_x - tick_w * 0.5,
					sy - space * 0.75,
					tick_w,
					layout.staff_h + space * 1.5,
					tick_col,
				)
				layer.draw_rect(
					l,
					hi_x - tick_w * 0.5,
					sy - space * 0.75,
					tick_w,
					layout.staff_h + space * 1.5,
					tick_col,
				)
			}
		}
	}

	weights := active_measure_weights(s)
	sys_widths := active_sys_widths(s)
	for sys_idx in 0 ..< layout.system_count {
		sys := layout.systems[sys_idx]
		sys_right_x := sys.x + sys.staff_w
		handle_y := barline_handle_y(sys.y, space)
		if sys_idx == 0 {
			open_style, has_open := system_opening_barline(s, 0)
			open_lx, open_rx, open_cx := barline_geometry(
				has_open ? open_style : .Single_Thin,
				sys.music_x0 + space * 0.25,
				sys_right_x,
				space,
				false,
				true,
			)
			is_popup_open := popup_target.kind == .Barline && popup_target.measure_idx == -1
			is_hovered_open :=
				!drag.active && hovered.kind == .Barline && hovered.measure_idx == -1
			highlight_open := is_hovered_open || is_popup_open
			is_custom_open := s.start_barline != .Single_Thin
			open_span := max(space * 0.24, open_rx - open_lx)
			open_strip_w := highlight_open ? max(2.2, open_span + space * 0.16) : max(1.4, open_span)
			open_strip_col :=
				highlight_open ? [4]f32{0.98, 0.70, 0.14, 0.65} : [4]f32{0.20, 0.52, 0.95, 0.18}
			layer.draw_rect(
				l,
				open_cx - open_strip_w * 0.5,
				sys.y,
				open_strip_w,
				layout.system_h,
				open_strip_col,
			)
			open_stem_col :=
				highlight_open ? hot_border : (is_custom_open ? custom_border : idle_border)
			layer.draw_rect(l, open_cx - 0.6, handle_y, 1.2, sys.y - handle_y, open_stem_col)
			open_sz := highlight_open ? space * 0.48 : space * 0.38
			open_fill := highlight_open ? hot_fill : (is_custom_open ? custom_fill : idle_fill)
			draw_handle_box(
				l,
				open_cx,
				handle_y,
				open_sz,
				border_thick,
				open_fill,
				open_stem_col,
			)
		}
		for m_idx in sys.start_measure ..< sys.end_measure {
			bx, bw := measure_x_and_w(layout, m_idx)
			is_sys_end := m_idx == sys.end_measure - 1
			b_style := barline_style_at(s, m_idx)
			eff_style := effective_right_barline(s, m_idx, is_sys_end)
			bar_left_x, bar_right_x, line_cx := barline_geometry(
				eff_style,
				bx + bw,
				sys_right_x,
				space,
				is_sys_end,
			)

			is_dragged :=
				drag.active &&
				drag.target.kind == .Barline &&
				drag.target.sys_idx == sys_idx &&
				drag.target.measure_idx == m_idx
			is_popup :=
				popup_target.kind == .Barline &&
				popup_target.sys_idx == sys_idx &&
				popup_target.measure_idx == m_idx
			is_hovered :=
				!drag.active &&
				hovered.kind == .Barline &&
				hovered.sys_idx == sys_idx &&
				hovered.measure_idx == m_idx
			has_custom_style :=
				b_style != .Single_Thin && !(m_idx == layout.total_measures - 1 && b_style == .Final)
			is_custom :=
				has_custom_style ||
				(m_idx < len(weights) &&
					weights[m_idx] > 0.0 &&
					abs(weights[m_idx] - 1.0) >= 0.0005) ||
				(m_idx == sys.end_measure - 1 &&
						sys_idx < len(sys_widths) &&
						sys_widths[sys_idx] > 0.0 &&
						abs(sys_widths[sys_idx] - 1.0) >= 0.0005)

			highlight := is_hovered || is_popup
			base_span := max(space * 0.24, bar_right_x - bar_left_x)
			strip_w := highlight ? max(2.2, base_span + space * 0.16) : max(1.4, base_span)
			strip_col :=
				highlight ? [4]f32{0.98, 0.70, 0.14, 0.65} : (is_dragged ? [4]f32{0.20, 0.52, 0.95, 0.28} : (b_style == .Invisible ? [4]f32{0.10, 0.62, 0.78, 0.34} : [4]f32{0.20, 0.52, 0.95, 0.18}))
			layer.draw_rect(
				l,
				line_cx - strip_w * 0.5,
				sys.y,
				strip_w,
				layout.system_h,
				strip_col,
			)

			stem_col := highlight ? hot_border : (is_custom ? custom_border : idle_border)
			layer.draw_rect(l, line_cx - 0.6, handle_y, 1.2, sys.y - handle_y, stem_col)

			if !is_dragged {
				h_sz := highlight ? space * 0.48 : space * 0.38
				fill := highlight ? hot_fill : (is_custom ? custom_fill : idle_fill)
				bord := highlight ? hot_border : (is_custom ? custom_border : idle_border)
				draw_handle_box(l, line_cx, handle_y, h_sz, border_thick, fill, bord)
			}
		}
	}

	if drag.active &&
	   drag.target.kind == .Barline &&
	   drag.target.sys_idx >= 0 &&
	   drag.target.sys_idx < layout.system_count {
		d_sys := layout.systems[drag.target.sys_idx]
		handle_y := barline_handle_y(d_sys.y, space)
		lo_x := drag.target.min_x
		hi_x := drag.target.max_x
		if hi_x >= lo_x {
			layer.draw_rect(
				l,
				lo_x,
				handle_y - 1.0,
				max(0.5, hi_x - lo_x),
				2.0,
				{0.20, 0.52, 0.95, 0.35},
			)
			tick_col := [4]f32{0.20, 0.52, 0.95, 0.50}
			layer.draw_rect(l, lo_x - 0.6, handle_y - space * 0.4, 1.2, space * 0.8, tick_col)
			layer.draw_rect(l, hi_x - 0.6, handle_y - space * 0.4, 1.2, space * 0.8, tick_col)
		}
		preview_w := max(1.8, space * 0.32)
		layer.draw_rect(
			l,
			drag.cur_x - preview_w * 0.5,
			handle_y,
			preview_w,
			(d_sys.y + layout.system_h) - handle_y,
			{0.96, 0.68, 0.12, 0.92},
		)
		draw_handle_box(
			l,
			drag.cur_x,
			handle_y,
			space * 0.50,
			border_thick,
			hot_fill,
			hot_border,
		)
	}

	p_lo, p_hi := visible_part_range(s)
	for sys_idx in 0 ..< layout.system_count {
		sys := layout.systems[sys_idx]
		staff_y := sys.y
		for p_idx in p_lo ..< p_hi {
			part := &s.parts[p_idx]
			for &staff, s_idx in part.staves {
				for m_idx in sys.start_measure ..< min(len(staff.measures), sys.end_measure) {
					sm := &staff.measures[m_idx]
					mf := compute_staff_measure_frame(s, layout, atlas, p_idx, s_idx, sys_idx, m_idx)
					beam_stems: [MAX_VOICE_ENTRIES]Entry_Beam_Stem
					beam_segs: [MAX_BEAM_SEGMENTS]Beam_Segment
					top_center_y := staff_y + layout.line_thick * 0.5
					for &voice, v_idx in sm.voices {
						if len(voice.entries) == 0 {
							continue
						}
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
						compute_voice_beams(
							voice.entries[:span_n],
							spans[:span_n],
							sm.meta.time_sig,
							staff.clef,
							top_center_y,
							space,
							mf.d_to_written,
							mf.c_to_written,
							atlas,
							beam_stems[:span_n],
							beam_segs[:],
						)
						for e_idx in 0 ..< span_n {
							entry := &voice.entries[e_idx]
							if len(entry.notes) == 0 {
								continue
							}
							cx := spans[e_idx].cx
							hy, note_top_y := entry_handle_geometry(
								entry,
								staff.clef,
								staff_y,
								layout.line_thick,
								space,
								mf.d_to_written,
								mf.c_to_written,
								beam_stems[e_idx],
							)
							is_dragged :=
								drag.active &&
								drag.target.kind == .Note_Handle &&
								drag.target.part_idx == p_idx &&
								drag.target.staff_idx == s_idx &&
								drag.target.measure_idx == m_idx &&
								drag.target.voice_idx == v_idx &&
								drag.target.entry_idx == e_idx
							is_popup :=
								popup_target.kind == .Note_Handle &&
								popup_target.part_idx == p_idx &&
								popup_target.staff_idx == s_idx &&
								popup_target.measure_idx == m_idx &&
								popup_target.voice_idx == v_idx &&
								popup_target.entry_idx == e_idx
							is_hovered :=
								!drag.active &&
								hovered.kind == .Note_Handle &&
								hovered.part_idx == p_idx &&
								hovered.staff_idx == s_idx &&
								hovered.measure_idx == m_idx &&
								hovered.voice_idx == v_idx &&
								hovered.entry_idx == e_idx
							is_custom := abs(entry.x_offset) >= 0.0005

							active := is_dragged || is_hovered || is_popup
							h_sz := active ? space * 0.44 : space * 0.34
							fill := active ? hot_fill : (is_custom ? custom_fill : idle_fill)
							bord := active ? hot_border : (is_custom ? custom_border : idle_border)

							stem_end_y :=
								active ? (note_top_y - space * 0.15) : min(staff_y, note_top_y - space * 0.15)
							if stem_end_y > hy + h_sz {
								stem_col :=
									active ? [4]f32{0.96, 0.68, 0.12, 0.72} : (is_custom ? [4]f32{0.10, 0.62, 0.78, 0.45} : [4]f32{0.20, 0.52, 0.95, 0.35})
								layer.draw_rect(
									l,
									cx - 0.5,
									hy + h_sz,
									1.0,
									stem_end_y - (hy + h_sz),
									stem_col,
								)
							}

							draw_handle_box(l, cx, hy, h_sz, border_thick, fill, bord)
						}
					}
				}

				// Dynamic & hairpin reposition handles on this staff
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
					is_custom_dyn := theory.dynamic_has_custom_offset(dm)
					match_dyn :: proc(
						t: Layout_Target,
						p_i, s_i, d_i: int,
					) -> bool {
						return is_dynamic_layout_kind(t.kind) &&
						       t.part_idx == p_i &&
						       t.staff_idx == s_i &&
						       t.dynamic_idx == d_i
					}

					if !theory.dynamic_is_spanner(dm.kind) {
						active :=
							(drag.active && match_dyn(drag.target, p_idx, s_idx, d_idx)) ||
							match_dyn(popup_target, p_idx, s_idx, d_idx) ||
							(!drag.active && match_dyn(hovered, p_idx, s_idx, d_idx))
						h_sz := active ? space * 0.44 : space * 0.34
						fill := active ? hot_fill : (is_custom_dyn ? custom_fill : idle_fill)
						bord := active ? hot_border : (is_custom_dyn ? custom_border : idle_border)
						stem_top := dg.cy + space * 0.42
						if dg.handle_y - h_sz > stem_top {
							stem_col :=
								active ? [4]f32{0.96, 0.68, 0.12, 0.75} : (is_custom_dyn ? [4]f32{0.10, 0.62, 0.78, 0.50} : [4]f32{0.20, 0.52, 0.95, 0.38})
							layer.draw_rect(
								l,
								dg.x0 - 0.5,
								stem_top,
								1.0,
								(dg.handle_y - h_sz) - stem_top,
								stem_col,
							)
						}
						draw_handle_box(l, dg.x0, dg.handle_y, h_sz, border_thick, fill, bord)
					}
					else {
						body_active :=
							(drag.active &&
								drag.target.kind == .Dynamic_Body &&
								match_dyn(drag.target, p_idx, s_idx, d_idx)) ||
							(!drag.active &&
								hovered.kind == .Dynamic_Body &&
								match_dyn(hovered, p_idx, s_idx, d_idx))
						start_active :=
							body_active ||
							(drag.active &&
								drag.target.kind == .Dynamic_Start &&
								match_dyn(drag.target, p_idx, s_idx, d_idx)) ||
							(popup_target.kind == .Dynamic_Start &&
								match_dyn(popup_target, p_idx, s_idx, d_idx)) ||
							(!drag.active &&
								hovered.kind == .Dynamic_Start &&
								match_dyn(hovered, p_idx, s_idx, d_idx))
						end_active :=
							body_active ||
							(drag.active &&
								drag.target.kind == .Dynamic_End &&
								match_dyn(drag.target, p_idx, s_idx, d_idx)) ||
							(popup_target.kind == .Dynamic_End &&
								match_dyn(popup_target, p_idx, s_idx, d_idx)) ||
							(!drag.active &&
								hovered.kind == .Dynamic_End &&
								match_dyn(hovered, p_idx, s_idx, d_idx))

						guide_col :=
							(start_active || end_active) ? [4]f32{0.96, 0.68, 0.12, 0.42} : [4]f32{0.20, 0.52, 0.95, 0.22}
						layer.draw_rect(
							l,
							dg.x0,
							dg.cy - 0.5,
							max(1.0, dg.x1 - dg.x0),
							1.0,
							guide_col,
						)

						if dg.starts_on_sys {
							s_custom := abs(dm.start_dx) >= 0.0005 || abs(dm.dy) >= 0.0005
							h_sz := start_active ? space * 0.44 : space * 0.34
							fill := start_active ? hot_fill : (s_custom ? custom_fill : idle_fill)
							bord :=
								start_active ? hot_border : (s_custom ? custom_border : idle_border)
							draw_handle_box(l, dg.x0, dg.handle_y, h_sz, border_thick, fill, bord)
						}
						if dg.ends_on_sys {
							e_custom := abs(dm.end_dx) >= 0.0005 || abs(dm.dy) >= 0.0005
							h_sz := end_active ? space * 0.44 : space * 0.34
							fill := end_active ? hot_fill : (e_custom ? custom_fill : idle_fill)
							bord :=
								end_active ? hot_border : (e_custom ? custom_border : idle_border)
							draw_handle_box(l, dg.x1, dg.handle_y, h_sz, border_thick, fill, bord)
						}
					}
				}
				staff_y += layout.staff_step_y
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
