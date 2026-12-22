package score

import "../layer"
import "../theory"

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
		sys_right_x := sys.x + sys.staff_w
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
									min_x       = sys.x,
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
									hi_x := dg.ends_on_sys ? max(sys.x, dg.x1 - space * 1.4) : (sys_right_x - space * 1.4)
									best_target = Layout_Target {
										kind        = .Dynamic_Start,
										sys_idx     = sys_idx,
										part_idx    = p_idx,
										staff_idx   = s_idx,
										measure_idx = dm.start_measure,
										dynamic_idx = d_idx,
										x           = dg.x0,
										y           = dg.handle_y,
										min_x       = sys.x,
										max_x       = max(sys.x, hi_x),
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
				// Slur & portamento handle boxes on this staff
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
					if pg.starts_on_sys {
						dx := abs(world_pos.x - pg.x0)
						dy := abs(world_pos.y - pg.y0)
						if dx <= box_tol && dy <= box_tol {
							dist_sq := dx * dx + dy * dy
							if dist_sq < best_dist_sq {
								best_dist_sq = dist_sq
								hi_x := pg.ends_on_sys ? max(sys.x, pg.x1 - space * 1.4) : (sys_right_x - space * 1.4)
								best_target = Layout_Target {
									kind        = .Phrase_Start,
									sys_idx     = sys_idx,
									part_idx    = p_idx,
									staff_idx   = s_idx,
									measure_idx = pm.start_measure,
									phrase_idx  = pr_idx,
									x           = pg.x0,
									y           = pg.y0,
									min_x       = sys.x,
									max_x       = max(sys.x, hi_x),
									min_y       = pg.min_y,
									max_y       = pg.max_y,
								}
							}
						}
					}
					if pg.ends_on_sys {
						dx := abs(world_pos.x - pg.x1)
						dy := abs(world_pos.y - pg.y1)
						if dx <= box_tol && dy <= box_tol {
							dist_sq := dx * dx + dy * dy
							if dist_sq < best_dist_sq {
								best_dist_sq = dist_sq
								lo_x := pg.starts_on_sys ? min(sys_right_x, pg.x0 + space * 1.4) : (sys.music_x0 + space * 1.4)
								best_target = Layout_Target {
									kind        = .Phrase_End,
									sys_idx     = sys_idx,
									part_idx    = p_idx,
									staff_idx   = s_idx,
									measure_idx = pm.end_measure,
									phrase_idx  = pr_idx,
									x           = pg.x1,
									y           = pg.y1,
									min_x       = lo_x,
									max_x       = max(lo_x, sys_right_x + space * 0.5),
									min_y       = pg.min_y,
									max_y       = pg.max_y,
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
			sys_right_x := sys.x + sys.staff_w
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
		sys_right_x := sys.x + sys.staff_w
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
									min_x       = sys.x + (world_pos.x - dg.x0),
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
								left_room := dg.x0 - sys.x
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

	// Hit-test slur / portamento bodies directly for 2D dragging
	best_phr := Layout_Target{}
	best_phr_dist_sq := max(f32)
	for sys_idx in 0 ..< layout.system_count {
		sys := layout.systems[sys_idx]
		if world_pos.y < sys.y - space * 8.5 ||
		   world_pos.y > sys.y + layout.system_h + space * 8.5 {
			continue
		}
		sys_right_x := sys.x + sys.staff_w
		staff_y := sys.y
		p_lo, p_hi := visible_part_range(s)
		for p_idx in p_lo ..< p_hi {
			part := &s.parts[p_idx]
			for &staff, s_idx in part.staves {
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
					if !pg.visible || world_pos.x < pg.x0 + space * 0.3 || world_pos.x > pg.x1 - space * 0.3 {
						continue
					}
					u := clamp((world_pos.x - pg.x0) / max(1.0, pg.x1 - pg.x0), 0.0, 1.0)
					chord_y := pg.y0 + (pg.y1 - pg.y0) * u
					arc_y := chord_y
					if !pg.is_portamento {
						bulge := 4.0 * u * (1.0 - u) * pg.arch_h
						arc_y = pg.above ? (chord_y - bulge) : (chord_y + bulge)
					}
					dy := abs(world_pos.y - arc_y)
					if dy <= space * 0.95 {
						dist_sq := dy * dy
						if dist_sq < best_phr_dist_sq {
							best_phr_dist_sq = dist_sq
							left_room := pg.x0 - sys.x
							right_room := (sys_right_x + space * 0.5) - pg.x1
							best_phr = Layout_Target {
								kind        = .Phrase_Body,
								sys_idx     = sys_idx,
								part_idx    = p_idx,
								staff_idx   = s_idx,
								measure_idx = pm.start_measure,
								phrase_idx  = pr_idx,
								x           = world_pos.x,
								y           = world_pos.y,
								min_x       = world_pos.x - max(0.0, left_room),
								max_x       = world_pos.x + max(0.0, right_room),
								min_y       = pg.min_y + (world_pos.y - pg.y0),
								max_y       = pg.max_y + (world_pos.y - pg.y0),
							}
						}
					}
				}
				staff_y += layout.staff_step_y
			}
		}
	}
	if best_phr.kind != .None {
		return best_phr
	}

	bar_tol := space * 1.15
	for sys_idx in 0 ..< layout.system_count {
		sys := layout.systems[sys_idx]
		bhy := barline_handle_y(sys.y, space)
		if world_pos.y < bhy - space * 0.6 ||
		   world_pos.y > sys.y + layout.system_h + space * 1.0 {
			continue
		}
		sys_right_x := sys.x + sys.staff_w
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
