package layer

import "core:fmt"
import "core:math"
import "core:os"
import "core:strings"
import stbtt "vendor:stb/truetype"

@(private = "file")
write_pdf_glyph :: proc(
	b: ^strings.Builder,
	font: ^stbtt.fontinfo,
	unit_scale: f32,
	page_h: f32,
	cmd: Pdf_Glyph,
) {
	glyph_idx := stbtt.FindGlyphIndex(font, cmd.cp)
	if glyph_idx == 0 {
		return
	}

	raw_verts: [^]stbtt.vertex
	num_verts := stbtt.GetGlyphShape(font, glyph_idx, &raw_verts)
	if num_verts <= 0 || raw_verts == nil {
		return
	}
	defer stbtt.FreeShape(font, raw_verts)

	sc := unit_scale * cmd.em_size
	origin := [2]f32{cmd.origin_x, page_h - cmd.origin_y}
	cur := origin
	has_path := false

	for v in raw_verts[:num_verts] {
		p := origin + {f32(v.x), f32(v.y)} * sc

		switch stbtt.vmove(v.type) {
		case .none:
		case .vmove:
			fmt.sbprintf(b, "%.3f %.3f m\n", p.x, p.y)
			cur = p
			has_path = true
		case .vline:
			fmt.sbprintf(b, "%.3f %.3f l\n", p.x, p.y)
			cur = p
			has_path = true
		case .vcurve:
			q := origin + {f32(v.cx), f32(v.cy)} * sc
			c1 := (cur + 2.0 * q) / 3.0
			c2 := (p + 2.0 * q) / 3.0
			fmt.sbprintf(b, "%.3f %.3f %.3f %.3f %.3f %.3f c\n", c1.x, c1.y, c2.x, c2.y, p.x, p.y)
			cur = p
			has_path = true
		case .vcubic:
			c1 := origin + {f32(v.cx), f32(v.cy)} * sc
			c2 := origin + {f32(v.cx1), f32(v.cy1)} * sc
			fmt.sbprintf(b, "%.3f %.3f %.3f %.3f %.3f %.3f c\n", c1.x, c1.y, c2.x, c2.y, p.x, p.y)
			cur = p
			has_path = true
		}
	}

	if has_path {
		strings.write_string(b, "f\n")
	}
}

write_pdf_document :: proc(
	path: string,
	page: Page_Setup,
	page_count: int,
	cmds: []Pdf_Cmd,
) -> bool {
	n_pages := max(1, page_count)
	page_w := page.width_pt
	page_h := page.height_pt
	page_step_y := page_h + PAGE_GAP_PT

	streams := make([]strings.Builder, n_pages)
	cur_rgbs := make([][3]f32, n_pages)
	for i in 0 ..< n_pages {
		streams[i] = strings.builder_make()
		cur_rgbs[i] = {-1.0, -1.0, -1.0}
	}
	defer {
		for &sb in streams {
			strings.builder_destroy(&sb)
		}
		delete(streams)
		delete(cur_rgbs)
	}

	cur_font: stbtt.fontinfo
	cur_font_ptr: rawptr = nil
	cur_unit_scale: f32 = 0.0

	set_page_rgb :: proc(b: ^strings.Builder, cur: ^[3]f32, rgb: [3]f32) {
		if rgb != cur^ {
			fmt.sbprintf(b, "%.4f %.4f %.4f rg\n", rgb.r, rgb.g, rgb.b)
			cur^ = rgb
		}
	}

	for cmd in cmds {
		switch c in cmd {
		case Pdf_Rect:
			if c.w <= 0.0 || c.h <= 0.0 || c.color.a <= 0.0 {
				continue
			}
			p_idx := clamp(int(c.y / page_step_y), 0, n_pages - 1)
			local_y := c.y - f32(p_idx) * page_step_y
			set_page_rgb(&streams[p_idx], &cur_rgbs[p_idx], c.color.rgb)
			pdf_x := c.x
			pdf_y := page_h - (local_y + c.h)
			fmt.sbprintf(&streams[p_idx], "%.3f %.3f %.3f %.3f re f\n", pdf_x, pdf_y, c.w, c.h)

		case Pdf_Line:
			if c.thick <= 0.0 || c.color.a <= 0.0 {
				continue
			}
			dx := c.x1 - c.x0
			dy := c.y1 - c.y0
			seg_len := math.sqrt_f32(dx * dx + dy * dy)
			if seg_len <= 0.0001 {
				continue
			}
			p_idx := clamp(int(c.y0 / page_step_y), 0, n_pages - 1)
			y0_loc := page_h - (c.y0 - f32(p_idx) * page_step_y)
			y1_loc := page_h - (c.y1 - f32(p_idx) * page_step_y)
			p_dx := c.x1 - c.x0
			p_dy := y1_loc - y0_loc
			p_len := math.sqrt_f32(p_dx * p_dx + p_dy * p_dy)
			if p_len <= 0.0001 {
				continue
			}
			nx := (-p_dy / p_len) * (c.thick * 0.5)
			ny := (p_dx / p_len) * (c.thick * 0.5)
			set_page_rgb(&streams[p_idx], &cur_rgbs[p_idx], c.color.rgb)
			fmt.sbprintf(
				&streams[p_idx],
				"%.3f %.3f m %.3f %.3f l %.3f %.3f l %.3f %.3f l h f\n",
				c.x0 + nx,
				y0_loc + ny,
				c.x1 + nx,
				y1_loc + ny,
				c.x1 - nx,
				y1_loc - ny,
				c.x0 - nx,
				y0_loc - ny,
			)

		case Pdf_Beam:
			if c.thick <= 0.0 || c.x1 <= c.x0 || c.color.a <= 0.0 {
				continue
			}
			p_idx := clamp(int(c.y0 / page_step_y), 0, n_pages - 1)
			y0_top := page_h - (c.y0 - f32(p_idx) * page_step_y)
			y1_top := page_h - (c.y1 - f32(p_idx) * page_step_y)
			y0_bot := y0_top - c.thick
			y1_bot := y1_top - c.thick
			set_page_rgb(&streams[p_idx], &cur_rgbs[p_idx], c.color.rgb)
			fmt.sbprintf(
				&streams[p_idx],
				"%.3f %.3f m %.3f %.3f l %.3f %.3f l %.3f %.3f l h f\n",
				c.x0,
				y0_top,
				c.x1,
				y1_top,
				c.x1,
				y1_bot,
				c.x0,
				y0_bot,
			)

		case Pdf_Curve:
			if c.color.a <= 0.0 {
				continue
			}
			p_idx := clamp(int(c.p0.y / page_step_y), 0, n_pages - 1)
			y_off := f32(p_idx) * page_step_y
			to_pdf :: proc(pt: [2]f32, y_off, page_h: f32) -> [2]f32 {
				return {pt.x, page_h - (pt.y - y_off)}
			}
			p0_out := to_pdf(c.p0 + c.tip_n, y_off, page_h)
			p3_out := to_pdf(c.p3 + c.tip_n, y_off, page_h)
			p3_in := to_pdf(c.p3 - c.tip_n, y_off, page_h)
			p0_in := to_pdf(c.p0 - c.tip_n, y_off, page_h)
			oc1 := to_pdf(c.outer_c1, y_off, page_h)
			oc2 := to_pdf(c.outer_c2, y_off, page_h)
			ic2 := to_pdf(c.inner_c2, y_off, page_h)
			ic1 := to_pdf(c.inner_c1, y_off, page_h)
			set_page_rgb(&streams[p_idx], &cur_rgbs[p_idx], c.color.rgb)
			fmt.sbprintf(
				&streams[p_idx],
				"%.3f %.3f m %.3f %.3f %.3f %.3f %.3f %.3f c %.3f %.3f l %.3f %.3f %.3f %.3f %.3f %.3f c h f\n",
				p0_out.x,
				p0_out.y,
				oc1.x,
				oc1.y,
				oc2.x,
				oc2.y,
				p3_out.x,
				p3_out.y,
				p3_in.x,
				p3_in.y,
				ic2.x,
				ic2.y,
				ic1.x,
				ic1.y,
				p0_in.x,
				p0_in.y,
			)

		case Pdf_Glyph:
			if c.color.a <= 0.0 || c.em_size <= 0.0 || len(c.font_bytes) == 0 {
				continue
			}
			fptr := raw_data(c.font_bytes)
			if fptr != cur_font_ptr {
				if !stbtt.InitFont(&cur_font, fptr, 0) {
					continue
				}
				cur_font_ptr = fptr
				cur_unit_scale = stbtt.ScaleForMappingEmToPixels(&cur_font, 1.0)
			}
			p_idx := clamp(int(c.origin_y / page_step_y), 0, n_pages - 1)
			local_cmd := c
			local_cmd.origin_y = c.origin_y - f32(p_idx) * page_step_y
			set_page_rgb(&streams[p_idx], &cur_rgbs[p_idx], c.color.rgb)
			write_pdf_glyph(&streams[p_idx], &cur_font, cur_unit_scale, page_h, local_cmd)
		}
	}

	pdf := strings.builder_make()
	defer strings.builder_destroy(&pdf)

	total_objs := 2 + n_pages * 2
	offsets := make([]int, total_objs + 1)
	defer delete(offsets)

	strings.write_string(&pdf, "%PDF-1.4\n%\xE2\xE3\xCF\xD3\n")

	offsets[1] = len(pdf.buf)
	strings.write_string(&pdf, "1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n")

	offsets[2] = len(pdf.buf)
	strings.write_string(&pdf, "2 0 obj\n<< /Type /Pages /Kids [")
	for p in 0 ..< n_pages {
		if p > 0 {
			strings.write_byte(&pdf, ' ')
		}
		fmt.sbprintf(&pdf, "%d 0 R", 3 + p * 2)
	}
	fmt.sbprintf(&pdf, "] /Count %d >>\nendobj\n", n_pages)

	for p in 0 ..< n_pages {
		page_obj := 3 + p * 2
		content_obj := 4 + p * 2
		content := strings.to_string(streams[p])

		offsets[page_obj] = len(pdf.buf)
		fmt.sbprintf(
			&pdf,
			"%d 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 %.3f %.3f] /Contents %d 0 R >>\nendobj\n",
			page_obj,
			page_w,
			page_h,
			content_obj,
		)

		offsets[content_obj] = len(pdf.buf)
		fmt.sbprintf(&pdf, "%d 0 obj\n<< /Length %d >>\nstream\n", content_obj, len(content))
		strings.write_string(&pdf, content)
		strings.write_string(&pdf, "\nendstream\nendobj\n")
	}

	xref_offset := len(pdf.buf)
	fmt.sbprintf(&pdf, "xref\n0 %d\n0000000000 65535 f \n", total_objs + 1)
	for i in 1 ..= total_objs {
		fmt.sbprintf(&pdf, "%010d 00000 n \n", offsets[i])
	}
	fmt.sbprintf(&pdf, "trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n", total_objs + 1)
	fmt.sbprintf(&pdf, "%d\n", xref_offset)
	strings.write_string(&pdf, "%%EOF\n")

	return os.write_entire_file(path, pdf.buf[:]) == nil
}
