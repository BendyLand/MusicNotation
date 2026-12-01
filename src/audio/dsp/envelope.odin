package audio_dsp

import "../timbre"

// Counts down note duration on every pre-release sample so longer attacks/decays never stretch rhythm.
step_duration_gate :: proc "contextless" (v: ^Voice) {
	switch v.stage {
	case .Attack, .Decay, .Sustain:
		if v.frames_rem == 0 {
			v.stage = .Release
			v.mod_attacking = false
		}
		else {
			v.frames_rem -= 1
		}
	case .Idle, .Release:
	}
}

// Advances the ADSR amplitude state machine; returns false when the voice has reached Idle.
step_amp_envelope :: proc "contextless" (v: ^Voice) -> bool {
	switch v.stage {
	case .Idle:
		return false

	case .Attack:
		v.env += v.attack_step
		if v.env >= 1.0 {
			v.env = 1.0
			v.stage = .Decay
		}

	case .Decay:
		v.env = v.sustain_level + (v.env - v.sustain_level) * v.decay_mul
		if v.sustain_level <= timbre.SILENCE_FLOOR {
			if v.env <= timbre.SILENCE_FLOOR {
				v.env = 0.0
				v.stage = .Idle
				return false
			}
		}
		else if v.env - v.sustain_level <= timbre.SILENCE_FLOOR {
			v.env = v.sustain_level
			v.stage = .Sustain
		}

	case .Sustain:
		v.env = v.sustain_level

	case .Release:
		v.env *= v.release_mul
		if v.env <= timbre.SILENCE_FLOOR {
			v.env = 0.0
			v.stage = .Idle
			return false
		}
	}
	return true
}

// Advances the independent normalized [0..1] timbre contour envelope.
step_mod_contour :: proc "contextless" (v: ^Voice) -> f32 {
	if v.stage == .Release {
		v.mod_attacking = false
		v.mod_env *= v.release_mul
	}
	else if v.mod_attacking {
		v.mod_env += v.mod_attack_step
		if v.mod_env >= 1.0 {
			v.mod_env = 1.0
			v.mod_attacking = false
		}
	}
	else {
		v.mod_env = v.mod_sustain + (v.mod_env - v.mod_sustain) * v.mod_decay_mul
	}
	return v.mod_env
}
