package main

import "audio"
import "visuals/score"
import "visuals/theory"

@(private)
Pending_Tie :: struct {
	active:    bool,
	pitch:     theory.Pitch,
	start_pos: theory.Rational,
	end_pos:   theory.Rational,
	artic:     theory.Articulation_Kind,
}

@(private)
Note_Emit_Ctx :: struct {
	s:                   ^score.Score,
	part_idx:            int,
	staff_idx:           int,
	start_bar_abs_whole: f64,
	sample_rate:         i32,
	bpm:                 f32,
	instrument:          audio.Instrument,
	pan:                 f32,
	part_id:             u8,
}

Playback_Cursor :: struct {
	start_measure: int,
	bpm:           f32,
}
