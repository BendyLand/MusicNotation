package visuals

import "layer"
import "theory"

toolbar_hit_test :: proc(mx, my: f32) -> (hit_res: Toolbar_Hit, rect: layer.Rect) {
	hit :: proc(mx, bx, by: f32) -> (layer.Rect, bool) {
		if mx >= bx && mx <= bx + BTN_SIZE {
			return {bx, by, BTN_SIZE, BTN_SIZE}, true
		}
		return {}, false
	}

	if my >= BTN_ROW1_Y && my <= BTN_ROW1_Y + BTN_SIZE {
		if r, ok := hit(mx, BTN_NEW_X, BTN_ROW1_Y); ok {
			return {action = .New_Score}, r
		}
		if r, ok := hit(mx, BTN_UNDO_X, BTN_ROW1_Y); ok {
			return {action = .Undo}, r
		}
		if r, ok := hit(mx, BTN_REDO_X, BTN_ROW1_Y); ok {
			return {action = .Redo}, r
		}
		if r, ok := hit(mx, BTN_PLAY_X, BTN_ROW1_Y); ok {
			return {action = .Toggle_Playback}, r
		}
		if mx >= BTN_TEMPO_X && mx <= BTN_TEMPO_X + BTN_TEMPO_W {
			return {action = .Open_Tempo_Popup}, {BTN_TEMPO_X, BTN_ROW1_Y, BTN_TEMPO_W, BTN_SIZE}
		}
		if r, ok := hit(mx, BTN_SELECT_X, BTN_ROW1_Y); ok {
			return {action = .Select_Mode}, r
		}
		if r, ok := hit(mx, BTN_LAYOUT_X, BTN_ROW1_Y); ok {
			return {action = .Toggle_Layout_Mode}, r
		}
		if r, ok := hit(mx, BTN_ERASER_X, BTN_ROW1_Y); ok {
			return {action = .Toggle_Erase_Mode}, r
		}
		if r, ok := hit(mx, BTN_ADD_BAR_X, BTN_ROW1_Y); ok {
			return {action = .Add_Measure}, r
		}
		if r, ok := hit(mx, BTN_REM_BAR_X, BTN_ROW1_Y); ok {
			return {action = .Remove_Measure}, r
		}
		if r, ok := hit(mx, BTN_PUSH_DOWN_X, BTN_ROW1_Y); ok {
			return {action = .Push_Measure_Down}, r
		}
		if r, ok := hit(mx, BTN_PULL_UP_X, BTN_ROW1_Y); ok {
			return {action = .Pull_Measure_Up}, r
		}
		if r, ok := hit(mx, BTN_LOCK_SYS_X, BTN_ROW1_Y); ok {
			return {action = .Toggle_System_Lock}, r
		}
		if mx >= BTN_PARTS_X && mx <= BTN_PARTS_X + BTN_PARTS_W {
			return {action = .Open_Parts_Picker}, {BTN_PARTS_X, BTN_ROW1_Y, BTN_PARTS_W, BTN_SIZE}
		}
		if r, ok := hit(mx, BTN_VIEW_PAGE_V_X, BTN_ROW1_Y); ok {
			return {action = .Set_View_Mode, view_mode = .Page_Vertical}, r
		}
		if r, ok := hit(mx, BTN_VIEW_PAGE_H_X, BTN_ROW1_Y); ok {
			return {action = .Set_View_Mode, view_mode = .Page_Horizontal}, r
		}
		if r, ok := hit(mx, BTN_VIEW_SCROLL_X, BTN_ROW1_Y); ok {
			return {action = .Set_View_Mode, view_mode = .Scroll}, r
		}
		if r, ok := hit(mx, BTN_EXPORT_X, BTN_ROW1_Y); ok {
			return {action = .Export_Pdf}, r
		}
		return {}, {}
	}

	if my >= BTN_ROW2_Y && my <= BTN_ROW2_Y + BTN_SIZE {
		for kind in theory.Note_Kind {
			if r, ok := hit(mx, BTN_NOTES_X0 + f32(int(kind)) * BTN_STEP_X, BTN_ROW2_Y); ok {
				return {action = .Select_Note_Duration, duration = kind}, r
			}
		}
		if r, ok := hit(mx, BTN_REST_X, BTN_ROW2_Y); ok {
			return {action = .Toggle_Rest}, r
		}
		if r, ok := hit(mx, BTN_DOT_X, BTN_ROW2_Y); ok {
			return {action = .Toggle_Dot}, r
		}
		if r, ok := hit(mx, BTN_TIE_X, BTN_ROW2_Y); ok {
			return {action = .Click_Tie}, r
		}
		acc_modes := [3]theory.Accidental_Override{.Flat, .Natural, .Sharp}
		for mode, i in acc_modes {
			if r, ok := hit(mx, BTN_ACC_X0 + f32(i) * BTN_STEP_X, BTN_ROW2_Y); ok {
				return {action = .Click_Accidental, accidental = mode}, r
			}
		}
		if r, ok := hit(mx, BTN_ARTIC_X, BTN_ROW2_Y); ok {
			return {action = .Open_Articulation_Picker}, r
		}
		if r, ok := hit(mx, BTN_PHRASE_X, BTN_ROW2_Y); ok {
			return {action = .Open_Phrase_Picker}, r
		}
		if r, ok := hit(mx, BTN_DYNAMICS_X, BTN_ROW2_Y); ok {
			return {action = .Open_Dynamics_Picker}, r
		}
		if r, ok := hit(mx, BTN_BARLINE_X, BTN_ROW2_Y); ok {
			return {action = .Open_Barline_Picker}, r
		}
		if r, ok := hit(mx, BTN_TRANSPOSE_X, BTN_ROW2_Y); ok {
			return {action = .Toggle_Concert_Pitch}, r
		}
		return {}, {}
	}

	return {}, {}
}

toolbar_hit_label :: proc(thit: Toolbar_Hit, is_playing: bool = false) -> string {
	switch thit.action {
	case .None:
		return ""
	case .New_Score:
		return "New / Open Score"
	case .Undo:
		return "Undo"
	case .Redo:
		return "Redo"
	case .Toggle_Playback:
		return is_playing ? "Stop Playback" : "Play Score"
	case .Open_Tempo_Popup:
		return "Tempo (BPM)"
	case .Select_Mode:
		return "Select Mode"
	case .Toggle_Layout_Mode:
		return "Reposition Mode"
	case .Toggle_Erase_Mode:
		return "Eraser"
	case .Add_Measure:
		return "Add Measure"
	case .Remove_Measure:
		return "Remove Measure"
	case .Push_Measure_Down:
		return "Push Measure Down"
	case .Pull_Measure_Up:
		return "Pull Measure Up"
	case .Toggle_System_Lock:
		return "Lock / Unlock System"
	case .Open_Parts_Picker:
		return "Manage Parts"
	case .Set_View_Mode:
		switch thit.view_mode {
		case .Page_Vertical:
			return "Vertical Page View"
		case .Page_Horizontal:
			return "Horizontal Page View"
		case .Scroll:
			return "Scroll View"
		}
	case .Export_Pdf:
		return "Export PDF"
	case .Select_Note_Duration:
		switch thit.duration {
		case .Whole:
			return "Whole Note"
		case .Half:
			return "Half Note"
		case .Quarter:
			return "Quarter Note"
		case .Eighth:
			return "Eighth Note"
		case .Sixteenth:
			return "Sixteenth Note"
		case .Thirty_Second:
			return "Thirty-Second Note"
		}
	case .Toggle_Rest:
		return "Toggle Rest"
	case .Toggle_Dot:
		return "Dotted Duration"
	case .Click_Tie:
		return "Tie Note (T)"
	case .Click_Accidental:
		switch thit.accidental {
		case .None:
			return ""
		case .Flat:
			return "Flat"
		case .Natural:
			return "Natural"
		case .Sharp:
			return "Sharp"
		}
	case .Open_Articulation_Picker:
		return "Articulations"
	case .Open_Phrase_Picker:
		return "Slurs & Portamento (S)"
	case .Open_Dynamics_Picker:
		return "Dynamics"
	case .Open_Barline_Picker:
		return "Barline Style"
	case .Toggle_Concert_Pitch:
		return "Toggle Concert Pitch"
	}
	return ""
}
