package audio_dsp

import "core:math"

@(private = "file")
body_band_set :: proc "contextless" (b: ^Body_Band, freq_hz, k, sample_rate: f32, reset_state: bool) {
	if reset_state {
		b.ic1eq = 0.0
		b.ic2eq = 0.0
	}
	fc := clamp(freq_hz, 40.0, sample_rate * 0.44)
	g := math.tan_f32(math.PI * fc / sample_rate)
	a1 := 1.0 / (1.0 + g * (g + k))
	a2 := g * a1
	b.a1 = a1
	b.a2 = a2
	b.a3 = g * a2
}

body_configure :: proc "contextless" (
	body: ^Body_Resonator,
	freq1: f32,
	freq2: f32,
	q: f32,
	mix: f32,
	sample_rate: f32,
	reset_state: bool,
) {
	if mix <= 0.0 || (freq1 <= 0.0 && freq2 <= 0.0) {
		body.enabled = false
		return
	}

	res_q := clamp(q > 0.0 ? q : 2.8, 0.7, 8.0)
	k := 1.0 / res_q
	f1 := freq1 > 0.0 ? freq1 : freq2
	f2 := freq2 > 0.0 ? freq2 : freq1

	body_band_set(&body.b1, f1, k, sample_rate, reset_state)
	body_band_set(&body.b2, f2, k, sample_rate, reset_state)

	clamped_mix := clamp(mix, 0.0, 0.65)
	body.dry_gain = 1.0 - 0.30 * clamped_mix
	// Fold unity-peaked band-pass normalization `k` and 0.65 two-band sum trim into `wet_k`.
	body.wet_k = clamped_mix * k * 0.85
	body.enabled = true
}

@(private = "file")
body_band_step :: proc "contextless" (b: ^Body_Band, input: f32) -> f32 {
	v3 := input - b.ic2eq
	v1 := b.a1 * b.ic1eq + b.a2 * v3
	v2 := b.ic2eq + b.a2 * b.ic1eq + b.a3 * v3
	b.ic1eq = 2.0 * v1 - b.ic1eq
	b.ic2eq = 2.0 * v2 - b.ic2eq
	return v1
}

// Blends two fixed-frequency wooden body / soundboard formant peaks with zero per-sample trigonometry.
body_step :: proc "contextless" (body: ^Body_Resonator, input: f32) -> f32 {
	if !body.enabled {
		return input
	}
	r1 := body_band_step(&body.b1, input)
	r2 := body_band_step(&body.b2, input)
	return input * body.dry_gain + (r1 + r2) * body.wet_k
}
