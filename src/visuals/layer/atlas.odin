package layer

import "../theory"
import "core:fmt"
import "core:mem"
import "core:os"
import gl "vendor:OpenGL"
import stbtt "vendor:stb/truetype"

atlas_create :: proc(
	path: string,
	codepoints: []rune,
	em_px: f32 = ATLAS_EM_PX,
) -> (
	atlas: Glyph_Atlas,
	ok: bool,
) {
	font_bytes, read_err := os.read_entire_file(path, context.allocator)
	if read_err != nil {
		fmt.eprintfln("Failed to read font file %s: %v", path, read_err)
		return {}, false
	}
	font: stbtt.fontinfo
	if !stbtt.InitFont(&font, raw_data(font_bytes), 0) {
		fmt.eprintfln("Failed to initialize font: %s", path)
		delete(font_bytes)
		return {}, false
	}
	atlas.font_bytes = font_bytes
	pixels := make([]u8, ATLAS_SIZE * ATLAS_SIZE)
	defer delete(pixels)
	atlas.glyphs = make(map[rune]Glyph_Metrics)
	scale := stbtt.ScaleForMappingEmToPixels(&font, em_px)
	ascent_i, descent_i, line_gap_i: i32
	stbtt.GetFontVMetrics(&font, &ascent_i, &descent_i, &line_gap_i)
	atlas.ascent = (f32(ascent_i) * scale) / em_px
	atlas.descent = (f32(descent_i) * scale) / em_px
	atlas.line_gap = (f32(line_gap_i) * scale) / em_px
	gap := 6
	pen_x := gap
	pen_y := gap
	row_h := 0
	for cp in codepoints {
		if cp in atlas.glyphs {
			continue
		}
		glyph_idx := stbtt.FindGlyphIndex(&font, cp)
		if glyph_idx == 0 {
			continue
		}
		adv_i, lsb_i: i32
		stbtt.GetGlyphHMetrics(&font, glyph_idx, &adv_i, &lsb_i)
		advance_em := (f32(adv_i) * scale) / em_px
		bm_w, bm_h, xoff, yoff: i32
		bitmap := stbtt.GetGlyphBitmap(&font, scale, scale, glyph_idx, &bm_w, &bm_h, &xoff, &yoff)
		if bitmap == nil || bm_w <= 0 || bm_h <= 0 {
			if bitmap != nil {
				stbtt.FreeBitmap(bitmap, nil)
			}
			atlas.glyphs[cp] = Glyph_Metrics {
				advance = advance_em,
			}
			continue
		}
		defer stbtt.FreeBitmap(bitmap, nil)
		w := int(bm_w)
		h := int(bm_h)
		if pen_x + w + gap > ATLAS_SIZE {
			pen_x = gap
			pen_y += row_h + gap
			row_h = 0
		}
		if pen_y + h + gap > ATLAS_SIZE {
			fmt.eprintfln("Glyph atlas full while packing U+%04X", cp)
			break
		}
		for row in 0 ..< h {
			dst_off := (pen_y + row) * ATLAS_SIZE + pen_x
			src_off := row * w
			mem.copy(&pixels[dst_off], mem.ptr_offset(bitmap, src_off), w)
		}
		atlas.glyphs[cp] = Glyph_Metrics {
			u0      = f32(pen_x) / f32(ATLAS_SIZE),
			v0      = f32(pen_y) / f32(ATLAS_SIZE),
			u1      = f32(pen_x + w) / f32(ATLAS_SIZE),
			v1      = f32(pen_y + h) / f32(ATLAS_SIZE),
			x0      = f32(xoff) / em_px,
			y0      = f32(yoff) / em_px,
			x1      = f32(xoff + bm_w) / em_px,
			y1      = f32(yoff + bm_h) / em_px,
			advance = advance_em,
		}
		pen_x += w + gap
		if h > row_h {
			row_h = h
		}
	}
	gl.GenTextures(1, &atlas.tex)
	gl.BindTexture(gl.TEXTURE_2D, atlas.tex)
	gl.PixelStorei(gl.UNPACK_ALIGNMENT, 1)
	gl.TexImage2D(
		gl.TEXTURE_2D,
		0,
		gl.R8,
		ATLAS_SIZE,
		ATLAS_SIZE,
		0,
		gl.RED,
		gl.UNSIGNED_BYTE,
		raw_data(pixels),
	)
	gl.GenerateMipmap(gl.TEXTURE_2D)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE)
	gl.BindTexture(gl.TEXTURE_2D, 0)
	return atlas, true
}

atlas_destroy :: proc(atlas: ^Glyph_Atlas) {
	if atlas.tex != 0 {
		gl.DeleteTextures(1, &atlas.tex)
		atlas.tex = 0
	}
	delete(atlas.glyphs)
	delete(atlas.font_bytes)
	atlas.font_bytes = nil
}

fonts_create :: proc() -> (fonts: Fonts, ok: bool) {
	music, music_ok := atlas_create(MUSIC_FONT_PATH, theory.SMUFL_GLYPHS[:], ATLAS_EM_PX)
	if !music_ok {
		return {}, false
	}

	ascii: [95]rune
	for i in 0 ..< 95 {
		ascii[i] = rune(0x20 + i)
	}
	text, text_ok := atlas_create(TEXT_FONT_PATH, ascii[:], TEXT_ATLAS_EM_PX)
	if !text_ok {
		atlas_destroy(&music)
		return {}, false
	}

	italic, italic_ok := atlas_create(ITALIC_FONT_PATH, ascii[:], TEXT_ATLAS_EM_PX)
	if !italic_ok {
		atlas_destroy(&text)
		atlas_destroy(&music)
		return {}, false
	}

	fonts.music = music
	fonts.text = text
	fonts.italic = italic
	return fonts, true
}

fonts_destroy :: proc(fonts: ^Fonts) {
	atlas_destroy(&fonts.music)
	atlas_destroy(&fonts.text)
	atlas_destroy(&fonts.italic)
}
