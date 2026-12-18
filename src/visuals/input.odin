package visuals

import "core:fmt"
import "layer"
import "score"
import "theory"
import win "window"

reset_editor_interaction :: proc(s: ^score.Score, drag: ^Drag_State) {
	score.cancel_layout_drag(s, &drag.layout)
	score.cancel_dynamic_drag(&drag.dyn_drag)
	popup_close(&drag.popup)
	drag.popup_target = {}
	drag.popup_style_target = .None
	drag.left_down = false
	drag.marquee = false
	drag.erasing = false
	drag.scroll_drag = .None
	drag.scroll_grab_off = 0.0
}

@(private = "file")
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

@(private = "file")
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
	if is_dyn {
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
		is_dyn,
	)
	return true
}

@(private = "file")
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

@(private = "file")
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

@(private = "file")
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

@(private = "file")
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

@(private = "file")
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

@(private = "file")
apply_system_layout_op :: proc(
	s: ^score.Score,
	atlas: ^layer.Glyph_Atlas,
	m_idx: int,
	op: proc(_: ^score.Score, _: ^score.Score_Layout, _: int) -> bool,
) -> bool {
	layout := score.compute_score_layout(s, atlas)
	return op(s, &layout, m_idx)
}

@(private = "file")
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

@(private = "file")
handle_editor_event_core :: proc(
	event: win.Event,
	s: ^score.Score,
	fonts: ^layer.Fonts,
	cam: ^layer.Camera,
	sel: ^score.Selection,
	tool: ^score.Editor_Tool,
	drag: ^Drag_State,
	is_playing: bool,
	win_w, win_h: f32,
	hist: ^score.History,
	skip_history: ^bool,
) -> Editor_Event_Result {
	if kd, is_kd := event.(win.Event_Key_Down); is_kd && kd.ctrl {
		if kd.key == .Z && !kd.shift {
			skip_history^ = true
			return execute_undo_or_redo(false, hist, s, sel, tool, drag)
		}
		if (kd.key == .Z && kd.shift) || (kd.key == .Y && !kd.shift) {
			skip_history^ = true
			return execute_undo_or_redo(true, hist, s, sel, tool, drag)
		}
	}
	if drag.popup.active {
		anchor_screen :=
			drag.popup.anchor_in_screen ? drag.popup.anchor_pos : layer.world_to_screen(cam^, win_w, win_h, drag.popup.anchor_pos)
		pres := popup_handle_event(
			&drag.popup,
			event,
			&fonts.text,
			anchor_screen,
			win_w,
			win_h,
		)
		if pres.handled {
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
			case .Select_Part_View:
				skip_history^ = true
				if score.set_active_part_view(s, pres.selected_part_view) {
					score.cancel_layout_drag(s, &drag.layout)
					score.cancel_dynamic_drag(&drag.dyn_drag)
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
	}

	res := Editor_Event_Result{}
	switch e in event {
	case win.Event_Quit:
		res.quit = true
	case win.Event_Redraw:
		res.redraw = true
	case win.Event_Text_Input:
	case win.Event_Key_Down:
		if e.ctrl {
			#partial switch e.key {
			case .A:
				set_editor_mode(s, tool, sel, drag, .Select)
				sel^ = score.select_all_measures(s)
				res.redraw = true
			case .N:
				reset_editor_interaction(s, drag)
				drag^ = {}
				res.open_wizard = true
				res.redraw = true
			case .S:
				skip_history^ = true
				res.score_dirty = true
			case .E, .P:
				res.export_pdf = true
			case .Equals:
				reset_editor_interaction(s, drag)
				if score.add_measure_at_selection(s, sel) {
					res.score_dirty = true
					res.redraw = true
				}
			case .Minus, .Backspace, .Delete:
				reset_editor_interaction(s, drag)
				if score.remove_measures_at_selection(s, sel) {
					res.score_dirty = true
					res.redraw = true
				}
			}
			return res
		}
		#partial switch e.key {
		case .Escape:
			if score.cancel_layout_drag(s, &drag.layout) ||
			   score.cancel_dynamic_drag(&drag.dyn_drag) {
				res.redraw = true
			}
			else if is_playing {
				res.stop_playback = true
				res.redraw = true
			}
			else if tool.mode == .Note_Select {
				set_editor_mode(s, tool, sel, drag, .Note_Entry)
				res.redraw = true
			}
			else if tool.mode == .Note_Entry ||
			        tool.mode == .Erase ||
			        tool.mode == .Layout ||
			        tool.mode == .Dynamics ||
			        tool.mode == .Articulation {
				set_editor_mode(s, tool, sel, drag, .Select)
				res.redraw = true
			}
			else if sel.active {
				sel^ = {}
				res.redraw = true
			}
			else {
				res.quit = true
			}
		case .Space:
			if !e.repeat {
				res.toggle_playback = true
				res.redraw = true
			}
		case .P:
			res.trigger_a440 = true
		case .C:
			if score.toggle_concert_pitch(s) {
				skip_history^ = true
				res.score_dirty = true
				res.redraw = true
			}
		case .B:
			if !e.repeat &&
			   open_barline_picker_menu(
				   drag,
				   s,
				   &fonts.music,
				   cam^,
				   sel,
				   tool,
				   false,
				   win_w,
				   win_h,
			   ) {
				res.redraw = true
			}
		case .A:
			if !e.repeat && open_articulation_picker_menu(drag, s, sel, tool) {
				res.redraw = true
			}
		case .D:
			if !e.repeat && open_dynamics_picker_menu(drag, s, sel, tool) {
				res.redraw = true
			}
		case .V:
			if !e.repeat && open_parts_picker_menu(drag, s) {
				res.redraw = true
			}
		case .W:
			if !e.repeat {
				next_view: score.View_Mode
				switch s.view_mode {
				case .Page_Vertical:
					next_view = .Page_Horizontal
				case .Page_Horizontal:
					next_view = .Scroll
				case .Scroll:
					next_view = .Page_Vertical
				}
				if switch_score_view_mode(
					s,
					fonts,
					cam,
					sel,
					tool,
					drag,
					next_view,
					win_w,
					win_h,
				) {
					skip_history^ = true
					res.score_dirty = true
					res.redraw = true
				}
			}
		case .Home:
			layout := score.compute_score_layout(s, &fonts.music)
			if jump_camera_to_score_edge(cam, &layout, false, win_w, win_h) {
				skip_history^ = true
				res.redraw = true
			}
		case .End:
			layout := score.compute_score_layout(s, &fonts.music)
			if jump_camera_to_score_edge(cam, &layout, true, win_w, win_h) {
				skip_history^ = true
				res.redraw = true
			}
		case .Enter:
			if tool.mode == .Note_Select {
				set_editor_mode(s, tool, sel, drag, .Note_Entry)
				res.redraw = true
			}
		case .E:
			if !e.repeat {
				next_mode: score.Edit_Mode = tool.mode == .Erase ? .Select : .Erase
				set_editor_mode(s, tool, sel, drag, next_mode)
				res.redraw = true
			}
		case .M:
			next_mode: score.Edit_Mode = tool.mode == .Layout ? .Select : .Layout
			set_editor_mode(s, tool, sel, drag, next_mode)
			res.redraw = true
		case .Tab:
			next_mode: score.Edit_Mode = .Select
			if e.shift {
				next_mode = tool.mode == .Layout ? .Select : .Layout
			}
			else if tool.mode == .Select {
				next_mode = .Note_Entry
			}
			set_editor_mode(s, tool, sel, drag, next_mode)
			res.redraw = true
		case .Left:
			if tool.mode == .Note_Select &&
			   tool.sel_note.active &&
			   score.step_selected_note_horizontal(s, &tool.sel_note, -1) {
				populate_selected_note_preview(s, tool.sel_note, &res)
				res.redraw = true
			}
			else if tool.mode == .Select &&
			        sel.active &&
			        score.step_selection_horizontal(s, sel, -1, e.shift) {
				res.redraw = true
			}
		case .Right:
			if tool.mode == .Note_Select &&
			   tool.sel_note.active &&
			   score.step_selected_note_horizontal(s, &tool.sel_note, 1) {
				populate_selected_note_preview(s, tool.sel_note, &res)
				res.redraw = true
			}
			else if tool.mode == .Select &&
			        sel.active &&
			        score.step_selection_horizontal(s, sel, 1, e.shift) {
				res.redraw = true
			}
		case .Down:
			if tool.mode == .Note_Select && tool.sel_note.active {
				delta := e.shift ? 7 : 1
				if score.step_selected_note_pitch(s, &tool.sel_note, delta) {
					populate_selected_note_preview(s, tool.sel_note, &res)
					res.score_dirty = true
					res.redraw = true
				}
			}
			else if tool.mode == .Select &&
			        sel.active &&
			        apply_system_layout_op(
				        s,
				        &fonts.music,
				        sel.start_measure,
				        score.push_measure_next_line,
			        ) {
				res.score_dirty = true
				res.redraw = true
			}
		case .Up:
			if tool.mode == .Note_Select && tool.sel_note.active {
				delta := e.shift ? -7 : -1
				if score.step_selected_note_pitch(s, &tool.sel_note, delta) {
					populate_selected_note_preview(s, tool.sel_note, &res)
					res.score_dirty = true
					res.redraw = true
				}
			}
			else if tool.mode == .Select &&
			        sel.active &&
			        apply_system_layout_op(
				        s,
				        &fonts.music,
				        sel.start_measure,
				        score.pull_measure_prev_line,
			        ) {
				res.score_dirty = true
				res.redraw = true
			}
		case .L:
			if tool.mode == .Select &&
			   sel.active &&
			   apply_system_layout_op(s, &fonts.music, sel.start_measure, score.lock_system) {
				res.score_dirty = true
				res.redraw = true
			}
		case .U:
			if tool.mode == .Select &&
			   sel.active &&
			   apply_system_layout_op(s, &fonts.music, sel.start_measure, score.unlock_system) {
				res.score_dirty = true
				res.redraw = true
			}
		case .Backspace, .Delete:
			if tool.mode == .Select && sel.active {
				if score.clear_selection(s, sel^) {
					res.score_dirty = true
					res.redraw = true
				}
			}
			else if tool.mode == .Note_Select && tool.sel_note.active {
				if score.delete_selected_note(s, &tool.sel_note) {
					res.score_dirty = true
				}
				set_editor_mode(s, tool, sel, drag, .Note_Entry)
				res.redraw = true
			}
			else if tool.mode == .Erase {
				mouse := win.mouse_pos()
				if mouse.y > layer.TOOLBAR_H && mouse.y < win_h - layer.STATUS_H {
					layout := score.compute_score_layout(s, &fonts.music)
					world := layer.screen_to_world(cam^, win_w, win_h, mouse)
					etarget := score.resolve_erase_target(s, &layout, &fonts.music, world)
					if score.apply_erase_target(s, etarget) {
						res.score_dirty = true
						res.redraw = true
					}
				}
			}
			else if tool.mode == .Note_Entry {
				mouse := win.mouse_pos()
				if mouse.y > layer.TOOLBAR_H && mouse.y < win_h - layer.STATUS_H {
					layout := score.compute_score_layout(s, &fonts.music)
					world := layer.screen_to_world(cam^, win_w, win_h, mouse)
					_, p_idx, st_idx, _, m_idx, _, ok := score.locate_measure_at_world(
						s,
						&layout,
						world,
						layout.space * 3.0,
					)
					if ok && score.pop_measure_last_entry(s, p_idx, st_idx, m_idx) {
						res.score_dirty = true
						res.redraw = true
					}
				}
			}
			else if tool.mode == .Layout && !drag.layout.active {
				mouse := win.mouse_pos()
				if mouse.y > layer.TOOLBAR_H && mouse.y < win_h - layer.STATUS_H {
					layout := score.compute_score_layout(s, &fonts.music)
					world := layer.screen_to_world(cam^, win_w, win_h, mouse)
					ltarget := score.resolve_layout_target(s, &layout, &fonts.music, world)
					if score.reset_layout_target(s, &layout, ltarget) {
						res.score_dirty = true
						res.redraw = true
					}
				}
			}
			else if tool.mode == .Dynamics && !drag.dyn_drag.active {
				mouse := win.mouse_pos()
				if mouse.y > layer.TOOLBAR_H && mouse.y < win_h - layer.STATUS_H {
					layout := score.compute_score_layout(s, &fonts.music)
					world := layer.screen_to_world(cam^, win_w, win_h, mouse)
					p_idx, st_idx, dyn_idx, ok := score.resolve_dynamic_at_world(
						s,
						&layout,
						&fonts.music,
						world,
					)
					if ok && score.remove_dynamic_at(s, p_idx, st_idx, dyn_idx) {
						res.score_dirty = true
						res.redraw = true
					}
				}
			}
			else if tool.mode == .Articulation {
				mouse := win.mouse_pos()
				if mouse.y > layer.TOOLBAR_H && mouse.y < win_h - layer.STATUS_H {
					layout := score.compute_score_layout(s, &fonts.music)
					world := layer.screen_to_world(cam^, win_w, win_h, mouse)
					atarget := score.resolve_articulation_target(s, &layout, &fonts.music, world)
					if mut, _ := score.apply_articulation_target(s, atarget, .None); mut {
						res.score_dirty = true
						res.redraw = true
					}
				}
			}
		case .Num_0:
			layout := score.compute_score_layout(s, &fonts.music)
			cam^ = score.fit_score_camera(s, &layout, win_w, win_h)
			res.redraw = true
		case .Num_1 ..= .Num_6:
			tool.duration = theory.Note_Kind(int(e.key) - int(win.Key.Num_1))
			set_editor_mode(s, tool, sel, drag, .Note_Entry)
			res.redraw = true
		case .R:
			if tool.mode != .Note_Entry {
				tool.is_rest = true
				set_editor_mode(s, tool, sel, drag, .Note_Entry)
			}
			else {
				reset_editor_interaction(s, drag)
				tool.is_rest = !tool.is_rest
			}
			res.redraw = true
		case .Period:
			reset_editor_interaction(s, drag)
			score.toggle_dot(tool)
			sel^ = {}
			res.redraw = true
		case .Minus:
			reset_editor_interaction(s, drag)
			if tool.mode == .Note_Select && tool.sel_note.active {
				if score.apply_selected_note_accidental(s, &tool.sel_note, .Flat) {
					populate_selected_note_preview(s, tool.sel_note, &res)
					res.score_dirty = true
				}
			}
			else {
				score.toggle_accidental(tool, .Flat)
				sel^ = {}
			}
			res.redraw = true
		case .N:
			reset_editor_interaction(s, drag)
			if tool.mode == .Note_Select && tool.sel_note.active {
				if score.apply_selected_note_accidental(s, &tool.sel_note, .Natural) {
					populate_selected_note_preview(s, tool.sel_note, &res)
					res.score_dirty = true
				}
			}
			else {
				score.toggle_accidental(tool, .Natural)
				sel^ = {}
			}
			res.redraw = true
		case .Equals:
			reset_editor_interaction(s, drag)
			if tool.mode == .Note_Select && tool.sel_note.active {
				if score.apply_selected_note_accidental(s, &tool.sel_note, .Sharp) {
					populate_selected_note_preview(s, tool.sel_note, &res)
					res.score_dirty = true
				}
			}
			else {
				score.toggle_accidental(tool, .Sharp)
				sel^ = {}
			}
			res.redraw = true
		}

	case win.Event_Mouse_Down:
		mx := f32(e.x)
		my := f32(e.y)
		if e.button == .Right {
			if tool.mode == .Layout &&
			   my > layer.TOOLBAR_H &&
			   my < win_h - layer.STATUS_H {
				layout := score.compute_score_layout(s, &fonts.music)
				world := layer.screen_to_world(cam^, win_w, win_h, {mx, my})
				box_target := score.hit_test_layout_box(s, &layout, &fonts.music, world)
				if box_target.kind != .None {
					score.cancel_layout_drag(s, &drag.layout)
					if open_target_popup(drag, s, &layout, &fonts.music, box_target) {
						res.redraw = true
						return res
					}
				}
			}
			drag.panning = true
			res.redraw = true
		}
		else if e.button == .Left {
			if my <= layer.TOOLBAR_H {
				thit, _ := toolbar_hit_test(mx, my)
				switch thit.action {
				case .None:
				case .New_Score:
					reset_editor_interaction(s, drag)
					drag^ = {}
					res.open_wizard = true
					res.redraw = true
				case .Undo:
					skip_history^ = true
					return execute_undo_or_redo(false, hist, s, sel, tool, drag)
				case .Redo:
					skip_history^ = true
					return execute_undo_or_redo(true, hist, s, sel, tool, drag)
				case .Toggle_Playback:
					res.toggle_playback = true
					res.redraw = true
				case .Select_Mode:
					set_editor_mode(s, tool, sel, drag, .Select)
					res.redraw = true
				case .Toggle_Layout_Mode:
					set_editor_mode(s, tool, sel, drag, tool.mode == .Layout ? .Select : .Layout)
					res.redraw = true
				case .Toggle_Erase_Mode:
					set_editor_mode(s, tool, sel, drag, tool.mode == .Erase ? .Select : .Erase)
					res.redraw = true
				case .Select_Note_Duration:
					tool.duration = thit.duration
					set_editor_mode(s, tool, sel, drag, .Note_Entry)
					res.redraw = true
				case .Toggle_Rest:
					if tool.mode != .Note_Entry {
						tool.is_rest = true
					}
					else {
						tool.is_rest = !tool.is_rest
					}
					set_editor_mode(s, tool, sel, drag, .Note_Entry)
					res.redraw = true
				case .Toggle_Dot:
					score.toggle_dot(tool)
					set_editor_mode(s, tool, sel, drag, tool.mode)
					res.redraw = true
				case .Click_Accidental:
					if tool.mode == .Note_Select && tool.sel_note.active {
						reset_editor_interaction(s, drag)
						tool.accidental = .None
						if score.apply_selected_note_accidental(s, &tool.sel_note, thit.accidental) {
							populate_selected_note_preview(s, tool.sel_note, &res)
							res.score_dirty = true
						}
					}
					else {
						score.toggle_accidental(tool, thit.accidental)
						set_editor_mode(s, tool, sel, drag, tool.mode)
					}
					res.redraw = true
				case .Open_Articulation_Picker:
					if open_articulation_picker_menu(drag, s, sel, tool) {
						res.redraw = true
					}
				case .Open_Dynamics_Picker:
					if open_dynamics_picker_menu(drag, s, sel, tool) {
						res.redraw = true
					}
				case .Add_Measure:
					reset_editor_interaction(s, drag)
					if score.add_measure_at_selection(s, sel) {
						res.score_dirty = true
						res.redraw = true
					}
				case .Remove_Measure:
					reset_editor_interaction(s, drag)
					if score.remove_measures_at_selection(s, sel) {
						res.score_dirty = true
						res.redraw = true
					}
				case .Push_Measure_Down:
					if sel.active &&
					   apply_system_layout_op(
						   s,
						   &fonts.music,
						   sel.start_measure,
						   score.push_measure_next_line,
					   ) {
						res.score_dirty = true
						res.redraw = true
					}
				case .Pull_Measure_Up:
					if sel.active &&
					   apply_system_layout_op(
						   s,
						   &fonts.music,
						   sel.start_measure,
						   score.pull_measure_prev_line,
					   ) {
						res.score_dirty = true
						res.redraw = true
					}
				case .Toggle_System_Lock:
					if sel.active &&
					   apply_system_layout_op(
						   s,
						   &fonts.music,
						   sel.start_measure,
						   score.toggle_system_lock,
					   ) {
						res.score_dirty = true
						res.redraw = true
					}
				case .Open_Barline_Picker:
					if open_barline_picker_menu(
						drag,
						s,
						&fonts.music,
						cam^,
						sel,
						tool,
						true,
						win_w,
						win_h,
					) {
						res.redraw = true
					}
				case .Open_Parts_Picker:
					if open_parts_picker_menu(drag, s) {
						res.redraw = true
					}
				case .Set_View_Mode:
					if switch_score_view_mode(
						s,
						fonts,
						cam,
						sel,
						tool,
						drag,
						thit.view_mode,
						win_w,
						win_h,
					) {
						skip_history^ = true
						res.score_dirty = true
						res.redraw = true
					}
				case .Toggle_Concert_Pitch:
					if score.toggle_concert_pitch(s) {
						skip_history^ = true
						res.score_dirty = true
						res.redraw = true
					}
				case .Export_Pdf:
					res.export_pdf = true
				}
			}
			else if my < win_h - layer.STATUS_H {
				layout := score.compute_score_layout(s, &fonts.music)
				sb := compute_canvas_scrollbars(&layout, cam^, win_w, win_h)
				if sb_axis, on_thumb := hit_test_canvas_scrollbar(sb, mx, my); sb_axis != .None {
					score.cancel_layout_drag(s, &drag.layout)
					score.cancel_dynamic_drag(&drag.dyn_drag)
					drag.left_down = false
					drag.marquee = false
					drag.erasing = false
					drag.scroll_drag = sb_axis
					if sb_axis == .Horizontal {
						drag.scroll_grab_off =
							on_thumb ? (mx - sb.h_thumb.x) : (sb.h_thumb.w * 0.5)
						if !on_thumb {
							cam.pos.x = layer.scrollbar_pos_to_cam(
								mx,
								drag.scroll_grab_off,
								sb.h_track.x,
								sb.h_track.w,
								sb.h_thumb.w,
								sb.h_lo,
								sb.h_hi,
							)
						}
					}
					else {
						drag.scroll_grab_off =
							on_thumb ? (my - sb.v_thumb.y) : (sb.v_thumb.h * 0.5)
						if !on_thumb {
							cam.pos.y = layer.scrollbar_pos_to_cam(
								my,
								drag.scroll_grab_off,
								sb.v_track.y,
								sb.v_track.h,
								sb.v_thumb.h,
								sb.v_lo,
								sb.v_hi,
							)
						}
					}
					skip_history^ = true
					res.redraw = true
					return res
				}
				world := layer.screen_to_world(cam^, win_w, win_h, {mx, my})
				if tool.mode == .Select {
					drag.left_down = true
					drag.marquee = false
					drag.press_pos = {e.x, e.y}
					drag.cur_pos = {e.x, e.y}
					next_sel := score.hit_test_measure(s, &layout, world, &fonts.music)
					if win.shift_held() && sel.active && next_sel.active {
						next_sel = score.union_selections(s, sel^, next_sel)
					}
					if next_sel != sel^ {
						sel^ = next_sel
						res.redraw = true
					}
				}
				else if tool.mode == .Note_Entry {
					// Resolve Note_Target once and pass directly to apply_note_target
					target := score.resolve_note_target(
						s,
						&layout,
						&fonts.music,
						tool.duration,
						tool.is_dotted,
						tool.is_rest,
						tool.accidental,
						world,
					)
					mutated, selected := score.apply_note_target(
						s,
						target,
						tool.duration,
						tool.is_dotted,
						tool.is_rest,
						tool.accidental,
						tool.articulation,
					)
					if selected.active {
						set_editor_mode(s, tool, sel, drag, .Note_Select)
						tool.sel_note = selected
						tool.accidental = .None
						populate_selected_note_preview(s, selected, &res)
						if mutated {
							res.score_dirty = true
						}
						res.redraw = true
					}
					else if mutated {
						if !tool.is_rest && target.kind != .None {
							res.preview_note = true
							res.preview_pitch = target.pitch
							res.preview_dur = target.effective_dur
							res.preview_part_idx = target.part_idx
							res.preview_staff = target.staff_idx
							res.preview_measure = target.measure_idx
							res.preview_artic = tool.articulation
						}
						res.score_dirty = true
						res.redraw = true
					}
				}
				else if tool.mode == .Note_Select {
					hit := score.resolve_erase_target(s, &layout, &fonts.music, world, false)
					if hit.valid && !hit.is_rest {
						clicked_sn := score.Selected_Note {
							active      = true,
							part_idx    = hit.part_idx,
							staff_idx   = hit.staff_idx,
							measure_idx = hit.measure_idx,
							voice_idx   = hit.voice_idx,
							entry_idx   = hit.entry_idx,
							note_idx    = hit.note_idx,
						}
						if clicked_sn == tool.sel_note {
							set_editor_mode(s, tool, sel, drag, .Note_Entry)
						}
						else {
							tool.sel_note = clicked_sn
							populate_selected_note_preview(s, clicked_sn, &res)
						}
						res.redraw = true
					}
					else {
						set_editor_mode(s, tool, sel, drag, .Note_Entry)
						res.redraw = true
					}
				}
				else if tool.mode == .Erase {
					drag.erasing = true
					etarget := score.resolve_erase_target(s, &layout, &fonts.music, world)
					if score.apply_erase_target(s, etarget) {
						res.score_dirty = true
					}
					res.redraw = true
				}
				else if tool.mode == .Dynamics {
					if tool.dyn_kind == .None {
						tool.dyn_kind = .MF
					}
					dtarget := score.resolve_dynamic_target(
						s,
						&layout,
						&fonts.music,
						world,
						false,
					)
					if dtarget.valid {
						drag.dyn_drag = score.begin_dynamic_drag(dtarget)
						res.redraw = true
					}
				}
				else if tool.mode == .Articulation {
					act_art := tool.artic_kind != .None ? tool.artic_kind : .Accent
					atarget := score.resolve_articulation_target(s, &layout, &fonts.music, world)
					if mut, applied := score.apply_articulation_target(s, atarget, act_art); mut {
						sn := score.Selected_Note {
							active      = true,
							part_idx    = atarget.part_idx,
							staff_idx   = atarget.staff_idx,
							measure_idx = atarget.measure_idx,
							voice_idx   = atarget.voice_idx,
							entry_idx   = atarget.entry_idx,
							note_idx    = 0,
						}
						populate_selected_note_preview(s, sn, &res)
						res.preview_artic = applied
						res.score_dirty = true
						res.redraw = true
					}
				}
				else if tool.mode == .Layout {
					if e.clicks >= 2 {
						box_target := score.hit_test_layout_box(s, &layout, &fonts.music, world)
						if box_target.kind != .None {
							score.cancel_layout_drag(s, &drag.layout)
							if open_target_popup(drag, s, &layout, &fonts.music, box_target) {
								res.redraw = true
								return res
							}
						}
					}
					target := score.resolve_layout_target(s, &layout, &fonts.music, world)
					if target.kind != .None {
						if target.kind == .Barline && target.measure_idx == -1 {
							if open_target_popup(drag, s, &layout, &fonts.music, target) {
								res.redraw = true
								return res
							}
						}
						drag.layout = score.begin_layout_drag(s, target)
						res.redraw = true
					}
				}
			}
		}

	case win.Event_Mouse_Up:
		if e.button == .Right {
			drag.panning = false
			res.redraw = true
		}
		else if e.button == .Left {
			if drag.layout.active {
				layout := score.compute_score_layout(s, &fonts.music)
				if score.finish_layout_drag(s, &layout, &drag.layout) {
					res.score_dirty = true
				}
				res.redraw = true
			}
			if drag.dyn_drag.active {
				act_dyn := tool.dyn_kind != .None ? tool.dyn_kind : .MF
				if score.finish_dynamic_drag(s, &drag.dyn_drag, act_dyn) {
					res.score_dirty = true
				}
				res.redraw = true
			}
			if drag.marquee || drag.scroll_drag != .None {
				res.redraw = true
			}
			drag.left_down = false
			drag.marquee = false
			drag.erasing = false
			drag.scroll_drag = .None
			drag.scroll_grab_off = 0.0
		}

	case win.Event_Mouse_Move:
		if drag.panning {
			cam.pos -= {f32(e.dx), f32(e.dy)} / cam.zoom
			res.redraw = true
		}
		else if drag.scroll_drag != .None {
			layout := score.compute_score_layout(s, &fonts.music)
			sb := compute_canvas_scrollbars(&layout, cam^, win_w, win_h)
			if drag.scroll_drag == .Horizontal && sb.has_h {
				cam.pos.x = layer.scrollbar_pos_to_cam(
					f32(e.x),
					drag.scroll_grab_off,
					sb.h_track.x,
					sb.h_track.w,
					sb.h_thumb.w,
					sb.h_lo,
					sb.h_hi,
				)
			}
			else if drag.scroll_drag == .Vertical && sb.has_v {
				cam.pos.y = layer.scrollbar_pos_to_cam(
					f32(e.y),
					drag.scroll_grab_off,
					sb.v_track.y,
					sb.v_track.h,
					sb.v_thumb.h,
					sb.v_lo,
					sb.v_hi,
				)
			}
			res.redraw = true
		}
		else {
			if drag.layout.active && tool.mode == .Layout {
				layout := score.compute_score_layout(s, &fonts.music)
				world := layer.screen_to_world(
					cam^,
					win_w,
					win_h,
					{f32(e.x), f32(e.y)},
				)
				if score.update_layout_drag(s, &layout, &fonts.music, &drag.layout, world) {
					res.redraw = true
				}
			}
			else if drag.dyn_drag.active && tool.mode == .Dynamics {
				act_dyn := tool.dyn_kind != .None ? tool.dyn_kind : .MF
				if theory.dynamic_is_spanner(act_dyn) {
					layout := score.compute_score_layout(s, &fonts.music)
					world := layer.screen_to_world(
						cam^,
						win_w,
						win_h,
						{f32(e.x), f32(e.y)},
					)
					dtarget := score.resolve_dynamic_target(
						s,
						&layout,
						&fonts.music,
						world,
						true,
					)
					if score.update_dynamic_drag(&drag.dyn_drag, dtarget) {
						res.redraw = true
					}
				}
			}
			else if drag.erasing && tool.mode == .Erase {
				layout := score.compute_score_layout(s, &fonts.music)
				world := layer.screen_to_world(
					cam^,
					win_w,
					win_h,
					{f32(e.x), f32(e.y)},
				)
				etarget := score.resolve_erase_target(s, &layout, &fonts.music, world)
				if score.apply_erase_target(s, etarget) {
					res.score_dirty = true
					res.redraw = true
				}
			}
			else if drag.left_down && tool.mode == .Select {
				drag.cur_pos = {e.x, e.y}
				dx := abs(drag.cur_pos.x - drag.press_pos.x)
				dy := abs(drag.cur_pos.y - drag.press_pos.y)
				if !drag.marquee && (dx > 4 || dy > 4) {
					drag.marquee = true
				}
				if drag.marquee {
					layout := score.compute_score_layout(s, &fonts.music)
					p0 := layer.screen_to_world(
						cam^,
						win_w,
						win_h,
						{f32(drag.press_pos.x), f32(drag.press_pos.y)},
					)
					p1 := layer.screen_to_world(
						cam^,
						win_w,
						win_h,
						{f32(drag.cur_pos.x), f32(drag.cur_pos.y)},
					)
					sel^ = score.select_measures_in_rect(
						s,
						&layout,
						min(p0.x, p1.x),
						min(p0.y, p1.y),
						abs(p1.x - p0.x),
						abs(p1.y - p0.y),
						&fonts.music,
					)
					res.redraw = true
				}
			}
			if tool.mode == .Note_Entry ||
			   tool.mode == .Erase ||
			   tool.mode == .Layout ||
			   tool.mode == .Dynamics ||
			   tool.mode == .Articulation ||
			   (win.ctrl_held() &&
				   (f32(e.y) <= layer.TOOLBAR_H + 8.0 ||
					   f32(e.y - e.dy) <= layer.TOOLBAR_H + 8.0)) ||
			   f32(e.x) >= win_w - 32.0 ||
			   f32(e.y) >= win_h - layer.STATUS_H - 32.0 {
				res.redraw = true
			}
		}

	case win.Event_Mouse_Wheel:
		layout := score.compute_score_layout(s, &fonts.music)
		if apply_canvas_wheel(
			cam,
			&layout,
			e.dx,
			e.dy,
			win.ctrl_held(),
			win.shift_held(),
			win.mouse_pos(),
			win_w,
			win_h,
		) {
			res.redraw = true
		}
	}

	return res
}

handle_editor_event :: proc(
	event: win.Event,
	s: ^score.Score,
	fonts: ^layer.Fonts,
	cam: ^layer.Camera,
	sel: ^score.Selection,
	tool: ^score.Editor_Tool,
	drag: ^Drag_State,
	is_playing: bool,
	win_w, win_h: f32,
	hist: ^score.History = nil,
) -> Editor_Event_Result {
	skip_history := false
	if hist == nil {
		return handle_editor_event_core(
			event,
			s,
			fonts,
			cam,
			sel,
			tool,
			drag,
			is_playing,
			win_w,
			win_h,
			nil,
			&skip_history,
		)
	}

	was_stroke := drag.layout.active || drag.erasing
	want_pre := false
	#partial switch _ in event {
	case win.Event_Key_Down, win.Event_Mouse_Down, win.Event_Mouse_Up:
		want_pre = !hist.stroke_active
	}
	pre: score.History_Entry
	if want_pre {
		pre = score.history_capture(s, sel^, tool.mode, tool.sel_note)
	}

	res := handle_editor_event_core(
		event,
		s,
		fonts,
		cam,
		sel,
		tool,
		drag,
		is_playing,
		win_w,
		win_h,
		hist,
		&skip_history,
	)
	now_stroke := drag.layout.active || drag.erasing

	if skip_history {
		if want_pre {
			score.destroy_history_entry(&pre)
		}
		if !now_stroke && hist.stroke_active {
			score.history_end_stroke(hist)
		}
		return res
	}

	if !was_stroke && now_stroke {
		if want_pre {
			score.history_begin_stroke(hist, pre, res.score_dirty)
		}
	}
	else if hist.stroke_active {
		if want_pre {
			score.destroy_history_entry(&pre)
		}
		if res.score_dirty {
			hist.stroke_mutated = true
		}
		if !now_stroke {
			score.history_end_stroke(hist)
		}
	}
	else if want_pre {
		if res.score_dirty {
			score.history_record_pre(hist, pre)
		}
		else {
			score.destroy_history_entry(&pre)
		}
	}

	return res
}
