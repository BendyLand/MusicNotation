package audio_dsp

import "../timbre"
import "core:math"

@(private = "file")
TRANSIENT_Q :: f32(2.2)

transient_configure :: proc "contextless" (
	ts: ^Transient_Shaper,
	noise_gain: f32,
	noise_sustain: f32,
	noise_decay_sec: f32,
	noise_center_hz: f32,
	dyn_scale: f32,
	sample_rate: f32,
	reset_state: bool,
) {
	if reset_state {
		ts.bp1 = 0.0
		ts.bp2 = 0.0
	}
	if noise_gain <= 0.0 {
		ts.env = 0.0
		ts.sustain = 0.0
		ts.gain = 0.0
		return
	}

	fc := clamp(noise_center_hz > 0.0 ? noise_center_hz : 1800.0, 80.0, sample_rate * 0.44)
	g := math.tan_f32(math.PI * fc / sample_rate)
	k := 1.0 / TRANSIENT_Q
	a1 := 1.0 / (1.0 + g * (g + k))
	a2 := g * a1
	a3 := g * a2

	ts.env = 1.0
	ts.sustain = clamp(noise_sustain, 0.0, 1.0)
	ts.decay_mul = timbre.exp_decay_mul(max(noise_decay_sec, 0.002), sample_rate)
	// Fold unity-gain band-pass normalization `k` and dynamic velocity scaling into `ts.gain`
	ts.gain = noise_gain * dyn_scale * k
	ts.a1 = a1
	ts.a2 = a2
	ts.a3 = a3
}

// Triggers a subtle 10% finger/valve/air micro-transient on legato/portamento slurs without full re-attack.
transient_retrigger_slur :: proc "contextless" (ts: ^Transient_Shaper) {
	if ts.gain > 0.0 {
		ts.env = max(ts.env, 0.10)
	}
}

// Generates one shaped attack/breath noise sample; skips PRNG and filter math once percussive tail finishes.
transient_step :: proc "contextless" (
	ts: ^Transient_Shaper,
	rng: ^u32,
	releasing: bool,
	release_mul: f32,
) -> f32 {
	if ts.gain <= 0.0 {
		return 0.0
	}
	if ts.env <= timbre.SILENCE_FLOOR && (releasing || ts.sustain <= timbre.SILENCE_FLOOR) {
		ts.env = 0.0
		return 0.0
	}

	white := rng_white_noise(rng)
	v3 := white - ts.bp2
	v1 := ts.a1 * ts.bp1 + ts.a2 * v3
	v2 := ts.bp2 + ts.a2 * ts.bp1 + ts.a3 * v3
	ts.bp1 = 2.0 * v1 - ts.bp1
	ts.bp2 = 2.0 * v2 - ts.bp2

	out := v1 * (ts.env * ts.gain)
	if releasing {
		ts.env *= release_mul
	}
	else {
		ts.env = ts.sustain + (ts.env - ts.sustain) * ts.decay_mul
	}
	return out
}
