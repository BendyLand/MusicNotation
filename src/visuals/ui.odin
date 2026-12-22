package visuals

import "layer"
import "score"
import "theory"
import win "window"
import "wizard"

draw_scene_with_layout :: proc(
	scene: ^win.Scene,
	s: ^score.Score,
	layout: ^score.Score_Layout,
	fonts: ^layer.Fonts,
	cam: layer.Camera,
	sel: score.Selection,
	tool: score.Editor_Tool,
	wiz: ^wizard.Wizard_State,
	drag: Drag_State,
	is_playing: bool,
	playhead: score.Playhead = {},
	can_undo: bool = false,
	can_redo: bool = false,
) {
	win.scene_begin(scene, {0.22, 0.23, 0.25, 1.0})
	win_w := f32(scene.window.win_w)
	win_h := f32(scene.window.win_h)
	mouse := win.mouse_pos()
	wiz_open := wiz != nil && wiz.active

	sb := compute_canvas_scrollbars(layout, cam, win_w, win_h)
	hov_sb_axis := Scrollbar_Axis.None
	if !wiz_open && !drag.popup.active && !drag.panning {
		hov_sb_axis, _ = hit_test_canvas_scrollbar(sb, mouse.x, mouse.y)
	}
	on_scrollbar := drag.scroll_drag != .None || hov_sb_axis != .None

	layer.draw_pages(
		win.scene_layer(scene, layer.LAYER_PAGE),
		layout.sheet_w,
		layout.sheet_h,
		layout.page_step_x,
		layout.page_step_y,
		layout.page_count,
	)
	score.draw_score(win.scene_layer(scene, layer.LAYER_SCORE), s, layout, fonts)

	overlay := win.scene_layer(scene, layer.LAYER_OVERLAY)
	score.draw_overlay(overlay, s, layout, sel, &fonts.music)
	score.draw_playhead(overlay, s, layout, &fonts.music, playhead)
	if !wiz_open && tool.mode == .Layout {
		hovered := score.Layout_Target{}
		if !drag.panning &&
		   !on_scrollbar &&
		   !drag.layout.active &&
		   !drag.popup.active &&
		   mouse.y > layer.TOOLBAR_H &&
		   mouse.y < win_h - layer.STATUS_H {
			world_mouse := layer.screen_to_world(cam, win_w, win_h, mouse)
			hovered = score.resolve_layout_target(s, layout, &fonts.music, world_mouse)
		}
		popup_target := drag.popup.active ? drag.popup_target : score.Layout_Target{}
		score.draw_layout_overlay(
			overlay,
			s,
			layout,
			&fonts.music,
			drag.layout,
			hovered,
			popup_target,
		)
	}
	else if !wiz_open && tool.mode == .Note_Select && tool.sel_note.active {
		score.draw_selected_note_overlay(overlay, s, layout, &fonts.music, tool.sel_note)
	}
	else if !wiz_open &&
	        tool.mode == .Erase &&
	        !drag.panning &&
	        !on_scrollbar &&
	        !drag.popup.active {
		if mouse.y > layer.TOOLBAR_H && mouse.y < win_h - layer.STATUS_H {
			world_mouse := layer.screen_to_world(cam, win_w, win_h, mouse)
			etarget := score.resolve_erase_target(s, layout, &fonts.music, world_mouse)
			score.draw_erase_cursor(overlay, s, layout, &fonts.music, etarget)
		}
	}
	else if !wiz_open && tool.mode == .Note_Entry && !drag.panning && !on_scrollbar {
		if mouse.y > layer.TOOLBAR_H && mouse.y < win_h - layer.STATUS_H {
			world_mouse := layer.screen_to_world(cam, win_w, win_h, mouse)
			target := score.resolve_note_target(
				s,
				layout,
				&fonts.music,
				tool.duration,
				tool.is_dotted,
				tool.is_rest,
				tool.accidental,
				world_mouse,
			)
			score.draw_note_cursor(
				overlay,
				layout,
				&fonts.music,
				tool,
				target,
				world_mouse,
			)
		}
	}
	else if !wiz_open &&
	        tool.mode == .Dynamics &&
	        !drag.panning &&
	        !on_scrollbar &&
	        !drag.popup.active {
		if mouse.y > layer.TOOLBAR_H && mouse.y < win_h - layer.STATUS_H {
			world_mouse := layer.screen_to_world(cam, win_w, win_h, mouse)
			act_dyn := tool.dyn_kind != .None ? tool.dyn_kind : .MF
			target := score.resolve_dynamic_target(
				s,
				layout,
				&fonts.music,
				world_mouse,
				drag.dyn_drag.active && theory.dynamic_is_spanner(act_dyn),
			)
			score.draw_dynamic_cursor(
				overlay,
				s,
				layout,
				fonts,
				act_dyn,
				target,
				drag.dyn_drag,
				world_mouse,
			)
		}
	}
	else if !wiz_open &&
	        tool.mode == .Articulation &&
	        !drag.panning &&
	        !on_scrollbar &&
	        !drag.popup.active {
		if mouse.y > layer.TOOLBAR_H && mouse.y < win_h - layer.STATUS_H {
			world_mouse := layer.screen_to_world(cam, win_w, win_h, mouse)
			act_art := tool.artic_kind != .None ? tool.artic_kind : .Accent
			target := score.resolve_articulation_target(s, layout, &fonts.music, world_mouse)
			score.draw_articulation_cursor(
				overlay,
				layout,
				&fonts.music,
				act_art,
				target,
				world_mouse,
			)
		}
	}
	else if !wiz_open &&
	        tool.mode == .Phrase &&
	        !drag.panning &&
	        !on_scrollbar &&
	        !drag.popup.active {
		if mouse.y > layer.TOOLBAR_H && mouse.y < win_h - layer.STATUS_H {
			world_mouse := layer.screen_to_world(cam, win_w, win_h, mouse)
			act_phr := tool.phrase_kind != .None ? tool.phrase_kind : .Slur
			target := score.resolve_phrase_target(s, layout, &fonts.music, world_mouse)
			score.draw_phrase_cursor(
				overlay,
				s,
				layout,
				fonts,
				act_phr,
				target,
				drag.phrase_drag,
				world_mouse,
			)
		}
	}

	ui_layer := win.scene_layer(scene, layer.LAYER_UI)
	if !wiz_open {
		draw_canvas_scrollbars(ui_layer, sb, drag.scroll_drag, hov_sb_axis)
	}
	if !wiz_open && drag.marquee {
		draw_marquee(
			ui_layer,
			f32(drag.press_pos.x),
			f32(drag.press_pos.y),
			f32(drag.cur_pos.x),
			f32(drag.cur_pos.y),
		)
	}
	barline_picker_open :=
		!wiz_open &&
		drag.popup.active &&
		drag.popup.mode == .Barline_Picker &&
		drag.popup.anchor_in_screen
	dynamics_picker_open :=
		!wiz_open &&
		drag.popup.active &&
		drag.popup.mode == .Dynamic_Picker &&
		drag.popup.anchor_in_screen
	artic_picker_open :=
		!wiz_open &&
		drag.popup.active &&
		drag.popup.mode == .Articulation_Picker &&
		drag.popup.anchor_in_screen
	parts_picker_open :=
		!wiz_open &&
		drag.popup.active &&
		drag.popup.mode == .Parts_Picker &&
		drag.popup.anchor_in_screen
	phrase_picker_open :=
		!wiz_open &&
		drag.popup.active &&
		drag.popup.mode == .Phrase_Picker &&
		drag.popup.anchor_in_screen
	tempo_popup_open :=
		!wiz_open &&
		drag.popup.active &&
		drag.popup.mode == .Tempo_Value &&
		drag.popup.anchor_in_screen
	draw_toolbar(
		ui_layer,
		s,
		layout,
		fonts,
		tool,
		sel,
		is_playing,
		win_w,
		barline_picker_open,
		dynamics_picker_open,
		artic_picker_open,
		can_undo,
		can_redo,
		parts_picker_open,
		phrase_picker_open,
		tempo_popup_open,
	)
	draw_status_bar(
		ui_layer,
		s,
		layout,
		fonts,
		tool,
		sel,
		is_playing,
		playhead,
		win_w,
		win_h,
	)

	pushed_popup := false
	if !wiz_open && drag.popup.active {
		popup_copy := drag.popup
		anchor_screen :=
			popup_copy.anchor_in_screen ? popup_copy.anchor_pos : layer.world_to_screen(cam, win_w, win_h, popup_copy.anchor_pos)
		win.scene_push(scene, .Screen)
		draw_layout_popup(
			win.scene_peek(scene),
			&popup_copy,
			fonts,
			anchor_screen,
			win_w,
			win_h,
		)
		pushed_popup = true
	}

	pushed_wizard := false
	if wiz_open {
		win.scene_push(scene, .Screen)
		wizard.draw_wizard(win.scene_peek(scene), wiz, fonts, win_w, win_h)
		pushed_wizard = true
	}

	pushed_tooltip := false
	if !wiz_open && win.ctrl_held() && mouse.y >= 0.0 && mouse.y <= layer.TOOLBAR_H {
		thit, btn_rect := toolbar_hit_test(mouse.x, mouse.y)
		if label := toolbar_hit_label(thit, is_playing); len(label) > 0 {
			win.scene_push(scene, .Screen)
			draw_toolbar_tooltip(win.scene_peek(scene), &fonts.text, label, btn_rect, win_w, win_h)
			pushed_tooltip = true
		}
	}

	win.scene_end(scene, cam)

	if pushed_tooltip {
		win.scene_pop(scene)
	}
	if pushed_wizard {
		win.scene_pop(scene)
	}
	if pushed_popup {
		win.scene_pop(scene)
	}
}

draw_scene :: proc(
	scene: ^win.Scene,
	s: ^score.Score,
	fonts: ^layer.Fonts,
	cam: layer.Camera,
	sel: score.Selection,
	tool: score.Editor_Tool,
	wiz: ^wizard.Wizard_State,
	drag: Drag_State,
	is_playing: bool,
	playhead: score.Playhead = {},
	can_undo: bool = false,
	can_redo: bool = false,
) {
	layout := score.compute_score_layout(s, &fonts.music)
	draw_scene_with_layout(
		scene,
		s,
		&layout,
		fonts,
		cam,
		sel,
		tool,
		wiz,
		drag,
		is_playing,
		playhead,
		can_undo,
		can_redo,
	)
}
