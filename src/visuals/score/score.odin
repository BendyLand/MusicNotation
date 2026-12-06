package score

import "../layer"
import "../theory"
import "../toml"
import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"

clear_measure :: proc(sm: ^Staff_Measure) {
	for &v in sm.voices {
		for &entry in v.entries {
			delete(entry.notes)
		}
		delete(v.entries)
	}
	clear(&sm.voices)
}

pop_last_entry :: proc(sm: ^Staff_Measure) -> bool {
	if len(sm.voices) == 0 || len(sm.voices[0].entries) == 0 {
		return false
	}
	v := &sm.voices[0]
	last := pop(&v.entries)
	delete(last.notes)
	return true
}

ensure_staff_measure :: proc(staff: ^Staff, bar_idx: int, ts: theory.Rational, key: i8) {
	for len(staff.measures) <= bar_idx {
		append(&staff.measures, Staff_Measure{})
	}
	staff.measures[bar_idx].meta = theory.Measure_Meta {
		time_sig = ts,
		key_sig  = key,
	}
}

write_meta_voice :: proc(b: ^strings.Builder, measures: []Staff_Measure) {
	strings.write_string(b, "meta = \"|")
	for &m, i in measures {
		cur := m.meta
		if i == 0 {
			fmt.sbprintf(
				b,
				" time:%d/%d key:%d |",
				cur.time_sig.num,
				cur.time_sig.den,
				cur.key_sig,
			)
			continue
		}
		prev := measures[i - 1].meta
		time_changed := cur.time_sig != prev.time_sig
		key_changed := cur.key_sig != prev.key_sig
		if time_changed {
			fmt.sbprintf(b, " time:%d/%d", cur.time_sig.num, cur.time_sig.den)
		}
		if key_changed {
			fmt.sbprintf(b, " key:%d", cur.key_sig)
		}
		strings.write_string(b, " |")
	}
	strings.write_byte(b, '"')
}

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

build_score_filename :: proc(b: ^strings.Builder, title: string, ext: string) -> string {
	for i in 0 ..< len(title) {
		c := title[i]
		is_alnum := (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
		if is_alnum || c == '-' || c == '_' {
			strings.write_byte(b, c)
		}
		else if c == ' ' || c == '\t' {
			if len(b.buf) > 0 && b.buf[len(b.buf) - 1] != '_' {
				strings.write_byte(b, '_')
			}
		}
	}

	for len(b.buf) > 0 {
		last := b.buf[len(b.buf) - 1]
		if last == '_' || last == '-' {
			pop(&b.buf)
		}
		else {
			break
		}
	}

	if len(b.buf) == 0 {
		strings.write_string(b, "score")
	}
	strings.write_string(b, ext)
	return strings.to_string(b^)
}

destroy_measure :: proc(sm: ^Staff_Measure) {
	clear_measure(sm)
	delete(sm.voices)
	sm.voices = nil
}

destroy_score :: proc(s: ^Score) {
	delete(s.file_path)
	delete(s.title)
	delete(s.subtitle)
	delete(s.composer)
	for &part in s.parts {
		delete(part.name)
		for &staff in part.staves {
			for &m in staff.measures {
				destroy_measure(&m)
			}
			delete(staff.measures)
		}
		delete(part.staves)
	}
	delete(s.parts)
	delete(s.breaks)
	delete(s.measure_weights)
	delete(s.sys_widths)
}

destroy :: proc {
	destroy_score,
	destroy_measure,
}

make_demo :: proc() -> Score {
	s := Score {
		version  = FORMAT_VERSION,
		title    = strings.clone("Demo Score"),
		subtitle = strings.clone(""),
		composer = strings.clone("Anonymous"),
		page     = layer.default_page_setup(),
	}
	part := Part {
		name = strings.clone("Piano"),
	}
	treble := Staff {
		clef = .Treble,
	}
	for _ in 0 ..< 4 {
		append(
			&treble.measures,
			Staff_Measure{meta = theory.Measure_Meta{time_sig = {4, 4}, key_sig = 0}},
		)
	}
	append(&part.staves, treble)
	append(&s.parts, part)
	return s
}

clear_selection :: proc(s: ^Score, sel: Selection) -> bool {
	if !sel.active {
		return false
	}
	changed := false
	flat_s := 0
	for &part in s.parts {
		for &staff in part.staves {
			if flat_s >= sel.start_staff && flat_s <= sel.end_staff {
				m_lo := clamp(sel.start_measure, 0, len(staff.measures))
				m_hi := clamp(sel.end_measure + 1, m_lo, len(staff.measures))
				for m_idx in m_lo ..< m_hi {
					sm := &staff.measures[m_idx]
					if len(sm.voices) > 0 {
						clear_measure(sm)
						changed = true
					}
				}
			}
			flat_s += 1
		}
	}
	return changed
}

insert_measure :: proc(s: ^Score, at_idx: int) -> bool {
	total := measure_count(s)
	if total >= 64 {
		return false
	}
	idx := clamp(at_idx, 0, total)

	for &part in s.parts {
		for &staff in part.staves {
			meta := theory.Measure_Meta {
				time_sig = {4, 4},
				key_sig  = 0,
			}
			if len(staff.measures) > 0 {
				ref_idx := idx > 0 ? min(idx - 1, len(staff.measures) - 1) : 0
				meta = staff.measures[ref_idx].meta
			}
			new_sm := Staff_Measure {
				meta = meta,
			}
			insert_at := clamp(idx, 0, len(staff.measures))
			inject_at(&staff.measures, insert_at, new_sm)
		}
	}

	for len(s.breaks) < total {
		append(&s.breaks, Measure_Break.Auto)
	}
	inject_at(&s.breaks, idx, Measure_Break.Auto)
	if len(s.measure_weights) > 0 {
		for len(s.measure_weights) < total {
			append(&s.measure_weights, 1.0)
		}
		inject_at(&s.measure_weights, idx, 1.0)
	}
	return true
}

toggle_measure_break :: proc(s: ^Score, m_idx: int, target: Measure_Break) -> bool {
	total := measure_count(s)
	if m_idx <= 0 || m_idx >= total {
		return false
	}
	for len(s.breaks) < total {
		append(&s.breaks, Measure_Break.Auto)
	}
	s.breaks[m_idx] = (s.breaks[m_idx] == target) ? .Auto : target
	return true
}

push_measure_next_line :: proc(s: ^Score, layout: ^Score_Layout, m_idx: int) -> bool {
	total := measure_count(s)
	sys, ok := find_system_for_measure(layout, m_idx)
	if !ok || m_idx <= sys.start_measure || m_idx >= total {
		return false
	}
	ensure_breaks_len(s, total)
	s.breaks[m_idx] = .Force_Next
	return true
}

pull_measure_prev_line :: proc(s: ^Score, layout: ^Score_Layout, m_idx: int) -> bool {
	total := measure_count(s)
	sys, ok := find_system_for_measure(layout, m_idx)
	if !ok || m_idx <= 0 || m_idx != sys.start_measure || m_idx >= total {
		return false
	}
	ensure_breaks_len(s, total)
	s.breaks[m_idx] = .Lock_Prev
	return true
}

lock_system :: proc(s: ^Score, layout: ^Score_Layout, m_idx: int) -> bool {
	total := measure_count(s)
	sys, ok := find_system_for_measure(layout, m_idx)
	if !ok || total <= 1 {
		return false
	}
	ensure_breaks_len(s, total)
	for m in sys.start_measure + 1 ..< sys.end_measure {
		s.breaks[m] = .Lock_Prev
	}
	if sys.start_measure > 0 {
		s.breaks[sys.start_measure] = .Force_Next
	}
	if sys.end_measure < total {
		s.breaks[sys.end_measure] = .Force_Next
	}
	return true
}

unlock_system :: proc(s: ^Score, layout: ^Score_Layout, m_idx: int) -> bool {
	sys, ok := find_system_for_measure(layout, m_idx)
	if !ok {
		return false
	}
	changed := false
	end_clamped := min(sys.end_measure + 1, len(s.breaks))
	for m in sys.start_measure ..< end_clamped {
		if s.breaks[m] != .Auto {
			s.breaks[m] = .Auto
			changed = true
		}
	}
	return changed
}

parse_meta_voice :: proc(text: string, staff: ^Staff) {
	cur_bar := 0
	cur_time := theory.Rational{4, 4}
	cur_key: i8 = 0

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
								ensure_staff_measure(staff, cur_bar, cur_time, cur_key)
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
								cur_time = ts
							}
						case "key":
							if fifths, ok := strconv.parse_int(v); ok {
								cur_key = i8(fifths)
							}
						}
					}
				}
				ensure_staff_measure(staff, cur_bar, cur_time, cur_key)
				cur_bar += 1
			}
		}
	}

	for i in cur_bar ..< len(staff.measures) {
		staff.measures[i].meta = theory.Measure_Meta {
			time_sig = cur_time,
			key_sig  = cur_key,
		}
	}
}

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

remove_measure :: proc(s: ^Score, at_idx: int) -> bool {
	total := measure_count(s)
	if total <= 1 || at_idx < 0 || at_idx >= total {
		return false
	}

	for &part in s.parts {
		for &staff in part.staves {
			if at_idx < len(staff.measures) {
				destroy(&staff.measures[at_idx])
				ordered_remove(&staff.measures, at_idx)
			}
		}
	}

	if at_idx < len(s.breaks) {
		ordered_remove(&s.breaks, at_idx)
	}
	if at_idx < len(s.measure_weights) {
		ordered_remove(&s.measure_weights, at_idx)
	}
	return true
}

toggle_system_lock :: proc(s: ^Score, layout: ^Score_Layout, m_idx: int) -> bool {
	total := measure_count(s)
	sys, ok := find_system_for_measure(layout, m_idx)
	if !ok {
		return false
	}
	if is_system_locked(s, sys, total) {
		return unlock_system(s, layout, m_idx)
	}
	return lock_system(s, layout, m_idx)
}

toggle_concert_pitch :: proc(s: ^Score) {
	s.concert_pitch = !s.concert_pitch
	save_score(s)
}

save_score :: proc(s: ^Score) {
	if len(s.file_path) == 0 {
		b := strings.builder_make()
		defer strings.builder_destroy(&b)
		s.file_path = strings.clone(build_score_filename(&b, s.title, ".toml"))
	}
	if save(s, s.file_path) {
		fmt.printfln("Saved %s", s.file_path)
	}
	else {
		fmt.eprintfln("Failed to save %s", s.file_path)
	}
}

add_measure_action :: proc(s: ^Score, sel: ^Selection) -> bool {
	target_idx := sel.active ? sel.end_measure + 1 : measure_count(s)
	if !insert_measure(s, target_idx) {
		return false
	}
	if sel.active {
		sel.start_measure = target_idx
		sel.end_measure = target_idx
	}
	save_score(s)
	return true
}

remove_measure_action :: proc(s: ^Score, sel: ^Selection) -> bool {
	total := measure_count(s)
	if total <= 1 {
		return false
	}
	if !sel.active {
		if !remove_measure(s, total - 1) {
			return false
		}
		save_score(s)
		return true
	}
	m_lo := clamp(sel.start_measure, 0, total - 1)
	m_hi := clamp(sel.end_measure, m_lo, total - 1)
	removed_any := false
	for m := m_hi; m >= m_lo; m -= 1 {
		if measure_count(s) <= 1 {
			break
		}
		if remove_measure(s, m) {
			removed_any = true
		}
	}
	if !removed_any {
		return false
	}
	new_total := measure_count(s)
	clamped := clamp(m_lo, 0, max(0, new_total - 1))
	sel.start_measure = clamped
	sel.end_measure = clamped
	save_score(s)
	return true
}

pop_entry_at_world :: proc(s: ^Score, atlas: ^layer.Glyph_Atlas, world_pos: [2]f32) -> bool {
	sel := hit_test_measure(s, atlas, world_pos)
	if !sel.active {
		return false
	}
	part_idx, staff_idx, ok := staff_at_flat_index(s, sel.start_staff)
	if !ok ||
	   sel.start_measure < 0 ||
	   sel.start_measure >= len(s.parts[part_idx].staves[staff_idx].measures) {
		return false
	}
	sm := &s.parts[part_idx].staves[staff_idx].measures[sel.start_measure]
	return pop_last_entry(sm)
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
	has_breaks := false
	for brk in s.breaks {
		if brk != .Auto {
			has_breaks = true
			break
		}
	}
	has_widths := false
	for idx in 0 ..< min(len(s.measure_weights), total_bars) {
		w := s.measure_weights[idx]
		if w > 0.0 && abs(w - 1.0) >= 0.0005 {
			has_widths = true
			break
		}
	}
	has_sys_widths := false
	for sw in s.sys_widths {
		if sw > 0.0 && abs(sw - 1.0) >= 0.0005 {
			has_sys_widths = true
			break
		}
	}
	if has_breaks || has_widths || has_sys_widths || s.concert_pitch {
		strings.write_string(&b, "\n[layout]\n")
		if s.concert_pitch {
			strings.write_string(&b, "concert_pitch = true\n")
		}
		if has_breaks {
			strings.write_string(&b, "breaks = \"")
			first := true
			for brk, idx in s.breaks {
				if brk == .Auto {
					continue
				}
				if !first {
					strings.write_byte(&b, ' ')
				}
				first = false
				tag := brk == .Force_Next ? "next" : "lock"
				fmt.sbprintf(&b, "%d:%s", idx, tag)
			}
			strings.write_string(&b, "\"\n")
		}
		if has_widths {
			strings.write_string(&b, "widths = \"")
			first := true
			for idx in 0 ..< min(len(s.measure_weights), total_bars) {
				w := s.measure_weights[idx]
				if w <= 0.0 || abs(w - 1.0) < 0.0005 {
					continue
				}
				if !first {
					strings.write_byte(&b, ' ')
				}
				first = false
				fmt.sbprintf(&b, "%d:%.4f", idx, w)
			}
			strings.write_string(&b, "\"\n")
		}
		if has_sys_widths {
			strings.write_string(&b, "sys_widths = \"")
			first := true
			for sw, idx in s.sys_widths {
				if sw <= 0.0 || abs(sw - 1.0) < 0.0005 {
					continue
				}
				if !first {
					strings.write_byte(&b, ' ')
				}
				first = false
				fmt.sbprintf(&b, "%d:%.4f", idx, sw)
			}
			strings.write_string(&b, "\"\n")
		}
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
		for &staff in part.staves {
			strings.write_string(&b, "\n[[parts.staves]]\n")
			fmt.sbprintfln(&b, "clef = \"%s\"", theory.clef_to_string(staff.clef))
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
					parse_meta_voice(meta_str, &staff)
					append(&part.staves, staff)
				}
			}
			append(&s.parts, part)
		}
	}
	if layout_tbl, has_layout := toml.get_table(root, "layout"); has_layout {
		s.concert_pitch = toml.get_or(layout_tbl, "concert_pitch", false)
		breaks_str := toml.get_or(layout_tbl, "breaks", "")
		if len(breaks_str) > 0 {
			tokens := strings.fields(breaks_str)
			defer delete(tokens)
			for tok in tokens {
				colon := strings.index_byte(tok, ':')
				if colon < 0 {
					continue
				}
				idx, ok_idx := strconv.parse_int(tok[:colon])
				if !ok_idx || idx <= 0 || idx >= 64 {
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
					for len(s.breaks) <= idx {
						append(&s.breaks, Measure_Break.Auto)
					}
					s.breaks[idx] = brk
				}
			}
		}
		widths_str := toml.get_or(layout_tbl, "widths", "")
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
				for len(s.measure_weights) <= idx {
					append(&s.measure_weights, 1.0)
				}
				s.measure_weights[idx] = clamp(val, 0.05, 16.0)
			}
		}
		sys_widths_str := toml.get_or(layout_tbl, "sys_widths", "")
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
				for len(s.sys_widths) <= idx {
					append(&s.sys_widths, 1.0)
				}
				s.sys_widths[idx] = clamp(val, 0.05, 1.0)
			}
		}
	}
	s.file_path = strings.clone(path)
	return s, true
}

apply_note_click :: proc(
	s: ^Score,
	atlas: ^layer.Glyph_Atlas,
	tool: Editor_Tool,
	world_pos: [2]f32,
) -> bool {
	target := resolve_note_target(s, atlas, tool, world_pos)
	#partial switch target.kind {
	case .None:
		return false
	case .Append_Entry:
		sm := &s.parts[target.part_idx].staves[target.staff_idx].measures[target.measure_idx]
		if len(sm.voices) == 0 {
			append(&sm.voices, theory.Voice{})
		}
		entry := theory.Entry {
			duration = target.effective_dur,
		}
		if !tool.is_rest {
			append(&entry.notes, theory.Note{pitch = target.pitch})
		}
		append(&sm.voices[0].entries, entry)
		return true
	case .Existing_Entry:
		part := &s.parts[target.part_idx]
		sm := &part.staves[target.staff_idx].measures[target.measure_idx]
		if len(sm.voices) == 0 || target.entry_idx >= len(sm.voices[0].entries) {
			return false
		}
		v := &sm.voices[0]
		entry := &v.entries[target.entry_idx]
		if tool.is_rest {
			if len(entry.notes) == 0 {
				return false
			}
			clear(&entry.notes)
			entry.x_offset = 0.0
			return true
		}
		// Pitched click onto an existing rest: fill or split the rest
		if len(entry.notes) == 0 {
			old_dur := entry.duration
			req_dur := theory.note_kind_to_rational(tool.duration)
			entry.x_offset = 0.0
			if theory.rational_cmp(req_dur, old_dur) < 0 {
				entry.duration = req_dur
				append(&entry.notes, theory.Note{pitch = target.pitch})
				rem := theory.rational_sub(old_dur, req_dur)
				theory.inject_remainder_rests(&v.entries, target.entry_idx + 1, rem)
			}
			else {
				append(&entry.notes, theory.Note{pitch = target.pitch})
			}
			return true
		}
		d_to_written, c_to_written, _ := theory.effective_transposition(
			part.transpose,
			sm.meta.key_sig,
			!s.concert_pitch,
		)
		// Pitched click onto an existing note/chord: update accidental, remove duplicate, or add chord tone
		for &n, n_idx in entry.notes {
			disp_p := theory.transpose_pitch(n.pitch, d_to_written, c_to_written)
			if disp_p.step == target.written_pitch.step &&
			   disp_p.octave == target.written_pitch.octave {
				if tool.accidental != .None && disp_p.alter != target.written_pitch.alter {
					n.pitch = target.pitch
					theory.sort_chord_notes(entry.notes[:])
					return true
				}
				ordered_remove(&entry.notes, n_idx)
				if len(entry.notes) == 0 {
					entry.x_offset = 0.0
					if target.entry_idx == len(v.entries) - 1 {
						last := pop(&v.entries)
						delete(last.notes)
					}
				}
				return true
			}
		}
		append(&entry.notes, theory.Note{pitch = target.pitch})
		theory.sort_chord_notes(entry.notes[:])
		return true
	}
	return false
}

@(private = "file")
lookup_layout_entry :: proc(s: ^Score, t: Layout_Target) -> (^theory.Entry, bool) {
	if t.part_idx < 0 || t.part_idx >= len(s.parts) {
		return nil, false
	}
	part := &s.parts[t.part_idx]
	if t.staff_idx < 0 || t.staff_idx >= len(part.staves) {
		return nil, false
	}
	staff := &part.staves[t.staff_idx]
	if t.measure_idx < 0 || t.measure_idx >= len(staff.measures) {
		return nil, false
	}
	sm := &staff.measures[t.measure_idx]
	if t.voice_idx < 0 || t.voice_idx >= len(sm.voices) {
		return nil, false
	}
	voice := &sm.voices[t.voice_idx]
	if t.entry_idx < 0 || t.entry_idx >= len(voice.entries) {
		return nil, false
	}
	return &voice.entries[t.entry_idx], true
}

@(private = "file")
set_entry_world_x :: proc(
	s: ^Score,
	atlas: ^layer.Glyph_Atlas,
	t: Layout_Target,
	clamped_x: f32,
) -> bool {
	entry_ptr, ok := lookup_layout_entry(s, t)
	if !ok {
		return false
	}
	layout := compute_score_layout(s, atlas)
	sys, sys_ok := find_system_for_measure(&layout, t.measure_idx)
	if !sys_ok {
		return false
	}
	part := &s.parts[t.part_idx]
	staff := &part.staves[t.staff_idx]
	sm := &staff.measures[t.measure_idx]
	voice := &sm.voices[t.voice_idx]
	notes_x0, usable_w := measure_notes_bounds(
		&layout,
		staff,
		part.transpose,
		!s.concert_pitch,
		t.measure_idx,
		sys,
		atlas,
	)
	cap := theory.measure_capacity(sm.meta)
	used := theory.voice_duration_sum(voice.entries[:])
	effective_cap := theory.rational_cmp(used, cap) > 0 ? used : cap
	cap_f := max(f32(0.03125), theory.rational_to_f32(effective_cap))
	cur_off := theory.Rational{0, 1}
	for i in 0 ..< t.entry_idx {
		cur_off = theory.rational_add(cur_off, voice.entries[i].duration)
	}
	beat_u := clamp(theory.rational_to_f32(cur_off), 0.0, cap_f) / cap_f
	target_u := measure_x_to_u(notes_x0, usable_w, layout.space, clamped_x)
	entry_ptr.x_offset = target_u - beat_u
	return true
}

@(private = "file")
apply_barline_drag :: proc(
	s: ^Score,
	atlas: ^layer.Glyph_Atlas,
	t: Layout_Target,
	clamped_x: f32,
) -> bool {
	layout := compute_score_layout(s, atlas)
	if t.sys_idx < 0 || t.sys_idx >= layout.system_count {
		return false
	}
	sys := layout.systems[t.sys_idx]
	if t.measure_idx < sys.start_measure || t.measure_idx >= sys.end_measure {
		return false
	}
	for len(s.measure_weights) < layout.total_measures {
		append(&s.measure_weights, 1.0)
	}

	cur_w: [MAX_MEASURES]f32
	for m in sys.start_measure ..< min(sys.end_measure, MAX_MEASURES) {
		_, bw := measure_x_and_w(&layout, sys, m)
		cur_w[m] = bw
	}

	if t.measure_idx + 1 < sys.end_measure {
		bx, bw := measure_x_and_w(&layout, sys, t.measure_idx)
		_, next_w := measure_x_and_w(&layout, sys, t.measure_idx + 1)
		pair_right_x := bx + bw + next_w
		cur_w[t.measure_idx] = max(layout.space * 2.0, clamped_x - bx)
		cur_w[t.measure_idx + 1] = max(layout.space * 2.0, pair_right_x - clamped_x)
	}
	else {
		bx, _ := measure_x_and_w(&layout, sys, t.measure_idx)
		cur_w[t.measure_idx] = max(layout.space * 2.0, clamped_x - bx)
		new_sys_w := clamp(
			clamped_x - s.page.margin_left,
			sys.header_w + f32(sys.end_measure - sys.start_measure) * layout.space * 4.0,
			layout.staff_w,
		)
		for len(s.sys_widths) <= t.sys_idx {
			append(&s.sys_widths, 1.0)
		}
		s.sys_widths[t.sys_idx] = new_sys_w / layout.staff_w
	}

	total_w: f32 = 0.0
	for m in sys.start_measure ..< min(sys.end_measure, MAX_MEASURES) {
		total_w += cur_w[m]
	}
	bars_in_sys := f32(max(1, sys.end_measure - sys.start_measure))
	avg_w := total_w > 0.0 ? (total_w / bars_in_sys) : 1.0
	for m in sys.start_measure ..< min(sys.end_measure, MAX_MEASURES) {
		s.measure_weights[m] = cur_w[m] / avg_w
	}
	return true
}

begin_layout_drag :: proc(s: ^Score, target: Layout_Target) -> Layout_Drag {
	if target.kind == .None {
		return {}
	}
	ld := Layout_Drag {
		active = true,
		target = target,
		cur_x  = target.x,
	}
	if target.kind == .Note_Handle {
		if entry_ptr, ok := lookup_layout_entry(s, target); ok {
			ld.orig_x_offset = entry_ptr.x_offset
		}
	}
	return ld
}

update_layout_drag :: proc(
	s: ^Score,
	atlas: ^layer.Glyph_Atlas,
	ld: ^Layout_Drag,
	world_x: f32,
) -> bool {
	if !ld.active {
		return false
	}
	clamped_x := clamp(world_x, ld.target.min_x, ld.target.max_x)
	if abs(clamped_x - ld.target.x) > 0.05 {
		ld.moved = true
	}
	ld.cur_x = clamped_x
	if ld.target.kind == .Note_Handle {
		return set_entry_world_x(s, atlas, ld.target, clamped_x)
	}
	return true
}

finish_layout_drag :: proc(
	s: ^Score,
	atlas: ^layer.Glyph_Atlas,
	ld: ^Layout_Drag,
) -> bool {
	if !ld.active {
		return false
	}
	moved := ld.moved
	target := ld.target
	cur_x := ld.cur_x
	ld^ = {}
	if !moved {
		return false
	}
	switch target.kind {
	case .None:
		return false
	case .Note_Handle:
		return true
	case .Barline:
		return apply_barline_drag(s, atlas, target, cur_x)
	}
	return false
}

cancel_layout_drag :: proc(s: ^Score, ld: ^Layout_Drag) -> bool {
	if !ld.active {
		return false
	}
	if ld.target.kind == .Note_Handle {
		if entry_ptr, ok := lookup_layout_entry(s, ld.target); ok {
			entry_ptr.x_offset = ld.orig_x_offset
		}
	}
	ld^ = {}
	return true
}

apply_layout_target_value :: proc(
	s: ^Score,
	atlas: ^layer.Glyph_Atlas,
	target: Layout_Target,
	local_val: f32,
) -> bool {
	metrics, ok := layout_target_metrics(s, atlas, target)
	if !ok {
		return false
	}
	layout := compute_score_layout(s, atlas)
	sys, sys_ok := find_system_for_measure(&layout, target.measure_idx)
	if !sys_ok {
		return false
	}
	bar_x, _ := measure_x_and_w(&layout, sys, target.measure_idx)
	clamped_local := clamp(local_val, metrics.min_val, metrics.max_val)
	clamped_world_x := bar_x + clamped_local
	switch target.kind {
	case .None:
		return false
	case .Note_Handle:
		return set_entry_world_x(s, atlas, target, clamped_world_x)
	case .Barline:
		return apply_barline_drag(s, atlas, target, clamped_world_x)
	}
	return false
}

reset_layout_target :: proc(
	s: ^Score,
	atlas: ^layer.Glyph_Atlas,
	target: Layout_Target,
) -> bool {
	switch target.kind {
	case .None:
		return false
	case .Note_Handle:
		entry_ptr, ok := lookup_layout_entry(s, target)
		if !ok || abs(entry_ptr.x_offset) < 0.0005 {
			return false
		}
		entry_ptr.x_offset = 0.0
		return true
	case .Barline:
		layout := compute_score_layout(s, atlas)
		if target.sys_idx < 0 || target.sys_idx >= layout.system_count {
			return false
		}
		sys := layout.systems[target.sys_idx]
		changed := false
		for m in sys.start_measure ..< min(sys.end_measure, len(s.measure_weights)) {
			if abs(s.measure_weights[m] - 1.0) >= 0.0005 {
				s.measure_weights[m] = 1.0
				changed = true
			}
		}
		if target.sys_idx < len(s.sys_widths) && abs(s.sys_widths[target.sys_idx] - 1.0) >= 0.0005 {
			s.sys_widths[target.sys_idx] = 1.0
			changed = true
		}
		return changed
	}
	return false
}

reset_layout_at_world :: proc(
	s: ^Score,
	atlas: ^layer.Glyph_Atlas,
	world_pos: [2]f32,
) -> bool {
	target := resolve_layout_target(s, atlas, world_pos)
	return reset_layout_target(s, atlas, target)
}

