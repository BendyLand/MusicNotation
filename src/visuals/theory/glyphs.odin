package theory

clef_glyph :: proc(clef: Clef) -> rune {
	switch clef {
	case .Treble:
		return SMUFL_G_CLEF
	case .Bass:
		return SMUFL_F_CLEF
	case .Alto:
		return SMUFL_C_CLEF
	case .Tenor:
		return SMUFL_C_CLEF
	}
	return SMUFL_G_CLEF
}

notehead_glyph :: proc(kind: Note_Kind) -> rune {
	switch kind {
	case .Whole:
		return SMUFL_NOTEHEAD_WHOLE
	case .Half:
		return SMUFL_NOTEHEAD_HALF
	case .Quarter, .Eighth, .Sixteenth, .Thirty_Second:
		return SMUFL_NOTEHEAD_BLACK
	}
	return SMUFL_NOTEHEAD_BLACK
}

flag_glyph :: proc(kind: Note_Kind, stem_up: bool) -> (rune, bool) {
	#partial switch kind {
	case .Eighth:
		return stem_up ? SMUFL_FLAG_8TH_UP : SMUFL_FLAG_8TH_DOWN, true
	case .Sixteenth:
		return stem_up ? SMUFL_FLAG_16TH_UP : SMUFL_FLAG_16TH_DOWN, true
	case .Thirty_Second:
		return stem_up ? SMUFL_FLAG_32ND_UP : SMUFL_FLAG_32ND_DOWN, true
	}
	return 0, false
}

accidental_glyph :: proc(alter: i8) -> rune {
	switch alter {
	case -2:
		return SMUFL_ACCIDENTAL_DOUBLE_FLAT
	case -1:
		return SMUFL_ACCIDENTAL_FLAT
	case 1:
		return SMUFL_ACCIDENTAL_SHARP
	case 2:
		return SMUFL_ACCIDENTAL_DOUBLE_SHARP
	case:
		return SMUFL_ACCIDENTAL_NATURAL
	}
}
