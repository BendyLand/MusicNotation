package audio_dsp

import "../timbre"

Waveform :: enum u8 {
	Sine,
	Triangle,
	Saw,
	Square,
}

Voice_Stage :: enum u8 {
	Idle,
	Attack,
	Decay,
	Sustain,
	Release,
}

// Independent 2-pole band-pass resonator for mechanical strike, pluck, reed, and breath transients.
Transient_Shaper :: struct {
	env:       f32,
	sustain:   f32,
	decay_mul: f32,
	gain:      f32,
	bp1:       f32,
	bp2:       f32,
	a1:        f32,
	a2:        f32,
	a3:        f32,
}

// 2-pole linear trapezoidal State-Variable Filter (Cytomic SVF) with 16-frame control-rate decimation.
Svf :: struct {
	ic1eq:          f32,
	ic2eq:          f32,
	k:              f32,
	a1:             f32,
	a2:             f32,
	a3:             f32,
	base_cutoff_hz: f32,
	env_octaves:    f32,
	max_cutoff_hz:  f32,
	inv_sr_pi:      f32,
	ctrl_div:       u8,
	enabled:        bool,
}

// Delayed pitch vibrato LFO with hold delay, fade-in ramp, and randomized per-voice phase.
Vibrato :: struct {
	delay_frames: u32,
	phase:        f32,
	phase_inc:    f32,
	env:          f32,
	rise_step:    f32,
	depth_ratio:  f32,
}

// Precomputed Poisson-kernel bandwidth envelope for Phase-Aligned Formant (PAF) synthesis.
Formant_Band :: struct {
	one_plus_r2: f32,
	two_r:       f32,
	norm:        f32,
}

// Vocal tract parameters for sawtooth-free choral formant synthesis.
Vocal_Tract :: struct {
	freq_hz:    f32,
	inv_f0:     f32,
	chest_gain: f32,
	f1_gain:    f32,
	f2_gain:    f32,
	f3_gain:    f32,
	b1:         Formant_Band,
	b2:         Formant_Band,
	b3:         Formant_Band,
}

Voice :: struct {
	stage:           Voice_Stage,
	mode:            timbre.Osc_Mode,
	mod_attacking:   bool,
	has_unison:      bool,
	// Primary & secondary/modulator oscillators (normalized [0.0, 1.0) phases)
	phase:           f32,
	phase_inc:       f32,
	mod_phase:       f32,
	mod_phase_inc:   f32,
	pulse_duty:      f32,
	// Amplitude ADSR envelope
	env:             f32,
	attack_step:     f32,
	decay_mul:       f32,
	sustain_level:   f32,
	release_mul:     f32,
	// Timbre / brightness contour envelope
	mod_env:         f32,
	mod_attack_step: f32,
	mod_decay_mul:   f32,
	mod_sustain:     f32,
	mod_index:       f32,
	// Physical articulation, subtractive SVF, delayed vibrato & vocal tract
	transient:       Transient_Shaper,
	svf:             Svf,
	vib:             Vibrato,
	tract:           Vocal_Tract,
	// Precomputed stereo pan & output gate
	pan_left:        f32,
	pan_right:       f32,
	gain:            f32,
	frames_rem:      u64,
}

REVERB_COMB_CAP    :: 1792
REVERB_ALLPASS_CAP :: 640

Comb_Filter :: struct {
	buf:          [REVERB_COMB_CAP]f32,
	size:         int,
	idx:          int,
	filter_store: f32,
}

Allpass_Filter :: struct {
	buf:  [REVERB_ALLPASS_CAP]f32,
	size: int,
	idx:  int,
}

// Fixed-memory stereo Schroeder / Freeverb room stage (4 parallel LP-combs -> 2 series all-passes per side).
Stereo_Reverb :: struct {
	combs_l:     [4]Comb_Filter,
	combs_r:     [4]Comb_Filter,
	allpass_l:   [2]Allpass_Filter,
	allpass_r:   [2]Allpass_Filter,
	feedback:    f32,
	damp:        f32,
	wet:         f32,
	initialized: bool,
}
