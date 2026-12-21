package score

import "../layer"
import "../theory"

measure_u_to_x :: proc(notes_x0, usable_w, space, u: f32) -> f32 {
	left_pad := min(space * 1.8, usable_w * 0.20)
	right_pad := min(space * 0.5, usable_w * 0.08)
	span := max(space * 1.0, usable_w - left_pad - right_pad)
	x_b0 := notes_x0 + left_pad
	x_b1 := x_b0 + span
	x_hi := notes_x0 + usable_w
	if u < 0.0 {
		return x_b0 + clamp(u, -1.0, 0.0) * left_pad
	}
	if u <= 1.0 {
		return x_b0 + u * span
	}
	return x_b1 + clamp(u - 1.0, 0.0, 1.0) * max(0.0, x_hi - x_b1)
}

measure_x_to_u :: proc(notes_x0, usable_w, space, x: f32) -> f32 {
	left_pad := min(space * 1.8, usable_w * 0.20)
	right_pad := min(space * 0.5, usable_w * 0.08)
	span := max(space * 1.0, usable_w - left_pad - right_pad)
	x_b0 := notes_x0 + left_pad
	x_b1 := x_b0 + span
	x_hi := notes_x0 + usable_w
	if x < x_b0 {
		return left_pad > 0.001 ? clamp((x - x_b0) / left_pad, -1.0, 0.0) : 0.0
	}
	if x <= x_b1 {
		return span > 0.001 ? clamp((x - x_b0) / span, 0.0, 1.0) : 0.0
	}
	rem := x_hi - x_b1
	return rem > 0.001 ? 1.0 + clamp((x - x_b1) / rem, 0.0, 1.0) : 1.0
}

beat_frac_to_x :: proc(notes_x0, usable_w, space, off_f, cap_f: f32) -> f32 {
	safe_cap := max(f32(0.03125), cap_f)
	clamped_off := clamp(off_f, 0.0, safe_cap)
	return measure_u_to_x(notes_x0, usable_w, space, clamped_off / safe_cap)
}

beat_to_x :: proc(notes_x0, usable_w, space: f32, offset, cap: theory.Rational) -> f32 {
	return beat_frac_to_x(
		notes_x0,
		usable_w,
		space,
		theory.rational_to_f32(offset),
		theory.rational_to_f32(cap),
	)
}

neighbor_corridor_bounds :: proc(
	left_anchor, left_clear, right_anchor, right_clear: f32,
) -> (
	lo_x, hi_x: f32,
) {
	lo_x = left_anchor + left_clear
	hi_x = right_anchor - right_clear
	if lo_x > hi_x {
		avail := max(0.0, right_anchor - left_anchor)
		total_clear := left_clear + right_clear
		if avail > 0.5 && total_clear > 0.0 {
			scale := (avail * 0.85) / total_clear
			lo_x = left_anchor + left_clear * scale
			hi_x = right_anchor - right_clear * scale
		}
		if lo_x > hi_x {
			mid := (left_anchor + right_anchor) * 0.5
			lo_x = mid
			hi_x = mid
		}
	}
	return lo_x, hi_x
}

barline_handle_y :: proc(sys_y, space: f32) -> f32 {
	return sys_y - space * 1.55
}

barline_total_width :: proc(
	style: theory.Barline_Style,
	space: f32,
) -> (
	total_w: f32,
	dots_left, dots_right: bool,
) {
	w0, w1, w2, gap_w, dot_span, _, dl, dr := theory.barline_spec(style, space)
	strokes_w := w0 + (w1 > 0.0 ? (gap_w + w1) : 0.0) + (w2 > 0.0 ? (gap_w + w2) : 0.0)
	total_w = strokes_w + (dl ? dot_span : 0.0) + (dr ? dot_span : 0.0)
	return total_w, dl, dr
}

barline_geometry :: proc(
	style: theory.Barline_Style,
	boundary_x, sys_right_x, space: f32,
	is_sys_end: bool,
	is_opening: bool = false,
) -> (
	left_x, right_x, center_x: f32,
) {
	thin_w := max(1.0, space * 0.18)
	total_w, dots_left, dots_right := barline_total_width(style, space)
	return layer.barline_bounds(
		boundary_x,
		sys_right_x,
		thin_w,
		total_w,
		is_sys_end,
		is_opening,
		dots_left,
		dots_right,
	)
}

measure_barline_insets :: proc(
	s: ^Score,
	m_idx, sys_start_m, sys_end_m: int,
	space: f32,
) -> (
	left_inset, right_inset: f32,
) {
	if m_idx == sys_start_m {
		if open_style, has_open := system_opening_barline(s, sys_start_m); has_open {
			open_w, _, _ := barline_total_width(open_style, space)
			left_inset = space * 0.25 + open_w + space * 0.25
		}
	}
	else if m_idx > sys_start_m {
		prev_style := barline_style_at(s, m_idx - 1)
		_, prev_rx, _ := barline_geometry(prev_style, 0.0, 0.0, space, false, false)
		thin_w := max(1.0, space * 0.18)
		left_inset = max(0.0, prev_rx - thin_w)
	}

	is_sys_end := m_idx == sys_end_m - 1
	cur_style := effective_right_barline(s, m_idx, is_sys_end)
	if cur_style != .Single_Thin && cur_style != .Dashed && cur_style != .Invisible {
		cur_lx, _, _ := barline_geometry(cur_style, 0.0, 0.0, space, is_sys_end, false)
		right_inset = max(0.0, -cur_lx)
	}
	return left_inset, right_inset
}

is_system_range_locked :: proc(
	breaks: []Measure_Break,
	start_measure, end_measure, total_measures: int,
) -> bool {
	if total_measures <= 1 || end_measure <= start_measure {
		return false
	}
	for m in start_measure + 1 ..< end_measure {
		if m >= len(breaks) || breaks[m] != .Lock_Prev {
			return false
		}
	}
	if start_measure > 0 {
		if start_measure >= len(breaks) || breaks[start_measure] != .Force_Next {
			return false
		}
	}
	if end_measure < total_measures {
		if end_measure >= len(breaks) || breaks[end_measure] != .Force_Next {
			return false
		}
	}
	return true
}

measure_x_and_w :: proc(layout: ^Score_Layout, m_idx: int) -> (bar_x, bar_w: f32) {
	if m_idx >= 0 && m_idx < MAX_MEASURES && m_idx < layout.total_measures {
		return layout.measure_x[m_idx], layout.measure_w[m_idx]
	}
	return 0.0, layout.space * 4.0
}

find_system_index_for_measure :: proc(layout: ^Score_Layout, m_idx: int) -> (sys_idx: int, ok: bool) {
	for i in 0 ..< layout.system_count {
		sys := layout.systems[i]
		if m_idx >= sys.start_measure && m_idx < sys.end_measure {
			return i, true
		}
	}
	return -1, false
}
