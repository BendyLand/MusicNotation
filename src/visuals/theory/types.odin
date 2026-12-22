package theory

import "../../shared"

// SMuFL codepoints (Bravura)
SMUFL_G_CLEF                  :: rune(0xE050)
SMUFL_G_CLEF_8VB              :: rune(0xE052)
SMUFL_C_CLEF                  :: rune(0xE05C)
SMUFL_F_CLEF                  :: rune(0xE062)
SMUFL_TIME_SIG_0              :: rune(0xE080)
SMUFL_NOTEHEAD_WHOLE          :: rune(0xE0A2)
SMUFL_NOTEHEAD_HALF           :: rune(0xE0A3)
SMUFL_NOTEHEAD_BLACK          :: rune(0xE0A4)
SMUFL_AUGMENTATION_DOT        :: rune(0xE1E7)
SMUFL_FLAG_8TH_UP             :: rune(0xE240)
SMUFL_FLAG_8TH_DOWN           :: rune(0xE241)
SMUFL_FLAG_16TH_UP            :: rune(0xE242)
SMUFL_FLAG_16TH_DOWN          :: rune(0xE243)
SMUFL_FLAG_32ND_UP            :: rune(0xE244)
SMUFL_FLAG_32ND_DOWN          :: rune(0xE245)
SMUFL_ACCIDENTAL_FLAT         :: rune(0xE260)
SMUFL_ACCIDENTAL_NATURAL      :: rune(0xE261)
SMUFL_ACCIDENTAL_SHARP        :: rune(0xE262)
SMUFL_ACCIDENTAL_DOUBLE_SHARP :: rune(0xE263)
SMUFL_ACCIDENTAL_DOUBLE_FLAT  :: rune(0xE264)
SMUFL_REST_WHOLE              :: rune(0xE4E3)
SMUFL_REST_HALF               :: rune(0xE4E4)
SMUFL_REST_QUARTER            :: rune(0xE4E5)
SMUFL_REST_8TH                :: rune(0xE4E6)
SMUFL_REST_16TH                      :: rune(0xE4E7)
SMUFL_REST_32ND                      :: rune(0xE4E8)
SMUFL_ARTIC_ACCENT_ABOVE             :: rune(0xE4A0)
SMUFL_ARTIC_ACCENT_BELOW             :: rune(0xE4A1)
SMUFL_ARTIC_STACCATO_ABOVE           :: rune(0xE4A2)
SMUFL_ARTIC_STACCATO_BELOW           :: rune(0xE4A3)
SMUFL_ARTIC_TENUTO_ABOVE             :: rune(0xE4A4)
SMUFL_ARTIC_TENUTO_BELOW             :: rune(0xE4A5)
SMUFL_ARTIC_STACCATISSIMO_ABOVE      :: rune(0xE4A6)
SMUFL_ARTIC_STACCATISSIMO_BELOW      :: rune(0xE4A7)
SMUFL_ARTIC_MARCATO_ABOVE            :: rune(0xE4AC)
SMUFL_ARTIC_MARCATO_BELOW            :: rune(0xE4AD)
SMUFL_ARTIC_MARCATO_STACCATO_ABOVE   :: rune(0xE4AE)
SMUFL_ARTIC_MARCATO_STACCATO_BELOW   :: rune(0xE4AF)
SMUFL_ARTIC_ACCENT_STACCATO_ABOVE    :: rune(0xE4B0)
SMUFL_ARTIC_ACCENT_STACCATO_BELOW    :: rune(0xE4B1)
SMUFL_ARTIC_TENUTO_STACCATO_ABOVE    :: rune(0xE4B2)
SMUFL_ARTIC_TENUTO_STACCATO_BELOW    :: rune(0xE4B3)
SMUFL_ARTIC_TENUTO_ACCENT_ABOVE      :: rune(0xE4B4)
SMUFL_ARTIC_TENUTO_ACCENT_BELOW      :: rune(0xE4B5)
SMUFL_ARTIC_MARCATO_TENUTO_ABOVE     :: rune(0xE4BC)
SMUFL_ARTIC_MARCATO_TENUTO_BELOW     :: rune(0xE4BD)
SMUFL_DYNAMIC_P                      :: rune(0xE520)
SMUFL_DYNAMIC_FORTE           :: rune(0xE522)
SMUFL_DYNAMIC_PPP             :: rune(0xE52A)
SMUFL_DYNAMIC_PP              :: rune(0xE52B)
SMUFL_DYNAMIC_MP              :: rune(0xE52C)
SMUFL_DYNAMIC_MF              :: rune(0xE52D)
SMUFL_DYNAMIC_FF              :: rune(0xE52F)
SMUFL_DYNAMIC_FFF             :: rune(0xE530)
SMUFL_DYNAMIC_FP              :: rune(0xE534)
SMUFL_DYNAMIC_SFZ             :: rune(0xE539)
SMUFL_METRONOME_QUARTER_UP    :: rune(0xECA5)

MIN_TEMPO_BPM :: f32(20.0)
MAX_TEMPO_BPM :: f32(320.0)

SMUFL_GLYPHS := [?]rune {
	SMUFL_G_CLEF,
	SMUFL_G_CLEF_8VB,
	SMUFL_C_CLEF,
	SMUFL_F_CLEF,
	SMUFL_TIME_SIG_0 + 0,
	SMUFL_TIME_SIG_0 + 1,
	SMUFL_TIME_SIG_0 + 2,
	SMUFL_TIME_SIG_0 + 3,
	SMUFL_TIME_SIG_0 + 4,
	SMUFL_TIME_SIG_0 + 5,
	SMUFL_TIME_SIG_0 + 6,
	SMUFL_TIME_SIG_0 + 7,
	SMUFL_TIME_SIG_0 + 8,
	SMUFL_TIME_SIG_0 + 9,
	SMUFL_NOTEHEAD_WHOLE,
	SMUFL_NOTEHEAD_HALF,
	SMUFL_NOTEHEAD_BLACK,
	SMUFL_AUGMENTATION_DOT,
	SMUFL_FLAG_8TH_UP,
	SMUFL_FLAG_8TH_DOWN,
	SMUFL_FLAG_16TH_UP,
	SMUFL_FLAG_16TH_DOWN,
	SMUFL_FLAG_32ND_UP,
	SMUFL_FLAG_32ND_DOWN,
	SMUFL_ACCIDENTAL_FLAT,
	SMUFL_ACCIDENTAL_NATURAL,
	SMUFL_ACCIDENTAL_SHARP,
	SMUFL_ACCIDENTAL_DOUBLE_SHARP,
	SMUFL_ACCIDENTAL_DOUBLE_FLAT,
	SMUFL_REST_WHOLE,
	SMUFL_REST_HALF,
	SMUFL_REST_QUARTER,
	SMUFL_REST_8TH,
	SMUFL_REST_16TH,
	SMUFL_REST_32ND,
	SMUFL_ARTIC_ACCENT_ABOVE,
	SMUFL_ARTIC_ACCENT_BELOW,
	SMUFL_ARTIC_STACCATO_ABOVE,
	SMUFL_ARTIC_STACCATO_BELOW,
	SMUFL_ARTIC_TENUTO_ABOVE,
	SMUFL_ARTIC_TENUTO_BELOW,
	SMUFL_ARTIC_STACCATISSIMO_ABOVE,
	SMUFL_ARTIC_STACCATISSIMO_BELOW,
	SMUFL_ARTIC_MARCATO_ABOVE,
	SMUFL_ARTIC_MARCATO_BELOW,
	SMUFL_ARTIC_MARCATO_STACCATO_ABOVE,
	SMUFL_ARTIC_MARCATO_STACCATO_BELOW,
	SMUFL_ARTIC_ACCENT_STACCATO_ABOVE,
	SMUFL_ARTIC_ACCENT_STACCATO_BELOW,
	SMUFL_ARTIC_TENUTO_STACCATO_ABOVE,
	SMUFL_ARTIC_TENUTO_STACCATO_BELOW,
	SMUFL_ARTIC_TENUTO_ACCENT_ABOVE,
	SMUFL_ARTIC_TENUTO_ACCENT_BELOW,
	SMUFL_ARTIC_MARCATO_TENUTO_ABOVE,
	SMUFL_ARTIC_MARCATO_TENUTO_BELOW,
	SMUFL_DYNAMIC_P,
	SMUFL_DYNAMIC_FORTE,
	SMUFL_DYNAMIC_PPP,
	SMUFL_DYNAMIC_PP,
	SMUFL_DYNAMIC_MP,
	SMUFL_DYNAMIC_MF,
	SMUFL_DYNAMIC_FF,
	SMUFL_DYNAMIC_FFF,
	SMUFL_DYNAMIC_FP,
	SMUFL_DYNAMIC_SFZ,
	SMUFL_METRONOME_QUARTER_UP,
}

Note_Kind :: enum {
	Whole,
	Half,
	Quarter,
	Eighth,
	Sixteenth,
	Thirty_Second,
}

Rational :: struct {
	num: i32,
	den: i32,
}

Step :: enum {
	C,
	D,
	E,
	F,
	G,
	A,
	B,
}

Clef :: enum {
	Treble,
	Treble_8vb,
	Bass,
	Alto,
	Tenor,
}

Accidental_Override :: enum {
	None,
	Flat,
	Natural,
	Sharp,
}

Pitch :: struct {
	step:   Step,
	octave: i8,
	alter:  i8, // -2 = bb, -1 = b, 0 = natural, 1 = #, 2 = x
}

Bar_Accidental_State :: struct {
	active: [11][Step]i8,
}

Measure_Meta :: struct {
	time_sig:  Rational, // e.g., {4, 4}
	key_sig:   i8,       // fifths: -7 (Cb) to +7 (C#)
	tempo_bpm: f32,      // <= 0.0 inherits active/default BPM (120); > 0.0 explicit quarter-note BPM
}

Articulation_Kind :: enum u8 {
	None,
	Staccato,
	Staccatissimo,
	Tenuto,
	Accent,
	Marcato,
	Tenuto_Staccato,
	Accent_Staccato,
	Marcato_Staccato,
	Tenuto_Accent,
	Marcato_Tenuto,
}

Note :: struct {
	pitch:     Pitch,
	tie_start: bool,
	tie_end:   bool,
}

// A single rhythmic slot in a voice. Empty `notes` array = Rest.
Entry :: struct {
	duration:     Rational,
	notes:        [dynamic]Note,
	x_offset:     f32,
	articulation: Articulation_Kind,
}

Voice :: struct {
	entries: [dynamic]Entry,
}

Transposition :: struct {
	diatonic:  i8, // Steps from written to concert (e.g., -1 for Bb Trumpet)
	chromatic: i8, // Semitones from written to concert (e.g., -2 for Bb Trumpet)
}

Transposition_Preset :: enum {
	Concert,
	Bb_Treble,
	Bb_Tenor,
	Eb_Alto,
	Eb_Sop,
	F_Horn,
	A_Clarinet,
	G_Alto_Flute,
	Octave_Up,
	Octave_Down,
}

Sound_Kind :: shared.Sound_Kind

Barline_Style :: enum u8 {
	Single_Thin,
	Single_Thick,
	Double_Thin,
	Final,
	Double_Thick,
	Dashed,
	Repeat_Start,
	Repeat_End,
	Repeat_Both,
	Invisible,
}

Dynamic_Kind :: enum u8 {
	None,
	PPP,
	PP,
	P,
	MP,
	MF,
	F,
	FF,
	FFF,
	FP,
	SFZ,
	Hairpin_Cresc,
	Hairpin_Dim,
	Written_Cresc,
	Written_Dim,
	Written_Decresc,
}

Dynamic_Mark :: struct {
	kind:          Dynamic_Kind,
	start_measure: int,
	start_beat:    Rational,
	end_measure:   int,
	end_beat:      Rational,
	start_dx:      f32,
	end_dx:        f32,
	dy:            f32,
}

Phrase_Kind :: enum u8 {
	None,
	Slur,
	Slur_Above,
	Slur_Below,
	Portamento,
}

Phrase_Mark :: struct {
	kind:          Phrase_Kind,
	start_measure: int,
	start_beat:    Rational,
	end_measure:   int,
	end_beat:      Rational,
	start_dx:      f32,
	end_dx:        f32,
	dy:            f32,
}

Instrument_Preset :: enum {
	Flute,
	Piccolo,
	Oboe,
	English_Horn,
	Clarinet_Bb,
	Bass_Clarinet,
	Bassoon,
	Alto_Sax,
	Tenor_Sax,
	Trumpet_Bb,
	Horn_F,
	Trombone,
	Tuba,
	Violin,
	Viola,
	Violoncello,
	Double_Bass,
	Pizzicato_Strings,
	Piano,
	Harpsichord,
	Acoustic_Guitar,
	Concert_Harp,
	Marimba,
	Soprano,
	Alto,
	Tenor,
	Bass,
}

Instrument_Preset_Spec :: struct {
	name:      string,
	clef:      Clef,
	is_grand:  bool,
	transpose: Transposition_Preset,
	sound:     Sound_Kind,
}
