package score

import "../layer"
import "../theory"
import "core:fmt"
import "core:strings"

draw_overlay :: proc(
	l: ^layer.Layer,
	s: ^Score,
	atlas: ^layer.Glyph_Atlas,
	sel: Selection,
) {
	layout := compute_score_layout(s, atlas)
	locked_sys: [MAX_SYSTEMS]bool
	// Non-printing padlock icon outside the right margin for locked systems
	for sys_idx in 0 ..< layout.system_count {
		sys := layout.systems[sys_idx]
		if is_system_locked(s, sys, layout.total_measures) {
			locked_sys[sys_idx] = true
			lx := s.page.margin_left + sys.staff_w + 8.0
			ly := sys.y + 2.0
			col := [4]f32{0.92, 0.66, 0.20, 0.92}
			layer.draw_rect_outline(l, lx + 1.5, ly, 6.0, 4.5, 1.4, col)
			layer.draw_rect(l, lx, ly + 3.5, 9.0, 5.5, col)
		}
	}
	// Non-printing break badges above individual unlocked measure boundaries
	for sys_idx in 0 ..< layout.system_count {
		sys := layout.systems[sys_idx]
		for m_idx in sys.start_measure ..< min(len(s.breaks), sys.end_measure) {
			if m_idx <= 0 {
				continue
			}
			brk := s.breaks[m_idx]
			if brk == .Auto {
				continue
			}
			if locked_sys[sys_idx] {
				continue
			}
			if brk == .Force_Next && sys_idx > 0 && locked_sys[sys_idx - 1] {
				continue
			}
			bx, _ := measure_x_and_w(&layout, sys, m_idx)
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
	if !sel.active {
		return
	}
	staves := total_staff_count(s)
	if staves <= 0 || layout.total_measures <= 0 {
		return
	}
	s_lo := clamp(sel.start_staff, 0, staves - 1)
	s_hi := clamp(sel.end_staff, s_lo, staves - 1)
	m_lo := clamp(sel.start_measure, 0, layout.total_measures - 1)
	m_hi := clamp(sel.end_measure, m_lo, layout.total_measures - 1)
	for sys_idx in 0 ..< layout.system_count {
		sys := layout.systems[sys_idx]
		ov_lo := max(sys.start_measure, m_lo)
		ov_hi := min(sys.end_measure - 1, m_hi)
		if ov_lo > ov_hi {
			continue
		}
		x0, _ := measure_x_and_w(&layout, sys, ov_lo)
		x1, w1 := measure_x_and_w(&layout, sys, ov_hi)
		x := x0
		w := (x1 + w1) - x0
		y0 := sys.y + f32(s_lo) * layout.staff_step_y - 4.0
		y1 := sys.y + f32(s_hi) * layout.staff_step_y + layout.staff_h + 4.0
		layer.draw_rect(l, x, y0, w, y1 - y0, {0.20, 0.50, 0.95, 0.22})
	}
}

draw_playhead :: proc(
	l: ^layer.Layer,
	s: ^Score,
	atlas: ^layer.Glyph_Atlas,
	ph: Playhead,
) {
	if !ph.active {
		return
	}
	layout := compute_score_layout(s, atlas)
	sys, ph_x, ok := playhead_world_geometry(s, &layout, atlas, ph)
	if !ok {
		return
	}

	space := layout.space
	em_size := space * 4.0
	disp_transposed := !s.concert_pitch
	bar_x, bar_w := measure_x_and_w(&layout, sys, ph.measure_idx)
	top_y := sys.y - space * 1.4
	bot_y := sys.y + layout.system_h + space * 1.4

	// Subtle tint across the active measure
	layer.draw_rect(
		l,
		bar_x,
		sys.y - space * 0.6,
		bar_w,
		layout.system_h + space * 1.2,
		{0.15, 0.76, 0.45, 0.06},
	)

	// Highlight sounding noteheads in the active measure across all staves
	note_glow := [4]f32{0.14, 0.78, 0.46, 0.28}
	spans: [MAX_VOICE_ENTRIES]Entry_Span
	staff_y := sys.y
	for &part in s.parts {
		for &staff in part.staves {
			if ph.measure_idx < len(staff.measures) {
				sm := &staff.measures[ph.measure_idx]
				cap := theory.measure_capacity(sm.meta)
				cap_f := max(f32(0.03125), theory.rational_to_f32(cap))
				notes_x0, usable_w := measure_notes_bounds(
					&layout,
					&staff,
					part.transpose,
					disp_transposed,
					ph.measure_idx,
					sys,
					atlas,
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

	// Crisp vertical playhead cursor line + top pointer cap
	line_w := max(1.4, space * 0.26)
	ph_col := [4]f32{0.12, 0.74, 0.43, 0.92}
	layer.draw_rect(l, ph_x - line_w * 0.5, top_y, line_w, bot_y - top_y, ph_col)
	cap_r := max(2.8, space * 0.55)
	layer.draw_rect(l, ph_x - cap_r, top_y - cap_r * 0.9, cap_r * 2.0, cap_r * 0.9, ph_col)
	layer.draw_rect(l, ph_x - cap_r * 0.55, top_y, cap_r * 1.1, cap_r * 0.55, ph_col)
}

export_pdf :: proc(s: ^Score, fonts: ^layer.Fonts, path: string) -> bool {
	if len(fonts.music.font_bytes) == 0 {
		return false
	}
	layout := compute_score_layout(s, &fonts.music)
	cmds: [dynamic]layer.Pdf_Cmd
	defer delete(cmds)

	export_layer := layer.Layer {
		space    = .World,
		visible  = true,
		pdf_cmds = &cmds,
	}
	draw_score(&export_layer, s, fonts)

	return layer.write_pdf_document(path, s.page, layout.page_count, cmds[:])
}

export_score_pdf :: proc(s: ^Score, fonts: ^layer.Fonts) {
	b := strings.builder_make()
	defer strings.builder_destroy(&b)

	path := build_score_filename(&b, s.title, ".pdf")
	if export_pdf(s, fonts, path) {
		fmt.printfln("Exported %s", path)
	}
	else {
		fmt.eprintfln("Failed to export %s", path)
	}
}

draw_score :: proc(l: ^layer.Layer, s: ^Score, fonts: ^layer.Fonts) {
	atlas := &fonts.music
	text_atlas := &fonts.text
	layout := compute_score_layout(s, atlas)
	page := s.page
	staff_w := layout.staff_w
	space := layout.space
	em_size := space * 4.0
	line_thick := layout.line_thick
	staff_h := layout.staff_h
	ink := [4]f32{0.08, 0.08, 0.08, 1.0}
	muted_ink := [4]f32{0.22, 0.22, 0.24, 1.0}
	disp_transposed := !s.concert_pitch
	// Score header block (Title, Subtitle, Composer)
	if len(s.title) > 0 {
		title_em: f32 = 20.0
		tw := layer.measure_text(text_atlas, s.title, title_em)
		layer.draw_text(
			l,
			text_atlas,
			s.title,
			(page.width_pt - tw) * 0.5,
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
			(page.width_pt - sw) * 0.5,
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
			page.width_pt - page.margin_right - cw,
			layout.first_staff_y - space * 2.2,
			comp_em,
			ink,
		)
	}
	bar_thick := max(1.0, space * 0.18)
	spans: [MAX_VOICE_ENTRIES]Entry_Span
	for sys_idx in 0 ..< layout.system_count {
		sys := layout.systems[sys_idx]
		staff_y := sys.y
		for &part in s.parts {
			part_top_y := staff_y
			part_staff_count := len(part.staves)
			for &staff in part.staves {
				top_center_y := staff_y + line_thick * 0.5
				for i in 0 ..< 5 {
					y := staff_y + f32(i) * space
					layer.draw_rect(l, page.margin_left, y, sys.staff_w, line_thick, ink)
				}
				layer.draw_rect(l, page.margin_left, staff_y, bar_thick, staff_h, ink)
				for m_idx in sys.start_measure ..< sys.end_measure {
					bx, bw := measure_x_and_w(&layout, sys, m_idx)
					x := bx + bw
					if m_idx == sys.end_measure - 1 {
						x = page.margin_left + sys.staff_w - bar_thick
					}
					layer.draw_rect(l, x, staff_y, bar_thick, staff_h, ink)
				}
				cursor_x := page.margin_left + space * 0.8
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
					bar_x, _ := measure_x_and_w(&layout, sys, m_idx)
					sm := &staff.measures[m_idx]
					d_to_written, c_to_written, cur_key := theory.effective_transposition(
						part.transpose,
						sm.meta.key_sig,
						disp_transposed,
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
							sig_x := bar_x + space * 0.6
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
					notes_x0, usable_w := measure_notes_bounds(
						&layout,
						&staff,
						part.transpose,
						disp_transposed,
						m_idx,
						sys,
						atlas,
					)
					cap := theory.measure_capacity(sm.meta)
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
						bar_acc := theory.bar_accidentals_init(cur_key)
						for e_idx in 0 ..< span_n {
							cx := spans[e_idx].cx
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
							)
						}
					}
				}
				staff_y += layout.staff_step_y
			}
			if part_staff_count > 0 {
				part_bot_y :=
					part_top_y + f32(part_staff_count - 1) * layout.staff_step_y + staff_h
				if part_staff_count > 1 {
					span_h := part_bot_y - part_top_y
					layer.draw_rect(l, page.margin_left, part_top_y, bar_thick, span_h, ink)
					layer.draw_rect(
						l,
						page.margin_left - space * 0.65,
						part_top_y,
						space * 0.32,
						span_h,
						ink,
					)
					for m_idx in sys.start_measure ..< sys.end_measure {
						bx, bw := measure_x_and_w(&layout, sys, m_idx)
						x := bx + bw
						if m_idx == sys.end_measure - 1 {
							x = page.margin_left + sys.staff_w - bar_thick
						}
						layer.draw_rect(l, x, part_top_y, bar_thick, span_h, ink)
					}
				}
				if len(part.name) > 0 {
					abbr_buf: [32]u8
					label :=
						sys_idx == 0 ? part.name : theory.abbreviate_part_name(part.name, abbr_buf[:])
					name_em: f32 = sys_idx == 0 ? 8.5 : 8.0
					label_col := sys_idx == 0 ? ink : muted_ink
					nw := layer.measure_text(text_atlas, label, name_em)
					right_edge :=
						page.margin_left - (part_staff_count > 1 ? space * 1.2 : space * 0.8)
					nx := max(6.0, right_edge - nw)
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
						max(0.0, right_edge - 6.0),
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
	s: ^Score,
	atlas: ^layer.Glyph_Atlas,
	tool: Editor_Tool,
	world_pos: [2]f32,
) {
	layout := compute_score_layout(s, atlas)
	space := layout.space
	em_size := space * 4.0
	target := resolve_note_target(s, atlas, tool, world_pos)
	if target.kind == .None {
		idle_ghost := [4]f32{0.18, 0.48, 0.92, 0.45}
		if tool.is_rest {
			layer.draw_rest(
				l,
				atlas,
				tool.duration,
				0,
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
			)
		}
		return
	}
	ghost_color :=
		target.will_delete ? [4]f32{0.88, 0.30, 0.26, 0.80} : [4]f32{0.18, 0.48, 0.92, 0.78}
	preview_kind, preview_dots := theory.classify_duration(target.effective_dur)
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
	if target.draw_acc && !target.will_delete {
		acc_cp := theory.accidental_glyph(target.written_pitch.alter)
		acc_w := layer.glyph_advance(atlas, acc_cp, em_size)
		layer.draw_glyph(l, atlas, acc_cp, head_x - acc_w - space * 0.25, cy, em_size, ghost_color)
	}
	layer.draw_note_symbol(l, atlas, preview_kind, stem_up, target.cx, cy, space, ghost_color)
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

draw_layout_overlay :: proc(
	l: ^layer.Layer,
	s: ^Score,
	atlas: ^layer.Glyph_Atlas,
	drag: Layout_Drag,
	hovered: Layout_Target,
	popup_target: Layout_Target = {},
) {
	layout := compute_score_layout(s, atlas)
	space := layout.space
	bar_thick := max(1.0, space * 0.18)
	disp_transposed := !s.concert_pitch
	spans: [MAX_VOICE_ENTRIES]Entry_Span

	border_thick := max(0.85, space * 0.16)
	idle_fill := [4]f32{0.96, 0.98, 1.0, 0.94}
	idle_border := [4]f32{0.18, 0.50, 0.94, 0.94}
	custom_fill := [4]f32{0.86, 0.97, 1.0, 0.96}
	custom_border := [4]f32{0.10, 0.62, 0.78, 0.96}
	hot_fill := [4]f32{0.99, 0.74, 0.18, 1.0}
	hot_border := [4]f32{0.52, 0.30, 0.04, 1.0}

	// Active note-handle lateral corridor between its two bounding symbols
	if drag.active &&
	   drag.target.kind == .Note_Handle &&
	   drag.target.sys_idx >= 0 &&
	   drag.target.sys_idx < layout.system_count {
		d_sys := layout.systems[drag.target.sys_idx]
		flat_s := 0
		found_staff := false
		for p_idx in 0 ..< len(s.parts) {
			for s_idx in 0 ..< len(s.parts[p_idx].staves) {
				if p_idx == drag.target.part_idx && s_idx == drag.target.staff_idx {
					found_staff = true
					break
				}
				flat_s += 1
			}
			if found_staff {
				break
			}
		}
		if found_staff {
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

	// Vertical barline handles & subtle interactive strips
	for sys_idx in 0 ..< layout.system_count {
		sys := layout.systems[sys_idx]
		handle_y := barline_handle_y(sys, space)
		for m_idx in sys.start_measure ..< sys.end_measure {
			bx, bw := measure_x_and_w(&layout, sys, m_idx)
			right_x := bx + bw
			line_cx :=
				m_idx == sys.end_measure - 1 ? (s.page.margin_left + sys.staff_w - bar_thick * 0.5) : (right_x + bar_thick * 0.5)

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
			is_custom :=
				(m_idx < len(s.measure_weights) &&
					s.measure_weights[m_idx] > 0.0 &&
					abs(s.measure_weights[m_idx] - 1.0) >= 0.0005) ||
				(m_idx == sys.end_measure - 1 &&
						sys_idx < len(s.sys_widths) &&
						s.sys_widths[sys_idx] > 0.0 &&
						abs(s.sys_widths[sys_idx] - 1.0) >= 0.0005)

			highlight := is_hovered || is_popup
			strip_w := highlight ? max(2.2, space * 0.36) : max(1.4, space * 0.24)
			strip_col :=
				highlight ? [4]f32{0.98, 0.70, 0.14, 0.65} : (is_dragged ? [4]f32{0.20, 0.52, 0.95, 0.28} : [4]f32{0.20, 0.52, 0.95, 0.18})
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

	// Live barline drag preview (notes inside stay stationary until mouse release)
	if drag.active &&
	   drag.target.kind == .Barline &&
	   drag.target.sys_idx >= 0 &&
	   drag.target.sys_idx < layout.system_count {
		d_sys := layout.systems[drag.target.sys_idx]
		handle_y := barline_handle_y(d_sys, space)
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

	// Individual note handles floating directly above each staff/note
	for sys_idx in 0 ..< layout.system_count {
		sys := layout.systems[sys_idx]
		staff_y := sys.y
		for &part, p_idx in s.parts {
			for &staff, s_idx in part.staves {
				for m_idx in sys.start_measure ..< min(len(staff.measures), sys.end_measure) {
					sm := &staff.measures[m_idx]
					notes_x0, usable_w := measure_notes_bounds(
						&layout,
						&staff,
						part.transpose,
						disp_transposed,
						m_idx,
						sys,
						atlas,
					)
					d_to_written, c_to_written, written_key := theory.effective_transposition(
						part.transpose,
						sm.meta.key_sig,
						disp_transposed,
					)
					cap := theory.measure_capacity(sm.meta)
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
							written_key,
							d_to_written,
							c_to_written,
							atlas,
							spans[:],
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
								d_to_written,
								c_to_written,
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

							// Subtle vertical leader line connecting the floating handle box toward the note/staff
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
				staff_y += layout.staff_step_y
			}
		}
	}
}

