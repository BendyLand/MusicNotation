package visuals

import "layer"
import "score"
import "theory"
import win "window"

@(private)
handle_canvas_mouse_down :: proc(
	e: win.Event_Mouse_Down,
	mx, my: f32,
	s: ^score.Score,
	fonts: ^layer.Fonts,
	cam: ^layer.Camera,
	sel: ^score.Selection,
	tool: ^score.Editor_Tool,
	drag: ^Drag_State,
	win_w, win_h: f32,
	skip_history: ^bool,
) -> Editor_Event_Result {
	res := Editor_Event_Result{}
				layout := score.compute_score_layout(s, &fonts.music)
				sb := compute_canvas_scrollbars(&layout, cam^, win_w, win_h)
				if sb_axis, on_thumb := hit_test_canvas_scrollbar(sb, mx, my); sb_axis != .None {
					score.cancel_layout_drag(s, &drag.layout)
					score.cancel_dynamic_drag(&drag.dyn_drag)
					score.cancel_phrase_drag(&drag.phrase_drag)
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
						tool.is_tied,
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
				else if tool.mode == .Phrase {
					if tool.phrase_kind == .None {
						tool.phrase_kind = .Slur
					}
					ptarget := score.resolve_phrase_target(s, &layout, &fonts.music, world)
					if ptarget.valid {
						drag.phrase_drag = score.begin_phrase_drag(ptarget)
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
	return res
}

@(private)
handle_editor_mouse_up :: proc(
	e: win.Event_Mouse_Up,
	s: ^score.Score,
	fonts: ^layer.Fonts,
	tool: ^score.Editor_Tool,
	drag: ^Drag_State,
) -> Editor_Event_Result {
	res := Editor_Event_Result{}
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
			if drag.phrase_drag.active {
				act_phr := tool.phrase_kind != .None ? tool.phrase_kind : .Slur
				if score.finish_phrase_drag(s, &drag.phrase_drag, act_phr) {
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
	return res
}

@(private)
handle_editor_mouse_move :: proc(
	e: win.Event_Mouse_Move,
	s: ^score.Score,
	fonts: ^layer.Fonts,
	cam: ^layer.Camera,
	sel: ^score.Selection,
	tool: ^score.Editor_Tool,
	drag: ^Drag_State,
	win_w, win_h: f32,
) -> Editor_Event_Result {
	res := Editor_Event_Result{}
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
			else if drag.phrase_drag.active && tool.mode == .Phrase {
				layout := score.compute_score_layout(s, &fonts.music)
				world := layer.screen_to_world(
					cam^,
					win_w,
					win_h,
					{f32(e.x), f32(e.y)},
				)
				ptarget := score.resolve_phrase_target(s, &layout, &fonts.music, world)
				if score.update_phrase_drag(&drag.phrase_drag, ptarget) {
					res.redraw = true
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
			   tool.mode == .Phrase ||
			   (win.ctrl_held() &&
				   (f32(e.y) <= layer.TOOLBAR_H + 8.0 ||
					   f32(e.y - e.dy) <= layer.TOOLBAR_H + 8.0)) ||
			   f32(e.x) >= win_w - 32.0 ||
			   f32(e.y) >= win_h - layer.STATUS_H - 32.0 {
				res.redraw = true
			}
		}
	return res
}

@(private)
handle_editor_mouse_wheel :: proc(
	e: win.Event_Mouse_Wheel,
	s: ^score.Score,
	fonts: ^layer.Fonts,
	cam: ^layer.Camera,
	win_w, win_h: f32,
) -> Editor_Event_Result {
	res := Editor_Event_Result{}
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
	return res
}
