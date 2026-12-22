package visuals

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

popup_open_phrase_picker :: proc(
	popup: ^Layout_Popup,
	title: string,
	cur_phrase: theory.Phrase_Kind,
	anchor_pos: [2]f32,
	anchor_in_screen: bool,
	has_sel_actions: bool,
) {
	popup^ = Layout_Popup {
		active           = true,
		mode             = .Phrase_Picker,
		anchor_pos       = anchor_pos,
		anchor_in_screen = anchor_in_screen,
		style_only       = true,
		has_sel_actions  = has_sel_actions,
		cur_phrase       = cur_phrase,
		hovered_style    = -1,
	}
	tlen := min(len(title), len(popup.title_buf))
	copy(popup.title_buf[:tlen], title[:tlen])
	popup.title_len = tlen
}

popup_open_tempo :: proc(
	popup: ^Layout_Popup,
	title: string,
	cur_bpm: f32,
	anchor_pos: [2]f32,
	anchor_in_screen: bool,
) {
	popup^ = Layout_Popup {
		active           = true,
		mode             = .Tempo_Value,
		cur_val          = cur_bpm,
		default_val      = 120.0,
		min_val          = theory.MIN_TEMPO_BPM,
		max_val          = theory.MAX_TEMPO_BPM,
		anchor_pos       = anchor_pos,
		anchor_in_screen = anchor_in_screen,
		hovered_style    = -1,
	}
	tlen := min(len(title), len(popup.title_buf))
	copy(popup.title_buf[:tlen], title[:tlen])
	popup.title_len = tlen
	popup_set_field_str(popup, false, cur_bpm)
}

popup_close :: proc(popup: ^Layout_Popup) {
	popup^ = {}
}

@(private)
popup_picker_or_value_key_down :: proc(popup: ^Layout_Popup, e: win.Event_Key_Down) -> Popup_Event_Result {
		if popup.mode == .Phrase_Picker {
			phr_cnt :: len(PHRASE_PICKER_KINDS)
			cur_idx := 0
			for k, idx in PHRASE_PICKER_KINDS {
				if k == popup.cur_phrase {
					cur_idx = idx
					break
				}
			}
			if popup.hovered_style >= 0 && popup.hovered_style < phr_cnt {
				cur_idx = popup.hovered_style
			}
			#partial switch e.key {
			case .Escape, .S:
				popup_close(popup)
				return {handled = true, action = .Cancel}
			case .Enter:
				chosen := PHRASE_PICKER_KINDS[cur_idx]
				popup_close(popup)
				return {
					handled         = true,
					action          = .Select_Phrase,
					selected_phrase = chosen,
				}
			case .Backspace, .Delete:
				popup_close(popup)
				return {handled = true, action = .Clear_Phrases}
			case .Left, .Up:
				popup.hovered_style = (cur_idx - 1) %% phr_cnt
				return {handled = true, action = .Redraw}
			case .Right, .Down:
				popup.hovered_style = (cur_idx + 1) %% phr_cnt
				return {handled = true, action = .Redraw}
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
				is_tempo := popup.mode == .Tempo_Value
				popup_close(popup)
				return {
					handled = true,
					action  = is_tempo ? .Apply_Tempo : .Apply,
					value   = vx,
					value_y = vy,
				}
			}
			return {handled = true}
		case .Up:
			step := popup.mode == .Tempo_Value ? (e.shift ? f32(10.0) : f32(4.0)) : (e.shift ? f32(5.0) : f32(1.0))
			popup_step_field_value(popup, is_y, step)
			return {handled = true, action = .Redraw}
		case .Down:
			step := popup.mode == .Tempo_Value ? (e.shift ? f32(-10.0) : f32(-4.0)) : (e.shift ? f32(-5.0) : f32(-1.0))
			popup_step_field_value(popup, is_y, step)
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
}

@(private)
popup_picker_or_value_mouse_down :: proc(
	popup: ^Layout_Popup,
	e: win.Event_Mouse_Down,
	text_atlas: ^layer.Glyph_Atlas,
	rects: ^Popup_Rects,
	mx, my: f32,
) -> Popup_Event_Result {
			if popup.mode == .Phrase_Picker {
				for i in 0 ..< len(PHRASE_PICKER_KINDS) {
					if layer.rect_contains(rects.phrase_btns[i], mx, my) {
						chosen := PHRASE_PICKER_KINDS[i]
						popup_close(popup)
						return {
							handled         = true,
							action          = .Select_Phrase,
							selected_phrase = chosen,
						}
					}
				}
				if popup.has_sel_actions {
					if layer.rect_contains(rects.btn_apply, mx, my) {
						chosen := popup.cur_phrase != .None ? popup.cur_phrase : .Slur
						popup_close(popup)
						return {
							handled         = true,
							action          = .Arm_Phrase_Tool,
							selected_phrase = chosen,
						}
					}
					if layer.rect_contains(rects.btn_reset, mx, my) {
						popup_close(popup)
						return {handled = true, action = .Clear_Phrases}
					}
				}
				else if layer.rect_contains(rects.btn_reset, mx, my) {
					popup_close(popup)
					return {handled = true, action = .Clear_Phrases}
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
				step := popup.mode == .Tempo_Value ? (win.shift_held() ? f32(-10.0) : f32(-4.0)) : (win.shift_held() ? f32(-5.0) : f32(-1.0))
				popup_step_field_value(popup, false, step)
				return {handled = true, action = .Redraw}
			}
			if layer.rect_contains(rects.btn_inc, mx, my) {
				popup.focus_y = false
				step := popup.mode == .Tempo_Value ? (win.shift_held() ? f32(10.0) : f32(4.0)) : (win.shift_held() ? f32(5.0) : f32(1.0))
				popup_step_field_value(popup, false, step)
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
					is_tempo := popup.mode == .Tempo_Value
					popup_close(popup)
					return {
						handled = true,
						action  = is_tempo ? .Apply_Tempo : .Apply,
						value   = vx,
						value_y = vy,
					}
				}
				return {handled = true}
			}
			if layer.rect_contains(rects.btn_reset, mx, my) {
				is_tempo := popup.mode == .Tempo_Value
				popup_close(popup)
				return {handled = true, action = is_tempo ? .Reset_Tempo : .Reset}
			}
			if layer.rect_contains(rects.btn_cancel, mx, my) {
				popup_close(popup)
				return {handled = true, action = .Cancel}
			}
			return {handled = true}
}

@(private)
popup_picker_or_value_mouse_move :: proc(
	popup: ^Layout_Popup,
	e: win.Event_Mouse_Move,
	text_atlas: ^layer.Glyph_Atlas,
	rects: ^Popup_Rects,
) -> Popup_Event_Result {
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
		if popup.mode == .Phrase_Picker {
			mx := f32(e.x)
			my := f32(e.y)
			next_hover := -1
			if layer.rect_contains(rects.card, mx, my) {
				for i in 0 ..< len(PHRASE_PICKER_KINDS) {
					if layer.rect_contains(rects.phrase_btns[i], mx, my) {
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
}
