package layer

import "core:fmt"
import "core:math"
import "core:math/linalg"
import gl "vendor:OpenGL"

@(private = "file")
VERT_SRC :: `#version 330 core
layout (location = 0) in vec2 a_pos;
layout (location = 1) in vec2 a_uv;
layout (location = 2) in vec4 a_color;
layout (location = 3) in float a_mode;

uniform mat4 u_proj;

out vec2 v_uv;
out vec4 v_color;
out float v_mode;

void main() {
	v_uv = a_uv;
	v_color = a_color;
	v_mode = a_mode;
	gl_Position = u_proj * vec4(a_pos, 0.0, 1.0);
}
`

@(private = "file")
FRAG_SRC :: `#version 330 core
in vec2 v_uv;
in vec4 v_color;
in float v_mode;

uniform sampler2D u_atlas;

out vec4 frag_color;

void main() {
	if (v_mode > 0.5) {
		float alpha = texture(u_atlas, v_uv).r;
		if (alpha <= 0.001) {
			discard;
		}
		frag_color = vec4(v_color.rgb, v_color.a * alpha);
	}
	else {
		frag_color = v_color;
	}
}
`

renderer_init :: proc() -> (r: Renderer, ok: bool) {
	program, shader_ok := gl.load_shaders_source(VERT_SRC, FRAG_SRC)
	if !shader_ok {
		fmt.eprintln("Failed to compile 2D shader program")
		return {}, false
	}

	r.program = program
	r.proj_loc = gl.GetUniformLocation(r.program, "u_proj")
	r.atlas_loc = gl.GetUniformLocation(r.program, "u_atlas")

	gl.GenVertexArrays(1, &r.vao)
	gl.GenBuffers(1, &r.vbo)

	gl.BindVertexArray(r.vao)
	gl.BindBuffer(gl.ARRAY_BUFFER, r.vbo)

	gl.EnableVertexAttribArray(0)
	gl.VertexAttribPointer(0, 2, gl.FLOAT, gl.FALSE, size_of(Vertex), offset_of(Vertex, pos))

	gl.EnableVertexAttribArray(1)
	gl.VertexAttribPointer(1, 2, gl.FLOAT, gl.FALSE, size_of(Vertex), offset_of(Vertex, uv))

	gl.EnableVertexAttribArray(2)
	gl.VertexAttribPointer(2, 4, gl.FLOAT, gl.FALSE, size_of(Vertex), offset_of(Vertex, color))

	gl.EnableVertexAttribArray(3)
	gl.VertexAttribPointer(3, 1, gl.FLOAT, gl.FALSE, size_of(Vertex), offset_of(Vertex, mode))

	gl.BindVertexArray(0)

	white_px := [1]u8{255}
	gl.GenTextures(1, &r.blank_tex)
	gl.BindTexture(gl.TEXTURE_2D, r.blank_tex)
	gl.PixelStorei(gl.UNPACK_ALIGNMENT, 1)
	gl.TexImage2D(gl.TEXTURE_2D, 0, gl.R8, 1, 1, 0, gl.RED, gl.UNSIGNED_BYTE, &white_px[0])
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE)
	gl.BindTexture(gl.TEXTURE_2D, 0)

	gl.Disable(gl.DEPTH_TEST)
	gl.Enable(gl.BLEND)
	gl.BlendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA)

	return r, true
}

renderer_destroy :: proc(r: ^Renderer) {
	for &l in r.layers {
		delete(l.verts)
	}
	if r.blank_tex != 0 {
		gl.DeleteTextures(1, &r.blank_tex)
		r.blank_tex = 0
	}
	gl.DeleteBuffers(1, &r.vbo)
	gl.DeleteVertexArrays(1, &r.vao)
	gl.DeleteProgram(r.program)
}

renderer_begin_frame :: proc(r: ^Renderer) {
	for &l in r.layers[:r.layer_count] {
		clear(&l.verts)
	}
}

renderer_flush :: proc(r: ^Renderer, cam: Camera, win_w, win_h: f32) {
	if win_w <= 0 || win_h <= 0 {
		return
	}
	screen_proj := linalg.matrix_ortho3d_f32(0, win_w, win_h, 0, -1, 1)
	half_w := (win_w * 0.5) / cam.zoom
	half_h := (win_h * 0.5) / cam.zoom
	world_proj := linalg.matrix_ortho3d_f32(
		cam.pos.x - half_w,
		cam.pos.x + half_w,
		cam.pos.y + half_h,
		cam.pos.y - half_h,
		-1,
		1,
	)

	gl.Disable(gl.DEPTH_TEST)
	gl.Enable(gl.BLEND)
	gl.BlendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA)
	gl.UseProgram(r.program)
	gl.Uniform1i(r.atlas_loc, 0)
	gl.ActiveTexture(gl.TEXTURE0)
	gl.BindVertexArray(r.vao)
	gl.BindBuffer(gl.ARRAY_BUFFER, r.vbo)

	for &l in r.layers[:r.layer_count] {
		if !l.visible || len(l.verts) == 0 {
			continue
		}
		proj := l.space == .Screen ? screen_proj : world_proj
		gl.UniformMatrix4fv(r.proj_loc, 1, gl.FALSE, &proj[0, 0])
		gl.BufferData(
			gl.ARRAY_BUFFER,
			len(l.verts) * size_of(Vertex),
			raw_data(l.verts),
			gl.STREAM_DRAW,
		)

		run_start := 0
		cur_tex: u32 = 0
		vert_count := len(l.verts)
		for i := 0; i + 2 < vert_count; i += 3 {
			tri_tex := l.verts[i].tex
			if tri_tex != 0 {
				if cur_tex == 0 {
					cur_tex = tri_tex
				}
				else if tri_tex != cur_tex {
					gl.BindTexture(gl.TEXTURE_2D, cur_tex)
					gl.DrawArrays(gl.TRIANGLES, i32(run_start), i32(i - run_start))
					run_start = i
					cur_tex = tri_tex
				}
			}
		}
		if run_start < vert_count {
			gl.BindTexture(gl.TEXTURE_2D, cur_tex != 0 ? cur_tex : r.blank_tex)
			gl.DrawArrays(gl.TRIANGLES, i32(run_start), i32(vert_count - run_start))
		}
	}

	gl.BindTexture(gl.TEXTURE_2D, 0)
	gl.BindVertexArray(0)
	gl.UseProgram(0)
}

draw_rect_xywh :: proc(l: ^Layer, x, y, w, h: f32, color: [4]f32) {
	if l.pdf_cmds != nil {
		append(l.pdf_cmds, Pdf_Rect{x = x, y = y, w = w, h = h, color = color})
		return
	}
	x0 := x
	y0 := y
	x1 := x + w
	y1 := y + h
	append(
		&l.verts,
		Vertex{{x0, y0}, {0, 0}, color, 0.0, 0},
		Vertex{{x1, y0}, {0, 0}, color, 0.0, 0},
		Vertex{{x1, y1}, {0, 0}, color, 0.0, 0},
		Vertex{{x0, y0}, {0, 0}, color, 0.0, 0},
		Vertex{{x1, y1}, {0, 0}, color, 0.0, 0},
		Vertex{{x0, y1}, {0, 0}, color, 0.0, 0},
	)
}

draw_rect_bounds :: proc(l: ^Layer, r: Rect, color: [4]f32) {
	draw_rect_xywh(l, r.x, r.y, r.w, r.h, color)
}

draw_rect :: proc {
	draw_rect_xywh,
	draw_rect_bounds,
}

draw_rect_outline_xywh :: proc(l: ^Layer, x, y, w, h, thick: f32, color: [4]f32) {
	draw_rect(l, x, y, w, thick, color)
	draw_rect(l, x, y + h - thick, w, thick, color)
	draw_rect(l, x, y + thick, thick, max(0.0, h - thick * 2.0), color)
	draw_rect(l, x + w - thick, y + thick, thick, max(0.0, h - thick * 2.0), color)
}

draw_rect_outline_bounds :: proc(l: ^Layer, r: Rect, thick: f32, color: [4]f32) {
	draw_rect_outline_xywh(l, r.x, r.y, r.w, r.h, thick, color)
}

draw_rect_outline :: proc {
	draw_rect_outline_xywh,
	draw_rect_outline_bounds,
}

draw_line :: proc(l: ^Layer, x0, y0, x1, y1, thick: f32, color: [4]f32) {
	if thick <= 0.0 || color.a <= 0.0 {
		return
	}
	if l.pdf_cmds != nil {
		append(
			l.pdf_cmds,
			Pdf_Line{x0 = x0, y0 = y0, x1 = x1, y1 = y1, thick = thick, color = color},
		)
		return
	}
	dx := x1 - x0
	dy := y1 - y0
	seg_len := math.sqrt_f32(dx * dx + dy * dy)
	if seg_len <= 0.0001 {
		return
	}
	nx := (-dy / seg_len) * (thick * 0.5)
	ny := (dx / seg_len) * (thick * 0.5)
	p0 := [2]f32{x0 + nx, y0 + ny}
	p1 := [2]f32{x1 + nx, y1 + ny}
	p2 := [2]f32{x1 - nx, y1 - ny}
	p3 := [2]f32{x0 - nx, y0 - ny}
	append(
		&l.verts,
		Vertex{p0, {0, 0}, color, 0.0, 0},
		Vertex{p1, {0, 0}, color, 0.0, 0},
		Vertex{p2, {0, 0}, color, 0.0, 0},
		Vertex{p0, {0, 0}, color, 0.0, 0},
		Vertex{p2, {0, 0}, color, 0.0, 0},
		Vertex{p3, {0, 0}, color, 0.0, 0},
	)
}

draw_dashed_hline :: proc(
	l: ^Layer,
	x0, x1, y, thick, dash_w, gap_w: f32,
	color: [4]f32,
) {
	if x1 <= x0 || thick <= 0.0 {
		return
	}
	step := max(1.0, dash_w + gap_w)
	cur_x := x0
	top_y := y - thick * 0.5
	for cur_x < x1 {
		seg_w := min(dash_w, x1 - cur_x)
		if seg_w > 0.0 {
			draw_rect(l, cur_x, top_y, seg_w, thick, color)
		}
		cur_x += step
	}
}

@(private)
draw_dashed_vline :: proc(
	l: ^Layer,
	x, top_y, w, span_h, dash_h, gap_h: f32,
	color: [4]f32,
) {
	if w <= 0.0 || span_h <= 0.0 {
		return
	}
	step := max(1.0, dash_h + gap_h)
	end_y := top_y + span_h
	cur_y := top_y
	for cur_y < end_y {
		seg_h := min(dash_h, end_y - cur_y)
		if seg_h > 0.0 {
			draw_rect(l, x, cur_y, w, seg_h, color)
		}
		cur_y += step
	}
}

draw_glyph :: proc(
	l: ^Layer,
	atlas: ^Glyph_Atlas,
	cp: rune,
	origin_x, origin_y, em_size: f32,
	color: [4]f32,
) {
	if atlas == nil {
		return
	}
	if l.pdf_cmds != nil {
		append(
			l.pdf_cmds,
			Pdf_Glyph {
				font_bytes = atlas.font_bytes,
				cp = cp,
				origin_x = origin_x,
				origin_y = origin_y,
				em_size = em_size,
				color = color,
			},
		)
		return
	}

	g, ok := atlas.glyphs[cp]
	if !ok || atlas.tex == 0 || g.x1 <= g.x0 || g.y1 <= g.y0 {
		return
	}

	x0 := origin_x + g.x0 * em_size
	y0 := origin_y + g.y0 * em_size
	x1 := origin_x + g.x1 * em_size
	y1 := origin_y + g.y1 * em_size

	append(
		&l.verts,
		Vertex{{x0, y0}, {g.u0, g.v0}, color, 1.0, atlas.tex},
		Vertex{{x1, y0}, {g.u1, g.v0}, color, 1.0, atlas.tex},
		Vertex{{x1, y1}, {g.u1, g.v1}, color, 1.0, atlas.tex},
		Vertex{{x0, y0}, {g.u0, g.v0}, color, 1.0, atlas.tex},
		Vertex{{x1, y1}, {g.u1, g.v1}, color, 1.0, atlas.tex},
		Vertex{{x0, y1}, {g.u0, g.v1}, color, 1.0, atlas.tex},
	)
}

draw_glyph_centered :: proc(
	l: ^Layer,
	atlas: ^Glyph_Atlas,
	cp: rune,
	cx, cy, em_size: f32,
	color: [4]f32,
) {
	if atlas == nil {
		return
	}
	if g, ok := atlas.glyphs[cp]; ok && g.x1 > g.x0 {
		ox := cx - (g.x0 + g.x1) * 0.5 * em_size
		oy := cy - (g.y0 + g.y1) * 0.5 * em_size
		draw_glyph(l, atlas, cp, ox, oy, em_size, color)
		return
	}
	adv := glyph_advance(atlas, cp, em_size)
	draw_glyph(l, atlas, cp, cx - adv * 0.5, cy, em_size, color)
}

draw_pages :: proc(
	l: ^Layer,
	sheet_w, sheet_h, step_x, step_y: f32,
	sheet_count: int,
) {
	for p in 0 ..< max(1, sheet_count) {
		px := f32(p) * step_x
		py := f32(p) * step_y
		draw_rect(l, px + 6.0, py + 8.0, sheet_w, sheet_h, {0.0, 0.0, 0.0, 0.28})
		draw_rect(l, px, py, sheet_w, sheet_h, {0.98, 0.97, 0.94, 1.0})
	}
}

draw_page :: proc(l: ^Layer, page: Page_Setup, page_count: int) {
	draw_pages(l, page.width_pt, page.height_pt, 0.0, page.height_pt + PAGE_GAP_PT, page_count)
}

draw_int :: proc(l: ^Layer, value: int, x, y, pixel_size: f32, color: [4]f32) {
	buf: [16]int
	count := format_int_glyphs(value, &buf)
	cursor_x := x
	for i in 0 ..< count {
		glyph := DIGIT_GLYPHS[buf[i]]
		for row in 0 ..< 5 {
			bits := glyph[row]
			for col in 0 ..< 3 {
				if (bits & (1 << u8(2 - col))) != 0 {
					draw_rect(
						l,
						cursor_x + f32(col) * pixel_size,
						y + f32(row) * pixel_size,
						pixel_size,
						pixel_size,
						color,
					)
				}
			}
		}
		cursor_x += 4.0 * pixel_size
	}
}

draw_text :: proc(
	l: ^Layer,
	atlas: ^Glyph_Atlas,
	text: string,
	x, baseline_y, em_size: f32,
	color: [4]f32,
) {
	if atlas == nil || len(text) == 0 {
		return
	}
	cursor_x := x
	for cp in text {
		draw_glyph(l, atlas, cp, cursor_x, baseline_y, em_size, color)
		cursor_x += glyph_advance(atlas, cp, em_size)
	}
}

draw_text_clipped :: proc(
	l: ^Layer,
	atlas: ^Glyph_Atlas,
	text: string,
	x, baseline_y, max_w, em_size: f32,
	color: [4]f32,
) {
	if atlas == nil || len(text) == 0 || max_w <= 0 {
		return
	}
	cursor_x := x
	for cp in text {
		adv := glyph_advance(atlas, cp, em_size)
		if cursor_x + adv > x + max_w {
			break
		}
		draw_glyph(l, atlas, cp, cursor_x, baseline_y, em_size, color)
		cursor_x += adv
	}
}

draw_text_centered :: proc(
	l: ^Layer,
	atlas: ^Glyph_Atlas,
	text: string,
	r: Rect,
	em_size: f32,
	color: [4]f32,
) {
	tw := measure_text(atlas, text, em_size)
	tx := r.x + (r.w - tw) * 0.5
	ty := text_baseline_in_rect(atlas, r, em_size)
	draw_text(l, atlas, text, tx, ty, em_size, color)
}
