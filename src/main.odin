package main

import "audio"
import "core:os"
import "visuals"
import "visuals/layer"
import "visuals/score"
import win "visuals/window"
import "visuals/wizard"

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
	sys_idx, ph_x, ok := score.playhead_world_geometry(
		s,
		&layout,
		atlas,
		ph.measure_idx,
		ph.beat_frac,
	)
	if !ok {
		return
	}
	sys := layout.systems[sys_idx]

	pad: f32 = 24.0
	view_top := layer.TOOLBAR_H + pad
	view_bot := win_h - layer.STATUS_H - pad
	if view_bot > view_top {
		v_lo, v_hi, has_v := layer.canvas_axis_scroll_bounds(
			layout.canvas_h,
			layer.TOOLBAR_H,
			win_h - layer.STATUS_H,
			win_h,
			pad,
			cam.zoom,
		)
		canvas_cy := (view_top + view_bot) * 0.5
		center_off_y := (canvas_cy - win_h * 0.5) / cam.zoom

		if layout.view_mode == .Page_Vertical &&
		   s.page.height_pt * cam.zoom <= (view_bot - view_top) + 1.0 {
			page_top_w := f32(sys.page_idx) * layout.page_step_y
			page_bot_w := page_top_w + s.page.height_pt
			page_top_s := (page_top_w - cam.pos.y) * cam.zoom + win_h * 0.5
			page_bot_s := (page_bot_w - cam.pos.y) * cam.zoom + win_h * 0.5
			if page_top_s < view_top - 1.0 || page_bot_s > view_bot + 1.0 {
				target_y := (page_top_w + page_bot_w) * 0.5 - center_off_y
				cam.pos.y = has_v ? clamp(target_y, v_lo, v_hi) : target_y
			}
		}
		else {
			sys_top_w := sys.y - layout.space * 2.5
			sys_bot_w := sys.y + layout.system_h + layout.space * 2.5
			sys_top_s := (sys_top_w - cam.pos.y) * cam.zoom + win_h * 0.5
			sys_bot_s := (sys_bot_w - cam.pos.y) * cam.zoom + win_h * 0.5
			if sys_top_s < view_top || sys_bot_s > view_bot {
				sys_h_s := (sys_bot_w - sys_top_w) * cam.zoom
				top_anchor_s := view_top + 12.0
				target_y :=
					sys_h_s <= (view_bot - top_anchor_s) ? (sys_top_w + (win_h * 0.5 - top_anchor_s) / cam.zoom) : ((sys_top_w + sys_bot_w) * 0.5 - center_off_y)
				cam.pos.y = has_v ? clamp(target_y, v_lo, v_hi) : target_y
			}
		}
	}

	view_left := pad
	view_right := win_w - pad
	if view_right <= view_left {
		return
	}

	h_lo, h_hi, has_h := layer.canvas_axis_scroll_bounds(
		layout.canvas_w,
		0.0,
		win_w,
		win_w,
		pad,
		cam.zoom,
	)
	ph_x_s := (ph_x - cam.pos.x) * cam.zoom + win_w * 0.5
	left_anchor_s := min(view_left + 16.0, (view_left + view_right) * 0.5)

	if layout.view_mode == .Scroll {
		if !has_h {
			return
		}
		bar_x, bar_w := score.measure_x_and_w(&layout, ph.measure_idx)
		bar_left_s := (bar_x - cam.pos.x) * cam.zoom + win_w * 0.5
		bar_right_s := ((bar_x + bar_w) - cam.pos.x) * cam.zoom + win_w * 0.5
		bar_fits := bar_w * cam.zoom <= (view_right - left_anchor_s)

		if bar_fits {
			if bar_left_s < view_left || bar_right_s > view_right {
				if ph.measure_idx == 0 {
					cam.pos.x = h_lo
				}
				else {
					ideal_x := bar_x + (win_w * 0.5 - left_anchor_s) / cam.zoom
					cam.pos.x = clamp(ideal_x, h_lo, h_hi)
				}
			}
		}
		else if ph_x_s < view_left || ph_x_s > view_right {
			ideal_x := ph_x + (win_w * 0.5 - left_anchor_s) / cam.zoom
			cam.pos.x = clamp(ideal_x, h_lo, h_hi)
		}
	}
	else if layout.view_mode == .Page_Horizontal {
		page_left_w := sys.page_x
		page_right_w := sys.page_x + s.page.width_pt
		page_w_s := (page_right_w - page_left_w) * cam.zoom
		if page_w_s <= (view_right - view_left) + 1.0 {
			page_left_s := (page_left_w - cam.pos.x) * cam.zoom + win_w * 0.5
			page_right_s := (page_right_w - cam.pos.x) * cam.zoom + win_w * 0.5
			if page_left_s < view_left - 1.0 || page_right_s > view_right + 1.0 {
				// Align the newly entered page to the left margin so multiple pages fit ahead when wide
				ideal_x := page_left_w + (win_w * 0.5 - view_left) / cam.zoom
				cam.pos.x = has_h ? clamp(ideal_x, h_lo, h_hi) : (page_left_w + page_right_w) * 0.5
			}
		}
		else if has_h && (ph_x_s < view_left || ph_x_s > view_right) {
			ideal_x := ph_x + (win_w * 0.5 - left_anchor_s) / cam.zoom
			cam.pos.x = clamp(ideal_x, h_lo, h_hi)
		}
	}
	else if has_h && (ph_x_s < view_left || ph_x_s > view_right) {
		ideal_x := ph_x + (win_w * 0.5 - left_anchor_s) / cam.zoom
		cam.pos.x = clamp(ideal_x, h_lo, h_hi)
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
	hist: ^score.History,
	aud: ^audio.Engine,
	running: ^bool,
) {
	pb_cursor := Playback_Cursor {
		bpm = audio.DEFAULT_BPM,
	}
	last_win_w := scene.window.win_w
	last_win_h := scene.window.win_h
	for running^ {
		was_playing := audio.is_playing(aud)
		events, wait_ok := win.wait_events(scene.window, was_playing ? 16 : -1)
		if !wait_ok {
			break
		}
		needs_redraw := false
		score_dirty := false
		win_w := f32(scene.window.win_w)
		win_h := f32(scene.window.win_h)
		if scene.window.win_w != last_win_w || scene.window.win_h != last_win_h {
			if wiz.active || scene.window.settle_frames > 0 {
				fit_layout := score.compute_score_layout(s, &fonts.music)
				cam^ = score.fit_score_camera(s, &fit_layout, win_w, win_h)
			}
			last_win_w = scene.window.win_w
			last_win_h = scene.window.win_h
			needs_redraw = true
		}

		for event in events {
			if wiz.active {
				wres := visuals.handle_wizard_event(
					event,
					wiz,
					s,
					fonts,
					cam,
					sel,
					drag,
					win_w,
					win_h,
					hist,
				)
				if wres.quit {
					running^ = false
				}
				if wres.score_dirty {
					score_dirty = true
				}
				if wres.redraw {
					needs_redraw = true
				}
				continue
			}

			eres := visuals.handle_editor_event(
				event,
				s,
				fonts,
				cam,
				sel,
				tool,
				drag,
				audio.is_playing(aud),
				win_w,
				win_h,
				hist,
			)
			if eres.quit {
				running^ = false
			}
			if eres.open_wizard {
				audio.stop(aud)
				wizard.wizard_init(wiz, true)
			}
			if eres.stop_playback {
				audio.stop(aud)
			}
			if eres.toggle_playback {
				toggle_score_playback(aud, &pb_cursor, s, sel^)
			}
			if eres.trigger_a440 {
				audio.trigger_note(aud, 440.0, 0.35)
			}
			if eres.preview_note {
				preview_score_note(
					aud,
					s,
					eres.preview_part_idx,
					eres.preview_staff,
					eres.preview_measure,
					eres.preview_beat,
					eres.preview_pitch,
					eres.preview_dur,
					eres.preview_artic,
				)
			}
			if eres.export_pdf {
				score.export_score_pdf(s, fonts)
			}
			if eres.score_dirty {
				score_dirty = true
			}
			if eres.redraw {
				needs_redraw = true
			}
		}

		// Single centralized persistence point for all editor, popup, and wizard mutations
		if score_dirty {
			score.save_score(s)
		}

		now_playing := audio.is_playing(aud)
		if now_playing || now_playing != was_playing {
			needs_redraw = true
		}

		playhead := compute_score_playhead(aud, pb_cursor, s)
		if playhead.active && !wiz.active && !drag.panning && drag.scroll_drag == .None {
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
			drag.scroll_drag == .None
		if hide_os_cursor {
			cur_layout := score.compute_score_layout(s, &fonts.music)
			if visuals.point_over_canvas_scrollbar(&cur_layout, cam^, win_w, win_h, mouse) {
				hide_os_cursor = false
			}
		}
		win.set_cursor_visible(!hide_os_cursor)
		if running^ && needs_redraw {
			visuals.draw_scene(
				scene,
				s,
				fonts,
				cam^,
				sel^,
				tool^,
				wiz,
				drag^,
				now_playing,
				playhead,
				score.history_can_undo(hist),
				score.history_can_redo(hist),
			)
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
	hist: score.History
	defer score.history_destroy(&hist)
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
	win.show(&w)
	init_layout := score.compute_score_layout(&s, &fonts.music)
	cam := score.fit_score_camera(&s, &init_layout, f32(w.win_w), f32(w.win_h))
	sel := score.Selection{}
	tool := score.Editor_Tool {
		mode       = .Select,
		duration   = .Quarter,
		is_rest    = false,
		accidental = .None,
		artic_kind = .Accent,
		dyn_kind   = .MF,
	}
	drag := visuals.Drag_State{}
	running := true
	visuals.draw_scene(&scene, &s, &fonts, cam, sel, tool, &wiz, drag, false)
	win.set_text_input(&w, wiz.active && wiz.focus != .None)
	main_loop(&cam, &scene, &s, &fonts, &sel, &tool, &drag, &wiz, &hist, &aud, &running)
}
