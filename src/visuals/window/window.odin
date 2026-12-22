package window

import "../layer"
import "core:fmt"
import gl "vendor:OpenGL"
import sdl "vendor:sdl2"

@(private = "file")
sync_window_dimensions :: proc(w: ^Window) {
	qw, qh: i32
	sdl.GetWindowSize(w.handle, &qw, &qh)
	if qw > 0 && qh > 0 {
		w.win_w = qw
		w.win_h = qh
	}
	dw, dh: i32
	sdl.GL_GetDrawableSize(w.handle, &dw, &dh)
	if dw > 0 && dh > 0 {
		w.draw_w = dw
		w.draw_h = dh
	}
	else {
		w.draw_w = w.win_w
		w.draw_h = w.win_h
	}
}

begin_frame :: proc(w: ^Window, clear_color: [4]f32) {
	sync_window_dimensions(w)

	if w.draw_w > 0 && w.draw_h > 0 {
		gl.Viewport(0, 0, w.draw_w, w.draw_h)
	}
	gl.ClearColor(clear_color.r, clear_color.g, clear_color.b, clear_color.a)
	gl.Clear(gl.COLOR_BUFFER_BIT)

	layer.renderer_begin_frame(&w.renderer)
}

end_frame :: proc(w: ^Window, cam: layer.Camera) {
	layer.renderer_flush(&w.renderer, cam, f32(w.win_w), f32(w.win_h))
	sdl.GL_SwapWindow(w.handle)
}

create :: proc(
	title: cstring,
	target_w, target_h, min_w, min_h: i32,
) -> (
	w: Window,
	ok: bool,
) {
	if sdl.InitSubSystem({.VIDEO}) != 0 {
		fmt.eprintfln("SDL_InitSubSystem(VIDEO) failed: %s", sdl.GetError())
		return {}, false
	}
	sdl.GL_SetAttribute(.CONTEXT_MAJOR_VERSION, 3)
	sdl.GL_SetAttribute(.CONTEXT_MINOR_VERSION, 3)
	sdl.GL_SetAttribute(.CONTEXT_PROFILE_MASK, i32(sdl.GLprofile.CORE))
	sdl.GL_SetAttribute(.CONTEXT_FLAGS, i32(sdl.GLcontextFlag.FORWARD_COMPATIBLE_FLAG))
	sdl.GL_SetAttribute(.DOUBLEBUFFER, 1)
	sdl.GL_SetAttribute(.MULTISAMPLEBUFFERS, 1)
	sdl.GL_SetAttribute(.MULTISAMPLESAMPLES, 4)
	init_w, init_h := compute_initial_size(target_w, target_h, min_w, min_h)
	// Start at slightly smaller dummy dimensions first, then resize to the real page-sized
	// portrait dimensions right after initial Wayland/libdecor mapping so the compositor honors it.
	dummy_w := max(min_w, init_w - 32)
	dummy_h := max(min_h, init_h - 32)
	handle := sdl.CreateWindow(
		title,
		sdl.WINDOWPOS_CENTERED,
		sdl.WINDOWPOS_CENTERED,
		dummy_w,
		dummy_h,
		{.OPENGL, .RESIZABLE, .ALLOW_HIGHDPI, .HIDDEN},
	)
	if handle == nil {
		fmt.eprintfln("CreateWindow failed: %s", sdl.GetError())
		sdl.QuitSubSystem({.VIDEO})
		return {}, false
	}
	gl_ctx := sdl.GL_CreateContext(handle)
	if gl_ctx == nil {
		fmt.eprintfln("GL_CreateContext failed: %s", sdl.GetError())
		sdl.DestroyWindow(handle)
		sdl.QuitSubSystem({.VIDEO})
		return {}, false
	}
	sdl.GL_MakeCurrent(handle, gl_ctx)
	sdl.GL_SetSwapInterval(1)
	gl.load_up_to(3, 3, sdl.gl_set_proc_address)
	gl.Enable(gl.MULTISAMPLE)
	renderer, r_ok := layer.renderer_init()
	if !r_ok {
		sdl.GL_DeleteContext(gl_ctx)
		sdl.DestroyWindow(handle)
		sdl.QuitSubSystem({.VIDEO})
		return {}, false
	}
	sdl.StopTextInput()
	sdl.SetWindowMinimumSize(handle, min_w, min_h)
	w.handle = handle
	w.gl_ctx = gl_ctx
	w.renderer = renderer
	w.min_w = min_w
	w.min_h = min_h
	w.target_w = init_w
	w.target_h = init_h
	w.win_w = dummy_w
	w.win_h = dummy_h
	w.draw_w = dummy_w
	w.draw_h = dummy_h
	sync_window_dimensions(&w)
	return w, true
}

show :: proc(w: ^Window) {
	if w.handle == nil {
		return
	}
	sdl.ShowWindow(w.handle)
	sdl.PumpEvents()
	sync_window_dimensions(w)
	w.resize_stage = 1
	w.settle_frames = 16
}

@(private = "file")
step_startup_resize :: proc(w: ^Window) -> bool {
	if w.handle == nil || w.resize_stage == 0 {
		return false
	}
	if w.resize_stage == 1 {
		sdl.SetWindowMinimumSize(w.handle, w.target_w, w.target_h)
		sdl.SetWindowSize(w.handle, w.target_w, w.target_h)
		sdl.SetWindowPosition(w.handle, sdl.WINDOWPOS_CENTERED, sdl.WINDOWPOS_CENTERED)
		sdl.PumpEvents()
		sync_window_dimensions(w)
		w.resize_stage = 2
		w.settle_frames = max(w.settle_frames, 12)
		return true
	}
	if w.resize_stage == 2 && w.settle_frames <= 6 {
		sdl.SetWindowMinimumSize(w.handle, w.min_w, w.min_h)
		sdl.PumpEvents()
		sync_window_dimensions(w)
		w.resize_stage = 0
		w.settle_frames = max(w.settle_frames, 8)
		return true
	}
	return false
}

destroy :: proc(w: ^Window) {
	if w.text_input_active {
		sdl.StopTextInput()
		w.text_input_active = false
	}
	sdl.ShowCursor(1)
	delete(w.events)
	layer.renderer_destroy(&w.renderer)
	sdl.GL_DeleteContext(w.gl_ctx)
	sdl.DestroyWindow(w.handle)
	sdl.QuitSubSystem({.VIDEO})
}

wait_events :: proc(w: ^Window, timeout_ms: i32 = -1) -> ([]Event, bool) {
	clear(&w.events)
	did_step_resize := step_startup_resize(w)
	eff_timeout := timeout_ms
	if w.settle_frames > 0 && (eff_timeout < 0 || eff_timeout > 16) {
		eff_timeout = 16
	}
	ev: sdl.Event
	if eff_timeout < 0 {
		if !sdl.WaitEvent(&ev) {
			return nil, false
		}
	}
	else {
		if !sdl.WaitEventTimeout(&ev, eff_timeout) {
			was_settling := w.settle_frames > 0
			if was_settling {
				w.settle_frames -= 1
			}
			if did_step_resize || was_settling {
				sync_window_dimensions(w)
				append(&w.events, Event_Redraw{})
			}
			return w.events[:], true
		}
	}
	for {
		#partial switch ev.type {
		case .QUIT:
			append(&w.events, Event_Quit{})
		case .KEYDOWN:
			sc := ev.key.keysym.scancode
			if (sc == .LCTRL || sc == .RCTRL) && ev.key.repeat == 0 {
				append(&w.events, Event_Redraw{})
			}
			else {
				key := Key.Unknown
				#partial switch sc {
				case .ESCAPE:
					key = .Escape
				case .SPACE:
					key = .Space
				case .RETURN, .KP_ENTER:
					key = .Enter
				case .TAB:
					key = .Tab
				case .BACKSPACE:
					key = .Backspace
				case .DELETE:
					key = .Delete
				case .LEFT:
					key = .Left
				case .RIGHT:
					key = .Right
				case .UP:
					key = .Up
				case .DOWN:
					key = .Down
				case .HOME:
					key = .Home
				case .END:
					key = .End
				case .INSERT:
					key = .Insert
				case .NUM0:
					key = .Num_0
				case .NUM1:
					key = .Num_1
				case .NUM2:
					key = .Num_2
				case .NUM3:
					key = .Num_3
				case .NUM4:
					key = .Num_4
				case .NUM5:
					key = .Num_5
				case .NUM6:
					key = .Num_6
				case .A:
					key = .A
				case .B:
					key = .B
				case .C:
					key = .C
				case .D:
					key = .D
				case .V:
					key = .V
				case .W:
					key = .W
				case .X:
					key = .X
				case .Y:
					key = .Y
				case .Z:
					key = .Z
				case .R:
					key = .R
				case .S:
					key = .S
				case .T:
					key = .T
				case .E:
					key = .E
				case .P:
					key = .P
				case .N:
					key = .N
				case .M:
					key = .M
				case .L:
					key = .L
				case .U:
					key = .U
				case .MINUS:
					key = .Minus
				case .EQUALS:
					key = .Equals
				case .PERIOD, .KP_PERIOD:
					key = .Period
				}
				append(
					&w.events,
					Event_Key_Down {
						key    = key,
						ctrl   = ctrl_held(),
						shift  = shift_held(),
						repeat = ev.key.repeat != 0,
					},
				)
			}
		case .KEYUP:
			sc := ev.key.keysym.scancode
			if sc == .LCTRL || sc == .RCTRL {
				append(&w.events, Event_Redraw{})
			}
		case .TEXTINPUT:
			ti := Event_Text_Input{}
			for i in 0 ..< len(ev.text.text) {
				b := u8(ev.text.text[i])
				if b == 0 {
					break
				}
				ti.text[i] = b
				ti.len = i + 1
			}
			if ti.len > 0 {
				append(&w.events, ti)
			}
		case .MOUSEBUTTONDOWN:
			append(
				&w.events,
				Event_Mouse_Down {
					button = translate_mouse_button(ev.button.button),
					x      = ev.button.x,
					y      = ev.button.y,
					clicks = ev.button.clicks,
				},
			)
		case .MOUSEBUTTONUP:
			append(
				&w.events,
				Event_Mouse_Up {
					button = translate_mouse_button(ev.button.button),
					x      = ev.button.x,
					y      = ev.button.y,
				},
			)
		case .MOUSEMOTION:
			append(
				&w.events,
				Event_Mouse_Move {
					x  = ev.motion.x,
					y  = ev.motion.y,
					dx = ev.motion.xrel,
					dy = ev.motion.yrel,
				},
			)
		case .MOUSEWHEEL:
			wx := ev.wheel.x
			wy := ev.wheel.y
			if ev.wheel.direction == u32(sdl.MouseWheelDirection.FLIPPED) {
				wx = -wx
				wy = -wy
			}
			append(&w.events, Event_Mouse_Wheel{dx = wx, dy = wy})
		case .WINDOWEVENT:
			#partial switch ev.window.event {
			case .SHOWN,
			     .EXPOSED,
			     .MOVED,
			     .MAXIMIZED,
			     .RESTORED,
			     .ENTER,
			     .LEAVE,
			     .FOCUS_GAINED,
			     .FOCUS_LOST,
			     .TAKE_FOCUS:
				sync_window_dimensions(w)
				w.settle_frames = max(w.settle_frames, 4)
				append(&w.events, Event_Redraw{})
			case .RESIZED, .SIZE_CHANGED:
				if ev.window.data1 > 0 && ev.window.data2 > 0 {
					w.win_w = ev.window.data1
					w.win_h = ev.window.data2
				}
				sync_window_dimensions(w)
				w.settle_frames = max(w.settle_frames, 4)
				if ev.window.event == .SIZE_CHANGED {
					fmt.printfln(
						"Resized: %dx%d (drawable: %dx%d)",
						w.win_w,
						w.win_h,
						w.draw_w,
						w.draw_h,
					)
				}
				append(&w.events, Event_Redraw{})
			}
		}
		if !sdl.PollEvent(&ev) {
			break
		}
	}
	if did_step_resize || w.settle_frames > 0 {
		if w.settle_frames > 0 {
			w.settle_frames -= 1
		}
		has_redraw := false
		for queued in w.events {
			if _, is_r := queued.(Event_Redraw); is_r {
				has_redraw = true
				break
			}
		}
		if !has_redraw {
			append(&w.events, Event_Redraw{})
		}
	}
	return w.events[:], true
}

