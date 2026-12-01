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
	ts: theory.Rational,
	fifths: i8,
	fill_rests: bool,
) -> score.Staff {
	staff := score.Staff {
		clef = clef,
	}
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
		append(&part.staves, build_wizard_staff(.Treble, bars, ts, fifths, wiz.fill_rests))
		append(&s.parts, part)
		return s
	}

	for &wp in wiz.parts {
		part := score.Part {
			name      = strings.clone(layer.text_buf_str(&wp.name)),
			sound     = wp.sound,
			transpose = theory.transposition_from_preset(wp.transpose),
		}
		if wp.is_grand {
			append(&part.staves, build_wizard_staff(.Treble, bars, ts, fifths, wiz.fill_rests))
			append(&part.staves, build_wizard_staff(.Bass, bars, ts, fifths, wiz.fill_rests))
		}
		else {
			append(&part.staves, build_wizard_staff(wp.clef, bars, ts, fifths, wiz.fill_rests))
		}
		append(&s.parts, part)
	}

	return s
}

open_wizard_file :: proc(
	s: ^score.Score,
	cam: ^layer.Camera,
	sel: ^score.Selection,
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
	cam^ = layer.fit_camera_to_page(s.page, win_w, win_h)
	wiz.active = false
	wiz.focus = .None
	wiz.selecting_text = false
	return true
}

apply_wizard_result :: proc(
	s: ^score.Score,
	cam: ^layer.Camera,
	sel: ^score.Selection,
	wiz: ^wizard.Wizard_State,
	win_w, win_h: f32,
) {
	score.destroy(s)
	s^ = from_wizard(wiz)
	score.save_score(s)
	sel^ = {}
	cam^ = layer.fit_camera_to_page(s.page, win_w, win_h)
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
	win_w, win_h: f32,
	running: ^bool,
) -> bool {
	#partial switch e in event {
	case win.Event_Quit:
		running^ = false
		return false
	case win.Event_Redraw:
		return true
	case win.Event_Text_Input:
		return wizard.wizard_text_input(wiz, e)
	case win.Event_Key_Down:
		switch wizard.wizard_key_down(wiz, e) {
		case .None:
			return false
		case .Redraw:
			return true
		case .Cancel:
			if wiz.can_cancel {
				wiz.active = false
				wiz.focus = .None
				wiz.selecting_text = false
				return true
			}
			running^ = false
			return false
		case .Finish:
			apply_wizard_result(s, cam, sel, wiz, win_w, win_h)
			return true
		case .Open_File:
			return open_wizard_file(s, cam, sel, wiz, win_w, win_h)
		}
	case win.Event_Mouse_Down:
		if e.button == .Left {
			switch wizard.wizard_click(wiz, fonts, win_w, win_h, f32(e.x), f32(e.y)) {
			case .None:
				return false
			case .Redraw:
				return true
			case .Cancel:
				if wiz.can_cancel {
					wiz.active = false
					wiz.focus = .None
					wiz.selecting_text = false
					return true
				}
			case .Finish:
				apply_wizard_result(s, cam, sel, wiz, win_w, win_h)
				return true
			case .Open_File:
				return open_wizard_file(s, cam, sel, wiz, win_w, win_h)
			}
		}
	case win.Event_Mouse_Move:
		return wizard.wizard_mouse_move(wiz, fonts, win_w, win_h, f32(e.x), f32(e.y))
	case win.Event_Mouse_Up:
		if e.button == .Left {
			wizard.wizard_mouse_up(wiz)
		}
	case win.Event_Mouse_Wheel:
		return wizard.wizard_scroll(wiz, e.dy)
	}
	return false
}
