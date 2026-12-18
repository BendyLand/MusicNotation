package shared

DEFAULT_BPM  :: f32(120.0)
DEFAULT_GAIN :: f32(0.14)
A4_HZ        :: f32(440.0)
A4_MIDI      :: 69
C4_HZ        :: f32(261.625565)

// Zero value (.Sine) preserves pure-sine behavior for default-initialized Note_Event literals.
Instrument :: enum u8 {
	Sine,
	Piano,
	Harpsichord,
	Guitar,
	Harp,
	Pizzicato,
	Mallet,
	Brass,
	Flute,
	Clarinet,
	Oboe,
	Strings,
	Choir,
}

// Part sound selection stored in Score models (.Auto infers Instrument from the part name).
Sound_Kind :: enum u8 {
	Auto,
	Sine,
	Piano,
	Harpsichord,
	Guitar,
	Harp,
	Pizzicato,
	Mallet,
	Brass,
	Flute,
	Clarinet,
	Oboe,
	Strings,
	Choir,
}

Articulation :: enum u8 {
	Legato,
	Portamento,
	Staccato,
	Accent,
}

Articulation_Set :: bit_set[Articulation; u8]
