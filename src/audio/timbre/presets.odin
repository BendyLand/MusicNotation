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
		output_gain        = 1.08,
	},
	.Guitar = {
		mode               = .Phase_Mod,
		attack_sec         = 0.0014,
		decay_sec          = 1.150,
		sustain_level      = 0.06,
		release_sec        = 0.140,
		mod_ratio          = 1.0,
		mod_index_peak     = 1.45,
		mod_index_sustain  = 0.18,
		mod_decay_sec      = 0.095,
		mod_attack_sec     = 0.001,
		noise_gain         = 0.22,
		noise_sustain      = 0.0,
		noise_decay_sec    = 0.007,
		noise_center_hz    = 1350.0,
		cutoff_ratio       = 2.8,
		cutoff_env_octaves = 2.6,
		resonance          = 0.95,
		output_gain        = 1.15,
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
		output_gain        = 1.10,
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
		output_gain        = 1.0,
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
		noise_sustain      = 0.11, // ~3% steady air whisper (0.28 * 0.11) after initial 25 ms breath chiff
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
		vib_delay_sec      = 0.280,
		vib_rise_sec       = 0.220,
		vib_rate_hz        = 5.1,
		vib_depth_cents    = 8.0,
		output_gain        = 0.76,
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
		vib_delay_sec      = 0.250,
		vib_rise_sec       = 0.200,
		vib_rate_hz        = 5.6,
		vib_depth_cents    = 14.0,
		output_gain        = 1.10,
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
		noise_sustain      = 0.11, // ~1.5% faint continuous high-frequency rosin noise
		noise_decay_sec    = 0.030,
		noise_center_hz    = 3600.0,
		cutoff_ratio       = 4.5,
		cutoff_env_octaves = 1.5,
		resonance          = 1.20,
		vib_delay_sec      = 0.260,
		vib_rise_sec       = 0.220,
		vib_rate_hz        = 5.5,
		vib_depth_cents    = 14.0,
		output_gain        = 1.30,
	},
	.Choir = {
		mode               = .Vocal_Formant,
		detune_cents       = 5.5,
		attack_sec         = 0.095,
		decay_sec          = 0.180,
		sustain_level      = 0.88,
		release_sec        = 0.190,
		mod_ratio          = 1.0,
		mod_index_peak     = 0.0,
		mod_index_sustain  = 0.0,
		mod_decay_sec      = 0.180,
		mod_attack_sec     = 0.020,
		noise_gain         = 0.12,
		noise_sustain      = 0.18, // Soft vocal breath air whisper around 2.65 kHz
		noise_decay_sec    = 0.040,
		noise_center_hz    = 2650.0,
		cutoff_ratio       = 6.5,
		cutoff_env_octaves = 0.0,
		resonance          = 0.75,
		vib_delay_sec      = 0.220,
		vib_rise_sec       = 0.250,
		vib_rate_hz        = 5.3,
		vib_depth_cents    = 16.0,
		output_gain        = 1.95,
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
	// Check multi-word woodwind/brass/string variants before bare vocal voice names (Alto/Tenor/Bass).
	if contains_ci(name, "flute") || contains_ci(name, "piccolo") || contains_ci(name, "recorder") {
		return .Flute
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
	if contains_ci(name, "guitar") ||
	   contains_ci(name, "harp") ||
	   contains_ci(name, "lute") ||
	   contains_ci(name, "mandolin") ||
	   contains_ci(name, "ukulele") {
		return .Guitar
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
