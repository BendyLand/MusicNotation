package audio_timbre

@(rodata)
PRESETS := [Instrument]Preset {
	.Sine = {
		mode              = .Phase_Mod,
		attack_sec        = 0.004,
		decay_sec         = 0.010,
		sustain_level     = 1.0,
		release_sec       = 0.020,
		mod_ratio         = 1.0,
		mod_index_peak    = 0.0,
		mod_index_sustain = 0.0,
		mod_decay_sec     = 0.010,
		mod_attack_sec    = 0.001,
		output_gain       = 1.0,
	},
	.Piano = {
		mode               = .Phase_Mod,
		attack_sec         = 0.0018,
		decay_sec          = 1.800,
		sustain_level      = 0.12,
		release_sec        = 0.130,
		mod_ratio          = 1.0008,
		mod_index_peak     = 1.20,
		mod_index_sustain  = 0.28,
		mod_decay_sec      = 0.085,
		mod_attack_sec     = 0.001,
		noise_gain         = 0.18,
		noise_sustain      = 0.0,
		noise_decay_sec    = 0.008,
		noise_center_hz    = 550.0,
		cutoff_ratio       = 3.4,
		cutoff_env_octaves = 2.4,
		resonance          = 0.75,
		body_freq_1        = 125.0,
		body_freq_2        = 680.0,
		body_q             = 2.2,
		body_mix           = 0.16,
		output_gain        = 1.10,
	},
	.Harpsichord = {
		mode               = .Waveguide,
		attack_sec         = 0.001,
		decay_sec          = 1.450,
		sustain_level      = 0.0,
		release_sec        = 0.065, // Crisp felt jack damper on note-off
		mod_ratio          = 1.0,
		noise_gain         = 0.62,
		noise_sustain      = 0.0,
		noise_decay_sec    = 0.0045,
		noise_center_hz    = 2600.0,
		pluck_pos          = 0.09, // Near-bridge quill plectrum nasal bite
		wg_damping         = 0.11,
		cutoff_ratio       = 10.0,
		cutoff_env_octaves = 0.0,
		resonance          = 0.85,
		body_freq_1        = 220.0,
		body_freq_2        = 1750.0,
		body_q             = 2.6,
		body_mix           = 0.22,
		output_gain        = 2.45,
	},
	.Guitar = {
		mode               = .Waveguide,
		attack_sec         = 0.0012,
		decay_sec          = 1.350,
		sustain_level      = 0.0,
		release_sec        = 0.160,
		mod_ratio          = 1.0,
		noise_gain         = 0.42,
		noise_sustain      = 0.0,
		noise_decay_sec    = 0.0065,
		noise_center_hz    = 1500.0,
		pluck_pos          = 0.28,
		wg_damping         = 0.24,
		cutoff_ratio       = 7.5,
		cutoff_env_octaves = 0.0,
		resonance          = 0.80,
		body_freq_1        = 105.0, // Acoustic guitar Helmholtz air-cavity mode
		body_freq_2        = 420.0, // Spruce soundboard top-plate resonance
		body_q             = 2.8,
		body_mix           = 0.26,
		vib_delay_sec      = 0.320,
		vib_rise_sec       = 0.250,
		vib_rate_hz        = 5.2,
		vib_depth_cents    = 8.0,
		output_gain        = 3.35,
	},
	.Harp = {
		mode               = .Waveguide,
		attack_sec         = 0.0015,
		decay_sec          = 2.200,
		sustain_level      = 0.0,
		release_sec        = 0.380,
		mod_ratio          = 1.0,
		noise_gain         = 0.32,
		noise_sustain      = 0.0,
		noise_decay_sec    = 0.0075,
		noise_center_hz    = 1100.0,
		pluck_pos          = 0.44, // Hollow center-string harp plucking
		wg_damping         = 0.30,
		cutoff_ratio       = 6.0,
		cutoff_env_octaves = 0.0,
		resonance          = 0.75,
		body_freq_1        = 140.0,
		body_freq_2        = 520.0,
		body_q             = 2.4,
		body_mix           = 0.24,
		output_gain        = 3.50,
	},
	.Pizzicato = {
		mode               = .Waveguide,
		attack_sec         = 0.0012,
		decay_sec          = 0.380,
		sustain_level      = 0.0,
		release_sec        = 0.110,
		mod_ratio          = 1.0,
		noise_gain         = 0.45,
		noise_sustain      = 0.0,
		noise_decay_sec    = 0.0055,
		noise_center_hz    = 1050.0,
		pluck_pos          = 0.32,
		wg_damping         = 0.38,
		cutoff_ratio       = 5.5,
		cutoff_env_octaves = 0.0,
		resonance          = 0.85,
		body_freq_1        = 280.0,
		body_freq_2        = 1950.0,
		body_q             = 2.8,
		body_mix           = 0.28,
		output_gain        = 3.75,
	},
	.Mallet = {
		mode               = .Phase_Mod,
		attack_sec         = 0.001,
		decay_sec          = 0.650,
		sustain_level      = 0.0,
		release_sec        = 0.200,
		mod_ratio          = 4.0,
		mod_index_peak     = 0.95,
		mod_index_sustain  = 0.0,
		mod_decay_sec      = 0.032,
		mod_attack_sec     = 0.001,
		noise_gain         = 0.14,
		noise_sustain      = 0.0,
		noise_decay_sec    = 0.006,
		noise_center_hz    = 950.0,
		cutoff_ratio       = 3.6,
		cutoff_env_octaves = 1.8,
		resonance          = 0.80,
		body_freq_1        = 240.0,
		body_freq_2        = 1080.0,
		body_q             = 2.2,
		body_mix           = 0.18,
		output_gain        = 1.12,
	},
	.Brass = {
		mode               = .Phase_Mod,
		attack_sec         = 0.042,
		decay_sec          = 0.160,
		sustain_level      = 0.86,
		release_sec        = 0.085,
		mod_ratio          = 1.0,
		mod_index_peak     = 2.50,
		mod_index_sustain  = 2.00,
		mod_decay_sec      = 0.200,
		mod_attack_sec     = 0.078,
		noise_gain         = 0.05,
		noise_sustain      = 0.0,
		noise_decay_sec    = 0.014,
		noise_center_hz    = 1600.0,
		cutoff_ratio       = 8.5,
		cutoff_env_octaves = 0.8,
		resonance          = 0.85,
		body_freq_1        = 680.0,
		body_freq_2        = 1850.0,
		body_q             = 2.0,
		body_mix           = 0.14,
		output_gain        = 1.02,
	},
	.Flute = {
		mode               = .Phase_Mod,
		attack_sec         = 0.035,
		decay_sec          = 0.120,
		sustain_level      = 0.88,
		release_sec        = 0.090,
		mod_ratio          = 1.0,
		mod_index_peak     = 0.42,
		mod_index_sustain  = 0.28,
		mod_decay_sec      = 0.120,
		mod_attack_sec     = 0.025,
		noise_gain         = 0.28,
		noise_sustain      = 0.11,
		noise_decay_sec    = 0.025,
		noise_center_hz    = 2800.0,
		cutoff_ratio       = 3.0,
		cutoff_env_octaves = 0.6,
		resonance          = 0.75,
		vib_delay_sec      = 0.300,
		vib_rise_sec       = 0.220,
		vib_rate_hz        = 5.8,
		vib_depth_cents    = 13.0,
		output_gain        = 0.90,
	},
	.Clarinet = {
		mode               = .Phase_Mod,
		attack_sec         = 0.026,
		decay_sec          = 0.120,
		sustain_level      = 0.86,
		release_sec        = 0.080,
		mod_ratio          = 2.0,
		mod_index_peak     = 1.05,
		mod_index_sustain  = 0.78,
		mod_decay_sec      = 0.140,
		mod_attack_sec     = 0.016,
		noise_gain         = 0.10,
		noise_sustain      = 0.06,
		noise_decay_sec    = 0.015,
		noise_center_hz    = 2100.0,
		cutoff_ratio       = 5.0,
		cutoff_env_octaves = 0.7,
		resonance          = 1.05,
		body_freq_1        = 460.0,
		body_freq_2        = 1480.0,
		body_q             = 2.2,
		body_mix           = 0.16,
		vib_delay_sec      = 0.280,
		vib_rise_sec       = 0.220,
		vib_rate_hz        = 5.1,
		vib_depth_cents    = 8.0,
		output_gain        = 0.78,
	},
	.Oboe = {
		mode               = .Poly_Pulse,
		pulse_duty         = 0.20,
		attack_sec         = 0.025,
		decay_sec          = 0.110,
		sustain_level      = 0.86,
		release_sec        = 0.085,
		mod_ratio          = 1.0,
		mod_index_peak     = 1.00,
		mod_index_sustain  = 0.65,
		mod_decay_sec      = 0.140,
		mod_attack_sec     = 0.018,
		noise_gain         = 0.16,
		noise_sustain      = 0.05,
		noise_decay_sec    = 0.012,
		noise_center_hz    = 1800.0,
		cutoff_ratio       = 3.8,
		cutoff_env_octaves = 0.8,
		resonance          = 2.40,
		body_freq_1        = 980.0,
		body_freq_2        = 2350.0,
		body_q             = 3.0,
		body_mix           = 0.22,
		vib_delay_sec      = 0.250,
		vib_rise_sec       = 0.200,
		vib_rate_hz        = 5.6,
		vib_depth_cents    = 14.0,
		output_gain        = 1.12,
	},
	.Strings = {
		mode               = .Poly_Saw,
		detune_cents       = 3.8,
		attack_sec         = 0.070,
		decay_sec          = 0.200,
		sustain_level      = 0.86,
		release_sec        = 0.180,
		mod_ratio          = 1.0,
		mod_index_peak     = 1.00,
		mod_index_sustain  = 0.55,
		mod_decay_sec      = 0.240,
		mod_attack_sec     = 0.045,
		noise_gain         = 0.14,
		noise_sustain      = 0.11,
		noise_decay_sec    = 0.030,
		noise_center_hz    = 3600.0,
		cutoff_ratio       = 4.5,
		cutoff_env_octaves = 1.5,
		resonance          = 1.20,
		body_freq_1        = 280.0,  // Violin/cello air-cavity Helmholtz resonance
		body_freq_2        = 2300.0, // Wooden bridge resonance ("bridge hill")
		body_q             = 2.8,
		body_mix           = 0.24,
		vib_delay_sec      = 0.260,
		vib_rise_sec       = 0.220,
		vib_rate_hz        = 5.5,
		vib_depth_cents    = 14.0,
		output_gain        = 1.35,
	},
	.Choir = {
		mode               = .Vocal_Formant,
		detune_cents       = 1.5,
		attack_sec         = 0.065,
		decay_sec          = 0.160,
		sustain_level      = 0.90,
		release_sec        = 0.160,
		mod_ratio          = 1.0,
		mod_index_peak     = 0.0,
		mod_index_sustain  = 0.0,
		mod_decay_sec      = 0.160,
		mod_attack_sec     = 0.020,
		noise_gain         = 0.03,
		noise_sustain      = 0.0,
		noise_decay_sec    = 0.022,
		noise_center_hz    = 1100.0,
		cutoff_ratio       = 2.6,
		cutoff_env_octaves = 0.0,
		resonance          = 0.707,
		vib_delay_sec      = 0.320,
		vib_rise_sec       = 0.300,
		vib_rate_hz        = 5.0,
		vib_depth_cents    = 6.5,
		output_gain        = 1.68,
	},
}

get_preset :: proc "contextless" (inst: Instrument) -> Preset {
	return PRESETS[inst]
}

@(private = "file")
contains_ci :: proc "contextless" (s, sub: string) -> bool {
	if len(sub) == 0 {
		return true
	}
	if len(sub) > len(s) {
		return false
	}
	for i in 0 ..= len(s) - len(sub) {
		match := true
		for j in 0 ..< len(sub) {
			ca := s[i + j]
			cb := sub[j]
			if ca >= 'A' && ca <= 'Z' {
				ca += 'a' - 'A'
			}
			if cb >= 'A' && cb <= 'Z' {
				cb += 'a' - 'A'
			}
			if ca != cb {
				match = false
				break
			}
		}
		if match {
			return true
		}
	}
	return false
}

instrument_for_part_name :: proc "contextless" (name: string) -> Instrument {
	// Check specific multi-word / plucked / woodwind variants before bare vocal voice names (Alto/Tenor/Bass).
	if contains_ci(name, "harpsichord") || contains_ci(name, "clavinet") || contains_ci(name, "cembalo") {
		return .Harpsichord
	}
	if contains_ci(name, "harp") {
		return .Harp
	}
	if contains_ci(name, "pizz") {
		return .Pizzicato
	}
	if contains_ci(name, "flute") || contains_ci(name, "piccolo") || contains_ci(name, "recorder") {
		return .Flute
	}
	if contains_ci(name, "guitar") ||
	   contains_ci(name, "lute") ||
	   contains_ci(name, "mandolin") ||
	   contains_ci(name, "ukulele") {
		return .Guitar
	}
	if contains_ci(name, "oboe") ||
	   contains_ci(name, "english horn") ||
	   contains_ci(name, "cor anglais") ||
	   contains_ci(name, "bassoon") {
		return .Oboe
	}
	if contains_ci(name, "clarinet") || contains_ci(name, "basset") || contains_ci(name, "sax") {
		return .Clarinet
	}
	if contains_ci(name, "trumpet") ||
	   contains_ci(name, "cornet") ||
	   contains_ci(name, "flugel") ||
	   contains_ci(name, "horn") ||
	   contains_ci(name, "trombone") ||
	   contains_ci(name, "euphonium") ||
	   contains_ci(name, "tuba") ||
	   contains_ci(name, "brass") {
		return .Brass
	}
	if contains_ci(name, "violin") ||
	   contains_ci(name, "viola") ||
	   contains_ci(name, "cello") ||
	   contains_ci(name, "contrabass") ||
	   contains_ci(name, "double bass") ||
	   contains_ci(name, "string") {
		return .Strings
	}
	if contains_ci(name, "marimba") ||
	   contains_ci(name, "vibraphone") ||
	   contains_ci(name, "xylophone") ||
	   contains_ci(name, "glockenspiel") ||
	   contains_ci(name, "bell") ||
	   contains_ci(name, "chime") ||
	   contains_ci(name, "timpani") ||
	   contains_ci(name, "mallet") {
		return .Mallet
	}
	if contains_ci(name, "soprano") ||
	   contains_ci(name, "alto") ||
	   contains_ci(name, "tenor") ||
	   contains_ci(name, "bass") ||
	   contains_ci(name, "choir") ||
	   contains_ci(name, "voice") ||
	   contains_ci(name, "vocal") {
		return .Choir
	}
	return .Piano
}
