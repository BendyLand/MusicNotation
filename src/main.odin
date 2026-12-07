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
				cam^ = layer.fit_camera_to_page(s.page, win_w, win_h)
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
			if eres.preview_note &&
			   eres.preview_part_idx >= 0 &&
			   eres.preview_part_idx < len(s.parts) {
				hz := theory.pitch_to_hz(eres.preview_pitch)
				dur := theory.rational_to_seconds(eres.preview_dur, audio.DEFAULT_BPM)
				inst := resolve_part_instrument(s.parts[eres.preview_part_idx])
				preview_mul: f32 = 1.0
				if eres.preview_staff >= 0 &&
				   eres.preview_staff < len(s.parts[eres.preview_part_idx].staves) {
					st := &s.parts[eres.preview_part_idx].staves[eres.preview_staff]
					pos_w := score.staff_pos_to_whole(st, eres.preview_measure, eres.preview_beat)
					preview_mul, _, _, _, _, _, _ = score.evaluate_staff_note_dynamics(
						s,
						eres.preview_part_idx,
						eres.preview_staff,
						pos_w,
						pos_w + 0.25,
					)
				}
				audio.trigger_note(aud, hz, dur, audio.DEFAULT_GAIN * preview_mul, inst)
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
	win.show(&w)
	cam := layer.fit_camera_to_page(s.page, f32(w.win_w), f32(w.win_h))
	sel := score.Selection{}
	tool := score.Editor_Tool {
		mode       = .Select,
		duration   = .Quarter,
		is_rest    = false,
		accidental = .None,
		dyn_kind   = .MF,
	}
	drag := visuals.Drag_State{}
	running := true
	visuals.draw_scene(&scene, &s, &fonts, cam, sel, tool, &wiz, drag, false)
	win.set_text_input(&w, wiz.active && wiz.focus != .None)
	main_loop(&cam, &scene, &s, &fonts, &sel, &tool, &drag, &wiz, &aud, &running)
}
