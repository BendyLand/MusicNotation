package audio_dsp

RNG_SEED_DEFAULT :: u32(0x9E3779B9)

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
