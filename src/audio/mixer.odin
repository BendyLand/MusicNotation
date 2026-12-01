package audio

import "dsp"
import "timbre"

mixer_any_active :: proc "contextless" (m: ^Mixer) -> bool {
	for &v in m.voices {
		if v.stage != .Idle {
			return true
		}
	}
	return false
}

// Prefers an idle slot, otherwise steals the quietest releasing voice, or the quietest active voice overall.
mixer_select_voice :: proc "contextless" (m: ^Mixer) -> ^dsp.Voice {
	target_idx := -1
	lowest_release_env := f32(2.0)
	lowest_any_env := f32(2.0)
	fallback_idx := 0

	for &v, i in m.voices {
		if v.stage == .Idle {
			target_idx = i
			break
		}
		if v.stage == .Release && v.env < lowest_release_env {
			lowest_release_env = v.env
			target_idx = i
		}
		if v.env < lowest_any_env {
			lowest_any_env = v.env
			fallback_idx = i
		}
	}

	if target_idx < 0 {
		target_idx = fallback_idx
	}
	return &m.voices[target_idx]
}

// Finds a currently active pre-release voice belonging to `part_id` for legato/portamento retargeting.
mixer_find_legato_voice :: proc "contextless" (m: ^Mixer, part_id: u8, mode: timbre.Osc_Mode) -> ^dsp.Voice {
	if part_id == 0 {
		return nil
	}
	best: ^dsp.Voice = nil
	best_env: f32 = -1.0
	for &v in m.voices {
		if v.part_id == part_id && v.mode == mode {
			switch v.stage {
			case .Attack, .Decay, .Sustain:
				if v.env > best_env {
					best_env = v.env
					best = &v
				}
			case .Idle, .Release:
			}
		}
	}
	return best
}

mixer_spawn_voice :: proc "contextless" (
	m: ^Mixer,
	freq_hz: f32,
	dur_frames: u64,
	gain: f32,
	instrument: Instrument,
	pan: f32 = 0.0,
	part_id: u8 = 0,
	articulation: Articulation_Set = {},
) {
	sr := m.sample_rate > 0.0 ? m.sample_rate : f32(SAMPLE_RATE)
	if freq_hz <= 0.0 || freq_hz >= sr * 0.5 || dur_frames == 0 || gain <= 0.0 {
		return
	}

	eff_dur := (.Staccato in articulation) ? max(u64(1), dur_frames / 2) : dur_frames
	eff_gain := (.Accent in articulation) ? (gain * 1.32) : gain
	preset := timbre.get_preset(instrument)

	is_slur := (.Legato in articulation) || (.Portamento in articulation)
	if is_slur && part_id != 0 {
		if active_v := mixer_find_legato_voice(m, part_id, preset.mode); active_v != nil {
			dsp.voice_retarget_legato(
				active_v,
				preset,
				freq_hz,
				eff_dur,
				eff_gain,
				pan,
				.Portamento in articulation,
				sr,
			)
			return
		}
	}

	v := mixer_select_voice(m)
	dsp.voice_configure(v, preset, freq_hz, eff_dur, eff_gain, pan, part_id, sr, &m.rng_state)
}

mixer_apply_expr :: proc "contextless" (m: ^Mixer, part_id: u8, target_expr: f32, dur_frames: u64) {
	if part_id == 0 {
		return
	}
	for &v in m.voices {
		if v.stage != .Idle && v.part_id == part_id {
			dsp.voice_set_expr_ramp(&v, target_expr, dur_frames)
		}
	}
}

mixer_release_all :: proc "contextless" (m: ^Mixer, hard: bool = false) {
	for &v in m.voices {
		dsp.voice_release(&v, hard)
	}
}

mixer_step_frame :: proc "contextless" (m: ^Mixer) -> (left, right: f32) {
	sr := m.sample_rate > 0.0 ? m.sample_rate : f32(SAMPLE_RATE)

	if m.playing {
		for m.event_idx < len(m.events) && m.events[m.event_idx].start_frame <= m.frame_cursor {
			ev := m.events[m.event_idx]
			mixer_spawn_voice(
				m,
				ev.freq_hz,
				ev.dur_frames,
				ev.gain,
				ev.instrument,
				ev.pan,
				ev.part_id,
				ev.articulation,
			)
			m.event_idx += 1
		}
		for m.expr_idx < len(m.expr_events) && m.expr_events[m.expr_idx].start_frame <= m.frame_cursor {
			ex := m.expr_events[m.expr_idx]
			mixer_apply_expr(m, ex.part_id, ex.target_expr, ex.dur_frames)
			m.expr_idx += 1
		}
		m.frame_cursor += 1
		if m.event_idx >= len(m.events) && !mixer_any_active(m) {
			m.playing = false
		}
	}

	dry_l: f32 = 0.0
	dry_r: f32 = 0.0
	for &v in m.voices {
		if v.stage != .Idle {
			vl, vr := dsp.voice_step(&v, &m.rng_state)
			dry_l += vl
			dry_r += vr
		}
	}

	wet_l, wet_r := dsp.reverb_step(&m.reverb, (dry_l + dry_r) * 0.5, sr)
	return dsp.soft_clip(dry_l + wet_l), dsp.soft_clip(dry_r + wet_r)
}
