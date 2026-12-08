package layer

import "../theory"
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

draw_beam_segment :: proc(l: ^Layer, x0, y0, x1, y1, thick: f32, color: [4]f32) {
	if thick <= 0.0 || x1 <= x0 || color.a <= 0.0 {
		return
	}
	if l.pdf_cmds != nil {
		append(
			l.pdf_cmds,
			Pdf_Beam{x0 = x0, y0 = y0, x1 = x1, y1 = y1, thick = thick, color = color},
		)
		return
	}
	p0 := [2]f32{x0, y0}
	p1 := [2]f32{x1, y1}
	p2 := [2]f32{x1, y1 + thick}
	p3 := [2]f32{x0, y0 + thick}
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

draw_hairpin :: proc(
	l: ^Layer,
	is_dim: bool,
	x0, x1, cy, left_open, right_open, thick: f32,
	color: [4]f32,
) {
	if x1 <= x0 + 0.5 || thick <= 0.0 {
		return
	}
	l_off := is_dim ? right_open : left_open
	r_off := is_dim ? left_open : right_open
	draw_line(l, x0, cy - l_off, x1, cy - r_off, thick, color)
	draw_line(l, x0, cy + l_off, x1, cy + r_off, thick, color)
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

draw_page :: proc(l: ^Layer, page: Page_Setup, page_count: int) {
	page_step_y := page.height_pt + PAGE_GAP_PT
	for p in 0 ..< max(1, page_count) {
		py := f32(p) * page_step_y
		draw_rect(l, 6, py + 8, page.width_pt, page.height_pt, {0.0, 0.0, 0.0, 0.28})
		draw_rect(l, 0, py, page.width_pt, page.height_pt, {0.98, 0.97, 0.94, 1.0})
	}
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

draw_clef :: proc(
	l: ^Layer,
	atlas: ^Glyph_Atlas,
	clef: theory.Clef,
	x, top_center_y, space, em_size: f32,
	color: [4]f32,
) {
	@(static, rodata)
	clef_offsets := [theory.Clef]f32 {
		.Treble     = 3.0,
		.Treble_8vb = 3.0,
		.Bass       = 1.0,
		.Alto       = 2.0,
		.Tenor      = 1.0,
	}
	y := top_center_y + clef_offsets[clef] * space
	draw_glyph(l, atlas, theory.clef_glyph(clef), x, y, em_size, color)
}

draw_key_sig :: proc(
	l: ^Layer,
	atlas: ^Glyph_Atlas,
	clef: theory.Clef,
	fifths: i8,
	start_x, top_center_y, space, em_size: f32,
	color: [4]f32,
) -> f32 {
	@(static, rodata)
	sharp_steps := [theory.Clef][7]int {
		.Treble     = {0, 3, -1, 2, 5, 1, 4},
		.Treble_8vb = {0, 3, -1, 2, 5, 1, 4},
		.Bass       = {2, 5, 1, 4, 7, 3, 6},
		.Alto       = {1, 4, 0, 3, 6, 2, 5},
		.Tenor      = {6, 2, 5, 1, 4, 0, 3},
	}
	@(static, rodata)
	flat_steps := [theory.Clef][7]int {
		.Treble     = {4, 1, 5, 2, 6, 3, 7},
		.Treble_8vb = {4, 1, 5, 2, 6, 3, 7},
		.Bass       = {6, 3, 7, 4, 8, 5, 9},
		.Alto       = {5, 2, 6, 3, 7, 4, 8},
		.Tenor      = {3, 0, 4, 1, 5, 2, 6},
	}
	x := start_x
	count := min(abs(int(fifths)), 7)
	cp := fifths > 0 ? theory.SMUFL_ACCIDENTAL_SHARP : theory.SMUFL_ACCIDENTAL_FLAT
	steps := fifths > 0 ? sharp_steps[clef] : flat_steps[clef]
	for i in 0 ..< count {
		y := top_center_y + f32(steps[i]) * (space * 0.5)
		draw_glyph(l, atlas, cp, x, y, em_size, color)
		x += space * 1.05
	}
	return x
}

draw_rest :: proc(
	l: ^Layer,
	atlas: ^Glyph_Atlas,
	kind: theory.Note_Kind,
	dots: int,
	cx, top_center_y, space, em_size: f32,
	color: [4]f32,
) {
	cp := theory.rest_glyph(kind)
	ry := top_center_y + (kind == .Whole ? f32(1.0) : f32(2.0)) * space
	rw := glyph_advance(atlas, cp, em_size)
	rx := cx - rw * 0.5
	draw_glyph(l, atlas, cp, rx, ry, em_size, color)
	if dots > 0 {
		dot_y := top_center_y + 1.5 * space
		for d in 0 ..< dots {
			dot_x := rx + rw + space * (0.35 + f32(d) * 0.55)
			draw_glyph(l, atlas, theory.SMUFL_AUGMENTATION_DOT, dot_x, dot_y, em_size, color)
		}
	}
}

draw_note_symbol :: proc(
	l: ^Layer,
	atlas: ^Glyph_Atlas,
	kind: theory.Note_Kind,
	stem_up: bool,
	cx, cy, space: f32,
	color: [4]f32,
	dots: int = 0,
	on_line: bool = false,
	artic: theory.Articulation_Kind = .None,
) {
	em_size := space * 4.0
	head_cp := theory.notehead_glyph(kind)
	head_w := glyph_advance(atlas, head_cp, em_size)
	head_x := cx - head_w * 0.5
	draw_glyph(l, atlas, head_cp, head_x, cy, em_size, color)
	if dots > 0 {
		dot_y := on_line ? cy - space * 0.5 : cy
		for d in 0 ..< dots {
			dot_x := head_x + head_w + space * (0.35 + f32(d) * 0.55)
			draw_glyph(l, atlas, theory.SMUFL_AUGMENTATION_DOT, dot_x, dot_y, em_size, color)
		}
	}
	if kind != .Whole {
		stem_thick := max(0.7, space * 0.12)
		stem_len := space * 3.5
		stem_x: f32
		stem_top, stem_bot: f32
		if stem_up {
			stem_x = head_x + head_w - stem_thick
			stem_bot = cy - space * 0.14
			stem_top = cy - stem_len
		}
		else {
			stem_x = head_x
			stem_top = cy + space * 0.14
			stem_bot = cy + stem_len
		}
		draw_rect(l, stem_x, stem_top, stem_thick, stem_bot - stem_top, color)
		if flag_cp, has_flag := theory.flag_glyph(kind, stem_up); has_flag {
			tip_y := stem_up ? stem_top : stem_bot
			draw_glyph(l, atlas, flag_cp, stem_x, tip_y, em_size, color)
		}
	}
	if cp, has_cp := theory.articulation_glyph(artic, !stem_up); has_cp {
		g, has_g := atlas.glyphs[cp]
		has_box := has_g && g.x1 > g.x0 && g.y1 > g.y0
		ox := has_box ? (cx - (g.x0 + g.x1) * 0.5 * em_size) : (cx - glyph_advance(atlas, cp, em_size) * 0.5)
		oy: f32
		if !stem_up {
			target_bot := cy - space * 0.90
			oy = has_box ? (target_bot - g.y1 * em_size) : (target_bot - space * 0.35)
		}
		else {
			target_top := cy + space * 0.90
			oy = has_box ? (target_top - g.y0 * em_size) : (target_top + space * 0.35)
		}
		draw_glyph(l, atlas, cp, ox, oy, em_size, color)
	}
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

draw_layer_badge :: proc(l: ^Layer, layer_idx: int, mouse: [2]f32, win_w, win_h: f32) {
	pixel_size: f32 = 3.0
	pad_x: f32 = 8.0
	pad_y: f32 = 6.0
	num_w, num_h := measure_int(layer_idx, pixel_size)
	box_w := num_w + pad_x * 2.0
	box_h := num_h + pad_y * 2.0
	x := clamp(mouse.x + 14.0, 4.0, max(4.0, win_w - box_w - 4.0))
	y := clamp(mouse.y + 14.0, 4.0, max(4.0, win_h - box_h - 4.0))
	draw_rect(l, x - 1.0, y - 1.0, box_w + 2.0, box_h + 2.0, {0.35, 0.60, 1.0, 0.85})
	draw_rect(l, x, y, box_w, box_h, {0.10, 0.11, 0.14, 0.94})
	draw_int(l, layer_idx, x + pad_x, y + pad_y, pixel_size, {0.95, 0.96, 0.98, 1.0})
}

draw_time_num :: proc(
	l: ^Layer,
	atlas: ^Glyph_Atlas,
	n: i32,
	cx, cy, em_size: f32,
	color: [4]f32,
) {
	digits: [8]i32
	count := 0
	v := n
	if v <= 0 {
		digits[0] = 0
		count = 1
	}
	else {
		for v > 0 && count < len(digits) {
			digits[count] = v % 10
			v /= 10
			count += 1
		}
	}
	total_w := measure_time_num(atlas, n, em_size)
	x := cx - total_w * 0.5
	for i := count - 1; i >= 0; i -= 1 {
		cp := theory.SMUFL_TIME_SIG_0 + rune(digits[i])
		draw_glyph(l, atlas, cp, x, cy, em_size, color)
		x += glyph_advance(atlas, cp, em_size)
	}
}

draw_ledger_lines_range :: proc(
	l: ^Layer,
	cx, top_center_y: f32,
	min_step, max_step: int,
	head_w, space, line_thick: f32,
	color: [4]f32,
) {
	ledger_w := head_w + space * 0.75
	ledger_thick := line_thick * 1.15
	x := cx - ledger_w * 0.5
	for st := -2; st >= min_step; st -= 2 {
		ly := top_center_y + f32(st) * (space * 0.5) - ledger_thick * 0.5
		draw_rect(l, x, ly, ledger_w, ledger_thick, color)
	}
	for st := 10; st <= max_step; st += 2 {
		ly := top_center_y + f32(st) * (space * 0.5) - ledger_thick * 0.5
		draw_rect(l, x, ly, ledger_w, ledger_thick, color)
	}
}

draw_ledger_lines_step :: proc(
	l: ^Layer,
	cx, top_center_y: f32,
	staff_step: int,
	head_w, space, line_thick: f32,
	color: [4]f32,
) {
	draw_ledger_lines_range(l, cx, top_center_y, staff_step, staff_step, head_w, space, line_thick, color)
}

draw_ledger_lines :: proc {
	draw_ledger_lines_range,
	draw_ledger_lines_step,
}

draw_time_sig :: proc(
	l: ^Layer,
	atlas: ^Glyph_Atlas,
	ts: theory.Rational,
	x, top_center_y, space, em_size: f32,
	color: [4]f32,
) {
	num_w := measure_time_num(atlas, ts.num, em_size)
	den_w := measure_time_num(atlas, ts.den, em_size)
	cx := x + max(num_w, den_w) * 0.5
	draw_time_num(l, atlas, ts.num, cx, top_center_y + 1.0 * space, em_size, color)
	draw_time_num(l, atlas, ts.den, cx, top_center_y + 3.0 * space, em_size, color)
}

@(private = "file")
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

draw_barline_strokes :: proc(
	l: ^Layer,
	style: theory.Barline_Style,
	left_x, top_y, span_h, space: f32,
	color: [4]f32,
) {
	w0, w1, w2, gap_w, dot_span, is_dashed, dots_left, _ := theory.barline_spec(style, space)
	if w0 <= 0.0 || span_h <= 0.0 {
		return
	}
	cur_x := left_x + (dots_left ? dot_span : 0.0)
	if is_dashed {
		draw_dashed_vline(
			l,
			cur_x,
			top_y,
			w0,
			span_h,
			max(1.6, space * 0.68),
			max(1.1, space * 0.44),
			color,
		)
	}
	else {
		draw_rect(l, cur_x, top_y, w0, span_h, color)
	}
	cur_x += w0
	if w1 > 0.0 {
		cur_x += gap_w
		draw_rect(l, cur_x, top_y, w1, span_h, color)
		cur_x += w1
	}
	if w2 > 0.0 {
		cur_x += gap_w
		draw_rect(l, cur_x, top_y, w2, span_h, color)
	}
}

draw_barline_dots :: proc(
	l: ^Layer,
	atlas: ^Glyph_Atlas,
	style: theory.Barline_Style,
	left_x, top_center_y, space, em_size: f32,
	color: [4]f32,
) {
	w0, w1, w2, gap_w, dot_span, _, dots_left, dots_right := theory.barline_spec(style, space)
	if (!dots_left && !dots_right) || atlas == nil || w0 <= 0.0 {
		return
	}
	strokes_x0 := left_x + (dots_left ? dot_span : 0.0)
	strokes_w := w0 + (w1 > 0.0 ? (gap_w + w1) : 0.0) + (w2 > 0.0 ? (gap_w + w2) : 0.0)
	dot_w := max(space * 0.36, glyph_advance(atlas, theory.SMUFL_AUGMENTATION_DOT, em_size))
	y1 := top_center_y + 1.5 * space
	y2 := top_center_y + 2.5 * space
	if dots_left {
		dx := strokes_x0 - space * 0.42 - dot_w
		draw_glyph(l, atlas, theory.SMUFL_AUGMENTATION_DOT, dx, y1, em_size, color)
		draw_glyph(l, atlas, theory.SMUFL_AUGMENTATION_DOT, dx, y2, em_size, color)
	}
	if dots_right {
		dx := strokes_x0 + strokes_w + space * 0.42
		draw_glyph(l, atlas, theory.SMUFL_AUGMENTATION_DOT, dx, y1, em_size, color)
		draw_glyph(l, atlas, theory.SMUFL_AUGMENTATION_DOT, dx, y2, em_size, color)
	}
}

draw_barline_icon :: proc(
	l: ^Layer,
	style: theory.Barline_Style,
	cx, top_y, h: f32,
	color: [4]f32,
) {
	if h <= 0.0 {
		return
	}
	if style == .Invisible {
		faint := [4]f32{color.r, color.g, color.b, color.a * 0.42}
		draw_dashed_vline(l, cx - 0.6, top_y, 1.2, h, max(1.6, h * 0.16), max(1.6, h * 0.18), faint)
		return
	}
	unit := max(2.8, h * 0.24)
	w0, w1, w2, gap_w, _, is_dashed, dots_left, dots_right := theory.barline_spec(style, unit)
	dot_sz := max(1.9, unit * 0.44)
	dot_pad := unit * 0.38
	dot_extra := dot_pad + dot_sz
	strokes_w := w0 + (w1 > 0.0 ? (gap_w + w1) : 0.0) + (w2 > 0.0 ? (gap_w + w2) : 0.0)
	total_w := strokes_w + (dots_left ? dot_extra : 0.0) + (dots_right ? dot_extra : 0.0)
	left_x := cx - total_w * 0.5
	strokes_x0 := left_x + (dots_left ? dot_extra : 0.0)

	cur_x := strokes_x0
	if is_dashed {
		draw_dashed_vline(l, cur_x, top_y, w0, h, max(2.0, h * 0.22), max(1.5, h * 0.16), color)
	}
	else {
		draw_rect(l, cur_x, top_y, w0, h, color)
	}
	cur_x += w0
	if w1 > 0.0 {
		cur_x += gap_w
		draw_rect(l, cur_x, top_y, w1, h, color)
		cur_x += w1
	}
	if w2 > 0.0 {
		cur_x += gap_w
		draw_rect(l, cur_x, top_y, w2, h, color)
		cur_x += w2
	}

	y1 := top_y + h * 0.375 - dot_sz * 0.5
	y2 := top_y + h * 0.625 - dot_sz * 0.5
	if dots_left {
		dx := strokes_x0 - dot_pad - dot_sz
		draw_rect(l, dx, y1, dot_sz, dot_sz, color)
		draw_rect(l, dx, y2, dot_sz, dot_sz, color)
	}
	if dots_right {
		dx := cur_x + dot_pad
		draw_rect(l, dx, y1, dot_sz, dot_sz, color)
		draw_rect(l, dx, y2, dot_sz, dot_sz, color)
	}
}

draw_dynamic_icon :: proc(
	l: ^Layer,
	music_atlas: ^Glyph_Atlas,
	italic_atlas: ^Glyph_Atlas,
	kind: theory.Dynamic_Kind,
	r: Rect,
	color: [4]f32,
) {
	cx := r.x + r.w * 0.5
	cy := r.y + r.h * 0.5
	if cp, has_cp := theory.dynamic_glyph(kind); has_cp {
		em: f32 = (kind == .PPP || kind == .FFF) ? 24.0 : 28.0
		draw_glyph_centered(l, music_atlas, cp, cx, cy, em, color)
		return
	}
	if theory.dynamic_is_hairpin(kind) {
		pad_x: f32 = 8.0
		draw_hairpin(
			l,
			kind == .Hairpin_Dim,
			r.x + pad_x,
			r.x + r.w - pad_x,
			cy,
			0.0,
			5.5,
			1.5,
			color,
		)
		return
	}
	label := theory.dynamic_written_text(kind)
	if len(label) > 0 && italic_atlas != nil {
		em: f32 = kind == .Written_Decresc ? 10.5 : 12.0
		draw_text_centered(l, italic_atlas, label, r, em, color)
	}
}

draw_articulation :: proc(
	l: ^Layer,
	atlas: ^Glyph_Atlas,
	kind: theory.Articulation_Kind,
	min_step, max_step: int,
	stem_up: bool,
	cx, top_center_y, space, em_size: f32,
	color: [4]f32,
) {
	if cp, ox, oy, _, _, ok := articulation_placement(
		atlas,
		kind,
		min_step,
		max_step,
		stem_up,
		cx,
		top_center_y,
		space,
		em_size,
	); ok {
		draw_glyph(l, atlas, cp, ox, oy, em_size, color)
	}
}

draw_articulation_icon :: proc(
	l: ^Layer,
	music_atlas: ^Glyph_Atlas,
	kind: theory.Articulation_Kind,
	r: Rect,
	color: [4]f32,
	compact: bool = false,
) {
	cx := r.x + r.w * 0.5
	if compact {
		// Toolbar button icon: prominent centered articulation mark over a subtle notehead
		cp, has_cp := theory.articulation_glyph(kind, true)
		if !has_cp {
			cp = theory.SMUFL_ARTIC_ACCENT_ABOVE
		}
		art_em: f32 = theory.articulation_always_outside_staff(kind) ? 18.5 : 22.0
		draw_glyph_centered(l, music_atlas, cp, cx - 1.2, r.y + r.h * 0.34, art_em, color)
		head_em: f32 = 12.5
		note_col := [4]f32{color.r, color.g, color.b, color.a * 0.80}
		draw_glyph_centered(
			l,
			music_atlas,
			theory.SMUFL_NOTEHEAD_BLACK,
			cx - 1.2,
			r.y + r.h * 0.72,
			head_em,
			note_col,
		)
		return
	}

	// Picker grid tile icon: miniature stem-down notehead at bottom with SMuFL articulation above
	cp, has_cp := theory.articulation_glyph(kind, true)
	if !has_cp {
		return
	}
	art_em: f32 = 24.0
	is_two_part :=
		kind == .Tenuto_Staccato ||
		kind == .Accent_Staccato ||
		kind == .Marcato_Staccato ||
		kind == .Tenuto_Accent ||
		kind == .Marcato_Tenuto
	art_cy := is_two_part ? (r.y + r.h * 0.31) : (r.y + r.h * 0.34)
	draw_glyph_centered(l, music_atlas, cp, cx, art_cy, art_em, color)

	note_col := [4]f32{color.r, color.g, color.b, color.a * 0.62}
	note_cy := r.y + r.h * 0.70
	head_em: f32 = 14.5
	head_w := max(4.2, glyph_advance(music_atlas, theory.SMUFL_NOTEHEAD_BLACK, head_em))
	draw_glyph_centered(l, music_atlas, theory.SMUFL_NOTEHEAD_BLACK, cx, note_cy, head_em, note_col)
	draw_rect(l, cx - head_w * 0.5, note_cy, 1.1, r.y + r.h - 3.5 - note_cy, note_col)
}

draw_entry :: proc(
	l: ^Layer,
	atlas: ^Glyph_Atlas,
	entry: ^theory.Entry,
	clef: theory.Clef,
	bar_acc: ^theory.Bar_Accidental_State,
	cx, top_center_y, space, line_thick, em_size: f32,
	color: [4]f32,
	diatonic_delta: int = 0,
	chromatic_delta: int = 0,
	beamed: bool = false,
	beam_stem_x: f32 = 0.0,
	beam_stem_top: f32 = 0.0,
	beam_stem_bot: f32 = 0.0,
	beam_stem_thick: f32 = 0.0,
	beam_stem_up: bool = false,
) {
	kind, dots := theory.classify_duration(entry.duration)
	if len(entry.notes) == 0 {
		draw_rest(l, atlas, kind, dots, cx, top_center_y, space, em_size, color)
		return
	}
	min_step := max(int)
	max_step := min(int)
	for note in entry.notes {
		disp_p := theory.transpose_pitch(note.pitch, diatonic_delta, chromatic_delta)
		st := theory.pitch_to_staff_step(disp_p, clef)
		if st < min_step {min_step = st}
		if st > max_step {max_step = st}
	}
	head_cp := theory.notehead_glyph(kind)
	head_w := glyph_advance(atlas, head_cp, em_size)
	head_x := cx - head_w * 0.5
	stem_up, stem_x, stem_top, stem_bot, stem_thick := stem_geometry(
		min_step,
		max_step,
		head_x,
		head_w,
		top_center_y,
		space,
	)
	draw_ledger_lines(l, cx, top_center_y, min_step, max_step, head_w, space, line_thick, color)
	for note in entry.notes {
		disp_note := note
		disp_note.pitch = theory.transpose_pitch(note.pitch, diatonic_delta, chromatic_delta)
		st := theory.pitch_to_staff_step(disp_note.pitch, clef)
		cy := top_center_y + f32(st) * (space * 0.5)
		draw_glyph(l, atlas, head_cp, head_x, cy, em_size, color)
		if theory.should_draw_accidental(bar_acc, disp_note) {
			acc_cp := theory.accidental_glyph(disp_note.pitch.alter)
			acc_w := glyph_advance(atlas, acc_cp, em_size)
			draw_glyph(l, atlas, acc_cp, head_x - acc_w - space * 0.25, cy, em_size, color)
		}
		if dots > 0 {
			dot_y := (st % 2 == 0) ? cy - space * 0.5 : cy
			for d in 0 ..< dots {
				dot_x := head_x + head_w + space * (0.35 + f32(d) * 0.55)
				draw_glyph(l, atlas, theory.SMUFL_AUGMENTATION_DOT, dot_x, dot_y, em_size, color)
			}
		}
	}
	if kind != theory.Note_Kind.Whole {
		if beamed {
			if beam_stem_bot > beam_stem_top {
				draw_rect(
					l,
					beam_stem_x,
					beam_stem_top,
					beam_stem_thick,
					beam_stem_bot - beam_stem_top,
					color,
				)
			}
		}
		else {
			draw_rect(l, stem_x, stem_top, stem_thick, stem_bot - stem_top, color)
			if flag_cp, has_flag := theory.flag_glyph(kind, stem_up); has_flag {
				tip_y := stem_up ? stem_top : stem_bot
				draw_glyph(l, atlas, flag_cp, stem_x, tip_y, em_size, color)
			}
		}
	}
	if entry.articulation != .None {
		eff_stem_up := beamed ? beam_stem_up : stem_up
		draw_articulation(
			l,
			atlas,
			entry.articulation,
			min_step,
			max_step,
			eff_stem_up,
			cx,
			top_center_y,
			space,
			em_size,
			color,
		)
	}
}
