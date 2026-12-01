package audio_dsp

import "../timbre"
import "core:math"

@(private = "file")
WG_DENORMAL_GUARD :: f32(1e-15)

@(private = "file")
waveguide_set_delay :: proc "contextless" (wg: ^Waveguide, period_samples: f32) {
	max_d := f32(WG_BUF_LEN - 4)
	total_d := clamp(period_samples - wg.lp_delay, 2.0, max_d)
	d_int := clamp(int(total_d - 0.5), 1, WG_BUF_LEN - 4)
	frac := total_d - f32(d_int)

	wg.delay_int = u16(d_int)
	// 1st-order Thiran all-pass coefficient for fractional delay `frac` in [0.5, 1.5).
	wg.ap_coeff = (1.0 - frac) / (1.0 + frac)
	wg.pluck_off = u16(clamp(int(wg.pluck_pos * total_d + 0.5), 1, max(1, d_int - 1)))
}

waveguide_configure :: proc "contextless" (
	wg: ^Waveguide,
	freq_hz: f32,
	decay_sec: f32,
	pluck_pos: f32,
	lp_damping: f32,
	excite_gain: f32,
	excite_decay_sec: f32,
	pick_cutoff_hz: f32,
	dyn_scale: f32,
	sample_rate: f32,
	reset_state: bool,
) {
	if reset_state {
		wg.buf = {}
		wg.write_idx = 0
		wg.ap_state = 0.0
		wg.lp_state = 0.0
		wg.exc_lp_state = 0.0
	}

	f0 := max(freq_hz, 24.0)
	pitch_damp_scale := clamp(220.0 / max(f0, 110.0), 0.35, 1.0)
	damp := clamp((lp_damping > 0.0 ? lp_damping : 0.22) * pitch_damp_scale, 0.02, 0.75)
	wg.lp_damp = damp
	wg.lp_delay = damp / max(1.0 - damp, 0.05)
	p_pos := clamp(pluck_pos > 0.0 ? pluck_pos : 0.28, 0.05, 0.50)
	wg.pluck_pos = p_pos
	wg.feedback = math.pow_f32(0.001, 1.0 / max(decay_sec * f0, 1.0))
	wg.ctrl_div = 0

	period_samples := sample_rate / f0
	waveguide_set_delay(wg, period_samples)

	// Normalize comb notch gain `1 / (2 * sin(PI * pluck_pos))` so near-bridge (0.09) and center (0.44) plucks match loudness
	comb_comp := 1.0 / max(2.0 * math.sin_f32(math.PI * p_pos), 0.45)
	vel_scale := clamp(0.65 + 0.35 * dyn_scale, 0.4, 1.5)

	// Half-period physical string displacement pulse + plectrum/finger noise texture
	wg.pulse_phase = 0.0
	wg.pulse_step = 1.0 / max(period_samples * 0.5, 2.0)
	wg.pulse_gain = 0.58 * comb_comp * vel_scale

	burst_sec := max(excite_decay_sec > 0.0 ? excite_decay_sec : 0.006, period_samples / sample_rate)
	pick_fc := clamp((pick_cutoff_hz > 0.0 ? pick_cutoff_hz : 2200.0) * dyn_scale, 300.0, sample_rate * 0.42)
	wg.exc_lp_alpha = 1.0 - math.exp_f32(-math.TAU * pick_fc / sample_rate)
	wg.exc_env = 1.0
	wg.exc_decay = timbre.exp_decay_mul(burst_sec, sample_rate)
	wg.exc_gain = (excite_gain > 0.0 ? excite_gain : 0.55) * 1.35 * comb_comp * vel_scale
	wg.energy_est = 1.0
}

waveguide_retarget :: proc "contextless" (wg: ^Waveguide, freq_hz, decay_sec, sample_rate: f32) {
	f0 := max(freq_hz, 24.0)
	wg.feedback = math.pow_f32(0.001, 1.0 / max(decay_sec * f0, 1.0))
	wg.ctrl_div = 0
	period_samples := sample_rate / f0
	waveguide_set_delay(wg, period_samples)
	// Gentle hammer-on / pull-off finger impulse on slurred string transitions
	wg.pulse_phase = 0.0
	wg.pulse_step = 1.0 / max(period_samples * 0.5, 2.0)
	wg.pulse_gain *= 0.18
	wg.exc_env = max(wg.exc_env, 0.12)
	wg.energy_est = max(wg.energy_est, 0.25)
}

// Steps the Karplus-Strong / Thiran fractional-delay waveguide with pluck-position comb excitation.
waveguide_step :: proc "contextless" (wg: ^Waveguide, rng: ^u32, live_phase_inc: f32) -> (sample: f32, active: bool) {
	if (wg.ctrl_div & 15) == 0 && live_phase_inc > 0.00049 {
		waveguide_set_delay(wg, 1.0 / live_phase_inc)
	}
	wg.ctrl_div += 1

	excitation: f32 = 0.0
	if wg.pulse_phase < 1.0 {
		excitation += math.sin_f32(wg.pulse_phase * math.PI) * wg.pulse_gain
		wg.pulse_phase += wg.pulse_step
	}
	if wg.exc_env > timbre.SILENCE_FLOOR {
		white := rng_white_noise(rng)
		wg.exc_lp_state += wg.exc_lp_alpha * (white - wg.exc_lp_state)
		excitation += wg.exc_lp_state * (wg.exc_env * wg.exc_gain)
		wg.exc_env *= wg.exc_decay
	}

	w := int(wg.write_idx)
	if excitation != 0.0 {
		// Inject +excitation ahead by `pluck_off` and -excitation at `w` -> comb pluck notch + exact zero DC.
		wg.buf[(w - int(wg.pluck_off)) & WG_BUF_MASK] += excitation
	}

	d := int(wg.delay_int)
	x0 := wg.buf[(w - d) & WG_BUF_MASK]
	x1 := wg.buf[(w - d - 1) & WG_BUF_MASK]

	ap_out := wg.ap_coeff * (x0 - wg.ap_state) + x1
	if abs(ap_out) < WG_DENORMAL_GUARD {
		ap_out = 0.0
	}
	wg.ap_state = ap_out

	lp := (1.0 - wg.lp_damp) * ap_out + wg.lp_damp * wg.lp_state
	if abs(lp) < WG_DENORMAL_GUARD {
		lp = 0.0
	}
	wg.lp_state = lp

	next_val := lp * wg.feedback - excitation
	if abs(next_val) < WG_DENORMAL_GUARD {
		next_val = 0.0
	}
	wg.buf[w] = next_val
	wg.write_idx = u16((w + 1) & WG_BUF_MASK)

	wg.energy_est = max(abs(lp), wg.energy_est * 0.9992)
	still_ringing :=
		wg.pulse_phase < 1.0 || wg.exc_env > timbre.SILENCE_FLOOR || wg.energy_est > timbre.SILENCE_FLOOR * 0.25
	return lp, still_ringing
}
