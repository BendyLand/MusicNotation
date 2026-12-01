package audio_dsp

import "../timbre"
import "core:math"

vibrato_configure :: proc "contextless" (
	vib: ^Vibrato,
	delay_sec: f32,
	rise_sec: f32,
	rate_hz: f32,
	depth_cents: f32,
	sample_rate: f32,
	initial_phase: f32,
) {
	vib.env = 0.0
	vib.phase = initial_phase
	if rate_hz <= 0.0 || depth_cents <= 0.0 {
		vib.delay_frames = 0
		vib.phase_inc = 0.0
		vib.rise_step = 0.0
		vib.depth_ratio = 0.0
		return
	}
	vib.delay_frames = u32(max(delay_sec, 0.0) * sample_rate)
	vib.phase_inc = rate_hz / sample_rate
	vib.rise_step = timbre.linear_step(max(rise_sec, 0.02), sample_rate)
	vib.depth_ratio = timbre.cents_to_ratio_delta(depth_cents)
}

// Holds pitch rock-solid during `delay_frames`, then fades in vibrato and returns a pitch multiplier.
vibrato_step :: proc "contextless" (vib: ^Vibrato, releasing: bool) -> f32 {
	if vib.depth_ratio <= 0.0 {
		return 1.0
	}
	if vib.delay_frames > 0 {
		vib.delay_frames -= 1
		return 1.0
	}
	if !releasing && vib.env < 1.0 {
		vib.env = min(f32(1.0), vib.env + vib.rise_step)
	}
	lfo_p := advance_phase(&vib.phase, vib.phase_inc)
	return 1.0 + math.sin_f32(lfo_p * math.TAU) * (vib.depth_ratio * vib.env)
}
