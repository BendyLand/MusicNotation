package visuals

import "layer"
import "score"

@(private)
handle_toolbar_click :: proc(
	mx, my: f32,
	s: ^score.Score,
	fonts: ^layer.Fonts,
	cam: ^layer.Camera,
	sel: ^score.Selection,
	tool: ^score.Editor_Tool,
	drag: ^Drag_State,
	win_w, win_h: f32,
	hist: ^score.History,
	skip_history: ^bool,
) -> Editor_Event_Result {
	res := Editor_Event_Result{}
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
				case .Open_Tempo_Popup:
					skip_history^ = true
					if open_tempo_popup_menu(drag, s, sel^) {
						res.redraw = true
					}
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
				case .Click_Tie:
					execute_tie_action(s, sel, tool, drag, &res)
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
				case .Open_Phrase_Picker:
					if open_phrase_picker_menu(drag, s, sel, tool) {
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
	return res
}
