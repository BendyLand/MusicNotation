package visuals

import "core:strconv"
import "core:strings"
import "layer"
import "theory"
import win "window"

popup_open :: proc(
	popup: ^Layout_Popup,
	title: string,
	cur_val, default_val, min_val, max_val: f32,
	anchor_world: [2]f32,
	has_styles: bool = false,
	cur_style: theory.Barline_Style = .Single_Thin,
	has_y: bool = false,
	cur_val_y: f32 = 0.0,
	default_val_y: f32 = 0.0,
	min_val_y: f32 = 0.0,
	max_val_y: f32 = 0.0,
	is_offset_xy: bool = false,
) {
	popup^ = Layout_Popup {
		active           = true,
		mode             = .Layout_Value,
		cur_val          = cur_val,
		default_val      = default_val,
		min_val          = min_val,
		max_val          = max_val,
		has_y            = has_y,
		is_offset_xy     = is_offset_xy,
		cur_val_y        = cur_val_y,
		default_val_y    = default_val_y,
		min_val_y        = min_val_y,
		max_val_y        = max_val_y,
		focus_y          = false,
		anchor_pos       = anchor_world,
		anchor_in_screen = false,
		has_styles       = has_styles,
		style_only       = false,
		cur_style        = cur_style,
		hovered_style    = -1,
	}
	tlen := min(len(title), len(popup.title_buf))
	copy(popup.title_buf[:tlen], title[:tlen])
	popup.title_len = tlen
	popup_set_field_str(popup, false, cur_val)
	if has_y {
		popup_set_field_str(popup, true, cur_val_y)
	}
}

popup_open_style_picker :: proc(
	popup: ^Layout_Popup,
	title: string,
	cur_style: theory.Barline_Style,
	anchor_pos: [2]f32,
	anchor_in_screen: bool,
) {
	popup^ = Layout_Popup {
		active           = true,
		mode             = .Barline_Picker,
		anchor_pos       = anchor_pos,
		anchor_in_screen = anchor_in_screen,
		has_styles       = true,
		style_only       = true,
		cur_style        = cur_style,
		hovered_style    = -1,
	}
	tlen := min(len(title), len(popup.title_buf))
	copy(popup.title_buf[:tlen], title[:tlen])
	popup.title_len = tlen
}

popup_open_dynamic_picker :: proc(
	popup: ^Layout_Popup,
	title: string,
	cur_dynamic: theory.Dynamic_Kind,
	anchor_pos: [2]f32,
	anchor_in_screen: bool,
	has_sel_actions: bool,
) {
	popup^ = Layout_Popup {
		active           = true,
		mode             = .Dynamic_Picker,
		anchor_pos       = anchor_pos,
		anchor_in_screen = anchor_in_screen,
		style_only       = true,
		has_sel_actions  = has_sel_actions,
		cur_dynamic      = cur_dynamic,
		hovered_style    = -1,
	}
	tlen := min(len(title), len(popup.title_buf))
	copy(popup.title_buf[:tlen], title[:tlen])
	popup.title_len = tlen
}

popup_open_articulation_picker :: proc(
	popup: ^Layout_Popup,
	title: string,
	cur_articulation: theory.Articulation_Kind,
	anchor_pos: [2]f32,
	anchor_in_screen: bool,
	has_sel_actions: bool,
) {
	popup^ = Layout_Popup {
		active           = true,
		mode             = .Articulation_Picker,
		anchor_pos       = anchor_pos,
		anchor_in_screen = anchor_in_screen,
		style_only       = true,
		has_sel_actions  = has_sel_actions,
		cur_articulation = cur_articulation,
		hovered_style    = -1,
	}
	tlen := min(len(title), len(popup.title_buf))
	copy(popup.title_buf[:tlen], title[:tlen])
	popup.title_len = tlen
}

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

popup_close :: proc(popup: ^Layout_Popup) {
	popup^ = {}
}

popup_handle_event :: proc(
	popup: ^Layout_Popup,
	event: win.Event,
	text_atlas: ^layer.Glyph_Atlas,
	anchor_screen: [2]f32,
	win_w, win_h: f32,
) -> Popup_Event_Result {
	if !popup.active {
		return {}
	}

	#partial switch e in event {
	case win.Event_Text_Input:
		if popup.style_only || win.ctrl_held() {
			return {handled = true}
		}
		text := e.text
		changed := popup_insert_numeric_bytes(popup, text[:e.len])
		return {handled = true, action = changed ? .Redraw : .None}

	case win.Event_Key_Down:
		if popup.mode == .Parts_Picker {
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
					popup_close(popup)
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
				popup_close(popup)
				return {handled = true, action = .Cancel}
			case .V:
				popup_close(popup)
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
					popup_close(popup)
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
		if popup.mode == .Articulation_Picker {
			art_cnt :: len(ARTICULATION_PICKER_KINDS)
			cur_idx := 3 // default Accent
			for k, idx in ARTICULATION_PICKER_KINDS {
				if k == popup.cur_articulation {
					cur_idx = idx
					break
				}
			}
			if popup.hovered_style >= 0 && popup.hovered_style < art_cnt {
				cur_idx = popup.hovered_style
			}
			#partial switch e.key {
			case .Escape, .A:
				popup_close(popup)
				return {handled = true, action = .Cancel}
			case .Enter:
				chosen := ARTICULATION_PICKER_KINDS[cur_idx]
				popup_close(popup)
				return {
					handled               = true,
					action                = .Select_Articulation,
					selected_articulation = chosen,
				}
			case .Backspace, .Delete:
				popup_close(popup)
				return {handled = true, action = .Clear_Articulation}
			case .Left:
				popup.hovered_style = (cur_idx - 1) %% art_cnt
				return {handled = true, action = .Redraw}
			case .Right:
				popup.hovered_style = (cur_idx + 1) %% art_cnt
				return {handled = true, action = .Redraw}
			case .Up, .Down:
				popup.hovered_style = (cur_idx + 5) %% art_cnt
				return {handled = true, action = .Redraw}
			}
			return {handled = true}
		}
		if popup.mode == .Dynamic_Picker {
			dyn_cnt :: len(DYNAMIC_PICKER_KINDS)
			cur_idx := 4 // default MF
			for k, idx in DYNAMIC_PICKER_KINDS {
				if k == popup.cur_dynamic {
					cur_idx = idx
					break
				}
			}
			if popup.hovered_style >= 0 && popup.hovered_style < dyn_cnt {
				cur_idx = popup.hovered_style
			}
			#partial switch e.key {
			case .Escape, .D:
				popup_close(popup)
				return {handled = true, action = .Cancel}
			case .Enter:
				chosen := DYNAMIC_PICKER_KINDS[cur_idx]
				popup_close(popup)
				return {
					handled          = true,
					action           = .Select_Dynamic,
					selected_dynamic = chosen,
				}
			case .Backspace, .Delete:
				if popup.has_sel_actions {
					popup_close(popup)
					return {handled = true, action = .Clear_Dynamics}
				}
			case .Left:
				popup.hovered_style = (cur_idx - 1) %% dyn_cnt
				return {handled = true, action = .Redraw}
			case .Right:
				popup.hovered_style = (cur_idx + 1) %% dyn_cnt
				return {handled = true, action = .Redraw}
			case .Up:
				popup.hovered_style = (cur_idx - 5) %% dyn_cnt
				return {handled = true, action = .Redraw}
			case .Down:
				popup.hovered_style = (cur_idx + 5) %% dyn_cnt
				return {handled = true, action = .Redraw}
			}
			return {handled = true}
		}
		if popup.style_only {
			#partial switch e.key {
			case .Escape, .B:
				popup_close(popup)
				return {handled = true, action = .Cancel}
			case .Enter:
				chosen :=
					popup.hovered_style >= 0 && popup.hovered_style < len(theory.Barline_Style) ? theory.Barline_Style(popup.hovered_style) : popup.cur_style
				popup_close(popup)
				return {
					handled        = true,
					action         = .Select_Style,
					selected_style = chosen,
				}
			case .Left:
				cur_idx := popup.hovered_style >= 0 ? popup.hovered_style : int(popup.cur_style)
				popup.hovered_style = (cur_idx - 1) %% len(theory.Barline_Style)
				return {handled = true, action = .Redraw}
			case .Right:
				cur_idx := popup.hovered_style >= 0 ? popup.hovered_style : int(popup.cur_style)
				popup.hovered_style = (cur_idx + 1) %% len(theory.Barline_Style)
				return {handled = true, action = .Redraw}
			case .Up, .Down:
				cur_idx := popup.hovered_style >= 0 ? popup.hovered_style : int(popup.cur_style)
				popup.hovered_style = (cur_idx + 5) %% len(theory.Barline_Style)
				return {handled = true, action = .Redraw}
			}
			return {handled = true}
		}
		is_y := popup.has_y && popup.focus_y
		tbuf := is_y ? &popup.input_y : &popup.input
		caret_ptr := is_y ? &popup.caret_y : &popup.caret
		anchor_ptr := is_y ? &popup.sel_anchor_y : &popup.sel_anchor
		if e.ctrl {
			#partial switch e.key {
			case .A:
				anchor_ptr^ = 0
				caret_ptr^ = tbuf.len
				return {handled = true, action = .Redraw}
			case .C, .Insert:
				popup_copy_to_clipboard(popup)
				return {handled = true}
			case .X:
				return {handled = true, action = popup_cut_to_clipboard(popup) ? .Redraw : .None}
			case .V:
				return {handled = true, action = popup_paste_from_clipboard(popup) ? .Redraw : .None}
			}
		}
		if e.shift {
			if e.key == .Insert {
				return {handled = true, action = popup_paste_from_clipboard(popup) ? .Redraw : .None}
			}
			if e.key == .Delete {
				return {handled = true, action = popup_cut_to_clipboard(popup) ? .Redraw : .None}
			}
		}
		#partial switch e.key {
		case .Escape:
			popup_close(popup)
			return {handled = true, action = .Cancel}
		case .Tab:
			if popup.has_y {
				popup.focus_y = !popup.focus_y
				popup.selecting_text = false
				if popup.focus_y {
					popup.sel_anchor_y = 0
					popup.caret_y = popup.input_y.len
				}
				else {
					popup.sel_anchor = 0
					popup.caret = popup.input.len
				}
				return {handled = true, action = .Redraw}
			}
			return {handled = true}
		case .Enter:
			if vx, vy, ok := popup_parse_values(popup); ok {
				popup_close(popup)
				return {handled = true, action = .Apply, value = vx, value_y = vy}
			}
			return {handled = true}
		case .Up:
			popup_step_field_value(popup, is_y, e.shift ? 5.0 : 1.0)
			return {handled = true, action = .Redraw}
		case .Down:
			popup_step_field_value(popup, is_y, e.shift ? -5.0 : -1.0)
			return {handled = true, action = .Redraw}
		case .Backspace:
			if lo, hi, has_sel := popup_active_sel_range(popup); has_sel {
				layer.text_buf_delete_range(tbuf, lo, hi)
				caret_ptr^ = lo
				anchor_ptr^ = lo
				return {handled = true, action = .Redraw}
			}
			if layer.text_buf_backspace(tbuf, caret_ptr, e.ctrl) {
				anchor_ptr^ = caret_ptr^
				return {handled = true, action = .Redraw}
			}
			return {handled = true}
		case .Delete:
			if lo, hi, has_sel := popup_active_sel_range(popup); has_sel {
				layer.text_buf_delete_range(tbuf, lo, hi)
				caret_ptr^ = lo
				anchor_ptr^ = lo
				return {handled = true, action = .Redraw}
			}
			if layer.text_buf_delete(tbuf, caret_ptr) {
				anchor_ptr^ = caret_ptr^
				return {handled = true, action = .Redraw}
			}
			return {handled = true}
		case .Left:
			if e.shift {
				if caret_ptr^ > 0 {
					caret_ptr^ -= 1
					return {handled = true, action = .Redraw}
				}
				return {handled = true}
			}
			if lo, _, has_sel := popup_active_sel_range(popup); has_sel {
				caret_ptr^ = lo
				anchor_ptr^ = lo
				return {handled = true, action = .Redraw}
			}
			if caret_ptr^ > 0 {
				caret_ptr^ -= 1
				anchor_ptr^ = caret_ptr^
				return {handled = true, action = .Redraw}
			}
			return {handled = true}
		case .Right:
			if e.shift {
				if caret_ptr^ < tbuf.len {
					caret_ptr^ += 1
					return {handled = true, action = .Redraw}
				}
				return {handled = true}
			}
			if _, hi, has_sel := popup_active_sel_range(popup); has_sel {
				caret_ptr^ = hi
				anchor_ptr^ = hi
				return {handled = true, action = .Redraw}
			}
			if caret_ptr^ < tbuf.len {
				caret_ptr^ += 1
				anchor_ptr^ = caret_ptr^
				return {handled = true, action = .Redraw}
			}
			return {handled = true}
		case .Home:
			caret_ptr^ = 0
			if !e.shift {
				anchor_ptr^ = 0
			}
			return {handled = true, action = .Redraw}
		case .End:
			caret_ptr^ = tbuf.len
			if !e.shift {
				anchor_ptr^ = caret_ptr^
			}
			return {handled = true, action = .Redraw}
		}
		return {handled = true}

	case win.Event_Mouse_Down:
		mx := f32(e.x)
		my := f32(e.y)
		rects := compute_popup_rects(anchor_screen, win_w, win_h, popup)
		if popup.mode == .Parts_Picker &&
		   popup.add_dropdown_open &&
		   layer.rect_contains(rects.add_sub_card, mx, my) {
			if e.button != .Left {
				return {handled = true}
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
						}
					}
					return {handled = true}
				}
			}
			tr := rects.add_scroll_track
			if mx >= tr.x - 4.0 && mx <= tr.x + tr.w + 6.0 && my >= tr.y && my <= tr.y + tr.h {
				max_sc := max(0, preset_cnt - ADD_PRESET_VISIBLE_ROWS)
				rel_t := clamp((my - tr.y) / max(1.0, tr.h), 0.0, 1.0)
				popup.add_scroll = int(rel_t * f32(max_sc) + 0.5)
				popup_clamp_add_scroll(popup)
				return {handled = true, action = .Redraw}
			}
			return {handled = true}
		}
		if layer.rect_contains(rects.card, mx, my) {
			if e.button != .Left {
				return {handled = true}
			}
			if popup.mode == .Parts_Picker {
				if popup.part_count > 1 {
					if layer.rect_contains(rects.part_full_btn, mx, my) {
						popup_close(popup)
						return {
							handled            = true,
							action             = .Select_Part_View,
							selected_part_view = -1,
						}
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
							return {handled = true, action = .Redraw}
						}
						if layer.rect_contains(rects.part_rem_btns[slot], mx, my) {
							return {
								handled         = true,
								action          = .Remove_Part,
								remove_part_idx = p_idx,
							}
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
						return {handled = true, action = .Redraw}
					}
				}
				return {handled = true}
			}
			if popup.mode == .Articulation_Picker {
				for i in 0 ..< len(ARTICULATION_PICKER_KINDS) {
					if layer.rect_contains(rects.artic_btns[i], mx, my) {
						chosen := ARTICULATION_PICKER_KINDS[i]
						popup_close(popup)
						return {
							handled               = true,
							action                = .Select_Articulation,
							selected_articulation = chosen,
						}
					}
				}
				if popup.has_sel_actions {
					if layer.rect_contains(rects.btn_apply, mx, my) {
						chosen := popup.cur_articulation != .None ? popup.cur_articulation : .Accent
						popup_close(popup)
						return {
							handled               = true,
							action                = .Arm_Articulation_Tool,
							selected_articulation = chosen,
						}
					}
					if layer.rect_contains(rects.btn_reset, mx, my) {
						popup_close(popup)
						return {handled = true, action = .Clear_Articulation}
					}
				}
				else if layer.rect_contains(rects.btn_reset, mx, my) {
					popup_close(popup)
					return {handled = true, action = .Clear_Articulation}
				}
				return {handled = true}
			}
			if popup.mode == .Dynamic_Picker {
				for i in 0 ..< len(DYNAMIC_PICKER_KINDS) {
					if layer.rect_contains(rects.dyn_btns[i], mx, my) {
						chosen := DYNAMIC_PICKER_KINDS[i]
						popup_close(popup)
						return {
							handled          = true,
							action           = .Select_Dynamic,
							selected_dynamic = chosen,
						}
					}
				}
				if popup.has_sel_actions {
					if layer.rect_contains(rects.btn_apply, mx, my) {
						chosen := popup.cur_dynamic != .None ? popup.cur_dynamic : .MF
						popup_close(popup)
						return {
							handled          = true,
							action           = .Arm_Dynamic_Tool,
							selected_dynamic = chosen,
						}
					}
					if layer.rect_contains(rects.btn_reset, mx, my) {
						popup_close(popup)
						return {handled = true, action = .Clear_Dynamics}
					}
				}
				return {handled = true}
			}
			if popup.has_styles {
				for i in 0 ..< len(theory.Barline_Style) {
					if layer.rect_contains(rects.style_btns[i], mx, my) {
						next_style := theory.Barline_Style(i)
						if popup.style_only {
							popup_close(popup)
							return {
								handled        = true,
								action         = .Select_Style,
								selected_style = next_style,
							}
						}
						popup.cur_style = next_style
						return {
							handled        = true,
							action         = .Select_Style,
							selected_style = next_style,
						}
					}
				}
			}
			if popup.style_only {
				return {handled = true}
			}
			if layer.rect_contains(rects.input, mx, my) {
				popup.focus_y = false
				if e.clicks >= 2 {
					popup.sel_anchor = 0
					popup.caret = popup.input.len
					popup.selecting_text = false
					return {handled = true, action = .Redraw}
				}
				next_caret := layer.caret_from_click(
					text_atlas,
					layer.text_buf_str(&popup.input),
					rects.input.x + POPUP_PAD_X,
					mx,
					POPUP_INPUT_EM,
				)
				if !win.shift_held() {
					popup.sel_anchor = next_caret
				}
				popup.caret = next_caret
				popup.selecting_text = true
				return {handled = true, action = .Redraw}
			}
			if layer.rect_contains(rects.btn_dec, mx, my) {
				popup.focus_y = false
				popup_step_field_value(popup, false, win.shift_held() ? -5.0 : -1.0)
				return {handled = true, action = .Redraw}
			}
			if layer.rect_contains(rects.btn_inc, mx, my) {
				popup.focus_y = false
				popup_step_field_value(popup, false, win.shift_held() ? 5.0 : 1.0)
				return {handled = true, action = .Redraw}
			}
			if popup.has_y {
				if layer.rect_contains(rects.input_y, mx, my) {
					popup.focus_y = true
					if e.clicks >= 2 {
						popup.sel_anchor_y = 0
						popup.caret_y = popup.input_y.len
						popup.selecting_text = false
						return {handled = true, action = .Redraw}
					}
					next_caret := layer.caret_from_click(
						text_atlas,
						layer.text_buf_str(&popup.input_y),
						rects.input_y.x + POPUP_PAD_X,
						mx,
						POPUP_INPUT_EM,
					)
					if !win.shift_held() {
						popup.sel_anchor_y = next_caret
					}
					popup.caret_y = next_caret
					popup.selecting_text = true
					return {handled = true, action = .Redraw}
				}
				if layer.rect_contains(rects.btn_dec_y, mx, my) {
					popup.focus_y = true
					popup_step_field_value(popup, true, win.shift_held() ? -5.0 : -1.0)
					return {handled = true, action = .Redraw}
				}
				if layer.rect_contains(rects.btn_inc_y, mx, my) {
					popup.focus_y = true
					popup_step_field_value(popup, true, win.shift_held() ? 5.0 : 1.0)
					return {handled = true, action = .Redraw}
				}
			}
			if layer.rect_contains(rects.btn_apply, mx, my) {
				if vx, vy, ok := popup_parse_values(popup); ok {
					popup_close(popup)
					return {handled = true, action = .Apply, value = vx, value_y = vy}
				}
				return {handled = true}
			}
			if layer.rect_contains(rects.btn_reset, mx, my) {
				popup_close(popup)
				return {handled = true, action = .Reset}
			}
			if layer.rect_contains(rects.btn_cancel, mx, my) {
				popup_close(popup)
				return {handled = true, action = .Cancel}
			}
			return {handled = true}
		}

		popup_close(popup)
		if e.button == .Right {
			return {
				handled   = true,
				action    = .Outside_Right_Click,
				click_pos = {mx, my},
			}
		}
		return {handled = true, action = .Cancel}

	case win.Event_Mouse_Move:
		rects := compute_popup_rects(anchor_screen, win_w, win_h, popup)
		if popup.selecting_text && !popup.style_only {
			is_y := popup.has_y && popup.focus_y
			ir := is_y ? rects.input_y : rects.input
			tbuf := is_y ? &popup.input_y : &popup.input
			caret_ptr := is_y ? &popup.caret_y : &popup.caret
			next_caret := layer.caret_from_click(
				text_atlas,
				layer.text_buf_str(tbuf),
				ir.x + POPUP_PAD_X,
				f32(e.x),
				POPUP_INPUT_EM,
			)
			if next_caret != caret_ptr^ {
				caret_ptr^ = next_caret
				return {handled = true, action = .Redraw}
			}
			return {handled = true}
		}
		if popup.mode == .Parts_Picker {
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
		if popup.mode == .Articulation_Picker {
			mx := f32(e.x)
			my := f32(e.y)
			next_hover := -1
			if layer.rect_contains(rects.card, mx, my) {
				for i in 0 ..< len(ARTICULATION_PICKER_KINDS) {
					if layer.rect_contains(rects.artic_btns[i], mx, my) {
						next_hover = i
						break
					}
				}
			}
			if next_hover != popup.hovered_style {
				popup.hovered_style = next_hover
				return {handled = true, action = .Redraw}
			}
			return {}
		}
		if popup.mode == .Dynamic_Picker {
			mx := f32(e.x)
			my := f32(e.y)
			next_hover := -1
			if layer.rect_contains(rects.card, mx, my) {
				for i in 0 ..< len(DYNAMIC_PICKER_KINDS) {
					if layer.rect_contains(rects.dyn_btns[i], mx, my) {
						next_hover = i
						break
					}
				}
			}
			if next_hover != popup.hovered_style {
				popup.hovered_style = next_hover
				return {handled = true, action = .Redraw}
			}
			return {}
		}
		if popup.has_styles {
			mx := f32(e.x)
			my := f32(e.y)
			next_hover := -1
			if layer.rect_contains(rects.card, mx, my) {
				for i in 0 ..< len(theory.Barline_Style) {
					if layer.rect_contains(rects.style_btns[i], mx, my) {
						next_hover = i
						break
					}
				}
			}
			if next_hover != popup.hovered_style {
				popup.hovered_style = next_hover
				return {handled = true, action = .Redraw}
			}
		}
		return {}

	case win.Event_Mouse_Up:
		if e.button == .Left && popup.mode == .Parts_Picker && popup.drag_part_pressed {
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
				popup_close(popup)
				return {
					handled            = true,
					action             = .Select_Part_View,
					selected_part_view = src,
				}
			}
			return {handled = true, action = .Redraw}
		}
		if e.button == .Left && popup.selecting_text {
			popup.selecting_text = false
			return {handled = true}
		}
		return {}

	case win.Event_Mouse_Wheel:
		if popup.mode == .Parts_Picker {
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
	}

	return {}
}
