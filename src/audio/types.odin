package audio

import sdl "vendor:sdl2"

SAMPLE_RATE   :: 48000
BUFFER_FRAMES :: 512
MAX_VOICES    :: 32

DEFAULT_BPM  :: f32(120.0)
DEFAULT_GAIN :: f32(0.14)

ATTACK_STEP  :: f32(1.0) / (0.004 * f32(SAMPLE_RATE)) // ~4 ms linear ramp up
RELEASE_STEP :: f32(1.0) / (0.015 * f32(SAMPLE_RATE)) // ~15 ms linear ramp down

Voice_Stage :: enum u8 {
	Idle,
	Attack,
	Sustain,
	Release,
}

Note_Event :: struct {
	start_frame: u64,
	dur_frames:  u64,
	freq_hz:     f32,
	gain:        f32,
}

Voice :: struct {
	stage:      Voice_Stage,
	phase:      f32,
	phase_inc:  f32,
	env:        f32,
	gain:       f32,
	frames_rem: u64,
}

// Heap-allocated so SDL's `userdata` pointer stays valid when `Engine` moves by value.
Mixer :: struct {
	voices:       [MAX_VOICES]Voice,
	events:       []Note_Event,
	event_idx:    int,
	frame_cursor: u64,
	playing:      bool,
}

Engine :: struct {
	dev:         sdl.AudioDeviceID,
	sample_rate: i32,
	mixer:       ^Mixer,
}


