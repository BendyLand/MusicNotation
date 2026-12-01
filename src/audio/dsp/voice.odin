package audio_dsp

import "../timbre"
import "core:math"

voice_configure :: proc "contextless" (
	v: ^Voice,
	preset: timbre.Preset,
	freq_hz: f32,
	dur_frames: u64,
	gain: f32,
	pan: f32,
	sample_rate: f32,
	rng: ^u32,
) {
	was_idle := v.stage == .Idle
	if was_idle {
		if preset.mode == .Phase_Mod {
			v.phase = 0.0
			v.mod_phase = 0.0
		}
		else {
			v.phase = rng_unit_float(rng)
			v.mod_phase = rng_unit_float(rng)
		}
		v.env = 0.0
		v.mod_env = 0.0
	}

	bright_scale, decay_scale := timbre.pitch_key_track(freq_hz, preset.mod_ratio, sample_rate)
	dyn_scale := timbre.dynamic_brightness_scale(gain)

	v.stage = .Attack
	v.mode = preset.mode
	v.has_unison = preset.detune_cents > 0.0
	v.pulse_duty = preset.pulse_duty > 0.0 ? preset.pulse_duty : 0.5

	switch preset.mode {
	case .Phase_Mod:
		v.phase_inc = freq_hz / sample_rate
		v.mod_phase_inc = (freq_hz * preset.mod_ratio) / sample_rate
		peak_rad := preset.mod_index_peak * dyn_scale * bright_scale
		v.mod_index = peak_rad * (1.0 / math.TAU)

	case .Poly_Saw, .Poly_Pulse:
		if v.has_unison {
			hi := timbre.cents_to_freq_mul(preset.detune_cents)
			v.phase_inc = (freq_hz / hi) / sample_rate
			v.mod_phase_inc = (freq_hz * hi) / sample_rate
		}
		else {
			v.phase_inc = freq_hz / sample_rate
			v.mod_phase_inc = 0.0
		}
		v.mod_index = preset.mod_index_peak

	case .Vocal_Formant:
		detune := preset.detune_cents > 0.0 ? preset.detune_cents : 3.2
		hi := timbre.cents_to_freq_mul(detune)
		v.phase_inc = (freq_hz / hi) / sample_rate
		v.mod_phase_inc = (freq_hz * hi) / sample_rate
		v.has_unison = true
		v.mod_index = clamp(dyn_scale, 0.65, 1.15)
		vocal_tract_configure(&v.tract, freq_hz)
	}

	v.attack_step = timbre.linear_step(preset.attack_sec, sample_rate)
	v.decay_mul = timbre.exp_decay_mul(preset.decay_sec * decay_scale, sample_rate)
	v.sustain_level = clamp(preset.sustain_level, 0.0, 1.0)
	v.release_mul = timbre.exp_decay_mul(preset.release_sec, sample_rate)

	has_contour := preset.mod_index_peak > 0.0 || preset.cutoff_env_octaves != 0.0
	v.mod_sustain =
		preset.mod_index_peak > 0.0 ? clamp(preset.mod_index_sustain / preset.mod_index_peak, 0.0, 1.0) : 0.0
	v.mod_attack_step = timbre.linear_step(max(preset.mod_attack_sec, 0.0008), sample_rate)
	v.mod_decay_mul = timbre.exp_decay_mul(preset.mod_decay_sec * decay_scale, sample_rate)
	v.mod_attacking = has_contour

	transient_configure(
		&v.transient,
		preset.noise_gain,
		preset.noise_sustain,
		preset.noise_decay_sec,
		preset.noise_center_hz,
		dyn_scale,
		sample_rate,
		was_idle,
	)

	svf_configure(
		&v.svf,
		freq_hz,
		preset.cutoff_ratio,
		preset.cutoff_env_octaves,
		preset.resonance,
		dyn_scale,
		sample_rate,
		was_idle,
	)

	vibrato_configure(
		&v.vib,
		preset.vib_delay_sec,
		preset.vib_rise_sec,
		preset.vib_rate_hz,
		preset.vib_depth_cents,
		sample_rate,
		rng_unit_float(rng),
	)

	v.pan_left, v.pan_right = timbre.constant_power_pan(pan)
	out_trim := preset.output_gain > 0.0 ? preset.output_gain : 1.0
	v.gain = gain * out_trim
	v.frames_rem = dur_frames
}

voice_release :: proc "contextless" (v: ^Voice, hard: bool = false) {
	if hard {
		v.stage = .Idle
		v.env = 0.0
		v.mod_env = 0.0
		v.mod_attacking = false
		return
	}
	switch v.stage {
	case .Attack, .Decay, .Sustain:
		v.stage = .Release
		v.mod_attacking = false
	case .Idle, .Release:
	}
}

@(private = "file")
synth_phase_mod :: proc "contextless" (v: ^Voice, pitch_mul, mod_contour: f32) -> f32 {
	mod_p := advance_phase(&v.mod_phase, v.mod_phase_inc * pitch_mul)
	car_p := advance_phase(&v.phase, v.phase_inc * pitch_mul)
	return pm_sample(car_p, mod_p, v.mod_index * mod_contour)
}

@(private = "file")
synth_poly_saw :: proc "contextless" (v: ^Voice, pitch_mul: f32) -> f32 {
	dt1 := v.phase_inc * pitch_mul
	p1 := advance_phase(&v.phase, dt1)
	if !v.has_unison {
		return osc_sample(.Saw, p1, dt1)
	}
	dt2 := v.mod_phase_inc * pitch_mul
	p2 := advance_phase(&v.mod_phase, dt2)
	return 0.7 * (osc_sample(.Saw, p1, dt1) + osc_sample(.Saw, p2, dt2))
}

@(private = "file")
synth_poly_pulse :: proc "contextless" (v: ^Voice, pitch_mul: f32) -> f32 {
	dt1 := v.phase_inc * pitch_mul
	p1 := advance_phase(&v.phase, dt1)
	if !v.has_unison {
		return pulse_sample(p1, v.pulse_duty, dt1)
	}
	dt2 := v.mod_phase_inc * pitch_mul
	p2 := advance_phase(&v.mod_phase, dt2)
	return 0.7 * (pulse_sample(p1, v.pulse_duty, dt1) + pulse_sample(p2, v.pulse_duty, dt2))
}

@(private = "file")
synth_vocal_formant :: proc "contextless" (v: ^Voice, pitch_mul, mod_contour: f32) -> f32 {
	p1 := advance_phase(&v.phase, v.phase_inc * pitch_mul)
	p2 := advance_phase(&v.mod_phase, v.mod_phase_inc * pitch_mul)
	openness := clamp(v.mod_index * mod_contour, 0.0, 1.2)
	return 0.5 * (vocal_tract_sample(&v.tract, p1, openness) + vocal_tract_sample(&v.tract, p2, openness))
}

voice_step :: proc "contextless" (v: ^Voice, rng: ^u32) -> (left, right: f32) {
	if v.stage == .Idle {
		return 0.0, 0.0
	}
	step_duration_gate(v)
	if !step_amp_envelope(v) {
		return 0.0, 0.0
	}

	releasing := v.stage == .Release
	pitch_mul := vibrato_step(&v.vib, releasing)
	mod_contour := step_mod_contour(v)
	noise := transient_step(&v.transient, rng, releasing, v.release_mul)

	raw_osc: f32 = 0.0
	switch v.mode {
	case .Phase_Mod:
		raw_osc = synth_phase_mod(v, pitch_mul, mod_contour)
	case .Poly_Saw:
		raw_osc = synth_poly_saw(v, pitch_mul)
	case .Poly_Pulse:
		raw_osc = synth_poly_pulse(v, pitch_mul)
	case .Vocal_Formant:
		raw_osc = synth_vocal_formant(v, pitch_mul, mod_contour)
	}

	filtered := svf_step_lp(&v.svf, raw_osc, mod_contour)
	mono := (filtered + noise) * (v.env * v.gain)
	return mono * v.pan_left, mono * v.pan_right
}
