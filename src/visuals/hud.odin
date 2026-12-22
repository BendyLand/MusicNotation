package visuals

import "core:fmt"
import "layer"
import "score"
import "theory"

draw_marquee :: proc(l: ^layer.Layer, x0, y0, x1, y1: f32) {
	rx := min(x0, x1)
	ry := min(y0, y1)
	rw := abs(x1 - x0)
	rh := abs(y1 - y0)
	if rw <= 0.0 || rh <= 0.0 {
		return
	}
	r := layer.Rect{rx, ry, rw, rh}
	layer.draw_rect(l, r, {0.22, 0.54, 0.96, 0.14})
	layer.draw_rect_outline(l, r, 1.0, {0.28, 0.60, 1.0, 0.85})
}

draw_status_bar :: proc(
	l: ^layer.Layer,
	s: ^score.Score,
	layout: ^score.Score_Layout,
	fonts: ^layer.Fonts,
	tool: score.Editor_Tool,
	sel: score.Selection,
	is_playing: bool,
	playhead: score.Playhead,
	win_w, win_h: f32,
) {
	text_atlas := &fonts.text
	total_bars := score.measure_count(s)
	iso_idx, is_iso := score.isolated_part_index(s)
	sys_locked := false
	if sel.active && s.view_mode != .Scroll {
		if sys_idx, ok := score.find_system_index_for_measure(layout, sel.start_measure); ok {
			sys := layout.systems[sys_idx]
			sys_locked = score.is_system_range_locked(
				score.active_breaks(s),
				sys.start_measure,
				sys.end_measure,
				layout.total_measures,
			)
		}
	}
	_, sel_wp, _, _, _, has_sel_note := score.selected_note_info(s, tool.sel_note)
	note_sel_active := tool.mode == .Note_Select && has_sel_note
	sel_note_artic := note_sel_active ? score.selected_note_articulation(s, tool.sel_note) : .None

	// Bottom status bar
	status_y := win_h - layer.STATUS_H
	layer.draw_rect(l, 0, status_y, win_w, layer.STATUS_H, {0.14, 0.15, 0.17, 0.96})
	status_buf: [256]u8
	tool_names := [score.Edit_Mode]string {
		.Select       = "Select",
		.Note_Entry   = "Note Entry",
		.Note_Select  = "Note Selected",
		.Erase        = "Eraser",
		.Layout       = "Reposition",
		.Dynamics     = "Dynamics",
		.Articulation = "Articulations",
		.Phrase       = "Slur / Phrase",
	}
	mode_str := is_playing ? "Playing" : tool_names[tool.mode]
	base_pitch_str := s.concert_pitch ? "Concert" : "Transposed"
	view_tag_buf: [64]u8
	pitch_str := base_pitch_str
	if is_iso {
		iso_name := len(s.parts[iso_idx].name) > 0 ? s.parts[iso_idx].name : "Part"
		pitch_str = fmt.bprintf(view_tag_buf[:], "Part: %s, %s", iso_name, base_pitch_str)
	}
	status_str: string
	if playhead.active {
		status_str = fmt.bprintf(
			status_buf[:],
			"Playing [%s]  |  Bar %d/%d, Beat %d  |  Space: Stop  |  C: Pitch",
			pitch_str,
			playhead.measure_idx + 1,
			total_bars,
			playhead.beat_num,
		)
	}
	else if note_sel_active {
		p_buf: [16]u8
		pname := theory.format_pitch_name(p_buf[:], sel_wp)
		tie_s, tie_e := score.selected_note_tie_state(s, tool.sel_note)
		tie_tag := (tie_s && tie_e) ? " ~both~" : (tie_s ? "~" : (tie_e ? " (tied)" : ""))
		if sel_note_artic != .None {
			status_str = fmt.bprintf(
				status_buf[:],
				"Note [%s%s, %s, Bar %d]  |  Up/Down: Pitch  |  -/N/=: Acc  |  T: Tie  |  A: Artic  |  Del: Erase",
				pname,
				tie_tag,
				theory.articulation_label(sel_note_artic),
				tool.sel_note.measure_idx + 1,
			)
		}
		else {
			status_str = fmt.bprintf(
				status_buf[:],
				"Note [%s%s, Bar %d]  |  Up/Down: Pitch (Shift: Oct)  |  -/N/=: Acc  |  T: Tie  |  A: Artic  |  Del: Erase",
				pname,
				tie_tag,
				tool.sel_note.measure_idx + 1,
			)
		}
	}
	else if tool.mode == .Erase {
		status_str = fmt.bprintf(
			status_buf[:],
			"Eraser [%s]  |  Click or drag placed notes to remove  |  E / Esc: Exit",
			pitch_str,
		)
	}
	else if tool.mode == .Layout {
		status_str = fmt.bprintf(
			status_buf[:],
			"Reposition [%s]  |  Drag barlines, notes, or dynamics  |  Right/Dbl-Click Box: Coords & Style  |  Del: Reset  |  M: Exit",
			pitch_str,
		)
	}
	else if tool.mode == .Dynamics {
		act_dyn := tool.dyn_kind != .None ? tool.dyn_kind : .MF
		hint := theory.dynamic_is_spanner(act_dyn) ? "Click/Drag range below staff" : "Click note/beat to place"
		status_str = fmt.bprintf(
			status_buf[:],
			"Dynamics [%s]  |  %s  |  D: Picker  |  Del: Remove  |  Esc: Exit",
			theory.dynamic_label(act_dyn),
			hint,
		)
	}
	else if tool.mode == .Articulation {
		act_art := tool.artic_kind != .None ? tool.artic_kind : .Accent
		status_str = fmt.bprintf(
			status_buf[:],
			"Articulations [%s]  |  Click placed notes to apply/toggle  |  A: Picker  |  Del: Remove  |  Esc: Exit",
			theory.articulation_label(act_art),
		)
	}
	else if tool.mode == .Phrase {
		act_phr := tool.phrase_kind != .None ? tool.phrase_kind : .Slur
		status_str = fmt.bprintf(
			status_buf[:],
			"Slurs & Phrase [%s]  |  Click/Drag across notes to connect  |  S: Picker  |  Del: Remove  |  Esc: Exit",
			theory.phrase_label(act_phr),
		)
	}
	else if sel.active {
		lock_str := sys_locked ? " [Locked]" : ""
		is_sub := score.selection_is_submeasure(s, sel)
		beat_buf: [32]u8
		beat_tag := ""
		if is_sub && sel.start_measure == sel.end_measure {
			sb, eb := score.selection_beat_bounds(s, sel)
			meta := score.measure_meta_at(s, sel.start_measure)
			beat_tag = theory.format_beat_range(beat_buf[:], sb, eb, meta.time_sig)
		}
		if sel.start_measure == sel.end_measure && sel.start_staff == sel.end_staff {
			p_idx, _, p_ok := score.staff_at_flat_index(s, sel.start_staff)
			part_name := p_ok ? s.parts[p_idx].name : ""
			tr_tag := p_ok ? theory.transposition_tag(s.parts[p_idx].transpose) : ""
			if len(beat_tag) > 0 && len(tr_tag) > 0 {
				status_str = fmt.bprintf(
					status_buf[:],
					"%s [%s]  |  Bar %d/%d, %s (%s, %s)%s  |  B: Barline  |  Space: Play  |  Del: Clear",
					mode_str,
					pitch_str,
					sel.start_measure + 1,
					total_bars,
					beat_tag,
					part_name,
					tr_tag,
					lock_str,
				)
			}
			else if len(beat_tag) > 0 {
				status_str = fmt.bprintf(
					status_buf[:],
					"%s [%s]  |  Bar %d/%d, %s (%s)%s  |  B: Barline  |  Space: Play  |  Del: Clear",
					mode_str,
					pitch_str,
					sel.start_measure + 1,
					total_bars,
					beat_tag,
					part_name,
					lock_str,
				)
			}
			else if len(tr_tag) > 0 {
				status_str = fmt.bprintf(
					status_buf[:],
					"%s [%s]  |  Bar %d/%d (%s, %s)%s  |  B: Barline  |  Space: Play  |  Del: Clear",
					mode_str,
					pitch_str,
					sel.start_measure + 1,
					total_bars,
					part_name,
					tr_tag,
					lock_str,
				)
			}
			else {
				status_str = fmt.bprintf(
					status_buf[:],
					"%s [%s]  |  Bar %d/%d (%s)%s  |  B: Barline  |  Space: Play  |  Del: Clear",
					mode_str,
					pitch_str,
					sel.start_measure + 1,
					total_bars,
					part_name,
					lock_str,
				)
			}
		}
		else if sel.start_measure == sel.end_measure && len(beat_tag) > 0 {
			staff_cnt := sel.end_staff - sel.start_staff + 1
			status_str = fmt.bprintf(
				status_buf[:],
				"%s [%s]  |  Bar %d/%d, %s (%d %s)%s  |  B: Barline  |  Space: Play  |  Del: Clear",
				mode_str,
				pitch_str,
				sel.start_measure + 1,
				total_bars,
				beat_tag,
				staff_cnt,
				staff_cnt == 1 ? "staff" : "staves",
				lock_str,
			)
		}
		else {
			staff_cnt := sel.end_staff - sel.start_staff + 1
			status_str = fmt.bprintf(
				status_buf[:],
				"%s [%s]  |  Bars %d-%d/%d (%d %s)%s  |  B: Barline  |  Space: Play  |  Del: Clear",
				mode_str,
				pitch_str,
				sel.start_measure + 1,
				sel.end_measure + 1,
				total_bars,
				staff_cnt,
				staff_cnt == 1 ? "staff" : "staves",
				lock_str,
			)
		}
	}
	else {
		if s.view_mode == .Scroll {
			status_str = fmt.bprintf(
				status_buf[:],
				"%s [%s]  |  %d Bars, Scroll View  |  W: View  |  V: Parts  |  M: Reposition  |  Space: Play  |  C: Pitch",
				mode_str,
				pitch_str,
				total_bars,
			)
		}
		else if s.view_mode == .Page_Horizontal {
			status_str = fmt.bprintf(
				status_buf[:],
				"%s [%s]  |  %d Bars, %d Pages (Horiz)  |  W: View  |  V: Parts  |  M: Reposition  |  Space: Play  |  C: Pitch",
				mode_str,
				pitch_str,
				total_bars,
				layout.page_count,
			)
		}
		else {
			status_str = fmt.bprintf(
				status_buf[:],
				"%s [%s]  |  %d Bars, %d Pages  |  W: View  |  V: Parts  |  M: Reposition  |  Space: Play  |  C: Pitch",
				mode_str,
				pitch_str,
				total_bars,
				layout.page_count,
			)
		}
	}
	by := layer.text_baseline_in_rect(text_atlas, status_y, layer.STATUS_H, 12.0)
	layer.draw_text(l, text_atlas, status_str, 10.0, by, 12.0, {0.72, 0.75, 0.80, 1.0})
}

draw_canvas_scrollbars :: proc(
	l: ^layer.Layer,
	sb: Canvas_Scrollbars,
	drag_axis, hover_axis: Scrollbar_Axis,
) {
	track_col := [4]f32{0.10, 0.11, 0.14, 0.72}
	idle_thumb := [4]f32{0.42, 0.60, 0.86, 0.78}
	hov_thumb := [4]f32{0.50, 0.70, 0.96, 0.92}
	act_thumb := [4]f32{0.28, 0.58, 0.98, 1.0}

	if sb.has_h {
		layer.draw_rect(l, sb.h_track, track_col)
		col :=
			drag_axis == .Horizontal ? act_thumb : (hover_axis == .Horizontal ? hov_thumb : idle_thumb)
		layer.draw_rect(l, sb.h_thumb, col)
	}
	if sb.has_v {
		layer.draw_rect(l, sb.v_track, track_col)
		col :=
			drag_axis == .Vertical ? act_thumb : (hover_axis == .Vertical ? hov_thumb : idle_thumb)
		layer.draw_rect(l, sb.v_thumb, col)
	}
}
