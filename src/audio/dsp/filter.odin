package audio_dsp

import "core:math"

svf_configure :: proc "contextless" (
	f: ^Svf,
	cutoff_ratio: f32,
	cutoff_env_octaves: f32,
	resonance: f32,
	dyn_scale: f32,
	sample_rate: f32,
	reset_state: bool,
) {
	if reset_state {
		f.ic1eq = 0.0
		f.ic2eq = 0.0
	}
	if cutoff_ratio <= 0.0 {
		f.enabled = false
		return
	}

	max_fc := sample_rate * 0.45
	dyn_fc := clamp(0.75 + 0.25 * dyn_scale, 0.55, 1.35)
	// Multiplying `live_phase_inc` (freq_hz / sample_rate) by `cutoff_scale` yields key-tracked Hz directly.
	f.cutoff_scale = cutoff_ratio * dyn_fc * sample_rate
	f.env_octaves = cutoff_env_octaves
	f.max_cutoff_hz = max_fc
	f.inv_sr_pi = math.PI / sample_rate
	f.k = 1.0 / max(resonance > 0.0 ? resonance : 0.7071, 0.5)
	f.ctrl_div = 0 // Force immediate coefficient computation on sample 0
	f.enabled = true
}

// Steps the linear trapezoidal SVF low-pass output, gliding cutoff with `live_phase_inc` & `expr` every 16 frames.
svf_step_lp :: proc "contextless" (
	f: ^Svf,
	input: f32,
	live_phase_inc: f32,
	mod_contour: f32,
	expr: f32,
) -> f32 {
	if !f.enabled {
		return input
	}

	if (f.ctrl_div & 15) == 0 {
		fc := max(live_phase_inc * f.cutoff_scale, 40.0)
		oct_shift := f.env_octaves * mod_contour + (expr - 1.0) * 1.1
		if oct_shift != 0.0 {
			fc *= math.pow_f32(2.0, clamp(oct_shift, -3.0, 4.0))
		}
		fc = clamp(fc, 30.0, f.max_cutoff_hz)
		g := math.tan_f32(fc * f.inv_sr_pi)
		a1 := 1.0 / (1.0 + g * (g + f.k))
		a2 := g * a1
		f.a1 = a1
		f.a2 = a2
		f.a3 = g * a2
	}
	f.ctrl_div += 1

	v3 := input - f.ic2eq
	v1 := f.a1 * f.ic1eq + f.a2 * v3
	v2 := f.ic2eq + f.a2 * f.ic1eq + f.a3 * v3
	f.ic1eq = 2.0 * v1 - f.ic1eq
	f.ic2eq = 2.0 * v2 - f.ic2eq
	return v2
}
