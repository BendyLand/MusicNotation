package audio_timbre

import "../../shared"
import "core:math"

// LN_001 is ln(0.001), covering 99.9% (-60 dB) of the target distance over the specified duration.
@(private = "file")
LN_001 :: f32(-6.9077553)

linear_step :: proc "contextless" (dur_sec, sample_rate: f32) -> f32 {
	frames := dur_sec * sample_rate
	if frames <= 1.0 {
		return 1.0
	}
	return 1.0 / frames
}

exp_decay_mul :: proc "contextless" (dur_sec, sample_rate: f32) -> f32 {
	frames := dur_sec * sample_rate
	if frames <= 1.0 {
		return 0.0
	}
	return math.exp_f32(LN_001 / frames)
}

// Scales harmonic brightness and transient intensity upward on accents and downward on quiet notes.
dynamic_brightness_scale :: proc "contextless" (gain: f32) -> f32 {
	ratio := max(gain, 0.0001) / DEFAULT_GAIN
	return clamp(math.pow_f32(ratio, 0.75), 0.25, 2.5)
}

cents_to_ratio_delta :: proc "contextless" (cents: f32) -> f32 {
	return shared.cents_to_ratio_delta(cents)
}

cents_to_freq_mul :: proc "contextless" (cents: f32) -> f32 {
	return shared.cents_to_freq_mul(cents)
}

// Precomputes constant-power stereo gains mapping [-1.0, 1.0] across [0, PI / 2] (center = PI / 4).
constant_power_pan :: proc "contextless" (pan: f32) -> (left, right: f32) {
	angle := (clamp(pan, -1.0, 1.0) + 1.0) * (math.PI * 0.25)
	return math.cos_f32(angle), math.sin_f32(angle)
}

// Attenuates upper-register modulation depth to mirror acoustic roll-off and prevent Nyquist foldback,
// and shortens high-note decay durations slightly like physical strings and bars.
pitch_key_track :: proc "contextless" (
	freq_hz: f32,
	mod_ratio: f32,
	sample_rate: f32,
) -> (
	brightness_scale: f32,
	decay_time_scale: f32,
) {
	octaves_above_c4 := max(f32(0.0), math.log2_f32(max(freq_hz, 20.0) / shared.C4_HZ))
	reg_atten := 1.0 / (1.0 + 0.35 * octaves_above_c4)

	nyquist := sample_rate * 0.5
	highest_carrier_or_mod := freq_hz * max(f32(1.0), mod_ratio)
	nyquist_margin := clamp((nyquist * 0.85 - highest_carrier_or_mod) / (nyquist * 0.55), 0.0, 1.0)

	brightness_scale = reg_atten * nyquist_margin
	decay_time_scale = clamp(1.0 / (1.0 + 0.18 * octaves_above_c4), 0.35, 1.0)
	return brightness_scale, decay_time_scale
}

instrument_for_part_name :: proc "contextless" (name: string) -> Instrument {
	return shared.instrument_for_part_name(name)
}
