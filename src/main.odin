package main

import "audio"
import "core:os"
import "visuals"
import "visuals/layer"
import "visuals/score"
import win "visuals/window"
import "visuals/wizard"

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
		mouse := win.mouse_pos()
		in_canvas := mouse.y > layer.TOOLBAR_H && mouse.y < win_h - layer.STATUS_H
		want_playhead_follow :=
			playhead.active && !wiz.active && !drag.panning && drag.scroll_drag == .None
		hide_os_cursor :=
			!wiz.active &&
			!drag.popup.active &&
			tool.mode == .Note_Entry &&
			in_canvas &&
			!drag.panning &&
			drag.scroll_drag == .None

		has_frame_layout := false
		frame_layout: score.Score_Layout
		if want_playhead_follow || hide_os_cursor || (running^ && needs_redraw) {
			frame_layout = score.compute_score_layout(s, &fonts.music)
			has_frame_layout = true
		}

		if want_playhead_follow {
			visuals.follow_playhead_camera(cam, s, &frame_layout, &fonts.music, playhead, win_w, win_h)
		}

		win.set_text_input(scene.window, (wiz.active && wiz.focus != .None) || drag.popup.active)
		if hide_os_cursor &&
		   visuals.point_over_canvas_scrollbar(&frame_layout, cam^, win_w, win_h, mouse) {
			hide_os_cursor = false
		}
		win.set_cursor_visible(!hide_os_cursor)

		if running^ && needs_redraw && has_frame_layout {
			visuals.draw_scene_with_layout(
				scene,
				s,
				&frame_layout,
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
	visuals.draw_scene_with_layout(&scene, &s, &init_layout, &fonts, cam, sel, tool, &wiz, drag, false)
	win.set_text_input(&w, wiz.active && wiz.focus != .None)
	main_loop(&cam, &scene, &s, &fonts, &sel, &tool, &drag, &wiz, &hist, &aud, &running)
}
