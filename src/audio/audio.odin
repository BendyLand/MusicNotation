package audio

import "../shared"
import "core:fmt"
import "core:slice"
import "dsp"
import sdl "vendor:sdl2"

@(private = "file")
audio_callback :: proc "c" (userdata: rawptr, stream: [^]u8, byte_len: i32) {
	out := ([^]f32)(stream)
	frame_count := int(byte_len) / (CHANNELS * size_of(f32))
	m := (^Mixer)(userdata)

	if m == nil {
		sample_count := frame_count * CHANNELS
		for i in 0 ..< sample_count {
			out[i] = 0.0
		}
		return
	}

	for i in 0 ..< frame_count {
		l, r := mixer_step_frame(m)
		out[i * 2] = l
		out[i * 2 + 1] = r
	}
}

instrument_for_part_name :: proc "contextless" (name: string) -> Instrument {
	return shared.instrument_for_part_name(name)
}

create :: proc() -> (e: Engine, ok: bool) {
	if sdl.InitSubSystem({.AUDIO}) != 0 {
		fmt.eprintfln("SDL audio init failed: %s", sdl.GetError())
		return {}, false
	}

	mixer := new(Mixer)
	mixer.sample_rate = f32(SAMPLE_RATE)
	mixer.rng_state = dsp.RNG_SEED_DEFAULT

	desired := sdl.AudioSpec {
		freq     = SAMPLE_RATE,
		format   = sdl.AUDIO_F32,
		channels = CHANNELS,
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

	actual_sr := obtained.freq > 0 ? obtained.freq : SAMPLE_RATE
	mixer.sample_rate = f32(actual_sr)
	dsp.reverb_init(&mixer.reverb, mixer.sample_rate)
	sdl.PauseAudioDevice(dev, false)

	return Engine {
		dev         = dev,
		sample_rate = actual_sr,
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
		delete(e.mixer.expr_events)
		free(e.mixer)
		e.mixer = nil
	}
	sdl.QuitSubSystem({.AUDIO})
}

play_events :: proc(
	e: ^Engine,
	events: []Note_Event,
	start_frame: u64 = 0,
	expr_events: []Expr_Event = nil,
) {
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

	owned_expr: []Expr_Event
	expr_start_idx := 0
	if len(expr_events) > 0 {
		owned_expr = slice.clone(expr_events)
		slice.sort_by(owned_expr, proc(a, b: Expr_Event) -> bool {
			return a.start_frame < b.start_frame
		})
		for expr_start_idx < len(owned_expr) && owned_expr[expr_start_idx].start_frame < start_frame {
			expr_start_idx += 1
		}
	}

	old_events: []Note_Event
	old_expr: []Expr_Event
	sdl.LockAudioDevice(e.dev)
	old_events = e.mixer.events
	old_expr = e.mixer.expr_events
	mixer_release_all(e.mixer, false)
	e.mixer.events = owned
	e.mixer.event_idx = start_idx
	e.mixer.expr_events = owned_expr
	e.mixer.expr_idx = expr_start_idx
	e.mixer.frame_cursor = start_frame
	e.mixer.playing = len(owned) > start_idx
	sdl.UnlockAudioDevice(e.dev)

	delete(old_events)
	delete(old_expr)
}

stop :: proc(e: ^Engine, hard: bool = false) {
	if e.dev == 0 || e.mixer == nil {
		return
	}

	sdl.LockAudioDevice(e.dev)
	e.mixer.playing = false
	mixer_release_all(e.mixer, hard)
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

trigger_note :: proc(
	e: ^Engine,
	freq_hz: f32,
	dur_sec: f32,
	gain: f32 = DEFAULT_GAIN,
	instrument: Instrument = .Sine,
	pan: f32 = 0.0,
	articulation: Articulation_Set = {},
) {
	if e.dev == 0 || e.mixer == nil || freq_hz <= 0.0 || dur_sec <= 0.0 {
		return
	}
	sr := f32(e.sample_rate)
	dur_frames := max(u64(1), u64(dur_sec * sr))

	sdl.LockAudioDevice(e.dev)
	mixer_spawn_voice(e.mixer, freq_hz, dur_frames, gain, instrument, pan, 0, articulation)
	sdl.UnlockAudioDevice(e.dev)
}
