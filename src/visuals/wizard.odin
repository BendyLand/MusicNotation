package visuals

import "core:strings"
import "layer"
import "score"
import "theory"
import win "window"
import "wizard"

@(private = "file")
build_wizard_staff :: proc(
	clef: theory.Clef,
	bars: int,
	ts_num, ts_den: i32,
	fifths: i8,
	fill_rests: bool,
) -> score.Staff {
	staff := score.Staff {
		clef = clef,
	}
	ts := theory.Rational{ts_num, ts_den}
	for _ in 0 ..< bars {
		sm := score.Staff_Measure {
			meta = theory.Measure_Meta{time_sig = ts, key_sig = fifths},
		}
		if fill_rests {
			v := theory.Voice{}
			theory.inject_remainder_rests(&v.entries, 0, ts)
			append(&sm.voices, v)
		}
		append(&staff.measures, sm)
	}
	return staff
}

from_wizard :: proc(wiz: ^wizard.Wizard_State) -> score.Score {
	s := score.Score {
		version  = score.FORMAT_VERSION,
		title    = strings.clone(layer.text_buf_str(&wiz.title)),
		subtitle = strings.clone(layer.text_buf_str(&wiz.subtitle)),
		composer = strings.clone(layer.text_buf_str(&wiz.composer)),
		page     = wizard.wizard_page_setup(wiz),
	}

	bars := clamp(wiz.measure_count, 1, 64)
	ts := wiz.time_sig.num > 0 && wiz.time_sig.den > 0 ? wiz.time_sig : theory.Rational{4, 4}
	fifths := clamp(wiz.fifths, -7, 7)

	if len(wiz.parts) == 0 {
		part := score.Part {
			name  = strings.clone("Treble"),
			sound = .Piano,
		}
		append(
			&part.staves,
			build_wizard_staff(.Treble, bars, ts.num, ts.den, fifths, wiz.fill_rests),
		)
		append(&s.parts, part)
		score.ensure_barlines_len(&s, bars)
		s.barlines[bars - 1] = .Final
		return s
	}

	for &wp in wiz.parts {
		part := score.Part {
			name      = strings.clone(layer.text_buf_str(&wp.name)),
			sound     = wp.sound,
			transpose = theory.transposition_from_preset(wp.transpose),
		}
		if wp.is_grand {
			append(
				&part.staves,
				build_wizard_staff(.Treble, bars, ts.num, ts.den, fifths, wiz.fill_rests),
			)
			append(
				&part.staves,
				build_wizard_staff(.Bass, bars, ts.num, ts.den, fifths, wiz.fill_rests),
			)
		}
		else {
			append(
				&part.staves,
				build_wizard_staff(wp.clef, bars, ts.num, ts.den, fifths, wiz.fill_rests),
			)
		}
		append(&s.parts, part)
	}

	score.ensure_barlines_len(&s, bars)
	s.barlines[bars - 1] = .Final
	return s
}

@(private = "file")
open_wizard_file :: proc(
	s: ^score.Score,
	fonts: ^layer.Fonts,
	cam: ^layer.Camera,
	sel: ^score.Selection,
	drag: ^Drag_State,
	wiz: ^wizard.Wizard_State,
	win_w, win_h: f32,
) -> bool {
	if wiz.selected_file < 0 || wiz.selected_file >= len(wiz.open_files) {
		return false
	}
	path := wiz.open_files[wiz.selected_file]
	loaded_score, ok := score.load(path)
	if !ok {
		return false
	}
	score.destroy(s)
	s^ = loaded_score
	sel^ = {}
	drag^ = {}
	layout := score.compute_score_layout(s, &fonts.music)
	cam^ = score.fit_score_camera(s, &layout, win_w, win_h)
	wiz.active = false
	wiz.focus = .None
	wiz.selecting_text = false
	return true
}

@(private = "file")
apply_wizard_result :: proc(
	s: ^score.Score,
	fonts: ^layer.Fonts,
	cam: ^layer.Camera,
	sel: ^score.Selection,
	drag: ^Drag_State,
	wiz: ^wizard.Wizard_State,
	win_w, win_h: f32,
) {
	score.destroy(s)
	s^ = from_wizard(wiz)
	sel^ = {}
	drag^ = {}
	layout := score.compute_score_layout(s, &fonts.music)
	cam^ = score.fit_score_camera(s, &layout, win_w, win_h)
	wiz.active = false
	wiz.focus = .None
	wiz.selecting_text = false
}

handle_wizard_event :: proc(
	event: win.Event,
	wiz: ^wizard.Wizard_State,
	s: ^score.Score,
	fonts: ^layer.Fonts,
	cam: ^layer.Camera,
	sel: ^score.Selection,
	drag: ^Drag_State,
	win_w, win_h: f32,
	hist: ^score.History = nil,
) -> Wizard_Bridge_Result {
	#partial switch e in event {
	case win.Event_Quit:
		return {quit = true}
	case win.Event_Redraw:
		return {redraw = true}
	case win.Event_Text_Input:
		return {redraw = wizard.wizard_text_input(wiz, e)}
	case win.Event_Key_Down:
		switch wizard.wizard_key_down(wiz, e) {
		case .None:
			return {}
		case .Redraw:
			return {redraw = true}
		case .Cancel:
			if wiz.can_cancel {
				wiz.active = false
				wiz.focus = .None
				wiz.selecting_text = false
				return {redraw = true}
			}
			return {quit = true}
		case .Finish:
			apply_wizard_result(s, fonts, cam, sel, drag, wiz, win_w, win_h)
			score.history_clear(hist)
			return {redraw = true, score_dirty = true}
		case .Open_File:
			opened := open_wizard_file(s, fonts, cam, sel, drag, wiz, win_w, win_h)
			if opened {
				score.history_clear(hist)
			}
			return {redraw = opened}
		}
	case win.Event_Mouse_Down:
		if e.button == .Left {
			switch wizard.wizard_click(wiz, fonts, win_w, win_h, f32(e.x), f32(e.y)) {
			case .None:
				return {}
			case .Redraw:
				return {redraw = true}
			case .Cancel:
				if wiz.can_cancel {
					wiz.active = false
					wiz.focus = .None
					wiz.selecting_text = false
					return {redraw = true}
				}
			case .Finish:
				apply_wizard_result(s, fonts, cam, sel, drag, wiz, win_w, win_h)
				score.history_clear(hist)
				return {redraw = true, score_dirty = true}
			case .Open_File:
				opened := open_wizard_file(s, fonts, cam, sel, drag, wiz, win_w, win_h)
				if opened {
					score.history_clear(hist)
				}
				return {redraw = opened}
			}
		}
	case win.Event_Mouse_Move:
		return {redraw = wizard.wizard_mouse_move(wiz, fonts, win_w, win_h, f32(e.x), f32(e.y))}
	case win.Event_Mouse_Up:
		if e.button == .Left {
			wizard.wizard_mouse_up(wiz)
		}
	case win.Event_Mouse_Wheel:
		return {redraw = wizard.wizard_scroll(wiz, e.dy)}
	}
	return {}
}
