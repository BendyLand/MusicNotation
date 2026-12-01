package audio_timbre

DEFAULT_GAIN  :: f32(0.14)
SILENCE_FLOOR :: f32(0.0001) // ~ -80 dB cutoff threshold for exponential tails

// Zero value (.Sine) preserves pure-sine behavior for default-initialized Note_Event literals.
Instrument :: enum u8 {
	Sine,
	Piano,
	Harpsichord,
	Guitar,
	Harp,
	Pizzicato,
	Mallet,
	Brass,
	Flute,
	Clarinet,
	Oboe,
	Strings,
	Choir,
}

Osc_Mode :: enum u8 {
	Phase_Mod,     // 2-operator phase modulation (Sine, Piano, Mallet, Brass, Flute, Clarinet)
	Poly_Saw,      // PolyBLEP sawtooth (Strings)
	Poly_Pulse,    // Variable-duty PolyBLEP pulse (Oboe, Bassoon, nasal double reeds)
	Vocal_Formant, // Warm closed-vowel formant synthesis (Choir)
	Waveguide,     // Karplus-Strong / Thiran fractional-delay physical string resonator (Guitar, Harp, Harpsichord, Pizzicato)
}

Articulation :: enum u8 {
	Legato,
	Portamento,
	Staccato,
	Accent,
}

Articulation_Set :: bit_set[Articulation; u8]

Preset :: struct {
	mode:               Osc_Mode,
	pulse_duty:         f32,
	detune_cents:       f32,
	// Amplitude ADSR contour
	attack_sec:         f32,
	decay_sec:          f32,
	sustain_level:      f32,
	release_sec:        f32,
	// Harmonic / filter brightness contour
	mod_ratio:          f32,
	mod_index_peak:     f32,
	mod_index_sustain:  f32,
	mod_decay_sec:      f32,
	mod_attack_sec:     f32,
	// Physical attack transient & breath noise shaper
	noise_gain:         f32,
	noise_sustain:      f32,
	noise_decay_sec:    f32,
	noise_center_hz:    f32,
	// Waveguide physical string parameters (.Waveguide mode)
	pluck_pos:          f32,
	wg_damping:         f32,
	// Key-tracked subtractive State-Variable Filter
	cutoff_ratio:       f32,
	cutoff_env_octaves: f32,
	resonance:          f32,
	// Fixed acoustic wooden body formant resonators
	body_freq_1:        f32,
	body_freq_2:        f32,
	body_q:             f32,
	body_mix:           f32,
	// Delayed pitch vibrato LFO
	vib_delay_sec:      f32,
	vib_rise_sec:       f32,
	vib_rate_hz:        f32,
	vib_depth_cents:    f32,
	// Per-archetype loudness normalization trim
	output_gain:        f32,
}
