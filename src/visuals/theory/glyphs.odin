package theory

@(rodata)
CLEF_GLYPHS := [Clef]rune {
	.Treble     = SMUFL_G_CLEF,
	.Treble_8vb = SMUFL_G_CLEF_8VB,
	.Bass       = SMUFL_F_CLEF,
	.Alto       = SMUFL_C_CLEF,
	.Tenor      = SMUFL_C_CLEF,
}

@(rodata)
NOTEHEAD_GLYPHS := [Note_Kind]rune {
	.Whole         = SMUFL_NOTEHEAD_WHOLE,
	.Half          = SMUFL_NOTEHEAD_HALF,
	.Quarter       = SMUFL_NOTEHEAD_BLACK,
	.Eighth        = SMUFL_NOTEHEAD_BLACK,
	.Sixteenth     = SMUFL_NOTEHEAD_BLACK,
	.Thirty_Second = SMUFL_NOTEHEAD_BLACK,
}

@(rodata)
REST_GLYPHS := [Note_Kind]rune {
	.Whole         = SMUFL_REST_WHOLE,
	.Half          = SMUFL_REST_HALF,
	.Quarter       = SMUFL_REST_QUARTER,
	.Eighth        = SMUFL_REST_8TH,
	.Sixteenth     = SMUFL_REST_16TH,
	.Thirty_Second = SMUFL_REST_32ND,
}

@(rodata)
FLAG_GLYPHS := [Note_Kind][2]rune {
	.Whole         = {},
	.Half          = {},
	.Quarter       = {},
	.Eighth        = {SMUFL_FLAG_8TH_DOWN, SMUFL_FLAG_8TH_UP},
	.Sixteenth     = {SMUFL_FLAG_16TH_DOWN, SMUFL_FLAG_16TH_UP},
	.Thirty_Second = {SMUFL_FLAG_32ND_DOWN, SMUFL_FLAG_32ND_UP},
}

clef_glyph :: proc(clef: Clef) -> rune {
	return CLEF_GLYPHS[clef]
}

notehead_glyph :: proc(kind: Note_Kind) -> rune {
	return NOTEHEAD_GLYPHS[kind]
}

rest_glyph :: proc(kind: Note_Kind) -> rune {
	return REST_GLYPHS[kind]
}

flag_glyph :: proc(kind: Note_Kind, stem_up: bool) -> (rune, bool) {
	cp := FLAG_GLYPHS[kind][int(stem_up)]
	return cp, cp != 0
}

accidental_glyph :: proc(alter: i8) -> rune {
	@(static, rodata)
	glyphs := [5]rune {
		SMUFL_ACCIDENTAL_DOUBLE_FLAT,
		SMUFL_ACCIDENTAL_FLAT,
		SMUFL_ACCIDENTAL_NATURAL,
		SMUFL_ACCIDENTAL_SHARP,
		SMUFL_ACCIDENTAL_DOUBLE_SHARP,
	}
	return alter >= -2 && alter <= 2 ? glyphs[alter + 2] : SMUFL_ACCIDENTAL_NATURAL
}

dynamic_glyph :: proc(kind: Dynamic_Kind) -> (rune, bool) {
	#partial switch kind {
	case .PPP:
		return SMUFL_DYNAMIC_PPP, true
	case .PP:
		return SMUFL_DYNAMIC_PP, true
	case .P:
		return SMUFL_DYNAMIC_P, true
	case .MP:
		return SMUFL_DYNAMIC_MP, true
	case .MF:
		return SMUFL_DYNAMIC_MF, true
	case .F:
		return SMUFL_DYNAMIC_FORTE, true
	case .FF:
		return SMUFL_DYNAMIC_FF, true
	case .FFF:
		return SMUFL_DYNAMIC_FFF, true
	case .FP:
		return SMUFL_DYNAMIC_FP, true
	case .SFZ:
		return SMUFL_DYNAMIC_SFZ, true
	}
	return 0, false
}

@(rodata)
ARTICULATION_GLYPHS := [Articulation_Kind][2]rune {
	.None             = {},
	.Staccato         = {SMUFL_ARTIC_STACCATO_BELOW, SMUFL_ARTIC_STACCATO_ABOVE},
	.Staccatissimo    = {SMUFL_ARTIC_STACCATISSIMO_BELOW, SMUFL_ARTIC_STACCATISSIMO_ABOVE},
	.Tenuto           = {SMUFL_ARTIC_TENUTO_BELOW, SMUFL_ARTIC_TENUTO_ABOVE},
	.Accent           = {SMUFL_ARTIC_ACCENT_BELOW, SMUFL_ARTIC_ACCENT_ABOVE},
	.Marcato          = {SMUFL_ARTIC_MARCATO_BELOW, SMUFL_ARTIC_MARCATO_ABOVE},
	.Tenuto_Staccato  = {SMUFL_ARTIC_TENUTO_STACCATO_BELOW, SMUFL_ARTIC_TENUTO_STACCATO_ABOVE},
	.Accent_Staccato  = {SMUFL_ARTIC_ACCENT_STACCATO_BELOW, SMUFL_ARTIC_ACCENT_STACCATO_ABOVE},
	.Marcato_Staccato = {SMUFL_ARTIC_MARCATO_STACCATO_BELOW, SMUFL_ARTIC_MARCATO_STACCATO_ABOVE},
	.Tenuto_Accent    = {SMUFL_ARTIC_TENUTO_ACCENT_BELOW, SMUFL_ARTIC_TENUTO_ACCENT_ABOVE},
	.Marcato_Tenuto   = {SMUFL_ARTIC_MARCATO_TENUTO_BELOW, SMUFL_ARTIC_MARCATO_TENUTO_ABOVE},
}

articulation_glyph :: proc(kind: Articulation_Kind, above: bool) -> (rune, bool) {
	cp := ARTICULATION_GLYPHS[kind][int(above)]
	return cp, cp != 0
}
