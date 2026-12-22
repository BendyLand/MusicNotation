package score

import "../layer"
import "../theory"
import "../toml"
import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"

@(private = "file")
parse_voice_key :: proc(k: string) -> (int, bool) {
	s := k
	if len(s) > 0 && (s[0] == 'v' || s[0] == 'V') {
		s = s[1:]
	}
	num, ok := strconv.parse_int(s)
	if !ok || num < 1 {
		return 0, false
	}
	return num - 1, true
}

@(private = "file")
write_meta_voice :: proc(b: ^strings.Builder, measures: []Staff_Measure) {
	strings.write_string(b, "meta = \"|")
	for &m, i in measures {
		cur := m.meta
		if i == 0 {
			fmt.sbprintf(
				b,
				" time:%d/%d key:%d",
				cur.time_sig.num,
				cur.time_sig.den,
				cur.key_sig,
			)
			if cur.tempo_bpm > 0.0 {
				fmt.sbprintf(b, " tempo:%g", theory.clamp_tempo_bpm(cur.tempo_bpm))
			}
			strings.write_string(b, " |")
			continue
		}
		prev := measures[i - 1].meta
		time_changed := cur.time_sig != prev.time_sig
		key_changed := cur.key_sig != prev.key_sig
		tempo_changed := abs(cur.tempo_bpm - prev.tempo_bpm) >= 0.05 && cur.tempo_bpm > 0.0
		if time_changed {
			fmt.sbprintf(b, " time:%d/%d", cur.time_sig.num, cur.time_sig.den)
		}
		if key_changed {
			fmt.sbprintf(b, " key:%d", cur.key_sig)
		}
		if tempo_changed {
			fmt.sbprintf(b, " tempo:%g", theory.clamp_tempo_bpm(cur.tempo_bpm))
		}
		strings.write_string(b, " |")
	}
	strings.write_byte(b, '"')
}

@(private = "file")
parse_meta_voice :: proc(text: string, staff: ^Staff, default_bpm: f32 = 0.0) {
	cur_bar := 0
	cur_ts_num: i32 = 4
	cur_ts_den: i32 = 4
	cur_key: i8 = 0
	cur_bpm: f32 = default_bpm > 0.0 ? theory.clamp_tempo_bpm(default_bpm) : 0.0

	if len(text) > 0 {
		rest := text
		for raw_line in strings.split_lines_iterator(&rest) {
			line := strings.trim_space(raw_line)
			if len(line) == 0 || line[0] != '|' {
				continue
			}
			trimmed := strings.trim_suffix(strings.trim_prefix(line, "|"), "|")
			for bar_text in strings.split_iterator(&trimmed, "|") {
				seg := strings.trim_space(bar_text)

				if len(seg) > 0 {
					tokens := strings.fields(seg)
					defer delete(tokens)

					if len(tokens) == 1 &&
					   len(tokens[0]) >= 2 &&
					   (tokens[0][0] == 'x' || tokens[0][0] == 'X') {
						if skip, ok := strconv.parse_int(tokens[0][1:]); ok && skip > 0 {
							for _ in 0 ..< skip {
								ensure_staff_measure(
									staff,
									cur_bar,
									cur_ts_num,
									cur_ts_den,
									cur_key,
									cur_bpm,
								)
								cur_bar += 1
							}
							continue
						}
					}

					for tok in tokens {
						colon := strings.index_byte(tok, ':')
						if colon < 0 {
							continue
						}
						k := tok[:colon]
						v := tok[colon + 1:]
						switch k {
						case "time":
							if ts, ok := theory.parse_rational(v); ok {
								cur_ts_num = ts.num
								cur_ts_den = ts.den
							}
						case "key":
							if fifths, ok := strconv.parse_int(v); ok {
								cur_key = i8(fifths)
							}
						case "tempo", "bpm":
							if bpm_val, ok := strconv.parse_f32(v); ok && bpm_val > 0.0 {
								cur_bpm = theory.clamp_tempo_bpm(bpm_val)
							}
						}
					}
				}
				ensure_staff_measure(staff, cur_bar, cur_ts_num, cur_ts_den, cur_key, cur_bpm)
				cur_bar += 1
			}
		}
	}

	for i in cur_bar ..< len(staff.measures) {
		staff.measures[i].meta = theory.Measure_Meta {
			time_sig  = {cur_ts_num, cur_ts_den},
			key_sig   = cur_key,
			tempo_bpm = cur_bpm,
		}
	}
}

@(private = "file")
parse_voice_text :: proc(text: string, staff: ^Staff, voice_idx: int) {
	cur_bar := 0
	rest := text
	for raw_line in strings.split_lines_iterator(&rest) {
		line := strings.trim_space(raw_line)
		if len(line) == 0 || line[0] != '|' {
			continue
		}
		trimmed := strings.trim_suffix(strings.trim_prefix(line, "|"), "|")
		for bar_text in strings.split_iterator(&trimmed, "|") {
			for len(staff.measures) <= cur_bar {
				append(&staff.measures, Staff_Measure{})
			}
			sm := &staff.measures[cur_bar]
			for len(sm.voices) <= voice_idx {
				append(&sm.voices, theory.Voice{})
			}
			theory.parse_bar(strings.trim_space(bar_text), &sm.voices[voice_idx])
			cur_bar += 1
		}
	}
}

@(private = "file")
has_layout_overrides :: proc(
	breaks: []Measure_Break,
	measure_weights: []f32,
	sys_widths: []f32,
	total_bars: int,
) -> (
	has_breaks, has_widths, has_sys_widths: bool,
) {
	for brk in breaks {
		if brk != .Auto {
			has_breaks = true
			break
		}
	}
	for idx in 0 ..< min(len(measure_weights), total_bars) {
		w := measure_weights[idx]
		if w > 0.0 && abs(w - 1.0) >= 0.0005 {
			has_widths = true
			break
		}
	}
	for sw in sys_widths {
		if sw > 0.0 && abs(sw - 1.0) >= 0.0005 {
			has_sys_widths = true
			break
		}
	}
	return
}

@(private = "file")
write_layout_overrides :: proc(
	b: ^strings.Builder,
	breaks: []Measure_Break,
	measure_weights: []f32,
	sys_widths: []f32,
	total_bars: int,
	has_breaks, has_widths, has_sys_widths: bool,
) {
	if has_breaks {
		strings.write_string(b, "breaks = \"")
		first := true
		for brk, idx in breaks {
			if brk == .Auto {
				continue
			}
			if !first {
				strings.write_byte(b, ' ')
			}
			first = false
			tag := brk == .Force_Next ? "next" : "lock"
			fmt.sbprintf(b, "%d:%s", idx, tag)
		}
		strings.write_string(b, "\"\n")
	}
	if has_widths {
		strings.write_string(b, "widths = \"")
		first := true
		for idx in 0 ..< min(len(measure_weights), total_bars) {
			w := measure_weights[idx]
			if w <= 0.0 || abs(w - 1.0) < 0.0005 {
				continue
			}
			if !first {
				strings.write_byte(b, ' ')
			}
			first = false
			fmt.sbprintf(b, "%d:%.4f", idx, w)
		}
		strings.write_string(b, "\"\n")
	}
	if has_sys_widths {
		strings.write_string(b, "sys_widths = \"")
		first := true
		for sw, idx in sys_widths {
			if sw <= 0.0 || abs(sw - 1.0) < 0.0005 {
				continue
			}
			if !first {
				strings.write_byte(b, ' ')
			}
			first = false
			fmt.sbprintf(b, "%d:%.4f", idx, sw)
		}
		strings.write_string(b, "\"\n")
	}
}

@(private = "file")
parse_layout_overrides :: proc(
	tbl: ^toml.Table,
	breaks: ^[dynamic]Measure_Break,
	measure_weights: ^[dynamic]f32,
	sys_widths: ^[dynamic]f32,
) {
	breaks_str := toml.get_or(tbl, "breaks", "")
	if len(breaks_str) > 0 {
		tokens := strings.fields(breaks_str)
		defer delete(tokens)
		for tok in tokens {
			colon := strings.index_byte(tok, ':')
			if colon < 0 {
				continue
			}
			idx, ok_idx := strconv.parse_int(tok[:colon])
			if !ok_idx || idx <= 0 || idx >= MAX_MEASURES {
				continue
			}
			tag := tok[colon + 1:]
			brk := Measure_Break.Auto
			if tag == "next" {
				brk = .Force_Next
			}
			else if tag == "lock" {
				brk = .Lock_Prev
			}
			if brk != .Auto {
				ensure_breaks_slice_len(breaks, idx + 1)
				breaks[idx] = brk
			}
		}
	}
	widths_str := toml.get_or(tbl, "widths", "")
	if len(widths_str) > 0 {
		tokens := strings.fields(widths_str)
		defer delete(tokens)
		for tok in tokens {
			colon := strings.index_byte(tok, ':')
			if colon < 0 {
				continue
			}
			idx, ok_idx := strconv.parse_int(tok[:colon])
			val, ok_val := strconv.parse_f32(tok[colon + 1:])
			if !ok_idx || !ok_val || idx < 0 || idx >= MAX_MEASURES {
				continue
			}
			ensure_weights_slice_len(measure_weights, idx + 1)
			measure_weights[idx] = clamp(val, 0.05, 16.0)
		}
	}
	sys_widths_str := toml.get_or(tbl, "sys_widths", "")
	if len(sys_widths_str) > 0 {
		tokens := strings.fields(sys_widths_str)
		defer delete(tokens)
		for tok in tokens {
			colon := strings.index_byte(tok, ':')
			if colon < 0 {
				continue
			}
			idx, ok_idx := strconv.parse_int(tok[:colon])
			val, ok_val := strconv.parse_f32(tok[colon + 1:])
			if !ok_idx || !ok_val || idx < 0 || idx >= MAX_SYSTEMS {
				continue
			}
			for len(sys_widths^) <= idx {
				append(sys_widths, 1.0)
			}
			sys_widths[idx] = clamp(val, 0.05, 1.0)
		}
	}
}

save :: proc(s: ^Score, path: string) -> bool {
	s.version = FORMAT_VERSION
	b := strings.builder_make()
	defer strings.builder_destroy(&b)
	fmt.sbprintfln(&b, "version = %d", s.version)
	strings.write_string(&b, "title = ")
	toml.write_toml_string(&b, s.title)
	strings.write_byte(&b, '\n')
	strings.write_string(&b, "subtitle = ")
	toml.write_toml_string(&b, s.subtitle)
	strings.write_byte(&b, '\n')
	strings.write_string(&b, "composer = ")
	toml.write_toml_string(&b, s.composer)
	strings.write_byte(&b, '\n')
	p := s.page
	strings.write_string(&b, "\n[page]\n")
	fmt.sbprintfln(&b, "width_pt = %g", p.width_pt)
	fmt.sbprintfln(&b, "height_pt = %g", p.height_pt)
	fmt.sbprintfln(&b, "margin_top = %g", p.margin_top)
	fmt.sbprintfln(&b, "margin_bottom = %g", p.margin_bottom)
	fmt.sbprintfln(&b, "margin_left = %g", p.margin_left)
	fmt.sbprintfln(&b, "margin_right = %g", p.margin_right)
	fmt.sbprintfln(&b, "staff_space_pt = %g", p.staff_space_pt)

	total_bars := measure_count(s)
	has_breaks, has_widths, has_sys_widths := has_layout_overrides(
		s.breaks[:],
		s.measure_weights[:],
		s.sys_widths[:],
		total_bars,
	)
	has_start_barline := s.start_barline != .Single_Thin
	has_barlines := false
	for idx in 0 ..< min(len(s.barlines), total_bars) {
		if s.barlines[idx] != .Single_Thin {
			has_barlines = true
			break
		}
	}
	has_view_mode := s.view_mode != .Page_Vertical
	if has_breaks ||
	   has_start_barline ||
	   has_barlines ||
	   has_widths ||
	   has_sys_widths ||
	   s.concert_pitch ||
	   has_view_mode {
		strings.write_string(&b, "\n[layout]\n")
		if has_view_mode {
			fmt.sbprintfln(&b, "view = \"%s\"", view_mode_to_string(s.view_mode))
		}
		if s.concert_pitch {
			strings.write_string(&b, "concert_pitch = true\n")
		}
		if has_start_barline {
			fmt.sbprintfln(&b, "start_barline = \"%s\"", theory.barline_style_to_string(s.start_barline))
		}
		if has_barlines {
			strings.write_string(&b, "barlines = \"")
			first := true
			for idx in 0 ..< min(len(s.barlines), total_bars) {
				style := s.barlines[idx]
				if style == .Single_Thin {
					continue
				}
				if !first {
					strings.write_byte(&b, ' ')
				}
				first = false
				fmt.sbprintf(&b, "%d:%s", idx, theory.barline_style_to_string(style))
			}
			strings.write_string(&b, "\"\n")
		}
		write_layout_overrides(
			&b,
			s.breaks[:],
			s.measure_weights[:],
			s.sys_widths[:],
			total_bars,
			has_breaks,
			has_widths,
			has_sys_widths,
		)
	}

	for &part in s.parts {
		strings.write_string(&b, "\n[[parts]]\n")
		strings.write_string(&b, "name = ")
		toml.write_toml_string(&b, part.name)
		strings.write_byte(&b, '\n')
		if part.sound != .Auto {
			fmt.sbprintfln(&b, "sound = \"%s\"", theory.sound_to_string(part.sound))
		}
		if part.transpose != {} || theory.default_transposition_for_name(part.name) != {} {
			fmt.sbprintfln(&b, "transpose_diatonic = %d", part.transpose.diatonic)
			fmt.sbprintfln(&b, "transpose_chromatic = %d", part.transpose.chromatic)
		}
		p_brks, p_widths, p_sysw := has_layout_overrides(
			part.breaks[:],
			part.measure_weights[:],
			part.sys_widths[:],
			total_bars,
		)
		write_layout_overrides(
			&b,
			part.breaks[:],
			part.measure_weights[:],
			part.sys_widths[:],
			total_bars,
			p_brks,
			p_widths,
			p_sysw,
		)
		for &staff in part.staves {
			strings.write_string(&b, "\n[[parts.staves]]\n")
			fmt.sbprintfln(&b, "clef = \"%s\"", theory.clef_to_string(staff.clef))
			if len(staff.dynamics) > 0 {
				strings.write_string(&b, "dynamics = \"")
				first_dyn := true
				for dm in staff.dynamics {
					if dm.kind == .None {
						continue
					}
					if !first_dyn {
						strings.write_byte(&b, ' ')
					}
					first_dyn = false
					theory.write_dynamic_mark(&b, dm)
				}
				strings.write_string(&b, "\"\n")
			}
			if len(staff.phrases) > 0 {
				strings.write_string(&b, "slurs = \"")
				first_phr := true
				for pm in staff.phrases {
					if pm.kind == .None {
						continue
					}
					if !first_phr {
						strings.write_byte(&b, ' ')
					}
					first_phr = false
					theory.write_phrase_mark(&b, pm)
				}
				strings.write_string(&b, "\"\n")
			}
			if len(staff.measures) == 0 {
				strings.write_string(&b, "voices = {}\n")
				continue
			}
			max_voices := 0
			for &sm in staff.measures {
				max_voices = max(max_voices, len(sm.voices))
			}
			strings.write_string(&b, "voices = { ")
			write_meta_voice(&b, staff.measures[:])
			for v_idx in 0 ..< max_voices {
				fmt.sbprintf(&b, ", v%d = \"|", v_idx + 1)
				for &sm in staff.measures {
					if v_idx < len(sm.voices) {
						last_dur := theory.Rational{}
						for &entry in sm.voices[v_idx].entries {
							strings.write_byte(&b, ' ')
							theory.write_entry(&b, &entry, entry.duration != last_dur)
							last_dur = entry.duration
						}
					}
					strings.write_string(&b, " |")
				}
				strings.write_byte(&b, '"')
			}
			strings.write_string(&b, " }\n")
		}
	}
	return os.write_entire_file(path, b.buf[:]) == nil
}

load :: proc(path: string) -> (s: Score, ok: bool) {
	root, err, parsed := toml.parse_file(path)
	if !parsed {
		if err.line > 0 {
			fmt.eprintfln("Failed to parse %s (%d:%d): %s", path, err.line, err.col, err.message)
		}
		return {}, false
	}
	defer toml.destroy(root)
	s.version = toml.get_or(root, "version", 0)
	if s.version != FORMAT_VERSION {
		return {}, false
	}
	s.title = strings.clone(toml.get_or(root, "title", ""))
	s.subtitle = strings.clone(toml.get_or(root, "subtitle", ""))
	s.composer = strings.clone(toml.get_or(root, "composer", ""))
	root_bpm := toml.get_or(root, "bpm", f32(0.0))
	if root_bpm <= 0.0 {
		root_bpm = toml.get_or(root, "tempo", f32(0.0))
	}
	if root_bpm <= 0.0 {
		if layout_tbl_early, has_layout_early := toml.get_table(root, "layout"); has_layout_early {
			root_bpm = toml.get_or(layout_tbl_early, "bpm", f32(0.0))
		}
	}
	s.page = layer.default_page_setup()
	if page_tbl, has_page := toml.get_table(root, "page"); has_page {
		s.page.width_pt = toml.get_or(page_tbl, "width_pt", s.page.width_pt)
		s.page.height_pt = toml.get_or(page_tbl, "height_pt", s.page.height_pt)
		s.page.margin_top = toml.get_or(page_tbl, "margin_top", s.page.margin_top)
		s.page.margin_bottom = toml.get_or(page_tbl, "margin_bottom", s.page.margin_bottom)
		s.page.margin_left = toml.get_or(page_tbl, "margin_left", s.page.margin_left)
		s.page.margin_right = toml.get_or(page_tbl, "margin_right", s.page.margin_right)
		s.page.staff_space_pt = toml.get_or(page_tbl, "staff_space_pt", s.page.staff_space_pt)
	}
	if parts_arr, has_parts := toml.get_array(root, "parts"); has_parts {
		for p_item in parts_arr.items {
			p_tbl, is_p_tbl := p_item.(^toml.Table)
			if !is_p_tbl {
				continue
			}
			part_name := strings.clone(toml.get_or(p_tbl, "name", ""))
			part_sound := theory.string_to_sound(toml.get_or(p_tbl, "sound", ""))
			part_tr := theory.default_transposition_for_name(part_name)
			if toml.has_key(p_tbl, "transpose_diatonic") ||
			   toml.has_key(p_tbl, "transpose_chromatic") {
				part_tr = theory.Transposition {
					diatonic  = i8(clamp(toml.get_or(p_tbl, "transpose_diatonic", 0), -28, 28)),
					chromatic = i8(clamp(toml.get_or(p_tbl, "transpose_chromatic", 0), -48, 48)),
				}
			}
			part := Part {
				name      = part_name,
				sound     = part_sound,
				transpose = part_tr,
			}
			parse_layout_overrides(
				p_tbl,
				&part.breaks,
				&part.measure_weights,
				&part.sys_widths,
			)
			if staves_arr, has_staves := toml.get_array(p_tbl, "staves"); has_staves {
				for st_item in staves_arr.items {
					st_tbl, is_st_tbl := st_item.(^toml.Table)
					if !is_st_tbl {
						continue
					}
					staff := Staff {
						clef = theory.string_to_clef(toml.get_or(st_tbl, "clef", "treble")),
					}
					meta_str := ""
					if voices_tbl, has_voices := toml.get_table(st_tbl, "voices"); has_voices {
						for v_key, v_val in voices_tbl.entries {
							if v_key == "meta" {
								continue
							}
							v_idx, key_ok := parse_voice_key(v_key)
							v_str, is_str := v_val.(string)
							if !key_ok || !is_str {
								continue
							}
							parse_voice_text(v_str, &staff, v_idx)
						}
						meta_str = toml.get_or(voices_tbl, "meta", "")
					}
					parse_meta_voice(meta_str, &staff, root_bpm)
					dyn_str := toml.get_or(st_tbl, "dynamics", "")
					if len(dyn_str) > 0 {
						dyn_tokens := strings.fields(dyn_str)
						defer delete(dyn_tokens)
						for dtok in dyn_tokens {
							if dm, dm_ok := theory.parse_dynamic_mark(dtok); dm_ok {
								append(&staff.dynamics, dm)
							}
						}
						sort_staff_dynamics(staff.dynamics[:])
					}
					slur_str := toml.get_or(st_tbl, "slurs", "")
					if len(slur_str) > 0 {
						slur_tokens := strings.fields(slur_str)
						defer delete(slur_tokens)
						for stok in slur_tokens {
							if pm, pm_ok := theory.parse_phrase_mark(stok); pm_ok {
								append(&staff.phrases, pm)
							}
						}
						sort_staff_phrases(staff.phrases[:])
					}
					append(&part.staves, staff)
				}
			}
			append(&s.parts, part)
		}
	}
	if layout_tbl, has_layout := toml.get_table(root, "layout"); has_layout {
		view_str := toml.get_or(layout_tbl, "view", "")
		if len(view_str) > 0 {
			if vm, ok_vm := string_to_view_mode(view_str); ok_vm {
				s.view_mode = vm
			}
		}
		s.concert_pitch = toml.get_or(layout_tbl, "concert_pitch", false)
		start_bar_str := toml.get_or(layout_tbl, "start_barline", "")
		if len(start_bar_str) > 0 {
			if st, ok_st := theory.string_to_barline_style(start_bar_str); ok_st {
				s.start_barline = st
			}
		}
		barlines_str := toml.get_or(layout_tbl, "barlines", "")
		if len(barlines_str) > 0 {
			tokens := strings.fields(barlines_str)
			defer delete(tokens)
			for tok in tokens {
				colon := strings.index_byte(tok, ':')
				if colon < 0 {
					continue
				}
				idx, ok_idx := strconv.parse_int(tok[:colon])
				style, ok_style := theory.string_to_barline_style(tok[colon + 1:])
				if !ok_idx || !ok_style || idx < 0 || idx >= MAX_MEASURES {
					continue
				}
				if style != .Single_Thin {
					ensure_barlines_len(&s, idx + 1)
					s.barlines[idx] = style
				}
			}
		}
		parse_layout_overrides(
			layout_tbl,
			&s.breaks,
			&s.measure_weights,
			&s.sys_widths,
		)
	}
	s.file_path = strings.clone(path)
	return s, true
}

save_score :: proc(s: ^Score) -> bool {
	if len(s.file_path) == 0 {
		b := strings.builder_make()
		defer strings.builder_destroy(&b)
		s.file_path = strings.clone(build_score_filename(&b, s.title, ".toml"))
	}
	if save(s, s.file_path) {
		fmt.printfln("Saved %s", s.file_path)
		return true
	}
	fmt.eprintfln("Failed to save %s", s.file_path)
	return false
}
