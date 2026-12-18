package audio_dsp

// Lock-free 3-shift xorshift32 PRNG suitable for real-time audio callbacks.
rng_next_u32 :: proc "contextless" (state: ^u32) -> u32 {
	x := state^
	if x == 0 {
		x = RNG_SEED_DEFAULT
	}
	x ~= x << 13
	x ~= x >> 17
	x ~= x << 5
	state^ = x
	return x
}

// Uniform white noise in [-1.0, 1.0].
rng_white_noise :: proc "contextless" (state: ^u32) -> f32 {
	u := rng_next_u32(state)
	return f32(i32(u)) * (1.0 / 2147483648.0)
}

// Uniform random phase in [0.0, 1.0).
rng_unit_float :: proc "contextless" (state: ^u32) -> f32 {
	u := rng_next_u32(state) >> 8
	return f32(u) * (1.0 / 16777216.0)
}

advance_phase :: proc "contextless" (phase: ^f32, inc: f32) -> f32 {
	cur := phase^
	next := cur + inc
	if next >= 1.0 {
		next -= f32(int(next))
	}
	phase^ = next
	return cur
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

soft_clip :: proc "contextless" (x: f32) -> f32 {
	c := clamp(x, -1.5, 1.5)
	return c - (4.0 / 27.0) * c * c * c
}
