package score

import "../layer"
import "../theory"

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

				// Slur & portamento reposition handles on this staff
				for pm, pr_idx in staff.phrases {
					pg := compute_phrase_system_geometry(
						s,
						layout,
						atlas,
						p_idx,
						s_idx,
						sys_idx,
						staff_y,
						pm,
					)
					if !pg.visible {
						continue
					}
					match_phr :: proc(
						t: Layout_Target,
						p_i, s_i, pr_i: int,
					) -> bool {
						return is_phrase_layout_kind(t.kind) &&
						       t.part_idx == p_i &&
						       t.staff_idx == s_i &&
						       t.phrase_idx == pr_i
					}
					body_active :=
						(drag.active &&
							drag.target.kind == .Phrase_Body &&
							match_phr(drag.target, p_idx, s_idx, pr_idx)) ||
						(!drag.active &&
							hovered.kind == .Phrase_Body &&
							match_phr(hovered, p_idx, s_idx, pr_idx))
					start_active :=
						body_active ||
						(drag.active &&
							drag.target.kind == .Phrase_Start &&
							match_phr(drag.target, p_idx, s_idx, pr_idx)) ||
						(popup_target.kind == .Phrase_Start &&
							match_phr(popup_target, p_idx, s_idx, pr_idx)) ||
						(!drag.active &&
							hovered.kind == .Phrase_Start &&
							match_phr(hovered, p_idx, s_idx, pr_idx))
					end_active :=
						body_active ||
						(drag.active &&
							drag.target.kind == .Phrase_End &&
							match_phr(drag.target, p_idx, s_idx, pr_idx)) ||
						(popup_target.kind == .Phrase_End &&
							match_phr(popup_target, p_idx, s_idx, pr_idx)) ||
						(!drag.active &&
							hovered.kind == .Phrase_End &&
							match_phr(hovered, p_idx, s_idx, pr_idx))

					guide_col :=
						(start_active || end_active) ? [4]f32{0.96, 0.68, 0.12, 0.42} : [4]f32{0.20, 0.52, 0.95, 0.22}
					layer.draw_line(l, pg.x0, pg.y0, pg.x1, pg.y1, 1.0, guide_col)

					if pg.starts_on_sys {
						s_custom := abs(pm.start_dx) >= 0.0005 || abs(pm.dy) >= 0.0005
						h_sz := start_active ? space * 0.44 : space * 0.34
						fill := start_active ? hot_fill : (s_custom ? custom_fill : idle_fill)
						bord :=
							start_active ? hot_border : (s_custom ? custom_border : idle_border)
						draw_handle_box(l, pg.x0, pg.y0, h_sz, border_thick, fill, bord)
					}
					if pg.ends_on_sys {
						e_custom := abs(pm.end_dx) >= 0.0005 || abs(pm.dy) >= 0.0005
						h_sz := end_active ? space * 0.44 : space * 0.34
						fill := end_active ? hot_fill : (e_custom ? custom_fill : idle_fill)
						bord :=
							end_active ? hot_border : (e_custom ? custom_border : idle_border)
						draw_handle_box(l, pg.x1, pg.y1, h_sz, border_thick, fill, bord)
					}
				}
				staff_y += layout.staff_step_y
			}
		}
	}
}
