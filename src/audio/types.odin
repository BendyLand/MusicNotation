package audio

import "dsp"
import "timbre"
import sdl "vendor:sdl2"

SAMPLE_RATE   :: 48000
CHANNELS      :: 2
BUFFER_FRAMES :: 512
MAX_VOICES    :: 32

DEFAULT_BPM  :: f32(120.0)
DEFAULT_GAIN :: timbre.DEFAULT_GAIN

Instrument :: timbre.Instrument

Note_Event :: struct {
	start_frame: u64,
	dur_frames:  u64,
	freq_hz:     f32,
	gain:        f32,
	pan:         f32, // [-1.0, 1.0]; zero-value 0.0 is dead center
	instrument:  Instrument,
}

// Heap-allocated so SDL's `userdata` pointer stays valid when `Engine` moves by value.
Mixer :: struct {
	voices:       [MAX_VOICES]dsp.Voice,
	reverb:       dsp.Stereo_Reverb,
	events:       []Note_Event,
	event_idx:    int,
	frame_cursor: u64,
	sample_rate:  f32,
	rng_state:    u32,
	playing:      bool,
}

Engine :: struct {
	dev:         sdl.AudioDeviceID,
	sample_rate: i32,
	mixer:       ^Mixer,
}
