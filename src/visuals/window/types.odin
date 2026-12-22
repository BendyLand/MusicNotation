package window

import "../layer"
import sdl "vendor:sdl2"

MIN_WIDTH     :: 320
MIN_HEIGHT    :: 240
TARGET_WIDTH  :: 800
TARGET_HEIGHT :: 900

Key :: enum {
	Unknown,
	Escape,
	Space,
	Enter,
	Tab,
	Backspace,
	Delete,
	Left,
	Right,
	Up,
	Down,
	Home,
	End,
	Insert,
	Num_0,
	Num_1,
	Num_2,
	Num_3,
	Num_4,
	Num_5,
	Num_6,
	A,
	B,
	C,
	D,
	V,
	W,
	X,
	Y,
	Z,
	R,
	S,
	T,
	E,
	P,
	N,
	M,
	L,
	U,
	Minus,
	Equals,
	Period,
}

Mouse_Button :: enum {
	Unknown,
	Left,
	Middle,
	Right,
}

Event_Quit :: struct {}
Event_Redraw :: struct {}

Event_Text_Input :: struct {
	text: [32]u8,
	len:  int,
}

Event_Mouse_Move :: struct {
	x, y:   i32,
	dx, dy: i32,
}

Event_Mouse_Wheel :: struct {
	dx, dy: i32,
}

Event_Key_Down :: struct {
	key:    Key,
	ctrl:   bool,
	shift:  bool,
	repeat: bool,
}

Event_Mouse_Down :: struct {
	button: Mouse_Button,
	x, y:   i32,
	clicks: u8,
}

Event_Mouse_Up :: struct {
	button: Mouse_Button,
	x, y:   i32,
}

Event :: union {
	Event_Quit,
	Event_Redraw,
	Event_Key_Down,
	Event_Text_Input,
	Event_Mouse_Down,
	Event_Mouse_Up,
	Event_Mouse_Move,
	Event_Mouse_Wheel,
}

Window :: struct {
	handle:             ^sdl.Window,
	gl_ctx:             sdl.GLContext,
	renderer:           layer.Renderer,
	min_w, min_h:       i32,
	target_w, target_h: i32,
	win_w, win_h:       i32,
	draw_w, draw_h:     i32,
	resize_stage:       int,
	settle_frames:      int,
	text_input_active:  bool,
	events:             [dynamic]Event,
}

Scene :: struct {
	window: ^Window,
}
