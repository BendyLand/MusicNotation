package wizard

import "../layer"
import "../theory"

WIZ_CARD_W            :: f32(640.0)
WIZ_CARD_H            :: f32(480.0)
WIZ_MAX_PARTS         :: 16
WIZ_VISIBLE_PART_ROWS :: 5
WIZ_VISIBLE_INST_ROWS :: 8
WIZ_VISIBLE_FILE_ROWS :: 9

@(rodata)
WIZ_TS_PRESETS := [6]theory.Rational{{4, 4}, {3, 4}, {2, 4}, {6, 8}, {2, 2}, {12, 8}}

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
	clef:      theory.Clef,
	is_grand:  bool,
	transpose: theory.Transposition_Preset,
	sound:     theory.Sound_Kind,
}

@(rodata)
WIZ_INSTRUMENT_PRESETS := [Instrument_Preset]Instrument_Preset_Spec {
	// Woodwinds
	.Flute             = {"Flute", .Treble, false, .Concert, .Flute},
	.Piccolo           = {"Piccolo", .Treble, false, .Octave_Up, .Flute},
	.Oboe              = {"Oboe", .Treble, false, .Concert, .Oboe},
	.English_Horn      = {"English Horn", .Treble, false, .F_Horn, .Oboe},
	.Clarinet_Bb       = {"Clarinet in Bb", .Treble, false, .Bb_Treble, .Clarinet},
	.Bass_Clarinet     = {"Bass Clarinet", .Treble, false, .Bb_Tenor, .Clarinet},
	.Bassoon           = {"Bassoon", .Tenor, false, .Concert, .Oboe},
	.Alto_Sax          = {"Alto Saxophone", .Treble, false, .Eb_Alto, .Clarinet},
	.Tenor_Sax         = {"Tenor Saxophone", .Treble, false, .Bb_Tenor, .Clarinet},
	// Brass
	.Trumpet_Bb        = {"Trumpet in Bb", .Treble, false, .Bb_Treble, .Brass},
	.Horn_F            = {"Horn in F", .Treble, false, .F_Horn, .Brass},
	.Trombone          = {"Trombone", .Bass, false, .Concert, .Brass},
	.Tuba              = {"Tuba", .Bass, false, .Concert, .Brass},
	// Strings
	.Violin            = {"Violin", .Treble, false, .Concert, .Strings},
	.Viola             = {"Viola", .Alto, false, .Concert, .Strings},
	.Violoncello       = {"Violoncello", .Bass, false, .Concert, .Strings},
	.Double_Bass       = {"Double Bass", .Bass, false, .Octave_Down, .Strings},
	.Pizzicato_Strings = {"Pizzicato Strings", .Treble, false, .Concert, .Pizzicato},
	// Keyboards, Plucked & Mallets
	.Piano             = {"Piano", .Treble, true, .Concert, .Piano},
	.Harpsichord       = {"Harpsichord", .Treble, true, .Concert, .Harpsichord},
	.Acoustic_Guitar   = {"Acoustic Guitar", .Treble, false, .Octave_Down, .Guitar},
	.Concert_Harp      = {"Concert Harp", .Treble, true, .Concert, .Harp},
	.Marimba           = {"Marimba", .Treble, false, .Concert, .Mallet},
	// Choir Voices
	.Soprano           = {"Soprano", .Treble, false, .Concert, .Choir},
	.Alto              = {"Alto", .Treble, false, .Concert, .Choir},
	.Tenor             = {"Tenor", .Treble_8vb, false, .Concert, .Choir},
	.Bass              = {"Bass", .Bass, false, .Concert, .Choir},
}

Wizard_Field :: enum {
	None,
	Title,
	Subtitle,
	Composer,
	Part_Name,
}

Page_Size_Preset :: enum {
	Letter,
	A4,
	Tabloid,
}

Staff_Size_Preset :: enum {
	Small,
	Medium,
	Large,
}

Ensemble_Preset :: enum {
	Solo,
	Grand_Staff,
	Choir_SATB,
	String_Quartet,
	Woodwind_Quintet,
	Brass_Quintet,
}

Wizard_Step :: enum {
	Document,
	Instruments,
	Time_And_Key,
	Open_File,
}

Wizard_Action :: enum {
	None,
	Redraw,
	Cancel,
	Finish,
	Open_File,
}

Wizard_State :: struct {
	active:               bool,
	can_cancel:           bool,
	step:                 Wizard_Step,
	focus:                Wizard_Field,
	caret:                int,
	title:                layer.Text_Buf,
	subtitle:             layer.Text_Buf,
	composer:             layer.Text_Buf,
	page_size:            Page_Size_Preset,
	landscape:            bool,
	staff_size:           Staff_Size_Preset,
	parts:                [dynamic]Wizard_Part,
	selected_part:        int,
	part_scroll:          int,
	selected_inst_preset: int,
	inst_dropdown_open:   bool,
	inst_dropdown_scroll: int,
	time_sig:             theory.Rational,
	fifths:               i8,
	is_minor:             bool,
	measure_count:        int,
	fill_rests:           bool,
	sel_anchor:           int,
	selecting_text:       bool,
	open_files:           [dynamic]string,
	selected_file:        int,
	file_scroll:          int,
}

Wizard_Part :: struct {
	name:      layer.Text_Buf,
	clef:      theory.Clef,
	is_grand:  bool,
	transpose: theory.Transposition_Preset,
	sound:     theory.Sound_Kind,
}

Wizard_Layout :: struct {
	card:                layer.Rect,
	btn_open_mode:       layer.Rect,
	btn_cancel:          layer.Rect,
	btn_back:            layer.Rect,
	btn_next:            layer.Rect,
	// Step 1: Document
	field_title:         layer.Rect,
	field_subtitle:      layer.Rect,
	field_composer:      layer.Rect,
	btn_staff_size:      [Staff_Size_Preset]layer.Rect,
	btn_page_size:       [Page_Size_Preset]layer.Rect,
	btn_orient:          [2]layer.Rect,
	page_preview:        layer.Rect,
	// Step 2: Instruments
	btn_ensemble:        [Ensemble_Preset]layer.Rect,
	btn_add_part:        [6]layer.Rect,
	inst_dropdown_btn:   layer.Rect,
	btn_add_inst:        layer.Rect,
	inst_dropdown_popup: layer.Rect,
	inst_dropdown_rows:  [WIZ_VISIBLE_INST_ROWS]layer.Rect,
	part_list:           layer.Rect,
	part_rows:           [WIZ_VISIBLE_PART_ROWS]layer.Rect,
	btn_part_up:         layer.Rect,
	btn_part_down:       layer.Rect,
	btn_part_remove:     layer.Rect,
	field_part_name:     layer.Rect,
	btn_part_clef:       [6]layer.Rect,
	btn_part_trans_prev: layer.Rect,
	part_trans_box:      layer.Rect,
	btn_part_trans_next: layer.Rect,
	btn_part_sound_prev: layer.Rect,
	part_sound_box:      layer.Rect,
	btn_part_sound_next: layer.Rect,
	// Step 3: Time & Key
	btn_ts_preset:       [6]layer.Rect,
	btn_ts_num_dec:      layer.Rect,
	btn_ts_num_inc:      layer.Rect,
	ts_num_box:          layer.Rect,
	btn_ts_den_dec:      layer.Rect,
	btn_ts_den_inc:      layer.Rect,
	ts_den_box:          layer.Rect,
	ts_preview:          layer.Rect,
	btn_bars:            [4]layer.Rect,
	bars_box:            layer.Rect,
	btn_fill_rests:      layer.Rect,
	btn_key_mode:        [2]layer.Rect,
	btn_key_flat:        layer.Rect,
	btn_key_sharp:       layer.Rect,
	key_name_box:        layer.Rect,
	ks_preview:          layer.Rect,
	// Open File view
	file_list:           layer.Rect,
	file_rows:           [WIZ_VISIBLE_FILE_ROWS]layer.Rect,
}
