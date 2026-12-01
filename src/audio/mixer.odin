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

mixer_spawn_voice :: proc "contextless" (
	m: ^Mixer,
	freq_hz: f32,
	dur_frames: u64,
	gain: f32,
	instrument: Instrument,
	pan: f32 = 0.0,
) {
	sr := m.sample_rate > 0.0 ? m.sample_rate : f32(SAMPLE_RATE)
	if freq_hz <= 0.0 || freq_hz >= sr * 0.5 || dur_frames == 0 || gain <= 0.0 {
		return
	}
	v := mixer_select_voice(m)
	preset := timbre.get_preset(instrument)
	dsp.voice_configure(v, preset, freq_hz, dur_frames, gain, pan, sr, &m.rng_state)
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
			mixer_spawn_voice(m, ev.freq_hz, ev.dur_frames, ev.gain, ev.instrument, ev.pan)
			m.event_idx += 1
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
