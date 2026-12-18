package visuals

import "layer"
import "score"

compute_canvas_scrollbars :: proc(
	layout: ^score.Score_Layout,
	cam: layer.Camera,
	win_w, win_h: f32,
) -> Canvas_Scrollbars {
	view_x0: f32 = 0.0
	view_x1 := win_w
	view_y0 := layer.TOOLBAR_H
	view_y1 := win_h - layer.STATUS_H
	if view_x1 <= view_x0 + 36.0 || view_y1 <= view_y0 + 36.0 {
		return {}
	}

	pad: f32 = 24.0
	h_lo, h_hi, has_h := layer.canvas_axis_scroll_bounds(
		layout.canvas_w,
		view_x0,
		view_x1,
		win_w,
		pad,
		cam.zoom,
	)
	v_lo, v_hi, has_v := layer.canvas_axis_scroll_bounds(
		layout.canvas_h,
		view_y0,
		view_y1,
		win_h,
		pad,
		cam.zoom,
	)

	sb := Canvas_Scrollbars {
		has_h = has_h,
		has_v = has_v,
		h_lo  = h_lo,
		h_hi  = h_hi,
		v_lo  = v_lo,
		v_hi  = v_hi,
	}

	v_reserve: f32 = has_v ? (SCROLLBAR_THICK + SCROLLBAR_MARGIN * 2.0) : 0.0
	h_reserve: f32 = has_h ? (SCROLLBAR_THICK + SCROLLBAR_MARGIN * 2.0) : 0.0

	if has_h {
		hx0 := SCROLLBAR_MARGIN + 3.0
		hw := max(32.0, win_w - hx0 - SCROLLBAR_MARGIN - 3.0 - v_reserve)
		hy := view_y1 - SCROLLBAR_MARGIN - SCROLLBAR_THICK
		sb.h_track = {hx0, hy, hw, SCROLLBAR_THICK}
		tx, tw := layer.compute_scrollbar_thumb(
			hx0,
			hw,
			cam.pos.x,
			h_lo,
			h_hi,
			max(1.0, (view_x1 - view_x0) - pad * 2.0),
			layout.canvas_w * cam.zoom,
		)
		sb.h_thumb = {tx, hy, tw, SCROLLBAR_THICK}
	}

	if has_v {
		vy0 := view_y0 + SCROLLBAR_MARGIN + 3.0
		vh := max(32.0, (view_y1 - vy0) - SCROLLBAR_MARGIN - 3.0 - h_reserve)
		vx := win_w - SCROLLBAR_MARGIN - SCROLLBAR_THICK
		sb.v_track = {vx, vy0, SCROLLBAR_THICK, vh}
		ty, th := layer.compute_scrollbar_thumb(
			vy0,
			vh,
			cam.pos.y,
			v_lo,
			v_hi,
			max(1.0, (view_y1 - view_y0) - pad * 2.0),
			layout.canvas_h * cam.zoom,
		)
		sb.v_thumb = {vx, ty, SCROLLBAR_THICK, th}
	}

	return sb
}

hit_test_canvas_scrollbar :: proc(
	sb: Canvas_Scrollbars,
	mx, my: f32,
) -> (
	axis: Scrollbar_Axis,
	on_thumb: bool,
) {
	if sb.has_h {
		ht := sb.h_track
		if mx >= ht.x &&
		   mx <= ht.x + ht.w &&
		   my >= ht.y - SCROLLBAR_HIT_PAD &&
		   my <= ht.y + ht.h + SCROLLBAR_HIT_PAD {
			return .Horizontal, mx >= sb.h_thumb.x && mx <= sb.h_thumb.x + sb.h_thumb.w
		}
	}
	if sb.has_v {
		vt := sb.v_track
		if mx >= vt.x - SCROLLBAR_HIT_PAD &&
		   mx <= vt.x + vt.w + SCROLLBAR_HIT_PAD &&
		   my >= vt.y &&
		   my <= vt.y + vt.h {
			return .Vertical, my >= sb.v_thumb.y && my <= sb.v_thumb.y + sb.v_thumb.h
		}
	}
	return .None, false
}

point_over_canvas_scrollbar :: proc(
	layout: ^score.Score_Layout,
	cam: layer.Camera,
	win_w, win_h: f32,
	pt: [2]f32,
) -> bool {
	sb := compute_canvas_scrollbars(layout, cam, win_w, win_h)
	axis, _ := hit_test_canvas_scrollbar(sb, pt.x, pt.y)
	return axis != .None
}

apply_canvas_wheel :: proc(
	cam: ^layer.Camera,
	layout: ^score.Score_Layout,
	dx, dy: i32,
	ctrl, shift: bool,
	mouse: [2]f32,
	win_w, win_h: f32,
) -> bool {
	if shift {
		zoom_delta := dy != 0 ? dy : -dx
		if zoom_delta == 0 {
			return false
		}
		old_zoom := cam.zoom
		world_before := layer.screen_to_world(cam^, win_w, win_h, mouse)
		factor: f32 = zoom_delta > 0 ? 1.12 : (1.0 / 1.12)
		cam.zoom = clamp(cam.zoom * factor, 0.25, 8.0)
		if cam.zoom == old_zoom {
			return false
		}
		if mouse.y > layer.TOOLBAR_H && mouse.y < win_h - layer.STATUS_H {
			world_after := layer.screen_to_world(cam^, win_w, win_h, mouse)
			cam.pos += world_before - world_after
		}
		return true
	}

	if dx == 0 && dy == 0 {
		return false
	}
	sb := compute_canvas_scrollbars(layout, cam^, win_w, win_h)
	step_world := SCROLL_WHEEL_PX / max(0.05, cam.zoom)
	horiz_primary := layout.view_mode != .Page_Vertical

	pan_x: f32 = 0.0
	pan_y: f32 = 0.0
	if dy != 0 {
		if horiz_primary != ctrl {
			pan_x -= f32(dy) * step_world
		}
		else {
			pan_y -= f32(dy) * step_world
		}
	}
	if dx != 0 {
		pan_x += f32(dx) * step_world
	}

	old_pos := cam.pos
	if pan_x != 0.0 {
		cam.pos.x = layer.step_scroll_clamped(cam.pos.x, pan_x, sb.h_lo, sb.h_hi)
	}
	if pan_y != 0.0 {
		cam.pos.y = layer.step_scroll_clamped(cam.pos.y, pan_y, sb.v_lo, sb.v_hi)
	}
	return cam.pos != old_pos
}

jump_camera_to_score_edge :: proc(
	cam: ^layer.Camera,
	layout: ^score.Score_Layout,
	to_end: bool,
	win_w, win_h: f32,
) -> bool {
	sb := compute_canvas_scrollbars(layout, cam^, win_w, win_h)
	old_pos := cam.pos
	if layout.view_mode != .Page_Vertical {
		if sb.has_h {
			cam.pos.x = to_end ? sb.h_hi : sb.h_lo
		}
	}
	else {
		if sb.has_v {
			cam.pos.y = to_end ? sb.v_hi : sb.v_lo
		}
	}
	return cam.pos != old_pos
}

refit_camera_for_view_switch :: proc(
	s: ^score.Score,
	old_layout, new_layout: ^score.Score_Layout,
	old_cam: layer.Camera,
	sel: score.Selection,
	tool: score.Editor_Tool,
	win_w, win_h: f32,
) -> layer.Camera {
	anchor_m := -1
	if tool.mode == .Note_Select && tool.sel_note.active {
		anchor_m = tool.sel_note.measure_idx
	}
	else if sel.active {
		anchor_m = sel.start_measure
	}
	else {
		canvas_cy := (layer.TOOLBAR_H + (win_h - layer.STATUS_H)) * 0.5
		center_world := layer.screen_to_world(old_cam, win_w, win_h, {win_w * 0.5, canvas_cy})
		best_dist := max(f32)
		for sys_i in 0 ..< old_layout.system_count {
			sys := old_layout.systems[sys_i]
			sys_cy := sys.y + old_layout.system_h * 0.5
			dy := abs(center_world.y - sys_cy)
			for m in sys.start_measure ..< sys.end_measure {
				bx, bw := score.measure_x_and_w(old_layout, m)
				dx := abs(center_world.x - (bx + bw * 0.5))
				dist := dx + dy * 1.5
				if dist < best_dist {
					best_dist = dist
					anchor_m = m
				}
			}
		}
	}

	next_cam := score.fit_score_camera(s, new_layout, win_w, win_h)
	if anchor_m <= 0 || anchor_m >= new_layout.total_measures {
		return next_cam
	}

	sys_idx, ok := score.find_system_index_for_measure(new_layout, anchor_m)
	if !ok {
		return next_cam
	}
	sb := compute_canvas_scrollbars(new_layout, next_cam, win_w, win_h)
	sys := new_layout.systems[sys_idx]
	bx, bw := score.measure_x_and_w(new_layout, anchor_m)
	if sb.has_h {
		target_x :=
			new_layout.view_mode == .Page_Horizontal ? (sys.page_x + s.page.width_pt * 0.5) : (bx + bw * 0.5)
		next_cam.pos.x = clamp(target_x, sb.h_lo, sb.h_hi)
	}
	if sb.has_v {
		canvas_cy := (layer.TOOLBAR_H + (win_h - layer.STATUS_H)) * 0.5
		sys_mid_y := sys.y + new_layout.system_h * 0.5
		target_y := sys_mid_y - (canvas_cy - win_h * 0.5) / max(0.05, next_cam.zoom)
		next_cam.pos.y = clamp(target_y, sb.v_lo, sb.v_hi)
	}
	return next_cam
}

follow_playhead_camera :: proc(
	cam: ^layer.Camera,
	s: ^score.Score,
	layout: ^score.Score_Layout,
	atlas: ^layer.Glyph_Atlas,
	ph: score.Playhead,
	win_w, win_h: f32,
) {
	if !ph.active {
		return
	}
	sys_idx, ph_x, ok := score.playhead_world_geometry(
		s,
		layout,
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
		bar_x, bar_w := score.measure_x_and_w(layout, ph.measure_idx)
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
