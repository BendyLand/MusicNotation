package visuals

import "layer"
import "score"
import "theory"
import win "window"

@(private)
handle_editor_key_down :: proc(
	e: win.Event_Key_Down,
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
			case .T:
				skip_history^ = true
				if open_tempo_popup_menu(drag, s, sel^) {
					res.redraw = true
				}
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
			   score.cancel_dynamic_drag(&drag.dyn_drag) ||
			   score.cancel_phrase_drag(&drag.phrase_drag) {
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
			        tool.mode == .Articulation ||
			        tool.mode == .Phrase {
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
		case .S:
			if !e.repeat && open_phrase_picker_menu(drag, s, sel, tool) {
				res.redraw = true
			}
		case .T:
			if !e.repeat {
				execute_tie_action(s, sel, tool, drag, &res)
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
			else if tool.mode == .Phrase && !drag.phrase_drag.active {
				mouse := win.mouse_pos()
				if mouse.y > layer.TOOLBAR_H && mouse.y < win_h - layer.STATUS_H {
					layout := score.compute_score_layout(s, &fonts.music)
					world := layer.screen_to_world(cam^, win_w, win_h, mouse)
					p_idx, st_idx, phr_idx, ok := score.resolve_phrase_at_world(
						s,
						&layout,
						&fonts.music,
						world,
					)
					if ok && score.remove_phrase_at(s, p_idx, st_idx, phr_idx) {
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
	return res
}
