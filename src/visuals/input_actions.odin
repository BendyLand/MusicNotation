package visuals

import "core:fmt"
import "layer"
import "score"
import "theory"
import win "window"

reset_editor_interaction :: proc(s: ^score.Score, drag: ^Drag_State) {
	score.cancel_layout_drag(s, &drag.layout)
	score.cancel_dynamic_drag(&drag.dyn_drag)
	score.cancel_phrase_drag(&drag.phrase_drag)
	popup_close(&drag.popup)
	drag.popup_target = {}
	drag.popup_style_target = .None
	drag.left_down = false
	drag.marquee = false
	drag.erasing = false
	drag.scroll_drag = .None
	drag.scroll_grab_off = 0.0
}

@(private)
switch_score_view_mode :: proc(
	s: ^score.Score,
	fonts: ^layer.Fonts,
	cam: ^layer.Camera,
	sel: ^score.Selection,
	tool: ^score.Editor_Tool,
	drag: ^Drag_State,
	next_view: score.View_Mode,
	win_w, win_h: f32,
) -> bool {
	if s.view_mode == next_view {
		return false
	}
	old_layout := score.compute_score_layout(s, &fonts.music)
	old_cam := cam^
	reset_editor_interaction(s, drag)
	score.set_view_mode(s, next_view)
	new_layout := score.compute_score_layout(s, &fonts.music)
	cam^ = refit_camera_for_view_switch(
		s,
		&old_layout,
		&new_layout,
		old_cam,
		sel^,
		tool^,
		win_w,
		win_h,
	)
	return true
}

@(private)
populate_selected_note_preview :: proc(
	s: ^score.Score,
	sn: score.Selected_Note,
	res: ^Editor_Event_Result,
) {
	if cp, _, _, dur, beat, ok := score.selected_note_info(s, sn); ok {
		res.preview_note = true
		res.preview_pitch = cp
		res.preview_dur = dur
		res.preview_part_idx = sn.part_idx
		res.preview_staff = sn.staff_idx
		res.preview_measure = sn.measure_idx
		res.preview_beat = beat
		res.preview_artic = score.selected_note_articulation(s, sn)
	}
}

set_editor_mode :: proc(
	s: ^score.Score,
	tool: ^score.Editor_Tool,
	sel: ^score.Selection,
	drag: ^Drag_State,
	next_mode: score.Edit_Mode,
) {
	reset_editor_interaction(s, drag)
	tool.mode = next_mode
	if next_mode != .Note_Select {
		tool.sel_note = {}
	}
	if next_mode != .Select {
		sel^ = {}
	}
}

open_target_popup :: proc(
	drag: ^Drag_State,
	s: ^score.Score,
	layout: ^score.Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	target: score.Layout_Target,
) -> bool {
	metrics, ok := score.layout_target_metrics(s, layout, atlas, target)
	if !ok {
		return false
	}
	title_buf: [64]u8
	title_str: string
	is_dyn := score.is_dynamic_layout_kind(target.kind)
	is_phr := score.is_phrase_layout_kind(target.kind)
	if is_phr {
		plabel := "Slur"
		if pm_ptr, pm_ok := score.lookup_phrase(
			s,
			target.part_idx,
			target.staff_idx,
			target.phrase_idx,
		); pm_ok {
			plabel = theory.phrase_label(pm_ptr.kind)
		}
		#partial switch target.kind {
		case .Phrase_Start:
			title_str = fmt.bprintf(
				title_buf[:],
				"%s Start (Bar %d)",
				plabel,
				target.measure_idx + 1,
			)
		case .Phrase_End:
			title_str = fmt.bprintf(
				title_buf[:],
				"%s End (Bar %d)",
				plabel,
				target.measure_idx + 1,
			)
		case:
			title_str = fmt.bprintf(
				title_buf[:],
				"%s Offset (Bar %d)",
				plabel,
				target.measure_idx + 1,
			)
		}
	}
	else if is_dyn {
		dlabel := "Dynamic"
		if dm_ptr, dm_ok := score.lookup_dynamic(
			s,
			target.part_idx,
			target.staff_idx,
			target.dynamic_idx,
		); dm_ok {
			dlabel = theory.dynamic_label(dm_ptr.kind)
		}
		#partial switch target.kind {
		case .Dynamic_Start:
			title_str = fmt.bprintf(
				title_buf[:],
				"%s Start (Bar %d)",
				dlabel,
				target.measure_idx + 1,
			)
		case .Dynamic_End:
			title_str = fmt.bprintf(
				title_buf[:],
				"%s End (Bar %d)",
				dlabel,
				target.measure_idx + 1,
			)
		case:
			title_str = fmt.bprintf(
				title_buf[:],
				"%s Offset (Bar %d)",
				dlabel,
				target.measure_idx + 1,
			)
		}
	}
	else if target.kind == .Note_Handle {
		title_str = fmt.bprintf(
			title_buf[:],
			"Note Position (Bar %d, #%d)",
			target.measure_idx + 1,
			target.entry_idx + 1,
		)
	}
	else {
		title_str = fmt.bprintf(
			title_buf[:],
			"Bar %d Barline / Width",
			target.measure_idx + 1,
		)
	}
	drag.popup_target = target
	is_barline := target.kind == .Barline
	drag.popup_style_target = is_barline ? .Layout_Barline : .None
	cur_style := is_barline ? score.barline_style_at(s, target.measure_idx) : .Single_Thin
	if is_barline && target.measure_idx == -1 {
		popup_open_style_picker(
			&drag.popup,
			"Opening Barline (Bar 1)",
			cur_style,
			metrics.world_pos,
			false,
		)
		return true
	}
	popup_open(
		&drag.popup,
		title_str,
		metrics.cur_val,
		metrics.default_val,
		metrics.min_val,
		metrics.max_val,
		metrics.world_pos,
		is_barline,
		cur_style,
		metrics.has_y,
		metrics.cur_val_y,
		metrics.default_val_y,
		metrics.min_val_y,
		metrics.max_val_y,
		is_dyn || is_phr,
	)
	return true
}

@(private)
open_barline_picker_menu :: proc(
	drag: ^Drag_State,
	s: ^score.Score,
	atlas: ^layer.Glyph_Atlas,
	cam: layer.Camera,
	sel: ^score.Selection,
	tool: ^score.Editor_Tool,
	from_toolbar: bool,
	win_w, win_h: f32,
) -> bool {
	if !from_toolbar && tool.mode == .Layout {
		mouse := win.mouse_pos()
		if mouse.y > layer.TOOLBAR_H && mouse.y < win_h - layer.STATUS_H {
			layout := score.compute_score_layout(s, atlas)
			world := layer.screen_to_world(cam, win_w, win_h, mouse)
			target := score.resolve_layout_target(s, &layout, atlas, world)
			if target.kind == .Barline {
				score.cancel_layout_drag(s, &drag.layout)
				if metrics, ok := score.layout_target_metrics(s, &layout, atlas, target); ok {
					title_buf: [64]u8
					title_str :=
						target.measure_idx == -1 ? "Opening Barline (Bar 1)" : fmt.bprintf(title_buf[:], "Select Barline (Bar %d)", target.measure_idx + 1)
					drag.popup_target = target
					drag.popup_style_target = .Layout_Barline
					popup_open_style_picker(
						&drag.popup,
						title_str,
						score.barline_style_at(s, target.measure_idx),
						metrics.world_pos,
						false,
					)
					return true
				}
			}
			if sys_i, _, _, _, m_idx, _, ok := score.locate_measure_at_world(
				s,
				&layout,
				world,
				layout.space * 3.0,
			); ok {
				score.cancel_layout_drag(s, &drag.layout)
				bx, bw := score.measure_x_and_w(&layout, m_idx)
				bhy := score.barline_handle_y(layout.systems[sys_i].y, layout.space)
				bar_target := score.Layout_Target {
					kind        = .Barline,
					sys_idx     = sys_i,
					measure_idx = m_idx,
					x           = bx + bw,
					y           = bhy,
				}
				title_buf: [64]u8
				title_str := fmt.bprintf(title_buf[:], "Select Barline (Bar %d)", m_idx + 1)
				drag.popup_target = bar_target
				drag.popup_style_target = .Layout_Barline
				popup_open_style_picker(
					&drag.popup,
					title_str,
					score.barline_style_at(s, m_idx),
					{bx + bw, bhy},
					false,
				)
				return true
			}
		}
	}

	total_bars := score.measure_count(s)
	if total_bars <= 0 {
		return false
	}
	if !sel.active {
		if tool.mode != .Select {
			set_editor_mode(s, tool, sel, drag, .Select)
		}
		staves := max(1, score.total_staff_count(s))
		sel^ = score.Selection {
			active        = true,
			start_staff   = 0,
			end_staff     = staves - 1,
			start_measure = 0,
			end_measure   = 0,
		}
	}
	else {
		reset_editor_interaction(s, drag)
	}

	title_buf: [64]u8
	title_str: string
	if sel.start_measure == sel.end_measure {
		title_str = fmt.bprintf(title_buf[:], "Select Barline (Bar %d)", sel.start_measure + 1)
	}
	else {
		title_str = fmt.bprintf(
			title_buf[:],
			"Select Barline (Bars %d-%d)",
			sel.start_measure + 1,
			sel.end_measure + 1,
		)
	}
	drag.popup_target = {}
	drag.popup_style_target = .Selection
	popup_open_style_picker(
		&drag.popup,
		title_str,
		score.selection_barline_preview(s, sel^),
		{BTN_BARLINE_X + BTN_SIZE * 0.5, BTN_ROW2_Y + BTN_SIZE + 4.0},
		true,
	)
	return true
}

@(private)
open_dynamics_picker_menu :: proc(
	drag: ^Drag_State,
	s: ^score.Score,
	sel: ^score.Selection,
	tool: ^score.Editor_Tool,
) -> bool {
	if score.measure_count(s) <= 0 {
		return false
	}
	score.cancel_layout_drag(s, &drag.layout)
	score.cancel_dynamic_drag(&drag.dyn_drag)
	drag.popup_target = {}
	drag.popup_style_target = .None

	has_sel := sel.active && tool.mode == .Select
	cur_dyn: theory.Dynamic_Kind = tool.dyn_kind != .None ? tool.dyn_kind : .MF
	title_buf: [64]u8
	title_str: string
	if has_sel {
		sel_dyn := score.selection_dynamic_preview(s, sel^)
		if sel_dyn != .None {
			cur_dyn = sel_dyn
		}
		if sel.start_measure == sel.end_measure {
			if score.selection_is_submeasure(s, sel^) {
				b_buf: [32]u8
				sb, eb := score.selection_beat_bounds(s, sel^)
				meta := score.measure_meta_at(s, sel.start_measure)
				btag := theory.format_beat_range(b_buf[:], sb, eb, meta.time_sig)
				title_str = fmt.bprintf(title_buf[:], "Dynamics (Bar %d, %s)", sel.start_measure + 1, btag)
			}
			else {
				title_str = fmt.bprintf(title_buf[:], "Dynamics (Bar %d)", sel.start_measure + 1)
			}
		}
		else {
			title_str = fmt.bprintf(
				title_buf[:],
				"Dynamics (Bars %d-%d)",
				sel.start_measure + 1,
				sel.end_measure + 1,
			)
		}
	}
	else {
		title_str = "Select Dynamic / Marking"
	}

	popup_open_dynamic_picker(
		&drag.popup,
		title_str,
		cur_dyn,
		{BTN_DYNAMICS_X + BTN_SIZE * 0.5, BTN_ROW2_Y + BTN_SIZE + 4.0},
		true,
		has_sel,
	)
	return true
}

@(private)
open_articulation_picker_menu :: proc(
	drag: ^Drag_State,
	s: ^score.Score,
	sel: ^score.Selection,
	tool: ^score.Editor_Tool,
) -> bool {
	if score.measure_count(s) <= 0 {
		return false
	}
	score.cancel_layout_drag(s, &drag.layout)
	score.cancel_dynamic_drag(&drag.dyn_drag)
	drag.popup_target = {}
	drag.popup_style_target = .None

	has_sel := sel.active && tool.mode == .Select
	cur_art: theory.Articulation_Kind = .None
	title_buf: [64]u8
	title_str: string

	if tool.mode == .Note_Select && tool.sel_note.active {
		cur_art = score.selected_note_articulation(s, tool.sel_note)
		title_str = fmt.bprintf(
			title_buf[:],
			"Note Articulation (Bar %d)",
			tool.sel_note.measure_idx + 1,
		)
	}
	else if tool.mode == .Note_Entry {
		cur_art = tool.articulation
		title_str = "Note Entry Articulation"
	}
	else if has_sel {
		cur_art = score.selection_articulation_preview(s, sel^)
		if sel.start_measure == sel.end_measure {
			if score.selection_is_submeasure(s, sel^) {
				b_buf: [32]u8
				sb, eb := score.selection_beat_bounds(s, sel^)
				meta := score.measure_meta_at(s, sel.start_measure)
				btag := theory.format_beat_range(b_buf[:], sb, eb, meta.time_sig)
				title_str = fmt.bprintf(title_buf[:], "Articulations (Bar %d, %s)", sel.start_measure + 1, btag)
			}
			else {
				title_str = fmt.bprintf(title_buf[:], "Articulations (Bar %d)", sel.start_measure + 1)
			}
		}
		else {
			title_str = fmt.bprintf(
				title_buf[:],
				"Articulations (Bars %d-%d)",
				sel.start_measure + 1,
				sel.end_measure + 1,
			)
		}
	}
	else {
		cur_art = tool.artic_kind != .None ? tool.artic_kind : .Accent
		title_str = "Select Articulation Symbol"
	}

	popup_open_articulation_picker(
		&drag.popup,
		title_str,
		cur_art,
		{BTN_ARTIC_X + BTN_SIZE * 0.5, BTN_ROW2_Y + BTN_SIZE + 4.0},
		true,
		has_sel,
	)
	return true
}

@(private)
open_phrase_picker_menu :: proc(
	drag: ^Drag_State,
	s: ^score.Score,
	sel: ^score.Selection,
	tool: ^score.Editor_Tool,
) -> bool {
	if score.measure_count(s) <= 0 {
		return false
	}
	score.cancel_layout_drag(s, &drag.layout)
	score.cancel_dynamic_drag(&drag.dyn_drag)
	score.cancel_phrase_drag(&drag.phrase_drag)
	drag.popup_target = {}
	drag.popup_style_target = .None

	has_sel := sel.active && tool.mode == .Select
	cur_phr: theory.Phrase_Kind = tool.phrase_kind != .None ? tool.phrase_kind : .Slur
	title_buf: [64]u8
	title_str: string
	if has_sel {
		sel_phr := score.selection_phrase_preview(s, sel^)
		if sel_phr != .None {
			cur_phr = sel_phr
		}
		if sel.start_measure == sel.end_measure {
			title_str = fmt.bprintf(title_buf[:], "Slur / Phrase (Bar %d)", sel.start_measure + 1)
		}
		else {
			title_str = fmt.bprintf(
				title_buf[:],
				"Slur / Phrase (Bars %d-%d)",
				sel.start_measure + 1,
				sel.end_measure + 1,
			)
		}
	}
	else {
		title_str = "Select Slur / Portamento"
	}

	popup_open_phrase_picker(
		&drag.popup,
		title_str,
		cur_phr,
		{BTN_PHRASE_X + BTN_SIZE * 0.5, BTN_ROW2_Y + BTN_SIZE + 4.0},
		true,
		has_sel,
	)
	return true
}

@(private)
open_tempo_popup_menu :: proc(
	drag: ^Drag_State,
	s: ^score.Score,
	sel: score.Selection,
) -> bool {
	if score.measure_count(s) <= 0 {
		return false
	}
	score.cancel_layout_drag(s, &drag.layout)
	score.cancel_dynamic_drag(&drag.dyn_drag)
	score.cancel_phrase_drag(&drag.phrase_drag)
	drag.popup_target = {}
	drag.popup_style_target = .None

	cur_bpm, _ := score.selection_tempo_bpm(s, sel)
	title_buf: [64]u8
	title_str: string
	if sel.active {
		if sel.start_measure == sel.end_measure {
			title_str = fmt.bprintf(title_buf[:], "Tempo from Bar %d", sel.start_measure + 1)
		}
		else {
			title_str = fmt.bprintf(
				title_buf[:],
				"Tempo (Bars %d-%d)",
				sel.start_measure + 1,
				sel.end_measure + 1,
			)
		}
	}
	else {
		title_str = "Score Tempo (BPM)"
	}

	popup_open_tempo(
		&drag.popup,
		title_str,
		cur_bpm,
		{BTN_TEMPO_X + BTN_TEMPO_W * 0.5, BTN_ROW1_Y + BTN_SIZE + 4.0},
		true,
	)
	return true
}

@(private)
execute_tie_action :: proc(
	s: ^score.Score,
	sel: ^score.Selection,
	tool: ^score.Editor_Tool,
	drag: ^Drag_State,
	res: ^Editor_Event_Result,
) {
	reset_editor_interaction(s, drag)
	if tool.mode == .Note_Select && tool.sel_note.active {
		if score.toggle_selected_note_tie(s, tool.sel_note) {
			populate_selected_note_preview(s, tool.sel_note, res)
			res.score_dirty = true
		}
		res.redraw = true
		return
	}
	if tool.mode == .Select && sel.active {
		if score.apply_selection_ties(s, sel^) {
			res.score_dirty = true
		}
		res.redraw = true
		return
	}
	score.toggle_tie(tool)
	set_editor_mode(s, tool, sel, drag, tool.mode)
	res.redraw = true
}

@(private)
sync_parts_popup :: proc(popup: ^Layout_Popup, s: ^score.Score) {
	cnt := clamp(len(s.parts), 0, PARTS_POPUP_MAX)
	popup.part_count = cnt
	if iso_idx, is_iso := score.isolated_part_index(s); is_iso {
		popup.active_part_view = iso_idx
	}
	else {
		popup.active_part_view = -1
	}

	title := cnt > 1 ? "View & Manage Parts" : "Manage Score Parts"
	tlen := min(len(title), len(popup.title_buf))
	copy(popup.title_buf[:tlen], title[:tlen])
	popup.title_len = tlen

	for i in 0 ..< cnt {
		part := &s.parts[i]
		fallback_buf: [24]u8
		pname := len(part.name) > 0 ? part.name : fmt.bprintf(fallback_buf[:], "Part %d", i + 1)
		nlen := min(len(pname), len(popup.part_names[i]))
		copy(popup.part_names[i][:nlen], pname[:nlen])
		popup.part_name_lens[i] = u8(nlen)

		tr_tag := theory.transposition_tag(part.transpose)
		tag_buf: [24]u8
		ptag := ""
		if len(tr_tag) > 0 && len(part.staves) > 1 {
			ptag = fmt.bprintf(tag_buf[:], "%s, %d st.", tr_tag, len(part.staves))
		}
		else if len(tr_tag) > 0 {
			ptag = tr_tag
		}
		else if len(part.staves) > 1 {
			ptag = fmt.bprintf(tag_buf[:], "%d staves", len(part.staves))
		}
		else if len(part.staves) == 1 {
			switch part.staves[0].clef {
			case .Treble:
				ptag = "Treble"
			case .Treble_8vb:
				ptag = "Treble 8vb"
			case .Alto:
				ptag = "Alto"
			case .Tenor:
				ptag = "Tenor"
			case .Bass:
				ptag = "Bass"
			}
		}
		glen := min(len(ptag), len(popup.part_tags[i]))
		copy(popup.part_tags[i][:glen], ptag[:glen])
		popup.part_tag_lens[i] = u8(glen)
	}

	if cnt >= PARTS_POPUP_MAX {
		popup.add_dropdown_open = false
		popup.hovered_add_btn = false
	}
	if cnt <= 1 {
		popup.hovered_part_row = -2
		popup.hovered_remove_idx = -1
	}
	else {
		if popup.hovered_part_row > cnt {
			popup.hovered_part_row = cnt - 1
		}
		if popup.hovered_remove_idx >= cnt {
			popup.hovered_remove_idx = -1
		}
	}
	popup_clamp_parts_scroll(popup)
}

@(private)
open_parts_picker_menu :: proc(drag: ^Drag_State, s: ^score.Score) -> bool {
	if len(s.parts) <= 0 {
		return false
	}
	score.cancel_layout_drag(s, &drag.layout)
	score.cancel_dynamic_drag(&drag.dyn_drag)
	drag.popup_target = {}
	drag.popup_style_target = .None

	popup_open_parts_picker(
		&drag.popup,
		{BTN_PARTS_X + BTN_PARTS_W * 0.5, BTN_ROW1_Y + BTN_SIZE + 4.0},
		true,
		drag.last_add_preset,
	)
	sync_parts_popup(&drag.popup, s)
	if drag.popup.active_part_view >= 0 {
		popup_scroll_parts_to_row(&drag.popup, drag.popup.active_part_view)
	}
	return true
}

@(private)
apply_system_layout_op :: proc(
	s: ^score.Score,
	atlas: ^layer.Glyph_Atlas,
	m_idx: int,
	op: proc(_: ^score.Score, _: ^score.Score_Layout, _: int) -> bool,
) -> bool {
	layout := score.compute_score_layout(s, atlas)
	return op(s, &layout, m_idx)
}

@(private)
execute_undo_or_redo :: proc(
	is_redo: bool,
	hist: ^score.History,
	s: ^score.Score,
	sel: ^score.Selection,
	tool: ^score.Editor_Tool,
	drag: ^Drag_State,
) -> Editor_Event_Result {
	res := Editor_Event_Result{}
	if drag.layout.active {
		score.cancel_layout_drag(s, &drag.layout)
		score.history_discard_pending(hist)
		res.redraw = true
	}
	else if hist != nil && hist.stroke_active {
		score.history_end_stroke(hist)
	}
	reset_editor_interaction(s, drag)
	applied := is_redo ? score.history_redo(hist, s, sel, tool) : score.history_undo(hist, s, sel, tool)
	if applied {
		if tool.mode == .Note_Select && tool.sel_note.active {
			populate_selected_note_preview(s, tool.sel_note, &res)
		}
		res.score_dirty = true
		res.redraw = true
	}
	return res
}

@(private)
apply_popup_event_result :: proc(
	pres: Popup_Event_Result,
	s: ^score.Score,
	fonts: ^layer.Fonts,
	cam: ^layer.Camera,
	sel: ^score.Selection,
	tool: ^score.Editor_Tool,
	drag: ^Drag_State,
	is_playing: bool,
	win_w, win_h: f32,
	skip_history: ^bool,
) -> Editor_Event_Result {
			res := Editor_Event_Result{}
			switch pres.action {
			case .None:
			case .Redraw:
				res.redraw = true
			case .Select_Style:
				if drag.popup_style_target == .Selection {
					if score.apply_selection_barline(s, sel^, pres.selected_style) {
						res.score_dirty = true
					}
					if !drag.popup.active {
						drag.popup_style_target = .None
					}
				}
				else if drag.popup_style_target == .Layout_Barline &&
				        drag.popup_target.kind == .Barline {
					if score.set_measure_barline(
						s,
						drag.popup_target.measure_idx,
						pres.selected_style,
					) {
						if drag.popup.active {
							layout := score.compute_score_layout(s, &fonts.music)
							if metrics, ok := score.layout_target_metrics(
								s,
								&layout,
								&fonts.music,
								drag.popup_target,
							); ok {
								drag.popup.min_val = metrics.min_val
								drag.popup.max_val = metrics.max_val
							}
						}
						res.score_dirty = true
					}
					if !drag.popup.active {
						drag.popup_target = {}
						drag.popup_style_target = .None
					}
				}
				res.redraw = true
			case .Select_Dynamic:
				tool.dyn_kind = pres.selected_dynamic
				if sel.active && tool.mode == .Select {
					if score.apply_selection_dynamic(s, sel^, pres.selected_dynamic) {
						res.score_dirty = true
					}
				}
				else {
					set_editor_mode(s, tool, sel, drag, .Dynamics)
				}
				res.redraw = true
			case .Clear_Dynamics:
				if sel.active && score.clear_selection_dynamics(s, sel^) {
					res.score_dirty = true
				}
				res.redraw = true
			case .Arm_Dynamic_Tool:
				tool.dyn_kind = pres.selected_dynamic != .None ? pres.selected_dynamic : .MF
				set_editor_mode(s, tool, sel, drag, .Dynamics)
				res.redraw = true
			case .Select_Articulation:
				chosen := pres.selected_articulation
				if tool.mode == .Note_Select && tool.sel_note.active {
					if score.apply_selected_note_articulation(s, tool.sel_note, chosen) {
						populate_selected_note_preview(s, tool.sel_note, &res)
						res.score_dirty = true
					}
				}
				else if tool.mode == .Note_Entry {
					tool.articulation = tool.articulation == chosen ? .None : chosen
					if tool.articulation != .None {
						tool.is_rest = false
					}
				}
				else if sel.active && tool.mode == .Select {
					tool.artic_kind = chosen
					if score.apply_selection_articulation(s, sel^, chosen) {
						res.score_dirty = true
					}
				}
				else {
					tool.artic_kind = chosen
					set_editor_mode(s, tool, sel, drag, .Articulation)
				}
				res.redraw = true
			case .Clear_Articulation:
				if tool.mode == .Note_Select && tool.sel_note.active {
					if score.apply_selected_note_articulation(s, tool.sel_note, .None) {
						res.score_dirty = true
					}
				}
				else if tool.mode == .Note_Entry {
					tool.articulation = .None
				}
				else if sel.active && tool.mode == .Select {
					if score.clear_selection_articulations(s, sel^) {
						res.score_dirty = true
					}
				}
				else if tool.mode == .Articulation {
					set_editor_mode(s, tool, sel, drag, .Select)
				}
				else {
					tool.articulation = .None
				}
				res.redraw = true
			case .Arm_Articulation_Tool:
				tool.artic_kind = pres.selected_articulation != .None ? pres.selected_articulation : .Accent
				set_editor_mode(s, tool, sel, drag, .Articulation)
				res.redraw = true
			case .Select_Phrase:
				tool.phrase_kind = pres.selected_phrase
				if sel.active && tool.mode == .Select {
					if score.apply_selection_phrase(s, sel^, pres.selected_phrase) {
						res.score_dirty = true
					}
				}
				else {
					set_editor_mode(s, tool, sel, drag, .Phrase)
				}
				res.redraw = true
			case .Clear_Phrases:
				if sel.active && score.clear_selection_phrases(s, sel^) {
					res.score_dirty = true
				}
				else if tool.mode == .Phrase {
					set_editor_mode(s, tool, sel, drag, .Select)
				}
				res.redraw = true
			case .Arm_Phrase_Tool:
				tool.phrase_kind = pres.selected_phrase != .None ? pres.selected_phrase : .Slur
				set_editor_mode(s, tool, sel, drag, .Phrase)
				res.redraw = true
			case .Apply_Tempo:
				if score.apply_score_tempo(s, sel^, pres.value) {
					res.score_dirty = true
					if is_playing {
						res.stop_playback = true
					}
				}
				res.redraw = true
			case .Reset_Tempo:
				if score.reset_score_tempo(s, sel^) {
					res.score_dirty = true
					if is_playing {
						res.stop_playback = true
					}
				}
				res.redraw = true
			case .Select_Part_View:
				skip_history^ = true
				if score.set_active_part_view(s, pres.selected_part_view) {
					score.cancel_layout_drag(s, &drag.layout)
					score.cancel_dynamic_drag(&drag.dyn_drag)
					score.cancel_phrase_drag(&drag.phrase_drag)
					sel^ = {}
					if tool.mode == .Note_Select {
						tool.sel_note = {}
						tool.mode = .Note_Entry
					}
					part_layout := score.compute_score_layout(s, &fonts.music)
					cam^ = score.fit_score_camera(s, &part_layout, win_w, win_h)
					if is_playing {
						res.stop_playback = true
					}
				}
				res.redraw = true
			case .Add_Part:
				drag.last_add_preset = pres.add_part_preset
				if new_idx, ok := score.add_part_from_preset(s, pres.add_part_preset); ok {
					res.score_dirty = true
					if is_playing {
						res.stop_playback = true
					}
					if drag.popup.active && drag.popup.mode == .Parts_Picker {
						sync_parts_popup(&drag.popup, s)
						popup_scroll_parts_to_row(&drag.popup, new_idx)
					}
				}
				res.redraw = true
			case .Remove_Part:
				_, was_iso := score.isolated_part_index(s)
				if score.remove_part(s, pres.remove_part_idx) {
					res.score_dirty = true
					sel^ = {}
					if tool.mode == .Note_Select {
						tool.sel_note = {}
						tool.mode = .Note_Entry
					}
					_, now_iso := score.isolated_part_index(s)
					if was_iso != now_iso {
						part_layout := score.compute_score_layout(s, &fonts.music)
						cam^ = score.fit_score_camera(s, &part_layout, win_w, win_h)
					}
					if is_playing {
						res.stop_playback = true
					}
					if drag.popup.active && drag.popup.mode == .Parts_Picker {
						sync_parts_popup(&drag.popup, s)
					}
				}
				res.redraw = true
			case .Move_Part:
				if score.move_part(s, pres.move_part_src, pres.move_part_dst) {
					res.score_dirty = true
					if _, is_iso := score.isolated_part_index(s); !is_iso {
						sel^ = {}
					}
					if tool.sel_note.active {
						tool.sel_note.part_idx = score.remap_moved_part_index(
							tool.sel_note.part_idx,
							pres.move_part_src,
							pres.move_part_dst,
						)
					}
					if is_playing {
						res.stop_playback = true
					}
					if drag.popup.active && drag.popup.mode == .Parts_Picker {
						sync_parts_popup(&drag.popup, s)
						drag.popup.hovered_part_row = pres.move_part_dst
						popup_scroll_parts_to_row(&drag.popup, pres.move_part_dst)
					}
				}
				res.redraw = true
			case .Cancel:
				drag.popup_target = {}
				drag.popup_style_target = .None
				res.redraw = true
			case .Apply:
				layout := score.compute_score_layout(s, &fonts.music)
				if score.apply_layout_target_value(
					s,
					&layout,
					&fonts.music,
					drag.popup_target,
					pres.value,
					pres.value_y,
				) {
					res.score_dirty = true
				}
				drag.popup_target = {}
				drag.popup_style_target = .None
				res.redraw = true
			case .Reset:
				layout := score.compute_score_layout(s, &fonts.music)
				if score.reset_layout_target(s, &layout, drag.popup_target) {
					res.score_dirty = true
				}
				drag.popup_target = {}
				drag.popup_style_target = .None
				res.redraw = true
			case .Outside_Right_Click:
				drag.popup_target = {}
				drag.popup_style_target = .None
				if tool.mode == .Layout &&
				   pres.click_pos.y > layer.TOOLBAR_H &&
				   pres.click_pos.y < win_h - layer.STATUS_H {
					layout := score.compute_score_layout(s, &fonts.music)
					world := layer.screen_to_world(cam^, win_w, win_h, pres.click_pos)
					box_target := score.hit_test_layout_box(s, &layout, &fonts.music, world)
					if box_target.kind != .None {
						open_target_popup(drag, s, &layout, &fonts.music, box_target)
					}
				}
				res.redraw = true
			}
			return res
}
