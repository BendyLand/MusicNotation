package audio_dsp

import "../timbre"
import "core:math"

@(private = "file")
compute_mode_increments :: proc "contextless" (
	preset: timbre.Preset,
	freq_hz: f32,
	sample_rate: f32,
) -> (
	base_inc: f32,
	mod_inc: f32,
	ratio_live: f32,
	has_unison: bool,
) {
	switch preset.mode {
	case .Phase_Mod:
		base_inc = freq_hz / sample_rate
		ratio_live = preset.mod_ratio
		mod_inc = base_inc * ratio_live
		return base_inc, mod_inc, ratio_live, false

	case .Poly_Saw, .Poly_Pulse:
		if preset.detune_cents > 0.0 {
			hi := timbre.cents_to_freq_mul(preset.detune_cents)
			base_inc = (freq_hz / hi) / sample_rate
			ratio_live = hi * hi
			mod_inc = base_inc * ratio_live
			return base_inc, mod_inc, ratio_live, true
		}
		base_inc = freq_hz / sample_rate
		return base_inc, 0.0, 0.0, false

	case .Vocal_Formant:
		detune := preset.detune_cents > 0.0 ? preset.detune_cents : 1.5
		hi := timbre.cents_to_freq_mul(detune)
		base_inc = (freq_hz / hi) / sample_rate
		ratio_live = hi * hi
		mod_inc = base_inc * ratio_live
		return base_inc, mod_inc, ratio_live, true

	case .Waveguide:
		base_inc = freq_hz / sample_rate
		return base_inc, 0.0, 0.0, false
	}
	return freq_hz / sample_rate, 0.0, 0.0, false
}

voice_configure :: proc "contextless" (
	v: ^Voice,
	preset: timbre.Preset,
	freq_hz: f32,
	dur_frames: u64,
	gain: f32,
	pan: f32,
	part_id: u8,
	sample_rate: f32,
	rng: ^u32,
) {
	was_idle := v.stage == .Idle
	if was_idle {
		if preset.mode == .Phase_Mod || preset.mode == .Waveguide {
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
	v.part_id = part_id
	v.pulse_duty = preset.pulse_duty > 0.0 ? preset.pulse_duty : 0.5

	base_inc, mod_inc, ratio_live, has_unison := compute_mode_increments(preset, freq_hz, sample_rate)
	v.phase_inc = base_inc
	v.target_phase_inc = base_inc
	v.glide_mul = 0.0
	v.mod_phase_inc = mod_inc
	v.mod_ratio_live = ratio_live
	v.has_unison = has_unison

	switch preset.mode {
	case .Phase_Mod:
		peak_rad := preset.mod_index_peak * dyn_scale * bright_scale
		v.mod_index = peak_rad * (1.0 / math.TAU)
	case .Poly_Saw, .Poly_Pulse:
		v.mod_index = preset.mod_index_peak
	case .Vocal_Formant:
		v.mod_index = clamp(dyn_scale, 0.65, 1.15)
		vocal_tract_configure(&v.tract, freq_hz)
	case .Waveguide:
		v.mod_index = preset.mod_index_peak
		waveguide_configure(
			&v.wg,
			freq_hz,
			preset.decay_sec * decay_scale,
			preset.pluck_pos,
			preset.wg_damping,
			preset.noise_gain,
			preset.noise_decay_sec,
			preset.noise_center_hz,
			dyn_scale,
			sample_rate,
			was_idle,
		)
	}

	v.attack_step = timbre.linear_step(preset.attack_sec, sample_rate)
	// On .Waveguide, keep ADSR at unity sustain while held so the physical feedback loop shapes string decay.
	v.decay_mul = timbre.exp_decay_mul(preset.decay_sec * decay_scale, sample_rate)
	v.sustain_level = preset.mode == .Waveguide ? 1.0 : clamp(preset.sustain_level, 0.0, 1.0)
	v.release_mul = timbre.exp_decay_mul(preset.release_sec, sample_rate)

	has_contour := preset.mod_index_peak > 0.0 || preset.cutoff_env_octaves != 0.0
	v.mod_sustain =
		preset.mod_index_peak > 0.0 ? clamp(preset.mod_index_sustain / preset.mod_index_peak, 0.0, 1.0) : 0.0
	v.mod_attack_step = timbre.linear_step(max(preset.mod_attack_sec, 0.0008), sample_rate)
	v.mod_decay_mul = timbre.exp_decay_mul(preset.mod_decay_sec * decay_scale, sample_rate)
	v.mod_attacking = has_contour

	v.expr = 1.0
	v.expr_target = 1.0
	v.expr_step = 0.0

	transient_configure(
		&v.transient,
		preset.mode == .Waveguide ? (preset.noise_gain * 0.25) : preset.noise_gain,
		preset.noise_sustain,
		preset.noise_decay_sec,
		preset.noise_center_hz,
		dyn_scale,
		sample_rate,
		was_idle,
	)

	svf_configure(
		&v.svf,
		preset.cutoff_ratio,
		preset.cutoff_env_octaves,
		preset.resonance,
		dyn_scale,
		sample_rate,
		was_idle,
	)

	body_configure(
		&v.body,
		preset.body_freq_1,
		preset.body_freq_2,
		preset.body_q,
		preset.body_mix,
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
	v.target_gain = v.gain
	v.gain_glide_mul = 0.0
	v.frames_rem = dur_frames
}

// Smoothly retargets an active voice on .Legato (6 ms) or .Portamento (48 ms) without re-triggering full attack.
voice_retarget_legato :: proc "contextless" (
	v: ^Voice,
	preset: timbre.Preset,
	freq_hz: f32,
	dur_frames: u64,
	gain: f32,
	pan: f32,
	portamento: bool,
	sample_rate: f32,
) {
	bright_scale, decay_scale := timbre.pitch_key_track(freq_hz, preset.mod_ratio, sample_rate)
	dyn_scale := timbre.dynamic_brightness_scale(gain)

	target_inc, _, ratio_live, has_unison := compute_mode_increments(preset, freq_hz, sample_rate)
	v.target_phase_inc = target_inc
	v.mod_ratio_live = ratio_live
	v.has_unison = has_unison
	v.glide_mul = timbre.exp_decay_mul(portamento ? 0.048 : 0.006, sample_rate)

	switch preset.mode {
	case .Phase_Mod:
		peak_rad := preset.mod_index_peak * dyn_scale * bright_scale
		v.mod_index = peak_rad * (1.0 / math.TAU)
	case .Poly_Saw, .Poly_Pulse:
		v.mod_index = preset.mod_index_peak
	case .Vocal_Formant:
		vocal_tract_configure(&v.tract, freq_hz)
	case .Waveguide:
		waveguide_retarget(&v.wg, freq_hz, preset.decay_sec * decay_scale, sample_rate)
	}

	if v.stage == .Attack && v.env >= 0.85 {
		v.stage = .Decay
	}
	v.sustain_level = preset.mode == .Waveguide ? 1.0 : clamp(preset.sustain_level, 0.0, 1.0)
	v.release_mul = timbre.exp_decay_mul(preset.release_sec, sample_rate)
	v.frames_rem = dur_frames

	svf_configure(
		&v.svf,
		preset.cutoff_ratio,
		preset.cutoff_env_octaves,
		preset.resonance,
		dyn_scale,
		sample_rate,
		false,
	)

	// 10% micro-transient for subtle valve/finger/air definition without machine-gunning full onset strikes.
	transient_retrigger_slur(&v.transient)

	v.pan_left, v.pan_right = timbre.constant_power_pan(pan)
	out_trim := preset.output_gain > 0.0 ? preset.output_gain : 1.0
	v.target_gain = gain * out_trim
	v.gain_glide_mul = timbre.exp_decay_mul(0.006, sample_rate)
}

voice_set_expr_ramp :: proc "contextless" (v: ^Voice, target_expr: f32, dur_frames: u64) {
	target := clamp(target_expr, 0.0, 2.5)
	v.expr_target = target
	if dur_frames == 0 {
		v.expr = target
		v.expr_step = 0.0
	}
	else {
		v.expr_step = (target - v.expr) / f32(dur_frames)
	}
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
synth_phase_mod :: proc "contextless" (v: ^Voice, pitch_mul, mod_contour, expr_bright: f32) -> f32 {
	mod_p := advance_phase(&v.mod_phase, v.mod_phase_inc * pitch_mul)
	car_p := advance_phase(&v.phase, v.phase_inc * pitch_mul)
	return pm_sample(car_p, mod_p, v.mod_index * mod_contour * expr_bright)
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

	step_pitch_and_gain_glide(v)
	expr_amp, expr_bright := step_expression(v)

	releasing := v.stage == .Release
	pitch_mul := vibrato_step(&v.vib, releasing)
	mod_contour := step_mod_contour(v)
	noise := transient_step(&v.transient, rng, releasing, v.release_mul)
	live_inc := v.phase_inc * pitch_mul

	tonal_and_transient: f32 = 0.0
	if v.mode == .Waveguide {
		wg_sig, active := waveguide_step(&v.wg, rng, live_inc)
		if !active {
			v.stage = .Idle
			v.env = 0.0
			return 0.0, 0.0
		}
		tonal_and_transient = svf_step_lp(&v.svf, wg_sig, live_inc, mod_contour, expr_amp) + noise
	}
	else {
		raw_osc: f32 = 0.0
		switch v.mode {
		case .Phase_Mod:
			raw_osc = synth_phase_mod(v, pitch_mul, mod_contour, expr_bright)
		case .Poly_Saw:
			raw_osc = synth_poly_saw(v, pitch_mul)
		case .Poly_Pulse:
			raw_osc = synth_poly_pulse(v, pitch_mul)
		case .Vocal_Formant:
			raw_osc = synth_vocal_formant(v, pitch_mul, mod_contour)
		case .Waveguide:
		}
		tonal_and_transient = svf_step_lp(&v.svf, raw_osc, live_inc, mod_contour, expr_amp) + noise
	}

	bodied := body_step(&v.body, tonal_and_transient)
	mono := bodied * (v.env * v.gain * expr_amp)
	return mono * v.pan_left, mono * v.pan_right
}
