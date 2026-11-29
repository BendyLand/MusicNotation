package audio

import "core:fmt"
import "core:math"
import "core:slice"
import sdl "vendor:sdl2"

@(private = "file")
soft_clip :: proc "contextless" (x: f32) -> f32 {
	c := clamp(x, -1.5, 1.5)
	return c - (4.0 / 27.0) * c * c * c
}

@(private = "file")
any_voice_active :: proc "contextless" (m: ^Mixer) -> bool {
	for &v in m.voices {
		if v.stage != .Idle {
			return true
		}
	}
	return false
}

@(private = "file")
spawn_voice :: proc "contextless" (
	m: ^Mixer,
	freq_hz: f32,
	dur_frames: u64,
	gain: f32,
	sample_rate: f32,
) {
	if freq_hz <= 0.0 || dur_frames == 0 || gain <= 0.0 || sample_rate <= 0.0 {
		return
	}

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

	v := &m.voices[target_idx]
	if v.stage == .Idle {
		v.phase = 0.0
		v.env = 0.0
	}
	v.stage = .Attack
	v.phase_inc = freq_hz / sample_rate
	v.gain = gain
	v.frames_rem = dur_frames
}

@(private = "file")
step_voice :: proc "contextless" (v: ^Voice) -> f32 {
	switch v.stage {
	case .Idle:
		return 0.0
	case .Attack:
		v.env += ATTACK_STEP
		if v.env >= 1.0 {
			v.env = 1.0
			v.stage = .Sustain
		}
	case .Sustain:
		if v.frames_rem == 0 {
			v.stage = .Release
		}
		else {
			v.frames_rem -= 1
		}
	case .Release:
		v.env -= RELEASE_STEP
		if v.env <= 0.0 {
			v.env = 0.0
			v.stage = .Idle
			return 0.0
		}
	}

	sample := math.sin_f32(v.phase * math.TAU) * v.env * v.gain
	v.phase += v.phase_inc
	if v.phase >= 1.0 {
		v.phase -= 1.0
	}
	return sample
}

@(private = "file")
audio_callback :: proc "c" (userdata: rawptr, stream: [^]u8, byte_len: i32) {
	out := ([^]f32)(stream)
	frame_count := int(byte_len) / size_of(f32)
	m := (^Mixer)(userdata)

	if m == nil {
		for i in 0 ..< frame_count {
			out[i] = 0.0
		}
		return
	}

	for i in 0 ..< frame_count {
		if m.playing {
			for m.event_idx < len(m.events) && m.events[m.event_idx].start_frame <= m.frame_cursor {
				ev := m.events[m.event_idx]
				spawn_voice(m, ev.freq_hz, ev.dur_frames, ev.gain, f32(SAMPLE_RATE))
				m.event_idx += 1
			}
			m.frame_cursor += 1
			if m.event_idx >= len(m.events) && !any_voice_active(m) {
				m.playing = false
			}
		}

		sum: f32 = 0.0
		for &v in m.voices {
			if v.stage != .Idle {
				sum += step_voice(&v)
			}
		}
		out[i] = soft_clip(sum)
	}
}

create :: proc() -> (e: Engine, ok: bool) {
	if sdl.InitSubSystem({.AUDIO}) != 0 {
		fmt.eprintfln("SDL audio init failed: %s", sdl.GetError())
		return {}, false
	}

	mixer := new(Mixer)

	desired := sdl.AudioSpec {
		freq     = SAMPLE_RATE,
		format   = sdl.AUDIO_F32,
		channels = 1,
		samples  = BUFFER_FRAMES,
		callback = audio_callback,
		userdata = mixer,
	}

	obtained: sdl.AudioSpec
	dev := sdl.OpenAudioDevice(nil, false, &desired, &obtained, {})
	if dev == 0 {
		fmt.eprintfln("OpenAudioDevice failed: %s", sdl.GetError())
		free(mixer)
		sdl.QuitSubSystem({.AUDIO})
		return {}, false
	}

	sdl.PauseAudioDevice(dev, false)

	return Engine {
		dev         = dev,
		sample_rate = obtained.freq > 0 ? obtained.freq : SAMPLE_RATE,
		mixer       = mixer,
	}, true
}

destroy :: proc(e: ^Engine) {
	if e.dev != 0 {
		sdl.CloseAudioDevice(e.dev)
		e.dev = 0
	}
	if e.mixer != nil {
		delete(e.mixer.events)
		free(e.mixer)
		e.mixer = nil
	}
	sdl.QuitSubSystem({.AUDIO})
}

trigger_note :: proc(e: ^Engine, freq_hz: f32, dur_sec: f32, gain: f32 = DEFAULT_GAIN) {
	if e.dev == 0 || e.mixer == nil || freq_hz <= 0.0 || dur_sec <= 0.0 {
		return
	}
	sr := f32(e.sample_rate)
	dur_frames := max(u64(1), u64(dur_sec * sr))

	sdl.LockAudioDevice(e.dev)
	spawn_voice(e.mixer, freq_hz, dur_frames, gain, sr)
	sdl.UnlockAudioDevice(e.dev)
}

play_events :: proc(e: ^Engine, events: []Note_Event, start_frame: u64 = 0) {
	if e.dev == 0 || e.mixer == nil {
		return
	}

	owned := slice.clone(events)
	slice.sort_by(owned, proc(a, b: Note_Event) -> bool {
		return a.start_frame < b.start_frame
	})

	start_idx := 0
	for start_idx < len(owned) && owned[start_idx].start_frame < start_frame {
		start_idx += 1
	}

	old_events: []Note_Event
	sdl.LockAudioDevice(e.dev)
	old_events = e.mixer.events
	for &v in e.mixer.voices {
		if v.stage == .Attack || v.stage == .Sustain {
			v.stage = .Release
		}
	}
	e.mixer.events = owned
	e.mixer.event_idx = start_idx
	e.mixer.frame_cursor = start_frame
	e.mixer.playing = len(owned) > start_idx
	sdl.UnlockAudioDevice(e.dev)

	delete(old_events)
}

stop :: proc(e: ^Engine, hard: bool = false) {
	if e.dev == 0 || e.mixer == nil {
		return
	}

	sdl.LockAudioDevice(e.dev)
	e.mixer.playing = false
	for &v in e.mixer.voices {
		if hard {
			v.stage = .Idle
			v.env = 0.0
		}
		else if v.stage == .Attack || v.stage == .Sustain {
			v.stage = .Release
		}
	}
	sdl.UnlockAudioDevice(e.dev)
}

is_playing :: proc(e: ^Engine) -> bool {
	if e.dev == 0 || e.mixer == nil {
		return false
	}
	sdl.LockAudioDevice(e.dev)
	playing := e.mixer.playing
	sdl.UnlockAudioDevice(e.dev)
	return playing
}

current_frame :: proc(e: ^Engine) -> u64 {
	if e.dev == 0 || e.mixer == nil {
		return 0
	}
	sdl.LockAudioDevice(e.dev)
	frame := e.mixer.frame_cursor
	sdl.UnlockAudioDevice(e.dev)
	return frame
}



