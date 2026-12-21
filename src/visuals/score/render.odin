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
