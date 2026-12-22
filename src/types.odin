package main

import "audio"
import "visuals/score"
import "visuals/theory"

Scheduled_Bar :: struct {
	measure_idx: int,
	cap:         theory.Rational,
	cap_whole:   f64,
	bpm:         f32,
	start_frame: u64,
	dur_frames:  u64,
}

@(private)
Pending_Tie :: struct {
	active:          bool,
	pitch:           theory.Pitch,
	start_frame:     u64,
	end_frame:       u64,
	abs_start_whole: f64,
	abs_end_whole:   f64,
	bpm:             f32,
	artic:           theory.Articulation_Kind,
	glide_in:        theory.Phrase_Kind,
	slur_out:        bool,
}

@(private)
Note_Emit_Ctx :: struct {
	s:           ^score.Score,
	part_idx:    int,
	staff_idx:   int,
	sample_rate: i32,
	instrument:  audio.Instrument,
	pan:         f32,
	part_id:     u8,
}

Playback_Cursor :: struct {
	start_measure: int,
	override_bpm:  f32,
}
