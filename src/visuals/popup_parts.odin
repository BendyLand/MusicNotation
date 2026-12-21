package visuals

import "layer"
import "theory"
import win "window"

popup_open_parts_picker :: proc(
	popup: ^Layout_Popup,
	anchor_pos: [2]f32,
	anchor_in_screen: bool,
	default_preset: theory.Instrument_Preset,
) {
	popup^ = Layout_Popup {
		active             = true,
		mode               = .Parts_Picker,
		anchor_pos         = anchor_pos,
		anchor_in_screen   = anchor_in_screen,
		style_only         = true,
		active_part_view   = -1,
		hovered_style      = -1,
		hovered_part_row   = -2,
		hovered_remove_idx = -1,
		add_preset         = default_preset,
		hovered_add_preset = -1,
	}
}

@(private)
popup_parts_key_down :: proc(popup: ^Layout_Popup, e: win.Event_Key_Down) -> Popup_Event_Result {
			preset_cnt :: len(theory.Instrument_Preset)
			if popup.add_dropdown_open {
				cur_p :=
					(popup.hovered_add_preset >= 0 && popup.hovered_add_preset < preset_cnt) ? popup.hovered_add_preset : int(popup.add_preset)
				#partial switch e.key {
				case .Escape, .Left:
					popup.add_dropdown_open = false
					popup.hovered_add_preset = -1
					return {handled = true, action = .Redraw}
				case .V:
					popup^ = {}
					return {handled = true, action = .Cancel}
				case .Up:
					next_p := (cur_p - 1) %% preset_cnt
					popup.hovered_add_preset = next_p
					popup.add_preset = theory.Instrument_Preset(next_p)
					popup_scroll_add_to_preset(popup, next_p)
					return {handled = true, action = .Redraw}
				case .Down:
					next_p := (cur_p + 1) %% preset_cnt
					popup.hovered_add_preset = next_p
					popup.add_preset = theory.Instrument_Preset(next_p)
					popup_scroll_add_to_preset(popup, next_p)
					return {handled = true, action = .Redraw}
				case .Home:
					popup.hovered_add_preset = 0
					popup.add_preset = theory.Instrument_Preset(0)
					popup_scroll_add_to_preset(popup, 0)
					return {handled = true, action = .Redraw}
				case .End:
					last_p := preset_cnt - 1
					popup.hovered_add_preset = last_p
					popup.add_preset = theory.Instrument_Preset(last_p)
					popup_scroll_add_to_preset(popup, last_p)
					return {handled = true, action = .Redraw}
				case .Enter:
					if popup.part_count < PARTS_POPUP_MAX {
						chosen := theory.Instrument_Preset(cur_p)
						popup.add_preset = chosen
						popup.add_dropdown_open = false
						popup.hovered_add_preset = -1
						return {
							handled         = true,
							action          = .Add_Part,
							add_part_preset = chosen,
						}
					}
				}
				return {handled = true}
			}

			#partial switch e.key {
			case .Escape:
				if popup.drag_part_pressed {
					popup.drag_part_pressed = false
					popup.drag_part_moved = false
					return {handled = true, action = .Redraw}
				}
				popup^ = {}
				return {handled = true, action = .Cancel}
			case .V:
				popup^ = {}
				return {handled = true, action = .Cancel}
			case .Right, .Equals:
				if popup.part_count < PARTS_POPUP_MAX {
					popup_open_add_submenu(popup)
					return {handled = true, action = .Redraw}
				}
			case .Up:
				if popup.part_count > 1 {
					if e.shift {
						src_p :=
							(popup.hovered_part_row >= 0 && popup.hovered_part_row < popup.part_count) ? popup.hovered_part_row : popup.active_part_view
						if src_p > 0 && src_p < popup.part_count {
							dst_p := src_p - 1
							popup.hovered_part_row = dst_p
							popup.hovered_add_btn = false
							popup_scroll_parts_to_row(popup, dst_p)
							return {
								handled       = true,
								action        = .Move_Part,
								move_part_src = src_p,
								move_part_dst = dst_p,
							}
						}
						return {handled = true}
					}
					has_add_row := popup.part_count < PARTS_POPUP_MAX
					max_row := has_add_row ? popup.part_count : (popup.part_count - 1)
					cur :=
						(popup.hovered_part_row >= -1 && popup.hovered_part_row <= max_row) ? popup.hovered_part_row : popup.active_part_view
					total_items := max_row + 2
					next := ((cur + 1 - 1) %% total_items) - 1
					popup.hovered_part_row = next
					popup.hovered_add_btn = has_add_row && next == popup.part_count
					if next >= 0 && next < popup.part_count {
						popup_scroll_parts_to_row(popup, next)
					}
					return {handled = true, action = .Redraw}
				}
				else if popup.part_count < PARTS_POPUP_MAX {
					popup.hovered_add_btn = true
					return {handled = true, action = .Redraw}
				}
			case .Down:
				if popup.part_count > 1 {
					if e.shift {
						src_p :=
							(popup.hovered_part_row >= 0 && popup.hovered_part_row < popup.part_count) ? popup.hovered_part_row : popup.active_part_view
						if src_p >= 0 && src_p + 1 < popup.part_count {
							dst_p := src_p + 1
							popup.hovered_part_row = dst_p
							popup.hovered_add_btn = false
							popup_scroll_parts_to_row(popup, dst_p)
							return {
								handled       = true,
								action        = .Move_Part,
								move_part_src = src_p,
								move_part_dst = dst_p,
							}
						}
						return {handled = true}
					}
					has_add_row := popup.part_count < PARTS_POPUP_MAX
					max_row := has_add_row ? popup.part_count : (popup.part_count - 1)
					cur :=
						(popup.hovered_part_row >= -1 && popup.hovered_part_row <= max_row) ? popup.hovered_part_row : popup.active_part_view
					total_items := max_row + 2
					next := ((cur + 1 + 1) %% total_items) - 1
					popup.hovered_part_row = next
					popup.hovered_add_btn = has_add_row && next == popup.part_count
					if next >= 0 && next < popup.part_count {
						popup_scroll_parts_to_row(popup, next)
					}
					return {handled = true, action = .Redraw}
				}
				else if popup.part_count < PARTS_POPUP_MAX {
					popup.hovered_add_btn = true
					return {handled = true, action = .Redraw}
				}
			case .Enter:
				if popup.part_count <= 1 ||
				   (popup.hovered_part_row == popup.part_count && popup.part_count < PARTS_POPUP_MAX) {
					if popup.part_count < PARTS_POPUP_MAX {
						popup_open_add_submenu(popup)
						return {handled = true, action = .Redraw}
					}
				}
				else if popup.part_count > 1 {
					chosen :=
						(popup.hovered_part_row >= -1 && popup.hovered_part_row < popup.part_count) ? popup.hovered_part_row : popup.active_part_view
					popup^ = {}
					return {
						handled            = true,
						action             = .Select_Part_View,
						selected_part_view = chosen,
					}
				}
			case .Backspace, .Delete:
				if popup.part_count > 1 {
					rem_idx :=
						(popup.hovered_part_row >= 0 && popup.hovered_part_row < popup.part_count) ? popup.hovered_part_row : popup.active_part_view
					if rem_idx >= 0 && rem_idx < popup.part_count {
						return {
							handled         = true,
							action          = .Remove_Part,
							remove_part_idx = rem_idx,
						}
					}
				}
			}
			return {handled = true}
}

@(private)
popup_parts_mouse_down :: proc(
	popup: ^Layout_Popup,
	e: win.Event_Mouse_Down,
	rects: ^Popup_Rects,
	mx, my: f32,
) -> (res: Popup_Event_Result, intercepted: bool) {
	if popup.add_dropdown_open && layer.rect_contains(rects.add_sub_card, mx, my) {
		if e.button != .Left {
			return {handled = true}, true
		}
		preset_cnt :: len(theory.Instrument_Preset)
		preset_vis := min(preset_cnt, ADD_PRESET_VISIBLE_ROWS)
		for slot in 0 ..< preset_vis {
			p_i := popup.add_scroll + slot
			if p_i >= preset_cnt {
				break
			}
			if layer.rect_contains(rects.add_preset_btns[slot], mx, my) {
				if popup.part_count < PARTS_POPUP_MAX {
					chosen := theory.Instrument_Preset(p_i)
					popup.add_preset = chosen
					popup.add_dropdown_open = false
					popup.hovered_add_preset = -1
					return {
						handled         = true,
						action          = .Add_Part,
						add_part_preset = chosen,
					}, true
				}
				return {handled = true}, true
			}
		}
		tr := rects.add_scroll_track
		if mx >= tr.x - 4.0 && mx <= tr.x + tr.w + 6.0 && my >= tr.y && my <= tr.y + tr.h {
			max_sc := max(0, preset_cnt - ADD_PRESET_VISIBLE_ROWS)
			rel_t := clamp((my - tr.y) / max(1.0, tr.h), 0.0, 1.0)
			popup.add_scroll = int(rel_t * f32(max_sc) + 0.5)
			popup_clamp_add_scroll(popup)
			return {handled = true, action = .Redraw}, true
		}
		return {handled = true}, true
	}
	if layer.rect_contains(rects.card, mx, my) {
		if e.button != .Left {
			return {handled = true}, true
		}
		if popup.part_count > 1 {
			if layer.rect_contains(rects.part_full_btn, mx, my) {
				popup^ = {}
				return {
					handled            = true,
					action             = .Select_Part_View,
					selected_part_view = -1,
				}, true
			}
			vis_rows := min(popup.part_count, PARTS_VISIBLE_ROWS)
			for slot in 0 ..< vis_rows {
				p_idx := popup.part_scroll + slot
				if p_idx >= popup.part_count {
					break
				}
				if layer.rect_contains(rects.part_row_btns[slot], mx, my) {
					popup.add_dropdown_open = false
					popup.hovered_add_preset = -1
					popup.drag_part_pressed = true
					popup.drag_part_moved = false
					popup.drag_part_src = p_idx
					popup.drag_part_dst = p_idx
					popup.drag_press_y = my
					popup.drag_cur_y = my
					popup.drag_grab_dy = my - rects.part_row_btns[slot].y
					popup.hovered_part_row = p_idx
					return {handled = true, action = .Redraw}, true
				}
				if layer.rect_contains(rects.part_rem_btns[slot], mx, my) {
					return {
						handled         = true,
						action          = .Remove_Part,
						remove_part_idx = p_idx,
					}, true
				}
			}
		}
		if layer.rect_contains(rects.btn_add_part, mx, my) {
			if popup.part_count < PARTS_POPUP_MAX {
				if popup.add_dropdown_open {
					popup.add_dropdown_open = false
					popup.hovered_add_preset = -1
				}
				else {
					popup_open_add_submenu(popup)
				}
				return {handled = true, action = .Redraw}, true
			}
		}
		return {handled = true}, true
	}
	return {}, false
}

@(private)
popup_parts_mouse_move :: proc(popup: ^Layout_Popup, e: win.Event_Mouse_Move, rects: ^Popup_Rects) -> Popup_Event_Result {
			mx := f32(e.x)
			my := f32(e.y)
			if popup.drag_part_pressed && popup.part_count > 1 {
				popup.drag_cur_y = my
				if !popup.drag_part_moved && abs(my - popup.drag_press_y) > 4.0 {
					popup.drag_part_moved = true
				}
				if popup.drag_part_moved {
					vis_rows := min(popup.part_count, PARTS_VISIBLE_ROWS)
					list_y0 := rects.part_row_btns[0].y
					list_bot := list_y0 + f32(vis_rows) * 29.0 - 3.0
					if popup.part_count > PARTS_VISIBLE_ROWS {
						if my < list_y0 && popup.part_scroll > 0 {
							popup.part_scroll -= 1
						}
						else if my > list_bot &&
						        popup.part_scroll < popup.part_count - PARTS_VISIBLE_ROWS {
							popup.part_scroll += 1
						}
					}
					pill_cy := (my - popup.drag_grab_dy) + 13.0
					rel_slot := pill_cy < list_y0 ? 0 : int((pill_cy - list_y0) / 29.0)
					rel_slot = clamp(rel_slot, 0, vis_rows - 1)
					popup.drag_part_dst = clamp(
						popup.part_scroll + rel_slot,
						0,
						popup.part_count - 1,
					)
					popup.hovered_part_row = popup.drag_part_dst
					popup.hovered_remove_idx = -1
					return {handled = true, action = .Redraw}
				}
				return {handled = true}
			}
			next_row := -2
			next_rem := -1
			next_add_btn := false
			next_add_preset := -1
			if popup.add_dropdown_open && layer.rect_contains(rects.add_sub_card, mx, my) {
				preset_cnt :: len(theory.Instrument_Preset)
				preset_vis := min(preset_cnt, ADD_PRESET_VISIBLE_ROWS)
				for slot in 0 ..< preset_vis {
					p_i := popup.add_scroll + slot
					if p_i >= preset_cnt {
						break
					}
					if layer.rect_contains(rects.add_preset_btns[slot], mx, my) {
						next_add_preset = p_i
						break
					}
				}
			}
			else if layer.rect_contains(rects.card, mx, my) {
				if popup.part_count > 1 {
					if layer.rect_contains(rects.part_full_btn, mx, my) {
						next_row = -1
					}
					else {
						vis_rows := min(popup.part_count, PARTS_VISIBLE_ROWS)
						for slot in 0 ..< vis_rows {
							p_idx := popup.part_scroll + slot
							if p_idx >= popup.part_count {
								break
							}
							if layer.rect_contains(rects.part_row_btns[slot], mx, my) {
								next_row = p_idx
								break
							}
							if layer.rect_contains(rects.part_rem_btns[slot], mx, my) {
								next_rem = p_idx
								break
							}
						}
					}
				}
				if layer.rect_contains(rects.btn_add_part, mx, my) {
					next_add_btn = true
					next_row = popup.part_count
				}
			}
			if next_row != popup.hovered_part_row ||
			   next_rem != popup.hovered_remove_idx ||
			   next_add_btn != popup.hovered_add_btn ||
			   next_add_preset != popup.hovered_add_preset {
				popup.hovered_part_row = next_row
				popup.hovered_remove_idx = next_rem
				popup.hovered_add_btn = next_add_btn
				popup.hovered_add_preset = next_add_preset
				return {handled = true, action = .Redraw}
			}
			return {}
}

@(private)
popup_parts_mouse_up :: proc(
	popup: ^Layout_Popup,
	e: win.Event_Mouse_Up,
	anchor_screen: [2]f32,
	win_w, win_h: f32,
) -> Popup_Event_Result {
			mx := f32(e.x)
			my := f32(e.y)
			rects := compute_popup_rects(anchor_screen, win_w, win_h, popup)
			was_moved := popup.drag_part_moved
			src := popup.drag_part_src
			dst := popup.drag_part_dst
			popup.drag_part_pressed = false
			popup.drag_part_moved = false
			if was_moved {
				if src != dst &&
				   src >= 0 &&
				   src < popup.part_count &&
				   dst >= 0 &&
				   dst < popup.part_count {
					popup.hovered_part_row = dst
					return {
						handled       = true,
						action        = .Move_Part,
						move_part_src = src,
						move_part_dst = dst,
					}
				}
				return {handled = true, action = .Redraw}
			}
			slot := src - popup.part_scroll
			vis_rows := min(popup.part_count, PARTS_VISIBLE_ROWS)
			if slot >= 0 &&
			   slot < vis_rows &&
			   src >= 0 &&
			   src < popup.part_count &&
			   layer.rect_contains(rects.part_row_btns[slot], mx, my) {
				popup^ = {}
				return {
					handled            = true,
					action             = .Select_Part_View,
					selected_part_view = src,
				}
			}
			return {handled = true, action = .Redraw}
}

@(private)
popup_parts_mouse_wheel :: proc(
	popup: ^Layout_Popup,
	e: win.Event_Mouse_Wheel,
	anchor_screen: [2]f32,
	win_w, win_h: f32,
) -> Popup_Event_Result {
			if e.dy != 0 {
				rects := compute_popup_rects(anchor_screen, win_w, win_h, popup)
				mouse := win.mouse_pos()
				if popup.add_dropdown_open &&
				   (layer.rect_contains(rects.add_sub_card, mouse.x, mouse.y) ||
					   !layer.rect_contains(rects.card, mouse.x, mouse.y)) {
					prev_sc := popup.add_scroll
					popup.add_scroll += e.dy > 0 ? -1 : 1
					popup_clamp_add_scroll(popup)
					return {
						handled = true,
						action  = popup.add_scroll != prev_sc ? .Redraw : .None,
					}
				}
				if popup.part_count > PARTS_VISIBLE_ROWS {
					prev_scroll := popup.part_scroll
					popup.part_scroll += e.dy > 0 ? -1 : 1
					popup_clamp_parts_scroll(popup)
					return {
						handled = true,
						action  = popup.part_scroll != prev_scroll ? .Redraw : .None,
					}
				}
			}
			return {handled = true}
}
