package wizard

import "../layer"
import "../theory"
import "core:os"
import "core:slice"
import "core:strings"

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

clamp_list_scroll :: proc(selected, scroll: ^int, total, visible: int) {
	if total == 0 {
		selected^ = 0
		scroll^ = 0
		return
	}
	selected^ = clamp(selected^, 0, total - 1)
	if selected^ < scroll^ {
		scroll^ = selected^
	}
	else if selected^ >= scroll^ + visible {
		scroll^ = selected^ - visible + 1
	}
	scroll^ = clamp(scroll^, 0, max(0, total - visible))
}

wizard_clamp_scroll :: proc(wiz: ^Wizard_State) {
	clamp_list_scroll(&wiz.selected_part, &wiz.part_scroll, len(wiz.parts), WIZ_VISIBLE_PART_ROWS)
}

wizard_clamp_inst_scroll :: proc(wiz: ^Wizard_State) {
	clamp_list_scroll(
		&wiz.selected_inst_preset,
		&wiz.inst_dropdown_scroll,
		len(Instrument_Preset),
		WIZ_VISIBLE_INST_ROWS,
	)
}

wizard_clamp_file_scroll :: proc(wiz: ^Wizard_State) {
	clamp_list_scroll(
		&wiz.selected_file,
		&wiz.file_scroll,
		len(wiz.open_files),
		WIZ_VISIBLE_FILE_ROWS,
	)
}

wizard_page_setup :: proc(wiz: ^Wizard_State) -> layer.Page_Setup {
	@(static, rodata)
	page_dims := [Page_Size_Preset][2]f32 {
		.Letter  = {612.0, 792.0},
		.A4      = {595.0, 842.0},
		.Tabloid = {792.0, 1224.0},
	}
	@(static, rodata)
	staff_spaces := [Staff_Size_Preset]f32 {
		.Small  = 5.0,
		.Medium = 6.0,
		.Large  = 7.0,
	}
	dims := page_dims[wiz.page_size]
	if wiz.landscape {
		dims = dims.yx
	}
	return layer.Page_Setup {
		width_pt = dims.x,
		height_pt = dims.y,
		margin_top = 72.0,
		margin_bottom = 72.0,
		margin_left = 72.0,
		margin_right = 54.0,
		staff_space_pt = staff_spaces[wiz.staff_size],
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

make_wizard_part :: proc(
	name: string,
	clef: theory.Clef,
	is_grand := false,
	transpose: theory.Transposition_Preset = .Concert,
	sound: theory.Sound_Kind = .Piano,
) -> Wizard_Part {
	wp := Wizard_Part {
		clef      = clef,
		is_grand  = is_grand,
		transpose = transpose,
		sound     = sound,
	}
	layer.text_buf_set(&wp.name, name)
	return wp
}

make_wizard_preset_part :: proc(preset: Instrument_Preset, custom_name := "") -> Wizard_Part {
	spec := theory.instrument_preset_spec(preset)
	label := len(custom_name) > 0 ? custom_name : spec.name
	return make_wizard_part(label, spec.clef, spec.is_grand, spec.transpose, spec.sound)
}

wizard_apply_ensemble :: proc(wiz: ^Wizard_State, preset: Ensemble_Preset) {
	clear(&wiz.parts)
	switch preset {
	case .Solo:
		append(&wiz.parts, make_wizard_part("Solo", .Treble, false, .Concert, .Piano))
	case .Grand_Staff:
		append(&wiz.parts, make_wizard_preset_part(.Piano))
	case .Choir_SATB:
		append(&wiz.parts, make_wizard_preset_part(.Soprano))
		append(&wiz.parts, make_wizard_preset_part(.Alto))
		append(&wiz.parts, make_wizard_preset_part(.Tenor))
		append(&wiz.parts, make_wizard_preset_part(.Bass))
	case .String_Quartet:
		append(&wiz.parts, make_wizard_preset_part(.Violin, "Violin I"))
		append(&wiz.parts, make_wizard_preset_part(.Violin, "Violin II"))
		append(&wiz.parts, make_wizard_preset_part(.Viola))
		append(&wiz.parts, make_wizard_preset_part(.Violoncello))
	case .Woodwind_Quintet:
		append(&wiz.parts, make_wizard_preset_part(.Flute))
		append(&wiz.parts, make_wizard_preset_part(.Oboe))
		append(&wiz.parts, make_wizard_preset_part(.Clarinet_Bb))
		append(&wiz.parts, make_wizard_preset_part(.Horn_F))
		append(&wiz.parts, make_wizard_preset_part(.Bassoon))
	case .Brass_Quintet:
		append(&wiz.parts, make_wizard_preset_part(.Trumpet_Bb, "Trumpet I"))
		append(&wiz.parts, make_wizard_preset_part(.Trumpet_Bb, "Trumpet II"))
		append(&wiz.parts, make_wizard_preset_part(.Horn_F))
		append(&wiz.parts, make_wizard_preset_part(.Trombone))
		append(&wiz.parts, make_wizard_preset_part(.Tuba))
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
	transpose: theory.Transposition_Preset = .Concert,
	sound: theory.Sound_Kind = .Piano,
) -> bool {
	if len(wiz.parts) >= WIZ_MAX_PARTS {
		return false
	}
	append(&wiz.parts, make_wizard_part(name, clef, is_grand, transpose, sound))
	wiz.selected_part = len(wiz.parts) - 1
	wizard_clamp_scroll(wiz)
	if wiz.focus == .Part_Name {
		wizard_focus_field(wiz, .Part_Name)
	}
	return true
}
