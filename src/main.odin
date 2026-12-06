package main

import "audio"
import "core:os"
import "visuals"
import "visuals/layer"
import "visuals/score"
import "visuals/theory"
import win "visuals/window"
import "visuals/wizard"

@(private = "file")
apply_layout_action :: proc(
	s: ^score.Score,
	fonts: ^layer.Fonts,
	m_idx: int,
	op: proc(_: ^score.Score, _: ^score.Score_Layout, _: int) -> bool,
) -> bool {
	layout := score.compute_score_layout(s, &fonts.music)
	if op(s, &layout, m_idx) {
		score.save_score(s)
		return true
	}
	return false
}

@(private = "file")
follow_playhead_camera :: proc(
	cam: ^layer.Camera,
	s: ^score.Score,
	atlas: ^layer.Glyph_Atlas,
	ph: score.Playhead,
	win_w, win_h: f32,
) {
	if !ph.active {
		return
	}
	layout := score.compute_score_layout(s, atlas)
	sys, ph_x, ok := score.playhead_world_geometry(s, &layout, atlas, ph)
	if !ok {
		return
	}

	view_top := layer.TOOLBAR_H + 20.0
	view_bot := win_h - layer.STATUS_H - 20.0
	if view_bot > view_top {
		sys_top_w := sys.y - layout.space * 2.5
		sys_bot_w := sys.y + layout.system_h + layout.space * 2.5
		sys_top_s := (sys_top_w - cam.pos.y) * cam.zoom + win_h * 0.5
		sys_bot_s := (sys_bot_w - cam.pos.y) * cam.zoom + win_h * 0.5
		if sys_top_s < view_top || sys_bot_s > view_bot {
			sys_h_s := (sys_bot_w - sys_top_w) * cam.zoom
			target_y :=
				sys_h_s <= (view_bot - view_top) ? (sys_top_w + sys_bot_w) * 0.5 : (sys_top_w + (win_h * 0.5 - view_top) / cam.zoom)
			cam.pos.y += (target_y - cam.pos.y) * 0.18
		}
	}

	view_left: f32 = 24.0
	view_right := win_w - 24.0
	if view_right > view_left {
		ph_x_s := (ph_x - cam.pos.x) * cam.zoom + win_w * 0.5
		if ph_x_s < view_left || ph_x_s > view_right {
			cam.pos.x += (ph_x - cam.pos.x) * 0.15
		}
	}
}

main_loop :: proc(
	cam: ^layer.Camera,
	scene: ^win.Scene,
	s: ^score.Score,
	fonts: ^layer.Fonts,
	sel: ^score.Selection,
	tool: ^score.Editor_Tool,
	drag: ^visuals.Drag_State,
	wiz: ^wizard.Wizard_State,
	aud: ^audio.Engine,
	running: ^bool,
) {
	pb_cursor := Playback_Cursor {
		bpm = audio.DEFAULT_BPM,
	}
	for running^ {
		was_playing := audio.is_playing(aud)
		events, wait_ok := win.wait_events(scene.window, was_playing ? 16 : -1)
		if !wait_ok {
			break
		}
		needs_redraw := false
		win_w := f32(scene.window.win_w)
		win_h := f32(scene.window.win_h)
		for event in events {
			if wiz.active {
				if visuals.handle_wizard_event(
					event,
					wiz,
					s,
					fonts,
					cam,
					sel,
					win_w,
					win_h,
					running,
				) {
					needs_redraw = true
				}
				continue
			}
			if drag.popup.active {
				handled, popup_redraw := visuals.handle_layout_popup_event(
					event,
					&drag.popup,
					s,
					fonts,
					cam^,
					win_w,
					win_h,
				)
				if popup_redraw {
					needs_redraw = true
				}
				if handled {
					continue
				}
			}
			switch e in event {
			case win.Event_Quit:
				running^ = false
			case win.Event_Redraw:
				needs_redraw = true
			case win.Event_Text_Input:
			case win.Event_Key_Down:
				if e.ctrl {
					#partial switch e.key {
					case .A:
						score.cancel_layout_drag(s, &drag.layout)
						tool.mode = .Select
						sel^ = score.select_all_measures(s)
						needs_redraw = true
					case .N:
						audio.stop(aud)
						score.cancel_layout_drag(s, &drag.layout)
						drag^ = {}
						wizard.wizard_init(wiz, true)
						needs_redraw = true
					case .S:
						score.save_score(s)
					case .E, .P:
						score.export_score_pdf(s, fonts)
					case .Equals:
						score.cancel_layout_drag(s, &drag.layout)
						if score.add_measure_action(s, sel) {
							needs_redraw = true
						}
					case .Minus, .Backspace, .Delete:
						score.cancel_layout_drag(s, &drag.layout)
						if score.remove_measure_action(s, sel) {
							needs_redraw = true
						}
					}
					continue
				}
				#partial switch e.key {
				case .Escape:
					if score.cancel_layout_drag(s, &drag.layout) {
						needs_redraw = true
					}
					else if audio.is_playing(aud) {
						audio.stop(aud)
						needs_redraw = true
					}
					else if tool.mode == .Note_Entry || tool.mode == .Layout {
						tool.mode = .Select
						needs_redraw = true
					}
					else if sel.active {
						sel^ = {}
						needs_redraw = true
					}
					else {
						running^ = false
					}
				case .Space:
					if !e.repeat {
						toggle_score_playback(aud, &pb_cursor, s, sel^)
						needs_redraw = true
					}
				case .P:
					audio.trigger_note(aud, 440.0, 0.35)
				case .C:
					score.toggle_concert_pitch(s)
					needs_redraw = true
				case .M:
					score.cancel_layout_drag(s, &drag.layout)
					if tool.mode == .Layout {
						tool.mode = .Select
					}
					else {
						tool.mode = .Layout
						sel^ = {}
					}
					needs_redraw = true
				case .Tab:
					score.cancel_layout_drag(s, &drag.layout)
					if e.shift {
						tool.mode = tool.mode == .Layout ? .Select : .Layout
						sel^ = {}
					}
					else if tool.mode == .Select {
						tool.mode = .Note_Entry
						sel^ = {}
					}
					else {
						tool.mode = .Select
					}
					needs_redraw = true
				case .Down:
					if tool.mode == .Select &&
					   sel.active &&
					   apply_layout_action(
						   s,
						   fonts,
						   sel.start_measure,
						   score.push_measure_next_line,
					   ) {
						needs_redraw = true
					}
				case .Up:
					if tool.mode == .Select &&
					   sel.active &&
					   apply_layout_action(
						   s,
						   fonts,
						   sel.start_measure,
						   score.pull_measure_prev_line,
					   ) {
						needs_redraw = true
					}
				case .L:
					if tool.mode == .Select &&
					   sel.active &&
					   apply_layout_action(s, fonts, sel.start_measure, score.lock_system) {
						needs_redraw = true
					}
				case .U:
					if tool.mode == .Select &&
					   sel.active &&
					   apply_layout_action(s, fonts, sel.start_measure, score.unlock_system) {
						needs_redraw = true
					}
				case .Backspace, .Delete:
					if tool.mode == .Select && sel.active {
						if score.clear_selection(s, sel^) {
							score.save_score(s)
							needs_redraw = true
						}
					}
					else if tool.mode == .Note_Entry {
						mouse := win.mouse_pos()
						if mouse.y > layer.TOOLBAR_H && mouse.y < win_h - layer.STATUS_H {
							world := layer.screen_to_world(cam^, win_w, win_h, mouse)
							if score.pop_entry_at_world(s, &fonts.music, world) {
								score.save_score(s)
								needs_redraw = true
							}
						}
					}
					else if tool.mode == .Layout && !drag.layout.active {
						mouse := win.mouse_pos()
						if mouse.y > layer.TOOLBAR_H && mouse.y < win_h - layer.STATUS_H {
							world := layer.screen_to_world(cam^, win_w, win_h, mouse)
							if score.reset_layout_at_world(s, &fonts.music, world) {
								score.save_score(s)
								needs_redraw = true
							}
						}
					}
				case .Num_0:
					cam^ = layer.fit_camera_to_page(s.page, win_w, win_h)
					needs_redraw = true
				case .Num_1 ..= .Num_6:
					score.cancel_layout_drag(s, &drag.layout)
					tool.mode = .Note_Entry
					tool.duration = theory.Note_Kind(int(e.key) - int(win.Key.Num_1))
					sel^ = {}
					needs_redraw = true
				case .R:
					score.cancel_layout_drag(s, &drag.layout)
					if tool.mode != .Note_Entry {
						tool.mode = .Note_Entry
						tool.is_rest = true
						sel^ = {}
					}
					else {
						tool.is_rest = !tool.is_rest
					}
					needs_redraw = true
				case .Minus:
					score.cancel_layout_drag(s, &drag.layout)
					score.toggle_accidental(tool, .Flat)
					sel^ = {}
					needs_redraw = true
				case .N:
					score.cancel_layout_drag(s, &drag.layout)
					score.toggle_accidental(tool, .Natural)
					sel^ = {}
					needs_redraw = true
				case .Equals:
					score.cancel_layout_drag(s, &drag.layout)
					score.toggle_accidental(tool, .Sharp)
					sel^ = {}
					needs_redraw = true
				}
			case win.Event_Mouse_Down:
				if e.button == .Right {
					mx := f32(e.x)
					my := f32(e.y)
					if tool.mode == .Layout &&
					   my > layer.TOOLBAR_H &&
					   my < win_h - layer.STATUS_H {
						world := layer.screen_to_world(cam^, win_w, win_h, {mx, my})
						box_target := score.hit_test_layout_box(s, &fonts.music, world)
						if box_target.kind != .None {
							score.cancel_layout_drag(s, &drag.layout)
							if visuals.open_layout_popup(&drag.popup, s, &fonts.music, box_target) {
								needs_redraw = true
								continue
							}
						}
					}
					drag.panning = true
					needs_redraw = true
				}
				else if e.button == .Left {
					mx := f32(e.x)
					my := f32(e.y)
					if my <= layer.TOOLBAR_H {
						switch visuals.toolbar_click(tool, mx, my) {
						case .None:
						case .New_Score:
							audio.stop(aud)
							score.cancel_layout_drag(s, &drag.layout)
							drag^ = {}
							wizard.wizard_init(wiz, true)
							needs_redraw = true
						case .Toggle_Playback:
							toggle_score_playback(aud, &pb_cursor, s, sel^)
							needs_redraw = true
						case .Tool_Changed:
							score.cancel_layout_drag(s, &drag.layout)
							visuals.close_layout_popup(&drag.popup)
							drag.left_down = false
							drag.marquee = false
							if tool.mode != .Select {
								sel^ = {}
							}
							needs_redraw = true
						case .Add_Measure:
							score.cancel_layout_drag(s, &drag.layout)
							if score.add_measure_action(s, sel) {
								needs_redraw = true
							}
						case .Remove_Measure:
							score.cancel_layout_drag(s, &drag.layout)
							if score.remove_measure_action(s, sel) {
								needs_redraw = true
							}
						case .Push_Measure_Down:
							if sel.active &&
							   apply_layout_action(
								   s,
								   fonts,
								   sel.start_measure,
								   score.push_measure_next_line,
							   ) {
								needs_redraw = true
							}
						case .Pull_Measure_Up:
							if sel.active &&
							   apply_layout_action(
								   s,
								   fonts,
								   sel.start_measure,
								   score.pull_measure_prev_line,
							   ) {
								needs_redraw = true
							}
						case .Toggle_System_Lock:
							if sel.active &&
							   apply_layout_action(
								   s,
								   fonts,
								   sel.start_measure,
								   score.toggle_system_lock,
							   ) {
								needs_redraw = true
							}
						case .Toggle_Concert_Pitch:
							score.toggle_concert_pitch(s)
							needs_redraw = true
						case .Export_Pdf:
							score.export_score_pdf(s, fonts)
						}
					}
					else if my < win_h - layer.STATUS_H {
						world := layer.screen_to_world(cam^, win_w, win_h, {mx, my})
						if tool.mode == .Select {
							drag.left_down = true
							drag.marquee = false
							drag.press_pos = {e.x, e.y}
							drag.cur_pos = {e.x, e.y}
							next_sel := score.hit_test_measure(s, &fonts.music, world)
							if next_sel != sel^ {
								sel^ = next_sel
								needs_redraw = true
							}
						}
						else if tool.mode == .Note_Entry {
							target := score.resolve_note_target(s, &fonts.music, tool^, world)
							if score.apply_note_click(s, &fonts.music, tool^, world) {
								if !tool.is_rest && !target.will_delete && target.kind != .None {
									hz := theory.pitch_to_hz(target.pitch)
									dur := theory.rational_to_seconds(
										target.effective_dur,
										audio.DEFAULT_BPM,
									)
									inst := resolve_part_instrument(s.parts[target.part_idx])
									audio.trigger_note(aud, hz, dur, audio.DEFAULT_GAIN, inst)
								}
								score.save_score(s)
								needs_redraw = true
							}
						}
						else if tool.mode == .Layout {
							if e.clicks >= 2 {
								box_target := score.hit_test_layout_box(s, &fonts.music, world)
								if box_target.kind != .None {
									score.cancel_layout_drag(s, &drag.layout)
									if visuals.open_layout_popup(
										&drag.popup,
										s,
										&fonts.music,
										box_target,
									) {
										needs_redraw = true
										continue
									}
								}
							}
							target := score.resolve_layout_target(s, &fonts.music, world)
							if target.kind != .None {
								drag.layout = score.begin_layout_drag(s, target)
								needs_redraw = true
							}
						}
					}
				}
			case win.Event_Mouse_Up:
				if e.button == .Right {
					drag.panning = false
					needs_redraw = true
				}
				else if e.button == .Left {
					if drag.layout.active {
						if score.finish_layout_drag(s, &fonts.music, &drag.layout) {
							score.save_score(s)
						}
						needs_redraw = true
					}
					if drag.marquee {
						needs_redraw = true
					}
					drag.left_down = false
					drag.marquee = false
				}
			case win.Event_Mouse_Move:
				if drag.panning {
					cam.pos -= {f32(e.dx), f32(e.dy)} / cam.zoom
					needs_redraw = true
				}
				else {
					if drag.layout.active && tool.mode == .Layout {
						world := layer.screen_to_world(
							cam^,
							win_w,
							win_h,
							{f32(e.x), f32(e.y)},
						)
						if score.update_layout_drag(s, &fonts.music, &drag.layout, world.x) {
							needs_redraw = true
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
							world_r := layer.Rect {
								x = min(p0.x, p1.x),
								y = min(p0.y, p1.y),
								w = abs(p1.x - p0.x),
								h = abs(p1.y - p0.y),
							}
							sel^ = score.select_measures_in_rect(s, &fonts.music, world_r)
							needs_redraw = true
						}
					}
					if tool.mode == .Note_Entry || tool.mode == .Layout || win.ctrl_held() {
						needs_redraw = true
					}
				}
			case win.Event_Mouse_Wheel:
				if e.dy != 0 {
					factor: f32 = e.dy > 0 ? 1.1 : (1.0 / 1.1)
					cam.zoom = clamp(cam.zoom * factor, 0.25, 8.0)
					needs_redraw = true
				}
			}
		}

		now_playing := audio.is_playing(aud)
		if now_playing || now_playing != was_playing {
			needs_redraw = true
		}

		playhead := compute_score_playhead(aud, pb_cursor, s)
		if playhead.active && !wiz.active && !drag.panning {
			follow_playhead_camera(cam, s, &fonts.music, playhead, win_w, win_h)
		}

		win.set_text_input(scene.window, (wiz.active && wiz.focus != .None) || drag.popup.active)
		mouse := win.mouse_pos()
		in_canvas := mouse.y > layer.TOOLBAR_H && mouse.y < win_h - layer.STATUS_H
		hide_os_cursor :=
			!wiz.active &&
			!drag.popup.active &&
			tool.mode == .Note_Entry &&
			in_canvas &&
			!drag.panning &&
			!win.ctrl_held()
		win.set_cursor_visible(!hide_os_cursor)
		if running^ && needs_redraw {
			visuals.draw_scene(scene, s, fonts, cam^, sel^, tool^, wiz, drag^, now_playing, playhead)
		}
	}
}

main :: proc() {
	context.allocator = track_leaks_init()
	defer track_leaks_finish()
	wiz: wizard.Wizard_State
	defer wizard.wizard_destroy(&wiz)
	s: score.Score
	loaded := false
	if len(os.args) > 1 {
		s, loaded = score.load(os.args[1])
	}
	if !loaded {
		s = score.make_demo()
		wizard.wizard_init(&wiz, false)
	}
	defer score.destroy(&s)
	w, ok := win.create(
		"Notation",
		win.TARGET_WIDTH,
		win.TARGET_HEIGHT,
		win.MIN_WIDTH,
		win.MIN_HEIGHT,
	)
	if !ok {
		return
	}
	defer win.destroy(&w)
	aud, _ := audio.create()
	defer audio.destroy(&aud)
	fonts, font_ok := layer.fonts_create()
	if !font_ok {
		return
	}
	defer layer.fonts_destroy(&fonts)
	scene := win.scene_init(&w, .World, .World, .World, .Screen)
	cam := layer.fit_camera_to_page(s.page, f32(w.win_w), f32(w.win_h))
	sel := score.Selection{}
	tool := score.Editor_Tool {
		mode       = .Select,
		duration   = .Quarter,
		is_rest    = false,
		accidental = .None,
	}
	drag := visuals.Drag_State{}
	running := true
	win.set_text_input(&w, wiz.active && wiz.focus != .None)
	visuals.draw_scene(&scene, &s, &fonts, cam, sel, tool, &wiz, drag, false)
	main_loop(&cam, &scene, &s, &fonts, &sel, &tool, &drag, &wiz, &aud, &running)
}
