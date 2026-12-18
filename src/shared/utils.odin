package shared

import "core:math"

ascii_lower :: proc "contextless" (c: u8) -> u8 {
	if c >= 'A' && c <= 'Z' {
		return c + ('a' - 'A')
	}
	return c
}

equal_ci :: proc "contextless" (a, b: string) -> bool {
	if len(a) != len(b) {
		return false
	}
	for i in 0 ..< len(a) {
		if ascii_lower(a[i]) != ascii_lower(b[i]) {
			return false
		}
	}
	return true
}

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
			if ascii_lower(s[i + j]) != ascii_lower(sub[j]) {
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

midi_to_hz :: proc "contextless" (midi_note: int) -> f32 {
	return A4_HZ * math.pow_f32(2.0, f32(midi_note - A4_MIDI) / 12.0)
}

cents_to_ratio_delta :: proc "contextless" (cents: f32) -> f32 {
	if cents <= 0.0 {
		return 0.0
	}
	return math.pow_f32(2.0, cents / 1200.0) - 1.0
}

cents_to_freq_mul :: proc "contextless" (cents: f32) -> f32 {
	if cents == 0.0 {
		return 1.0
	}
	return math.pow_f32(2.0, cents / 1200.0)
}

whole_to_seconds :: proc "contextless" (whole_notes: f32, bpm: f32 = DEFAULT_BPM) -> f32 {
	return whole_notes * (240.0 / max(bpm, 1.0))
}

frames_per_whole :: proc "contextless" (sample_rate: i32, bpm: f32 = DEFAULT_BPM) -> f64 {
	return f64(sample_rate) * (240.0 / f64(max(bpm, 1.0)))
}

instrument_sustains :: proc "contextless" (inst: Instrument) -> bool {
	#partial switch inst {
	case .Brass, .Flute, .Clarinet, .Oboe, .Strings, .Choir:
		return true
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

resolve_sound_instrument :: proc "contextless" (sound: Sound_Kind, part_name: string) -> Instrument {
	switch sound {
	case .Auto:
		return instrument_for_part_name(part_name)
	case .Sine:
		return .Sine
	case .Piano:
		return .Piano
	case .Harpsichord:
		return .Harpsichord
	case .Guitar:
		return .Guitar
	case .Harp:
		return .Harp
	case .Pizzicato:
		return .Pizzicato
	case .Mallet:
		return .Mallet
	case .Brass:
		return .Brass
	case .Flute:
		return .Flute
	case .Clarinet:
		return .Clarinet
	case .Oboe:
		return .Oboe
	case .Strings:
		return .Strings
	case .Choir:
		return .Choir
	}
	return .Piano
}
