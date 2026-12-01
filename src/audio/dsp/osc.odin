package audio_dsp

import "core:math"

advance_phase :: proc "contextless" (phase: ^f32, inc: f32) -> f32 {
	cur := phase^
	next := cur + inc
	if next >= 1.0 {
		next -= f32(int(next))
	}
	phase^ = next
	return cur
}

pm_sample :: proc "contextless" (carrier_phase, mod_phase, mod_depth: f32) -> f32 {
	if mod_depth <= 0.0 {
		return math.sin_f32(carrier_phase * math.TAU)
	}
	phase_offset := math.sin_f32(mod_phase * math.TAU) * mod_depth
	return math.sin_f32((carrier_phase + phase_offset) * math.TAU)
}

poly_blep :: proc "contextless" (t: f32, dt: f32) -> f32 {
	if dt <= 0.0 {
		return 0.0
	}
	if t < dt {
		n := t / dt
		return n + n - n * n - 1.0
	}
	if t > 1.0 - dt {
		n := (t - 1.0) / dt
		return n * n + n + n + 1.0
	}
	return 0.0
}

// Variable-duty PolyBLEP pulse wave with zero-DC mean compensation (e.g. 0.20 duty for nasal double reeds).
pulse_sample :: proc "contextless" (phase, duty, dt: f32) -> f32 {
	w := clamp(duty, 0.05, 0.95)
	p_fall := phase - w
	if p_fall < 0.0 {
		p_fall += 1.0
	}
	naive := (phase < w ? f32(1.0) : f32(-1.0)) - (2.0 * w - 1.0)
	raw := naive + poly_blep(phase, dt) - poly_blep(p_fall, dt)
	return raw * 0.6
}

osc_sample :: proc "contextless" (waveform: Waveform, phase: f32, dt: f32) -> f32 {
	switch waveform {
	case .Sine:
		return math.sin_f32(phase * math.TAU)

	case .Triangle:
		p := phase + 0.25
		if p >= 1.0 {
			p -= 1.0
		}
		return 1.0 - 4.0 * abs(p - 0.5)

	case .Saw:
		raw := (2.0 * phase - 1.0) - poly_blep(phase, dt)
		return raw * 0.7

	case .Square:
		return pulse_sample(phase, 0.5, dt)
	}
	return 0.0
}

soft_clip :: proc "contextless" (x: f32) -> f32 {
	c := clamp(x, -1.5, 1.5)
	return c - (4.0 / 27.0) * c * c * c
}
