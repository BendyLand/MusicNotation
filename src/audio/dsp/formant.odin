package audio_dsp

import "core:math"

@(private = "file")
formant_band_init :: proc "contextless" (f0_hz, bw_hz: f32) -> Formant_Band {
	denom_bw := max(f0_hz * 2.0, 220.0)
	r := clamp(math.exp_f32(-math.PI * bw_hz / denom_bw), 0.48, 0.74)
	norm := (1.0 - r * r) * math.sqrt_f32((1.0 - r) / (1.0 + r))
	return Formant_Band{one_plus_r2 = 1.0 + r * r, two_r = 2.0 * r, norm = norm}
}

vocal_tract_configure :: proc "contextless" (vt: ^Vocal_Tract, freq_hz: f32) {
	f0 := max(freq_hz, 20.0)
	chest_boost := clamp(240.0 / max(f0, 110.0), 0.85, 1.30)
	head_atten := min(f32(1.0), 320.0 / max(f0, 100.0))

	vt.freq_hz = f0
	vt.inv_f0 = 1.0 / f0
	vt.chest_gain = 0.55 * chest_boost
	vt.f1_gain = 0.46 * head_atten
	vt.f2_gain = 0.22 * head_atten
	vt.f3_gain = 0.09 * head_atten
	vt.b1 = formant_band_init(f0, 90.0)
	vt.b2 = formant_band_init(f0, 115.0)
	vt.b3 = formant_band_init(f0, 220.0)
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

// Synthesizes a stationary hollow choral "Ooo / Ohh" vowel with deep 1–2 kHz scoop (distinct from brass).
vocal_tract_sample :: proc "contextless" (vt: ^Vocal_Tract, phase, openness: f32) -> f32 {
	_ = openness
	theta := phase * math.TAU
	sin_t := math.sin_f32(theta)
	cos_t := math.cos_f32(theta)

	// Pure fundamental glottal chest without 2nd-harmonic brassy reinforcement or upward wah-sweep
	glottal := 0.68 * sin_t

	f1_hz := min(max(395.0, vt.freq_hz * 1.04), 12000.0)
	f2_hz := f32(810.0)
	f3_hz := f32(2680.0)

	v1 := paf_band_cos(vt.b1, theta, cos_t, f1_hz * vt.inv_f0)
	v2 := paf_band_sin(vt.b2, theta, cos_t, f2_hz * vt.inv_f0)
	v3 := paf_band_cos(vt.b3, theta, cos_t, f3_hz * vt.inv_f0)

	return vt.chest_gain * glottal + vt.f1_gain * v1 + vt.f2_gain * v2 + vt.f3_gain * v3
}
