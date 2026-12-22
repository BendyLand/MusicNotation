package score

import "../theory"
import "core:strings"

@(private = "file")
clone_slice_to_dynamic :: proc(src: []$T) -> [dynamic]T {
	if len(src) == 0 {
		return nil
	}
	dst := make([dynamic]T, len(src))
	copy(dst[:], src)
	return dst
}

clone_score :: proc(src: ^Score) -> Score {
	dst := Score {
		version         = src.version,
		file_path       = len(src.file_path) > 0 ? strings.clone(src.file_path) : "",
		title           = len(src.title) > 0 ? strings.clone(src.title) : "",
		subtitle        = len(src.subtitle) > 0 ? strings.clone(src.subtitle) : "",
		composer        = len(src.composer) > 0 ? strings.clone(src.composer) : "",
		page            = src.page,
		breaks          = clone_slice_to_dynamic(src.breaks[:]),
		start_barline   = src.start_barline,
		barlines        = clone_slice_to_dynamic(src.barlines[:]),
		measure_weights = clone_slice_to_dynamic(src.measure_weights[:]),
		sys_widths      = clone_slice_to_dynamic(src.sys_widths[:]),
		concert_pitch   = src.concert_pitch,
		view_mode       = src.view_mode,
		isolate_part    = src.isolate_part,
		active_part     = src.active_part,
	}
	if len(src.parts) > 0 {
		dst.parts = make([dynamic]Part, len(src.parts))
		for &sp, p_i in src.parts {
			dp := Part {
				name            = len(sp.name) > 0 ? strings.clone(sp.name) : "",
				sound           = sp.sound,
				transpose       = sp.transpose,
				breaks          = clone_slice_to_dynamic(sp.breaks[:]),
				measure_weights = clone_slice_to_dynamic(sp.measure_weights[:]),
				sys_widths      = clone_slice_to_dynamic(sp.sys_widths[:]),
			}
			if len(sp.staves) > 0 {
				dp.staves = make([dynamic]Staff, len(sp.staves))
				for &ss, st_i in sp.staves {
					ds := Staff {
						clef     = ss.clef,
						dynamics = clone_slice_to_dynamic(ss.dynamics[:]),
						phrases  = clone_slice_to_dynamic(ss.phrases[:]),
					}
					if len(ss.measures) > 0 {
						ds.measures = make([dynamic]Staff_Measure, len(ss.measures))
						for &sm, m_i in ss.measures {
							dm := Staff_Measure {
								meta = sm.meta,
							}
							if len(sm.voices) > 0 {
								dm.voices = make([dynamic]theory.Voice, len(sm.voices))
								for &sv, v_i in sm.voices {
									dv := theory.Voice{}
									if len(sv.entries) > 0 {
										dv.entries = make([dynamic]theory.Entry, len(sv.entries))
										for &se, e_i in sv.entries {
											dv.entries[e_i] = theory.Entry {
												duration     = se.duration,
												notes        = clone_slice_to_dynamic(se.notes[:]),
												x_offset     = se.x_offset,
												articulation = se.articulation,
											}
										}
									}
									dm.voices[v_i] = dv
								}
							}
							ds.measures[m_i] = dm
						}
					}
					dp.staves[st_i] = ds
				}
			}
			dst.parts[p_i] = dp
		}
	}
	return dst
}

destroy_history_entry :: proc(he: ^History_Entry) {
	destroy_score(&he.snapshot)
	he^ = {}
}

history_clear_redo :: proc(h: ^History) {
	if h == nil {
		return
	}
	for &e in h.redo_stack {
		destroy_history_entry(&e)
	}
	clear(&h.redo_stack)
}

history_discard_pending :: proc(h: ^History) {
	if h == nil {
		return
	}
	if h.has_pending {
		destroy_history_entry(&h.pending)
	}
	h.has_pending = false
	h.stroke_active = false
	h.stroke_mutated = false
}

history_clear :: proc(h: ^History) {
	if h == nil {
		return
	}
	history_discard_pending(h)
	for &e in h.undo_stack {
		destroy_history_entry(&e)
	}
	clear(&h.undo_stack)
	history_clear_redo(h)
}

history_destroy :: proc(h: ^History) {
	if h == nil {
		return
	}
	history_clear(h)
	delete(h.undo_stack)
	delete(h.redo_stack)
	h^ = {}
}

history_can_undo :: proc(h: ^History) -> bool {
	return h != nil && (len(h.undo_stack) > 0 || (h.has_pending && h.stroke_mutated))
}

history_can_redo :: proc(h: ^History) -> bool {
	return h != nil && len(h.redo_stack) > 0
}

history_capture :: proc(
	s: ^Score,
	sel: Selection,
	mode: Edit_Mode,
	sel_note: Selected_Note,
) -> History_Entry {
	return History_Entry {
		snapshot = clone_score(s),
		sel      = sel,
		mode     = mode,
		sel_note = sel_note,
	}
}

@(private = "file")
history_push_stack :: proc(stack: ^[dynamic]History_Entry, entry: History_Entry) {
	if len(stack^) >= MAX_HISTORY_STEPS {
		destroy_history_entry(&stack[0])
		ordered_remove(stack, 0)
	}
	append(stack, entry)
}

history_record_pre :: proc(h: ^History, pre: History_Entry) {
	if h == nil {
		tmp := pre
		destroy_history_entry(&tmp)
		return
	}
	history_push_stack(&h.undo_stack, pre)
	history_clear_redo(h)
}

history_begin_stroke :: proc(h: ^History, pre: History_Entry, mutated_now: bool) {
	if h == nil {
		tmp := pre
		destroy_history_entry(&tmp)
		return
	}
	history_discard_pending(h)
	h.pending = pre
	h.has_pending = true
	h.stroke_active = true
	h.stroke_mutated = mutated_now
}

history_end_stroke :: proc(h: ^History) {
	if h == nil || !h.stroke_active {
		return
	}
	if h.has_pending && h.stroke_mutated {
		entry := h.pending
		h.pending = {}
		h.has_pending = false
		h.stroke_active = false
		h.stroke_mutated = false
		history_record_pre(h, entry)
	}
	else {
		history_discard_pending(h)
	}
}

@(private = "file")
clamp_restored_selection :: proc(s: ^Score, raw_sel: Selection) -> Selection {
	if !raw_sel.active {
		return {}
	}
	bars := measure_count(s)
	staves := total_staff_count(s)
	if bars <= 0 || staves <= 0 {
		return {}
	}
	s_lo := clamp(raw_sel.start_staff, 0, staves - 1)
	s_hi := clamp(raw_sel.end_staff, s_lo, staves - 1)
	m_lo := clamp(raw_sel.start_measure, 0, bars - 1)
	m_hi := clamp(raw_sel.end_measure, m_lo, bars - 1)
	clamped := Selection {
		active        = true,
		start_staff   = s_lo,
		end_staff     = s_hi,
		start_measure = m_lo,
		end_measure   = m_hi,
		start_beat    = raw_sel.start_beat,
		end_beat      = raw_sel.end_beat,
	}
	sb, eb := selection_beat_bounds(s, clamped)
	clamped.start_beat = sb
	clamped.end_beat = eb
	return clamped
}

@(private = "file")
apply_history_entry :: proc(
	entry: ^History_Entry,
	s: ^Score,
	sel: ^Selection,
	tool: ^Editor_Tool,
) {
	keep_concert := s.concert_pitch
	keep_view := s.view_mode
	keep_iso := s.isolate_part
	keep_active := s.active_part
	keep_path := len(s.file_path) > 0 ? strings.clone(s.file_path) : ""
	restored := clone_score(&entry.snapshot)
	restored.concert_pitch = keep_concert
	restored.view_mode = keep_view
	if keep_iso && len(restored.parts) > 1 && keep_active >= 0 && keep_active < len(restored.parts) {
		restored.isolate_part = true
		restored.active_part = keep_active
	}
	else {
		restored.isolate_part = false
		restored.active_part = 0
	}
	if len(keep_path) > 0 {
		delete(restored.file_path)
		restored.file_path = keep_path
	}
	same_view :=
		restored.isolate_part == entry.snapshot.isolate_part &&
		(!restored.isolate_part || restored.active_part == entry.snapshot.active_part)
	destroy_score(s)
	s^ = restored

	if entry.mode == .Note_Select {
		_, _, n_ok := lookup_note(
			s,
			entry.sel_note.part_idx,
			entry.sel_note.staff_idx,
			entry.sel_note.measure_idx,
			entry.sel_note.voice_idx,
			entry.sel_note.entry_idx,
			entry.sel_note.note_idx,
		)
		_, vis_ok := staff_flat_index(s, entry.sel_note.part_idx, entry.sel_note.staff_idx)
		if entry.sel_note.active && n_ok && vis_ok {
			tool.mode = .Note_Select
			tool.sel_note = entry.sel_note
			sel^ = {}
		}
		else {
			tool.mode = .Note_Entry
			tool.sel_note = {}
			sel^ = {}
		}
	}
	else {
		tool.mode = entry.mode
		tool.sel_note = {}
		sel^ = (tool.mode == .Select && same_view) ? clamp_restored_selection(s, entry.sel) : Selection{}
	}
}

history_undo :: proc(
	h: ^History,
	s: ^Score,
	sel: ^Selection,
	tool: ^Editor_Tool,
) -> bool {
	if h == nil {
		return false
	}
	if h.stroke_active {
		history_end_stroke(h)
	}
	if len(h.undo_stack) == 0 {
		return false
	}
	cur := history_capture(s, sel^, tool.mode, tool.sel_note)
	history_push_stack(&h.redo_stack, cur)
	prev := pop(&h.undo_stack)
	defer destroy_history_entry(&prev)
	apply_history_entry(&prev, s, sel, tool)
	return true
}

history_redo :: proc(
	h: ^History,
	s: ^Score,
	sel: ^Selection,
	tool: ^Editor_Tool,
) -> bool {
	if h == nil {
		return false
	}
	if h.stroke_active {
		history_discard_pending(h)
	}
	if len(h.redo_stack) == 0 {
		return false
	}
	cur := history_capture(s, sel^, tool.mode, tool.sel_note)
	history_push_stack(&h.undo_stack, cur)
	next := pop(&h.redo_stack)
	defer destroy_history_entry(&next)
	apply_history_entry(&next, s, sel, tool)
	return true
}
