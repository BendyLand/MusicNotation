package audio_dsp

import "core:math"

@(private = "file")
formant_band_init :: proc "contextless" (f0_hz, bw_hz: f32) -> Formant_Band {
	denom_bw := max(f0_hz * 2.4, 260.0)
	r := clamp(math.exp_f32(-math.PI * bw_hz / denom_bw), 0.28, 0.50)
	norm := (1.0 - r * r) * math.sqrt_f32((1.0 - r) / (1.0 + r))
	return Formant_Band{one_plus_r2 = 1.0 + r * r, two_r = 2.0 * r, norm = norm}
}

vocal_tract_configure :: proc "contextless" (vt: ^Vocal_Tract, freq_hz: f32) {
	f0 := max(freq_hz, 20.0)
	head_atten := min(f32(1.0), 260.0 / max(f0, 100.0))

	vt.freq_hz = f0
	vt.inv_f0 = 1.0 / f0
	vt.f1_gain = 0.26 * head_atten
	vt.f2_gain = 0.08 * head_atten
	vt.b1 = formant_band_init(f0, 160.0)
	vt.b2 = formant_band_init(f0, 220.0)
}

@(private = "file")
paf_band_cos :: proc "contextless" (b: Formant_Band, theta, cos_t, h: f32) -> f32 {
	n_i := int(h)
	n := f32(n_i)
	frac := h - n
	carrier := (1.0 - frac) * math.cos_f32(n * theta) + frac * math.cos_f32((n + 1.0) * theta)
	win := b.norm / max(b.one_plus_r2 - b.two_r * cos_t, 1e-5)
	return carrier * win
}

@(private = "file")
paf_band_sin :: proc "contextless" (b: Formant_Band, theta, cos_t, h: f32) -> f32 {
	n_i := int(h)
	n := f32(n_i)
	frac := h - n
	carrier := (1.0 - frac) * math.sin_f32(n * theta) + frac * math.sin_f32((n + 1.0) * theta)
	win := b.norm / max(b.one_plus_r2 - b.two_r * cos_t, 1e-5)
	return carrier * win
}

// Synthesizes a warm, neutral closed-vowel ("Ooo / Mmm") tone free of synthetic buzz or chorus wobble.
vocal_tract_sample :: proc "contextless" (vt: ^Vocal_Tract, phase, openness: f32) -> f32 {
	_ = openness
	theta := phase * math.TAU
	sin_t := math.sin_f32(theta)
	cos_t := math.cos_f32(theta)

	// Pure, rounded fundamental with a touch of soft 2nd-harmonic warmth
	fundamental := 0.78 * sin_t + 0.28 * sin_t * cos_t

	f1_hz := min(max(350.0, vt.freq_hz * 1.02), 12000.0)
	f2_hz := f32(720.0)

	v1 := paf_band_cos(vt.b1, theta, cos_t, f1_hz * vt.inv_f0)
	v2 := paf_band_sin(vt.b2, theta, cos_t, f2_hz * vt.inv_f0)

	return fundamental + vt.f1_gain * v1 + vt.f2_gain * v2
}
