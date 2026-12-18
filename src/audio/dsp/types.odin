package audio_dsp

import "../timbre"

RNG_SEED_DEFAULT :: u32(0x9E3779B9)

WG_BUF_LEN  :: 2048
WG_BUF_MASK :: WG_BUF_LEN - 1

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
	ic1eq:         f32,
	ic2eq:         f32,
	k:             f32,
	a1:            f32,
	a2:            f32,
	a3:            f32,
	cutoff_scale:  f32, // cutoff_ratio * dyn_fc * sample_rate (tracks live gliding phase_inc)
	env_octaves:   f32,
	max_cutoff_hz: f32,
	inv_sr_pi:     f32,
	ctrl_div:      u8,
	enabled:       bool,
}

// Fixed-frequency biquad/trapezoidal band-pass state for wooden soundboard & air-cavity formants.
Body_Band :: struct {
	ic1eq: f32,
	ic2eq: f32,
	a1:    f32,
	a2:    f32,
	a3:    f32,
}

Body_Resonator :: struct {
	b1:       Body_Band,
	b2:       Body_Band,
	dry_gain: f32,
	wet_k:    f32,
	enabled:  bool,
}

// Karplus-Strong / Thiran fractional-delay circular waveguide string resonator.
Waveguide :: struct {
	buf:          [WG_BUF_LEN]f32,
	write_idx:    u16,
	delay_int:    u16,
	pluck_off:    u16,
	ctrl_div:     u8,
	ap_coeff:     f32,
	ap_state:     f32,
	lp_state:     f32,
	lp_damp:      f32,
	lp_delay:     f32,
	pluck_pos:    f32,
	feedback:     f32,
	// Physical pluck displacement pulse + plectrum/finger texture burst
	pulse_phase:  f32,
	pulse_step:   f32,
	pulse_gain:   f32,
	exc_env:      f32,
	exc_decay:    f32,
	exc_lp_state: f32,
	exc_lp_alpha: f32,
	exc_gain:     f32,
	energy_est:   f32,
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

// Vocal tract parameters for warm, neutral choral synthesis.
Vocal_Tract :: struct {
	freq_hz: f32,
	inv_f0:  f32,
	f1_gain: f32,
	f2_gain: f32,
	b1:      Formant_Band,
	b2:      Formant_Band,
}

Voice :: struct {
	stage:            Voice_Stage,
	mode:             timbre.Osc_Mode,
	part_id:          u8,
	mod_attacking:    bool,
	has_unison:       bool,
	// Primary & secondary/modulator oscillators + legato/portamento pitch glide
	phase:            f32,
	phase_inc:        f32,
	target_phase_inc: f32,
	glide_mul:        f32,
	mod_phase:        f32,
	mod_phase_inc:    f32,
	mod_ratio_live:   f32,
	pulse_duty:       f32,
	// Amplitude ADSR envelope
	env:              f32,
	attack_step:      f32,
	decay_mul:        f32,
	sustain_level:    f32,
	release_mul:      f32,
	// Timbre / brightness contour envelope
	mod_env:          f32,
	mod_attack_step:  f32,
	mod_decay_mul:    f32,
	mod_sustain:      f32,
	mod_index:        f32,
	// Continuous mid-note expression curve (crescendos, swells)
	expr:             f32,
	expr_target:      f32,
	expr_step:        f32,
	// Physical articulation, SVF, body formants, vibrato, vocal tract & waveguide
	transient:        Transient_Shaper,
	svf:              Svf,
	body:             Body_Resonator,
	vib:              Vibrato,
	tract:            Vocal_Tract,
	wg:               Waveguide,
	// Precomputed stereo pan, smooth gain glide & duration gate
	pan_left:         f32,
	pan_right:        f32,
	gain:             f32,
	target_gain:      f32,
	gain_glide_mul:   f32,
	frames_rem:       u64,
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
