package theory

import "core:strings"

@(rodata)
BARLINE_STYLE_LABELS := [Barline_Style]string {
	.Single_Thin  = "Single Thin",
	.Single_Thick = "Single Thick",
	.Double_Thin  = "Double Thin",
	.Final        = "Final (Thin-Thick)",
	.Double_Thick = "Double Thick",
	.Dashed       = "Dashed",
	.Repeat_Start = "Forward Repeat",
	.Repeat_End   = "End Repeat",
	.Repeat_Both  = "Start/End Repeat",
	.Invisible    = "Invisible",
}

@(rodata)
BARLINE_STYLE_KEYS := [Barline_Style]string {
	.Single_Thin  = "single_thin",
	.Single_Thick = "single_thick",
	.Double_Thin  = "double_thin",
	.Final        = "final",
	.Double_Thick = "double_thick",
	.Dashed       = "dashed",
	.Repeat_Start = "repeat_start",
	.Repeat_End   = "repeat_end",
	.Repeat_Both  = "repeat_both",
	.Invisible    = "invisible",
}

barline_style_label :: proc(style: Barline_Style) -> string {
	return BARLINE_STYLE_LABELS[style]
}

barline_style_to_string :: proc(style: Barline_Style) -> string {
	return BARLINE_STYLE_KEYS[style]
}

string_to_barline_style :: proc(text: string) -> (Barline_Style, bool) {
	trimmed := strings.trim_space(text)
	if len(trimmed) == 0 {
		return .Single_Thin, false
	}
	for key, style in BARLINE_STYLE_KEYS {
		if strings.equal_fold(trimmed, key) {
			return style, true
		}
	}
	if strings.equal_fold(trimmed, "thin") || strings.equal_fold(trimmed, "single") {
		return .Single_Thin, true
	}
	if strings.equal_fold(trimmed, "thick") || strings.equal_fold(trimmed, "heavy") {
		return .Single_Thick, true
	}
	if strings.equal_fold(trimmed, "double") {
		return .Double_Thin, true
	}
	if strings.equal_fold(trimmed, "thin_thick") {
		return .Final, true
	}
	if strings.equal_fold(trimmed, "forward_repeat") {
		return .Repeat_Start, true
	}
	if strings.equal_fold(trimmed, "backward_repeat") {
		return .Repeat_End, true
	}
	if strings.equal_fold(trimmed, "double_repeat") {
		return .Repeat_Both, true
	}
	if strings.equal_fold(trimmed, "none") || strings.equal_fold(trimmed, "hidden") {
		return .Invisible, true
	}
	return .Single_Thin, false
}

step_barline_style :: proc(cur: Barline_Style, delta: int) -> Barline_Style {
	count :: len(Barline_Style)
	return Barline_Style((int(cur) + delta) %% count)
}

barline_spec :: proc(
	style: Barline_Style,
	space: f32,
) -> (
	w0, w1, w2, gap_w, dot_span: f32,
	is_dashed, dots_left, dots_right: bool,
) {
	thin_w := max(1.0, space * 0.18)
	thick_w := max(2.2, space * 0.52)
	gap := max(1.4, space * 0.36)
	d_span := space * 1.15
	switch style {
	case .Single_Thin:
		return thin_w, 0.0, 0.0, 0.0, 0.0, false, false, false
	case .Single_Thick:
		return thick_w, 0.0, 0.0, 0.0, 0.0, false, false, false
	case .Double_Thin:
		return thin_w, thin_w, 0.0, gap, 0.0, false, false, false
	case .Final:
		return thin_w, thick_w, 0.0, gap, 0.0, false, false, false
	case .Double_Thick:
		return thick_w, thick_w, 0.0, gap, 0.0, false, false, false
	case .Dashed:
		return thin_w, 0.0, 0.0, 0.0, 0.0, true, false, false
	case .Repeat_Start:
		return thick_w, thin_w, 0.0, gap, d_span, false, false, true
	case .Repeat_End:
		return thin_w, thick_w, 0.0, gap, d_span, false, true, false
	case .Repeat_Both:
		return thin_w, thick_w, thin_w, gap, d_span, false, true, true
	case .Invisible:
		return 0.0, 0.0, 0.0, 0.0, 0.0, false, false, false
	}
	return thin_w, 0.0, 0.0, 0.0, 0.0, false, false, false
}

@(rodata)
DYNAMIC_LABELS := [Dynamic_Kind]string {
	.None            = "None",
	.PPP             = "ppp (Pianississimo)",
	.PP              = "pp (Pianissimo)",
	.P               = "p (Piano)",
	.MP              = "mp (Mezzo-piano)",
	.MF              = "mf (Mezzo-forte)",
	.F               = "f (Forte)",
	.FF              = "ff (Fortissimo)",
	.FFF             = "fff (Fortississimo)",
	.FP              = "fp (Fortepiano)",
	.SFZ             = "sfz (Sforzando)",
	.Hairpin_Cresc   = "< (Hairpin Crescendo)",
	.Hairpin_Dim     = "> (Hairpin Diminuendo)",
	.Written_Cresc   = "cresc. (Written Crescendo)",
	.Written_Dim     = "dim. (Written Diminuendo)",
	.Written_Decresc = "decresc. (Written Decrescendo)",
}

@(rodata)
DYNAMIC_KEYS := [Dynamic_Kind]string {
	.None            = "",
	.PPP             = "ppp",
	.PP              = "pp",
	.P               = "p",
	.MP              = "mp",
	.MF              = "mf",
	.F               = "f",
	.FF              = "ff",
	.FFF             = "fff",
	.FP              = "fp",
	.SFZ             = "sfz",
	.Hairpin_Cresc   = "<",
	.Hairpin_Dim     = ">",
	.Written_Cresc   = "cresc",
	.Written_Dim     = "dim",
	.Written_Decresc = "decresc",
}

dynamic_label :: proc(kind: Dynamic_Kind) -> string {
	return DYNAMIC_LABELS[kind]
}

dynamic_to_string :: proc(kind: Dynamic_Kind) -> string {
	return DYNAMIC_KEYS[kind]
}

string_to_dynamic :: proc(text: string) -> (Dynamic_Kind, bool) {
	trimmed := strings.trim_space(text)
	if len(trimmed) == 0 {
		return .None, false
	}
	for key, kind in DYNAMIC_KEYS {
		if kind != .None && strings.equal_fold(trimmed, key) {
			return kind, true
		}
	}
	if strings.equal_fold(trimmed, "cresc.") {
		return .Written_Cresc, true
	}
	if strings.equal_fold(trimmed, "dim.") {
		return .Written_Dim, true
	}
	if strings.equal_fold(trimmed, "decresc.") {
		return .Written_Decresc, true
	}
	if strings.equal_fold(trimmed, "hairpin_cresc") || strings.equal_fold(trimmed, "cresc_hairpin") {
		return .Hairpin_Cresc, true
	}
	if strings.equal_fold(trimmed, "hairpin_dim") || strings.equal_fold(trimmed, "dim_hairpin") {
		return .Hairpin_Dim, true
	}
	return .None, false
}

dynamic_is_spanner :: proc(kind: Dynamic_Kind) -> bool {
	#partial switch kind {
	case .Hairpin_Cresc, .Hairpin_Dim, .Written_Cresc, .Written_Dim, .Written_Decresc:
		return true
	}
	return false
}

dynamic_is_hairpin :: proc(kind: Dynamic_Kind) -> bool {
	return kind == .Hairpin_Cresc || kind == .Hairpin_Dim
}

dynamic_is_cresc :: proc(kind: Dynamic_Kind) -> bool {
	return kind == .Hairpin_Cresc || kind == .Written_Cresc
}

dynamic_is_level :: proc(kind: Dynamic_Kind) -> bool {
	#partial switch kind {
	case .PPP, .PP, .P, .MP, .MF, .F, .FF, .FFF:
		return true
	}
	return false
}

dynamic_written_text :: proc(kind: Dynamic_Kind) -> string {
	#partial switch kind {
	case .Written_Cresc:
		return "cresc."
	case .Written_Dim:
		return "dim."
	case .Written_Decresc:
		return "decresc."
	}
	return ""
}

// Normalized gain multiplier relative to DEFAULT_GAIN (where mf = 1.0).
dynamic_gain_mul :: proc(kind: Dynamic_Kind) -> f32 {
	#partial switch kind {
	case .PPP:
		return 0.22
	case .PP:
		return 0.36
	case .P:
		return 0.54
	case .MP:
		return 0.76
	case .MF:
		return 1.00
	case .F:
		return 1.32
	case .FF:
		return 1.68
	case .FFF:
		return 2.05
	case .FP:
		return 1.38
	case .SFZ:
		return 1.72
	}
	return 1.00
}

dynamic_has_custom_offset :: proc(dm: Dynamic_Mark) -> bool {
	if abs(dm.start_dx) >= 0.0005 || abs(dm.dy) >= 0.0005 {
		return true
	}
	return dynamic_is_spanner(dm.kind) && abs(dm.end_dx) >= 0.0005
}

@(rodata)
ARTICULATION_LABELS := [Articulation_Kind]string {
	.None             = "None",
	.Staccato         = "Staccato (.)",
	.Staccatissimo    = "Staccatissimo (Wedge)",
	.Tenuto           = "Tenuto (-)",
	.Accent           = "Accent (>)",
	.Marcato          = "Marcato (^)",
	.Tenuto_Staccato  = "Tenuto-Staccato / Portato (-.)",
	.Accent_Staccato  = "Staccato-Accent (>.)",
	.Marcato_Staccato = "Marcato-Staccato (^.)",
	.Tenuto_Accent    = "Tenuto-Accent (>-)",
	.Marcato_Tenuto   = "Marcato-Tenuto (^-)",
}

@(rodata)
ARTICULATION_KEYS := [Articulation_Kind]string {
	.None             = "",
	.Staccato         = "staccato",
	.Staccatissimo    = "staccatissimo",
	.Tenuto           = "tenuto",
	.Accent           = "accent",
	.Marcato          = "marcato",
	.Tenuto_Staccato  = "tenuto_staccato",
	.Accent_Staccato  = "accent_staccato",
	.Marcato_Staccato = "marcato_staccato",
	.Tenuto_Accent    = "tenuto_accent",
	.Marcato_Tenuto   = "marcato_tenuto",
}

articulation_label :: proc(kind: Articulation_Kind) -> string {
	return ARTICULATION_LABELS[kind]
}

articulation_to_string :: proc(kind: Articulation_Kind) -> string {
	return ARTICULATION_KEYS[kind]
}

string_to_articulation :: proc(text: string) -> (Articulation_Kind, bool) {
	trimmed := strings.trim_space(text)
	if len(trimmed) == 0 {
		return .None, false
	}
	for key, kind in ARTICULATION_KEYS {
		if kind != .None && strings.equal_fold(trimmed, key) {
			return kind, true
		}
	}
	if strings.equal_fold(trimmed, "stac") || trimmed == "." {
		return .Staccato, true
	}
	if strings.equal_fold(trimmed, "staccatiss") || strings.equal_fold(trimmed, "wedge") {
		return .Staccatissimo, true
	}
	if strings.equal_fold(trimmed, "ten") || trimmed == "-" {
		return .Tenuto, true
	}
	if strings.equal_fold(trimmed, "acc") || trimmed == ">" {
		return .Accent, true
	}
	if strings.equal_fold(trimmed, "marc") || trimmed == "^" {
		return .Marcato, true
	}
	if strings.equal_fold(trimmed, "portato") ||
	   strings.equal_fold(trimmed, "staccato_tenuto") ||
	   strings.equal_fold(trimmed, "ten_stac") {
		return .Tenuto_Staccato, true
	}
	if strings.equal_fold(trimmed, "staccato_accent") || strings.equal_fold(trimmed, "acc_stac") {
		return .Accent_Staccato, true
	}
	if strings.equal_fold(trimmed, "staccato_marcato") || strings.equal_fold(trimmed, "marc_stac") {
		return .Marcato_Staccato, true
	}
	if strings.equal_fold(trimmed, "accent_tenuto") || strings.equal_fold(trimmed, "ten_acc") {
		return .Tenuto_Accent, true
	}
	if strings.equal_fold(trimmed, "tenuto_marcato") || strings.equal_fold(trimmed, "marc_ten") {
		return .Marcato_Tenuto, true
	}
	return .None, false
}

// Accents, marcatos, and two-part combined articulations always sit outside the 5-line staff.
articulation_always_outside_staff :: proc(kind: Articulation_Kind) -> bool {
	#partial switch kind {
	case .Accent,
	     .Marcato,
	     .Tenuto_Staccato,
	     .Accent_Staccato,
	     .Marcato_Staccato,
	     .Tenuto_Accent,
	     .Marcato_Tenuto:
		return true
	}
	return false
}

@(rodata)
PHRASE_LABELS := [Phrase_Kind]string {
	.None       = "None",
	.Slur       = "Slur (Auto Direction)",
	.Slur_Above = "Slur Above",
	.Slur_Below = "Slur Below",
	.Portamento = "Portamento Slide",
}

@(rodata)
PHRASE_KEYS := [Phrase_Kind]string {
	.None       = "",
	.Slur       = "slur",
	.Slur_Above = "above",
	.Slur_Below = "below",
	.Portamento = "portamento",
}

phrase_label :: proc(kind: Phrase_Kind) -> string {
	return PHRASE_LABELS[kind]
}

phrase_to_string :: proc(kind: Phrase_Kind) -> string {
	return PHRASE_KEYS[kind]
}

string_to_phrase :: proc(text: string) -> (Phrase_Kind, bool) {
	trimmed := strings.trim_space(text)
	if len(trimmed) == 0 {
		return .Slur, true
	}
	for key, kind in PHRASE_KEYS {
		if kind != .None && strings.equal_fold(trimmed, key) {
			return kind, true
		}
	}
	if strings.equal_fold(trimmed, "slur_above") || strings.equal_fold(trimmed, "up") {
		return .Slur_Above, true
	}
	if strings.equal_fold(trimmed, "slur_below") || strings.equal_fold(trimmed, "down") {
		return .Slur_Below, true
	}
	if strings.equal_fold(trimmed, "port") ||
	   strings.equal_fold(trimmed, "port.") ||
	   strings.equal_fold(trimmed, "gliss") ||
	   strings.equal_fold(trimmed, "slide") {
		return .Portamento, true
	}
	return .None, false
}

phrase_is_slur :: proc(kind: Phrase_Kind) -> bool {
	return kind == .Slur || kind == .Slur_Above || kind == .Slur_Below
}

phrase_has_custom_offset :: proc(pm: Phrase_Mark) -> bool {
	return abs(pm.start_dx) >= 0.0005 || abs(pm.end_dx) >= 0.0005 || abs(pm.dy) >= 0.0005
}
