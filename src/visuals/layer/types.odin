package layer

MAX_LAYERS :: 32

LAYER_PAGE    :: 0
LAYER_SCORE   :: 1
LAYER_OVERLAY :: 2
LAYER_UI      :: 3

ATLAS_SIZE       :: 1024
ATLAS_EM_PX      :: f32(128.0)
TEXT_ATLAS_EM_PX :: f32(80.0)

MUSIC_FONT_PATH  :: "Bravura.otf"
TEXT_FONT_PATH   :: "liberation/LiberationMono-Regular.ttf"
ITALIC_FONT_PATH :: "liberation/LiberationSerif-Italic.ttf"

TOOLBAR_ROW_H :: f32(36.0)
TOOLBAR_H     :: TOOLBAR_ROW_H * 2.0
STATUS_H      :: f32(24.0)
PAGE_GAP_PT   :: f32(28.0)

CURVE_RIBBON_STEPS :: 20
TEXT_BUF_MAX       :: 128

DIGIT_GLYPHS := [11][5]u8 {
	{0b111, 0b101, 0b101, 0b101, 0b111}, // 0
	{0b010, 0b110, 0b010, 0b010, 0b111}, // 1
	{0b111, 0b001, 0b111, 0b100, 0b111}, // 2
	{0b111, 0b001, 0b111, 0b001, 0b111}, // 3
	{0b101, 0b101, 0b111, 0b001, 0b001}, // 4
	{0b111, 0b100, 0b111, 0b001, 0b111}, // 5
	{0b111, 0b100, 0b111, 0b101, 0b111}, // 6
	{0b111, 0b001, 0b001, 0b010, 0b010}, // 7
	{0b111, 0b101, 0b111, 0b101, 0b111}, // 8
	{0b111, 0b101, 0b111, 0b001, 0b111}, // 9
	{0b000, 0b000, 0b111, 0b000, 0b000}, // -
}

Rect :: struct {
	x, y, w, h: f32,
}

Camera :: struct {
	pos:  [2]f32, // World coordinate at the center of the viewport (in points)
	zoom: f32, // Pixels per world unit
}

Page_Setup :: struct {
	width_pt:       f32,
	height_pt:      f32,
	margin_top:     f32,
	margin_bottom:  f32,
	margin_left:    f32,
	margin_right:   f32,
	staff_space_pt: f32,
}

Text_Buf :: struct {
	buf: [TEXT_BUF_MAX]u8,
	len: int,
}

Glyph_Metrics :: struct {
	u0, v0, u1, v1: f32, // UV rect in atlas [0..1]
	x0, y0, x1, y1: f32, // Quad bounds relative to glyph origin in em units
	advance:        f32, // Horizontal advance in em units
}

Pdf_Rect :: struct {
	x, y, w, h: f32,
	color:      [4]f32,
}

Pdf_Line :: struct {
	x0, y0, x1, y1, thick: f32,
	color:                 [4]f32,
}

Pdf_Beam :: struct {
	x0, y0, x1, y1, thick: f32,
	color:                 [4]f32,
}

Pdf_Curve :: struct {
	p0, p3:             [2]f32,
	outer_c1, outer_c2: [2]f32,
	inner_c1, inner_c2: [2]f32,
	tip_n:              [2]f32,
	color:              [4]f32,
}

Pdf_Glyph :: struct {
	font_bytes:         []u8,
	cp:                 rune,
	origin_x, origin_y: f32,
	em_size:            f32,
	color:              [4]f32,
}

Layer_Space :: enum {
	World,
	Screen,
}

Vertex :: struct {
	pos:   [2]f32,
	uv:    [2]f32,
	color: [4]f32,
	mode:  f32, // 0.0 = solid geometry, 1.0 = alpha glyph
	tex:   u32, // 0 = solid geometry, otherwise GL texture ID
}

Glyph_Atlas :: struct {
	tex:        u32,
	glyphs:     map[rune]Glyph_Metrics,
	font_bytes: []u8,
	ascent:     f32,
	descent:    f32,
	line_gap:   f32,
}

Fonts :: struct {
	music:  Glyph_Atlas,
	text:   Glyph_Atlas,
	italic: Glyph_Atlas,
}

Pdf_Cmd :: union {
	Pdf_Rect,
	Pdf_Line,
	Pdf_Beam,
	Pdf_Curve,
	Pdf_Glyph,
}

Layer :: struct {
	space:    Layer_Space,
	visible:  bool,
	verts:    [dynamic]Vertex,
	pdf_cmds: ^[dynamic]Pdf_Cmd,
}

Renderer :: struct {
	program:     u32,
	vao:         u32,
	vbo:         u32,
	blank_tex:   u32,
	proj_loc:    i32,
	atlas_loc:   i32,
	layers:      [MAX_LAYERS]Layer,
	layer_count: int,
}
