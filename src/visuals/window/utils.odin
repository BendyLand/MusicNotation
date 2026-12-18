package window

import "../layer"
import "core:strings"
import sdl "vendor:sdl2"

@(private = "file")
fallback_clipboard_buf: [layer.TEXT_BUF_MAX]u8
@(private = "file")
fallback_clipboard_len: int

compute_initial_size :: proc(target_w, target_h, min_w, min_h: i32) -> (w, h: i32) {
	usable: sdl.Rect
	if sdl.GetDisplayUsableBounds(0, &usable) != 0 {
		return target_w, target_h
	}
	max_h := max(i32(min_h), usable.h - 80)
	max_w := max(i32(min_w), usable.w - 80)
	scale := min(f32(1.0), f32(max_h) / f32(target_h), f32(max_w) / f32(target_w))
	return i32(f32(target_w) * scale), i32(f32(target_h) * scale)
}

ctrl_held :: proc() -> bool {
	return (sdl.GetModState() & sdl.KMOD_CTRL) != {}
}

shift_held :: proc() -> bool {
	return (sdl.GetModState() & sdl.KMOD_SHIFT) != {}
}

mouse_pos :: proc() -> [2]f32 {
	x, y: i32
	sdl.GetMouseState(&x, &y)
	return {f32(x), f32(y)}
}

left_mouse_down :: proc() -> bool {
	return (sdl.GetMouseState(nil, nil) & sdl.BUTTON_LMASK) != 0
}

set_cursor_visible :: proc(visible: bool) {
	target: i32 = visible ? 1 : 0
	if sdl.ShowCursor(-1) != target {
		sdl.ShowCursor(target)
	}
}

translate_mouse_button :: proc(btn: u8) -> Mouse_Button {
	switch btn {
	case sdl.BUTTON_LEFT:
		return .Left
	case sdl.BUTTON_MIDDLE:
		return .Middle
	case sdl.BUTTON_RIGHT:
		return .Right
	case:
		return .Unknown
	}
}

set_text_input :: proc(w: ^Window, active: bool) {
	if w.text_input_active == active {
		return
	}
	w.text_input_active = active
	if active {
		sdl.StartTextInput()
	}
	else {
		sdl.StopTextInput()
	}
}

set_clipboard_text :: proc(text: string) -> bool {
	n := min(len(text), len(fallback_clipboard_buf))
	copy(fallback_clipboard_buf[:n], text[:n])
	fallback_clipboard_len = n

	if sdl.WasInit({.VIDEO}) == {} {
		return true
	}
	if len(text) < 256 {
		buf: [256]u8
		copy(buf[:len(text)], text)
		buf[len(text)] = 0
		return sdl.SetClipboardText(cstring(&buf[0])) == 0
	}
	cstr := strings.clone_to_cstring(text)
	defer delete(cstr)
	return sdl.SetClipboardText(cstr) == 0
}

get_clipboard_text :: proc(dst: []u8) -> int {
	if len(dst) == 0 {
		return 0
	}
	if sdl.WasInit({.VIDEO}) == {} {
		n := min(fallback_clipboard_len, len(dst))
		copy(dst[:n], fallback_clipboard_buf[:n])
		return n
	}
	if !sdl.HasClipboardText() {
		return 0
	}
	raw := sdl.GetClipboardText()
	if raw == nil {
		return 0
	}
	defer sdl.free(rawptr(raw))
	s := string(raw)
	n := min(len(s), len(dst))
	copy(dst[:n], s[:n])
	return n
}
