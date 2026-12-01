package audio_dsp

import "../timbre"
import "core:math"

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

// Glides `phase_inc` (keeping `mod_phase_inc` ratio-locked) and `gain` during legato/portamento slurs.
step_pitch_and_gain_glide :: proc "contextless" (v: ^Voice) {
	if v.glide_mul > 0.0 && v.phase_inc != v.target_phase_inc {
		next := v.target_phase_inc + (v.phase_inc - v.target_phase_inc) * v.glide_mul
		if abs(next - v.target_phase_inc) < 1e-8 {
			next = v.target_phase_inc
		}
		v.phase_inc = next
		v.mod_phase_inc = next * v.mod_ratio_live
	}
	if v.gain_glide_mul > 0.0 && v.gain != v.target_gain {
		next_g := v.target_gain + (v.gain - v.target_gain) * v.gain_glide_mul
		if abs(next_g - v.target_gain) < 1e-6 {
			next_g = v.target_gain
		}
		v.gain = next_g
	}
}

// Steps mid-note expression `v.expr` and returns amplitude and nonlinear harmonic-brightness scalars.
step_expression :: proc "contextless" (v: ^Voice) -> (expr_amp, expr_bright: f32) {
	if v.expr_step != 0.0 {
		v.expr += v.expr_step
		if (v.expr_step > 0.0 && v.expr >= v.expr_target) ||
		   (v.expr_step < 0.0 && v.expr <= v.expr_target) {
			v.expr = v.expr_target
			v.expr_step = 0.0
		}
	}
	amp := max(f32(0.0), v.expr)
	// Nonlinear `expr^1.5` curve so crescendos bloom brightly and decrescendos mellow smoothly.
	bright := clamp(amp * math.sqrt_f32(amp), 0.15, 3.0)
	return amp, bright
}
