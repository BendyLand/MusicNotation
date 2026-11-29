package wizard

import "../layer"
import "../theory"
import win "../window"
import "core:os"
import "core:slice"
import "core:strings"
import sdl "vendor:sdl2"

make_wizard_part :: proc(name: string, clef: theory.Clef, is_grand := false) -> Wizard_Part {
	wp := Wizard_Part {
		clef     = clef,
		is_grand = is_grand,
	}
	layer.text_buf_set(&wp.name, name)
	return wp
}

wizard_active_buf :: proc(wiz: ^Wizard_State) -> ^layer.Text_Buf {
	switch wiz.focus {
	case .None:
		return nil
	case .Title:
		return &wiz.title
	case .Subtitle:
		return &wiz.subtitle
	case .Composer:
		return &wiz.composer
	case .Part_Name:
		if wiz.selected_part >= 0 && wiz.selected_part < len(wiz.parts) {
			return &wiz.parts[wiz.selected_part].name
		}
		return nil
	}
	return nil
}

wizard_sel_range :: proc(wiz: ^Wizard_State, tb_len: int) -> (lo, hi: int, has_sel: bool) {
	a := clamp(wiz.sel_anchor, 0, tb_len)
	b := clamp(wiz.caret, 0, tb_len)
	if a == b {
		return a, b, false
	}
	return min(a, b), max(a, b), true
}

wizard_clamp_scroll :: proc(wiz: ^Wizard_State) {
	if len(wiz.parts) == 0 {
		wiz.selected_part = 0
		wiz.part_scroll = 0
		return
	}
	wiz.selected_part = clamp(wiz.selected_part, 0, len(wiz.parts) - 1)
	max_scroll := max(0, len(wiz.parts) - WIZ_VISIBLE_PART_ROWS)
	wiz.part_scroll = clamp(wiz.part_scroll, 0, max_scroll)
	if wiz.selected_part < wiz.part_scroll {
		wiz.part_scroll = wiz.selected_part
	}
	else if wiz.selected_part >= wiz.part_scroll + WIZ_VISIBLE_PART_ROWS {
		wiz.part_scroll = wiz.selected_part - WIZ_VISIBLE_PART_ROWS + 1
	}
}

wizard_clamp_file_scroll :: proc(wiz: ^Wizard_State) {
	if len(wiz.open_files) == 0 {
		wiz.selected_file = 0
		wiz.file_scroll = 0
		return
	}
	wiz.selected_file = clamp(wiz.selected_file, 0, len(wiz.open_files) - 1)
	if wiz.selected_file < wiz.file_scroll {
		wiz.file_scroll = wiz.selected_file
	}
	if wiz.selected_file >= wiz.file_scroll + WIZ_VISIBLE_FILE_ROWS {
		wiz.file_scroll = wiz.selected_file - WIZ_VISIBLE_FILE_ROWS + 1
	}
	max_scroll := max(0, len(wiz.open_files) - WIZ_VISIBLE_FILE_ROWS)
	wiz.file_scroll = clamp(wiz.file_scroll, 0, max_scroll)
}

wizard_mouse_up :: proc(wiz: ^Wizard_State) {
	wiz.selecting_text = false
}

wizard_scroll :: proc(wiz: ^Wizard_State, dy: i32) -> bool {
	if dy == 0 {
		return false
	}
	if wiz.step == .Instruments && len(wiz.parts) > WIZ_VISIBLE_PART_ROWS {
		max_scroll := len(wiz.parts) - WIZ_VISIBLE_PART_ROWS
		next := clamp(wiz.part_scroll - int(dy), 0, max_scroll)
		if next != wiz.part_scroll {
			wiz.part_scroll = next
			return true
		}
	}
	else if wiz.step == .Open_File && len(wiz.open_files) > WIZ_VISIBLE_FILE_ROWS {
		max_scroll := len(wiz.open_files) - WIZ_VISIBLE_FILE_ROWS
		next := clamp(wiz.file_scroll - int(dy), 0, max_scroll)
		if next != wiz.file_scroll {
			wiz.file_scroll = next
			return true
		}
	}
	return false
}

wizard_destroy :: proc(wiz: ^Wizard_State) {
	delete(wiz.parts)
	for f in wiz.open_files {
		delete(f)
	}
	delete(wiz.open_files)
}

wizard_page_setup :: proc(wiz: ^Wizard_State) -> layer.Page_Setup {
	base_w: f32 = 612.0
	base_h: f32 = 792.0
	switch wiz.page_size {
	case .Letter:
		base_w = 612.0
		base_h = 792.0
	case .A4:
		base_w = 595.0
		base_h = 842.0
	case .Tabloid:
		base_w = 792.0
		base_h = 1224.0
	}
	if wiz.landscape {
		base_w, base_h = base_h, base_w
	}
	space: f32 = 6.0
	switch wiz.staff_size {
	case .Small:
		space = 5.0
	case .Medium:
		space = 6.0
	case .Large:
		space = 7.0
	}
	return layer.Page_Setup {
		width_pt = base_w,
		height_pt = base_h,
		margin_top = 72.0,
		margin_bottom = 72.0,
		margin_left = 72.0,
		margin_right = 54.0,
		staff_space_pt = space,
	}
}

wizard_focus_field :: proc(wiz: ^Wizard_State, field: Wizard_Field) {
	wiz.focus = field
	wiz.selecting_text = false
	if tb := wizard_active_buf(wiz); tb != nil {
		wiz.caret = tb.len
		wiz.sel_anchor = tb.len
	}
	else {
		wiz.caret = 0
		wiz.sel_anchor = 0
	}
}

wizard_refresh_files :: proc(wiz: ^Wizard_State) {
	for f in wiz.open_files {
		delete(f)
	}
	clear(&wiz.open_files)
	wiz.selected_file = 0
	wiz.file_scroll = 0

	fis, err := os.read_all_directory_by_path(".", context.allocator)
	if err != nil {
		return
	}
	defer os.file_info_slice_delete(fis, context.allocator)

	for fi in fis {
		if fi.type != .Directory && strings.has_suffix(fi.name, ".toml") {
			append(&wiz.open_files, strings.clone(fi.name))
		}
	}
	slice.sort(wiz.open_files[:])
	wizard_clamp_file_scroll(wiz)
}

wizard_text_input :: proc(wiz: ^Wizard_State, e: win.Event_Text_Input) -> bool {
	tb := wizard_active_buf(wiz)
	if tb == nil || e.len <= 0 {
		return false
	}
	changed := false
	if lo, hi, has_sel := wizard_sel_range(wiz, tb.len); has_sel {
		changed = layer.text_buf_delete_range(tb, lo, hi)
		wiz.caret = lo
		wiz.sel_anchor = lo
	}
	text := e.text
	if layer.text_buf_insert_ascii(tb, &wiz.caret, text[:e.len]) {
		wiz.sel_anchor = wiz.caret
		changed = true
	}
	return changed
}

wizard_mouse_move :: proc(
	wiz: ^Wizard_State,
	fonts: ^layer.Fonts,
	win_w, win_h, mx, my: f32,
) -> bool {
	if !wiz.selecting_text {
		return false
	}
	// Safety check: if the left button was released outside the window, stop selecting.
	if (sdl.GetMouseState(nil, nil) & sdl.BUTTON_LMASK) == 0 {
		wiz.selecting_text = false
		return false
	}
	tb := wizard_active_buf(wiz)
	if tb == nil {
		wiz.selecting_text = false
		return false
	}
	wl := compute_wizard_layout(win_w, win_h)
	r, ok := wizard_focused_rect(wl, wiz.focus)
	if !ok {
		return false
	}
	next_caret := layer.caret_from_click(&fonts.text, layer.text_buf_str(tb), r.x + 8.0, mx, 13.0)
	if next_caret != wiz.caret {
		wiz.caret = next_caret
		return true
	}
	return false
}

wizard_apply_ensemble :: proc(wiz: ^Wizard_State, preset: Ensemble_Preset) {
	clear(&wiz.parts)
	switch preset {
	case .Solo:
		append(&wiz.parts, make_wizard_part("Solo", .Treble, false))
	case .Grand_Staff:
		append(&wiz.parts, make_wizard_part("Piano", .Treble, true))
	case .Choir_SATB:
		append(&wiz.parts, make_wizard_part("Soprano", .Treble, false))
		append(&wiz.parts, make_wizard_part("Alto", .Treble, false))
		append(&wiz.parts, make_wizard_part("Tenor", .Tenor, false))
		append(&wiz.parts, make_wizard_part("Bass", .Bass, false))
	case .String_Quartet:
		append(&wiz.parts, make_wizard_part("Violin I", .Treble, false))
		append(&wiz.parts, make_wizard_part("Violin II", .Treble, false))
		append(&wiz.parts, make_wizard_part("Viola", .Alto, false))
		append(&wiz.parts, make_wizard_part("Violoncello", .Bass, false))
	case .Brass_Quintet:
		append(&wiz.parts, make_wizard_part("Trumpet I", .Treble, false))
		append(&wiz.parts, make_wizard_part("Trumpet II", .Treble, false))
		append(&wiz.parts, make_wizard_part("Horn in F", .Treble, false))
		append(&wiz.parts, make_wizard_part("Trombone", .Bass, false))
		append(&wiz.parts, make_wizard_part("Tuba", .Bass, false))
	}
	wiz.selected_part = 0
	wiz.part_scroll = 0
	if wiz.focus == .Part_Name {
		wizard_focus_field(wiz, .Part_Name)
	}
}

wizard_add_part :: proc(
	wiz: ^Wizard_State,
	name: string,
	clef: theory.Clef,
	is_grand := false,
) -> bool {
	if len(wiz.parts) >= WIZ_MAX_PARTS {
		return false
	}
	append(&wiz.parts, make_wizard_part(name, clef, is_grand))
	wiz.selected_part = len(wiz.parts) - 1
	wizard_clamp_scroll(wiz)
	if wiz.focus == .Part_Name {
		wizard_focus_field(wiz, .Part_Name)
	}
	return true
}

wizard_key_down :: proc(wiz: ^Wizard_State, e: win.Event_Key_Down) -> Wizard_Action {
	if tb := wizard_active_buf(wiz); tb != nil {
		if e.ctrl && e.key == .A {
			wiz.sel_anchor = 0
			wiz.caret = tb.len
			return .Redraw
		}
		#partial switch e.key {
		case .Backspace:
			if lo, hi, has_sel := wizard_sel_range(wiz, tb.len); has_sel {
				layer.text_buf_delete_range(tb, lo, hi)
				wiz.caret = lo
				wiz.sel_anchor = lo
				return .Redraw
			}
			if layer.text_buf_backspace(tb, &wiz.caret, e.ctrl) {
				wiz.sel_anchor = wiz.caret
				return .Redraw
			}
			return .None
		case .Delete:
			if lo, hi, has_sel := wizard_sel_range(wiz, tb.len); has_sel {
				layer.text_buf_delete_range(tb, lo, hi)
				wiz.caret = lo
				wiz.sel_anchor = lo
				return .Redraw
			}
			if layer.text_buf_delete(tb, &wiz.caret) {
				wiz.sel_anchor = wiz.caret
				return .Redraw
			}
			return .None
		case .Left:
			if e.shift {
				if wiz.caret > 0 {
					wiz.caret -= 1
					return .Redraw
				}
				return .None
			}
			if lo, _, has_sel := wizard_sel_range(wiz, tb.len); has_sel {
				wiz.caret = lo
				wiz.sel_anchor = lo
				return .Redraw
			}
			if wiz.caret > 0 {
				wiz.caret -= 1
				wiz.sel_anchor = wiz.caret
				return .Redraw
			}
			return .None
		case .Right:
			if e.shift {
				if wiz.caret < tb.len {
					wiz.caret += 1
					return .Redraw
				}
				return .None
			}
			if _, hi, has_sel := wizard_sel_range(wiz, tb.len); has_sel {
				wiz.caret = hi
				wiz.sel_anchor = hi
				return .Redraw
			}
			if wiz.caret < tb.len {
				wiz.caret += 1
				wiz.sel_anchor = wiz.caret
				return .Redraw
			}
			return .None
		case .Home:
			wiz.caret = 0
			if !e.shift {
				wiz.sel_anchor = 0
			}
			return .Redraw
		case .End:
			wiz.caret = tb.len
			if !e.shift {
				wiz.sel_anchor = tb.len
			}
			return .Redraw
		case .Tab:
			if wiz.step == .Document {
				if e.shift {
					switch wiz.focus {
					case .Title:
						wizard_focus_field(wiz, .Composer)
					case .Subtitle:
						wizard_focus_field(wiz, .Title)
					case .Composer:
						wizard_focus_field(wiz, .Subtitle)
					case .None, .Part_Name:
						wizard_focus_field(wiz, .Title)
					}
				}
				else {
					switch wiz.focus {
					case .Title:
						wizard_focus_field(wiz, .Subtitle)
					case .Subtitle:
						wizard_focus_field(wiz, .Composer)
					case .Composer:
						wizard_focus_field(wiz, .Title)
					case .None, .Part_Name:
						wizard_focus_field(wiz, .Title)
					}
				}
				return .Redraw
			}
		}
	}

	#partial switch e.key {
	case .Escape:
		return .Cancel
	case .Enter:
		switch wiz.step {
		case .Document:
			wiz.step = .Instruments
			wizard_focus_field(wiz, .None)
			return .Redraw
		case .Instruments:
			wiz.step = .Time_And_Key
			wizard_focus_field(wiz, .None)
			return .Redraw
		case .Time_And_Key:
			return .Finish
		case .Open_File:
			if wiz.selected_file >= 0 && wiz.selected_file < len(wiz.open_files) {
				return .Open_File
			}
			return .None
		}
	case .Up:
		if wiz.step == .Instruments && wiz.focus == .None && wiz.selected_part > 0 {
			wiz.selected_part -= 1
			wizard_clamp_scroll(wiz)
			return .Redraw
		}
		if wiz.step == .Open_File && wiz.selected_file > 0 {
			wiz.selected_file -= 1
			wizard_clamp_file_scroll(wiz)
			return .Redraw
		}
	case .Down:
		if wiz.step == .Instruments &&
		   wiz.focus == .None &&
		   wiz.selected_part + 1 < len(wiz.parts) {
			wiz.selected_part += 1
			wizard_clamp_scroll(wiz)
			return .Redraw
		}
		if wiz.step == .Open_File && wiz.selected_file + 1 < len(wiz.open_files) {
			wiz.selected_file += 1
			wizard_clamp_file_scroll(wiz)
			return .Redraw
		}
	}
	return .None
}

wizard_init :: proc(wiz: ^Wizard_State, can_cancel: bool) {
	wiz.active = true
	wiz.can_cancel = can_cancel
	wiz.step = .Document
	layer.text_buf_set(&wiz.title, "Untitled Score")
	layer.text_buf_set(&wiz.subtitle, "")
	layer.text_buf_set(&wiz.composer, "")
	wiz.page_size = .Letter
	wiz.landscape = false
	wiz.staff_size = .Medium
	wizard_apply_ensemble(wiz, .Grand_Staff)
	wiz.time_sig = {4, 4}
	wiz.fifths = 0
	wiz.is_minor = false
	wiz.measure_count = 4
	wiz.fill_rests = false
	wiz.selecting_text = false
	wizard_refresh_files(wiz)
	wizard_focus_field(wiz, .Title)
}

wizard_click :: proc(
	wiz: ^Wizard_State,
	fonts: ^layer.Fonts,
	win_w, win_h, mx, my: f32,
) -> Wizard_Action {
	wl := compute_wizard_layout(win_w, win_h)
	text_atlas := &fonts.text
	wiz.selecting_text = false
	if layer.rect_contains(wl.btn_open_mode, mx, my) {
		if wiz.step == .Open_File {
			wiz.step = .Document
			wizard_focus_field(wiz, .Title)
		}
		else {
			wizard_refresh_files(wiz)
			wiz.step = .Open_File
			wizard_focus_field(wiz, .None)
		}
		return .Redraw
	}
	if wiz.can_cancel && layer.rect_contains(wl.btn_cancel, mx, my) {
		return .Cancel
	}
	if (wiz.step == .Instruments || wiz.step == .Time_And_Key) &&
	   layer.rect_contains(wl.btn_back, mx, my) {
		if wiz.step == .Time_And_Key {
			wiz.step = .Instruments
			wizard_focus_field(wiz, .None)
		}
		else {
			wiz.step = .Document
			wizard_focus_field(wiz, .Title)
		}
		return .Redraw
	}
	if layer.rect_contains(wl.btn_next, mx, my) {
		switch wiz.step {
		case .Document:
			wiz.step = .Instruments
			wizard_focus_field(wiz, .None)
			return .Redraw
		case .Instruments:
			wiz.step = .Time_And_Key
			wizard_focus_field(wiz, .None)
			return .Redraw
		case .Time_And_Key:
			return .Finish
		case .Open_File:
			if wiz.selected_file >= 0 && wiz.selected_file < len(wiz.open_files) {
				return .Open_File
			}
			return .None
		}
	}
	switch wiz.step {
	case .Document:
		if layer.rect_contains(wl.field_title, mx, my) {
			next_caret := layer.caret_from_click(
				text_atlas,
				layer.text_buf_str(&wiz.title),
				wl.field_title.x + 8.0,
				mx,
				13.0,
			)
			if wiz.focus != .Title || !win.shift_held() {
				wiz.sel_anchor = next_caret
			}
			wiz.focus = .Title
			wiz.caret = next_caret
			wiz.selecting_text = true
			return .Redraw
		}
		if layer.rect_contains(wl.field_subtitle, mx, my) {
			next_caret := layer.caret_from_click(
				text_atlas,
				layer.text_buf_str(&wiz.subtitle),
				wl.field_subtitle.x + 8.0,
				mx,
				13.0,
			)
			if wiz.focus != .Subtitle || !win.shift_held() {
				wiz.sel_anchor = next_caret
			}
			wiz.focus = .Subtitle
			wiz.caret = next_caret
			wiz.selecting_text = true
			return .Redraw
		}
		if layer.rect_contains(wl.field_composer, mx, my) {
			next_caret := layer.caret_from_click(
				text_atlas,
				layer.text_buf_str(&wiz.composer),
				wl.field_composer.x + 8.0,
				mx,
				13.0,
			)
			if wiz.focus != .Composer || !win.shift_held() {
				wiz.sel_anchor = next_caret
			}
			wiz.focus = .Composer
			wiz.caret = next_caret
			wiz.selecting_text = true
			return .Redraw
		}
		for i in 0 ..< 3 {
			if layer.rect_contains(wl.btn_staff_size[i], mx, my) {
				wiz.staff_size = Staff_Size_Preset(i)
				return .Redraw
			}
			if layer.rect_contains(wl.btn_page_size[i], mx, my) {
				wiz.page_size = Page_Size_Preset(i)
				return .Redraw
			}
		}
		if layer.rect_contains(wl.btn_orient[0], mx, my) {
			wiz.landscape = false
			return .Redraw
		}
		if layer.rect_contains(wl.btn_orient[1], mx, my) {
			wiz.landscape = true
			return .Redraw
		}
	case .Instruments:
		for i in 0 ..< 5 {
			if layer.rect_contains(wl.btn_ensemble[i], mx, my) {
				wizard_apply_ensemble(wiz, Ensemble_Preset(i))
				return .Redraw
			}
		}
		if layer.rect_contains(wl.btn_add_part[0], mx, my) {
			if wizard_add_part(wiz, "Treble", .Treble, false) {return .Redraw}
		}
		if layer.rect_contains(wl.btn_add_part[1], mx, my) {
			if wizard_add_part(wiz, "Bass", .Bass, false) {return .Redraw}
		}
		if layer.rect_contains(wl.btn_add_part[2], mx, my) {
			if wizard_add_part(wiz, "Alto", .Alto, false) {return .Redraw}
		}
		if layer.rect_contains(wl.btn_add_part[3], mx, my) {
			if wizard_add_part(wiz, "Tenor", .Tenor, false) {return .Redraw}
		}
		if layer.rect_contains(wl.btn_add_part[4], mx, my) {
			if wizard_add_part(wiz, "Piano", .Treble, true) {return .Redraw}
		}
		for vis_i in 0 ..< WIZ_VISIBLE_PART_ROWS {
			p_idx := wiz.part_scroll + vis_i
			if p_idx >= len(wiz.parts) {
				break
			}
			if layer.rect_contains(wl.part_rows[vis_i], mx, my) {
				wiz.selected_part = p_idx
				if wiz.focus == .Part_Name {
					wizard_focus_field(wiz, .Part_Name)
				}
				return .Redraw
			}
		}
		if layer.rect_contains(wl.btn_part_up, mx, my) {
			if wiz.selected_part > 0 && wiz.selected_part < len(wiz.parts) {
				wiz.parts[wiz.selected_part], wiz.parts[wiz.selected_part - 1] =
					wiz.parts[wiz.selected_part - 1], wiz.parts[wiz.selected_part]
				wiz.selected_part -= 1
				wizard_clamp_scroll(wiz)
				return .Redraw
			}
		}
		if layer.rect_contains(wl.btn_part_down, mx, my) {
			if wiz.selected_part >= 0 && wiz.selected_part + 1 < len(wiz.parts) {
				wiz.parts[wiz.selected_part], wiz.parts[wiz.selected_part + 1] =
					wiz.parts[wiz.selected_part + 1], wiz.parts[wiz.selected_part]
				wiz.selected_part += 1
				wizard_clamp_scroll(wiz)
				return .Redraw
			}
		}
		if layer.rect_contains(wl.btn_part_remove, mx, my) {
			if len(wiz.parts) > 1 && wiz.selected_part >= 0 && wiz.selected_part < len(wiz.parts) {
				ordered_remove(&wiz.parts, wiz.selected_part)
				wizard_clamp_scroll(wiz)
				if wiz.focus == .Part_Name {
					wizard_focus_field(wiz, .Part_Name)
				}
				return .Redraw
			}
		}
		if wiz.selected_part >= 0 && wiz.selected_part < len(wiz.parts) {
			sel_part := &wiz.parts[wiz.selected_part]
			if layer.rect_contains(wl.field_part_name, mx, my) {
				next_caret := layer.caret_from_click(
					text_atlas,
					layer.text_buf_str(&sel_part.name),
					wl.field_part_name.x + 8.0,
					mx,
					13.0,
				)
				if wiz.focus != .Part_Name || !win.shift_held() {
					wiz.sel_anchor = next_caret
				}
				wiz.focus = .Part_Name
				wiz.caret = next_caret
				wiz.selecting_text = true
				return .Redraw
			}
			for i in 0 ..< 5 {
				if layer.rect_contains(wl.btn_part_clef[i], mx, my) {
					if i == 4 {
						sel_part.is_grand = true
						sel_part.clef = .Treble
					}
					else {
						sel_part.is_grand = false
						sel_part.clef = theory.Clef(i)
					}
					return .Redraw
				}
			}
		}
	case .Time_And_Key:
		ts_presets := [6]theory.Rational{{4, 4}, {3, 4}, {2, 4}, {6, 8}, {2, 2}, {12, 8}}
		for ts, i in ts_presets {
			if layer.rect_contains(wl.btn_ts_preset[i], mx, my) {
				wiz.time_sig = ts
				return .Redraw
			}
		}
		if layer.rect_contains(wl.btn_ts_num_dec, mx, my) {
			wiz.time_sig.num = clamp(wiz.time_sig.num - 1, 1, 16)
			return .Redraw
		}
		if layer.rect_contains(wl.btn_ts_num_inc, mx, my) {
			wiz.time_sig.num = clamp(wiz.time_sig.num + 1, 1, 16)
			return .Redraw
		}
		if layer.rect_contains(wl.btn_ts_den_dec, mx, my) {
			wiz.time_sig.den = theory.step_beat_unit(wiz.time_sig.den, -1)
			return .Redraw
		}
		if layer.rect_contains(wl.btn_ts_den_inc, mx, my) {
			wiz.time_sig.den = theory.step_beat_unit(wiz.time_sig.den, 1)
			return .Redraw
		}
		bar_deltas := [4]int{-4, -1, 1, 4}
		for delta, i in bar_deltas {
			if layer.rect_contains(wl.btn_bars[i], mx, my) {
				wiz.measure_count = clamp(wiz.measure_count + delta, 1, 64)
				return .Redraw
			}
		}
		if layer.rect_contains(wl.btn_fill_rests, mx, my) {
			wiz.fill_rests = !wiz.fill_rests
			return .Redraw
		}
		if layer.rect_contains(wl.btn_key_mode[0], mx, my) {
			wiz.is_minor = false
			return .Redraw
		}
		if layer.rect_contains(wl.btn_key_mode[1], mx, my) {
			wiz.is_minor = true
			return .Redraw
		}
		if layer.rect_contains(wl.btn_key_flat, mx, my) {
			wiz.fifths = clamp(wiz.fifths - 1, -7, 7)
			return .Redraw
		}
		if layer.rect_contains(wl.btn_key_sharp, mx, my) {
			wiz.fifths = clamp(wiz.fifths + 1, -7, 7)
			return .Redraw
		}
	case .Open_File:
		for vis_i in 0 ..< WIZ_VISIBLE_FILE_ROWS {
			f_idx := wiz.file_scroll + vis_i
			if f_idx >= len(wiz.open_files) {
				break
			}
			if layer.rect_contains(wl.file_rows[vis_i], mx, my) {
				wiz.selected_file = f_idx
				return .Redraw
			}
		}
	}
	if wiz.focus != .None {
		wiz.focus = .None
		return .Redraw
	}
	return .None
}
