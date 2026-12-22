package main

import "audio"
import "core:slice"
import "shared"
import "visuals/score"
import "visuals/theory"

build_playback_schedule :: proc(
	s: ^score.Score,
	start_measure: int,
	sample_rate: i32,
	override_bpm: f32 = 0.0,
) -> [dynamic]Scheduled_Bar {
	sched: [dynamic]Scheduled_Bar
	total_bars := score.measure_count(s)
	if total_bars <= 0 {
		return sched
	}

	sr := sample_rate > 0 ? sample_rate : audio.SAMPLE_RATE
	start_bar := clamp(start_measure, 0, total_bars - 1)
	repeat_anchor := start_bar
	repeated_at: [score.MAX_MEASURES]bool
	cur_frame: u64 = 0
	max_steps := max(64, total_bars * 4)

	m := start_bar
	for m < total_bars && len(sched) < max_steps {
		if m == 0 && s.start_barline == .Repeat_Start {
			repeat_anchor = 0
		}
		else if m > start_bar {
			prev_b := score.barline_style_at(s, m - 1)
			if prev_b == .Repeat_Start || prev_b == .Repeat_Both {
				repeat_anchor = m
			}
		}

		meta := score.measure_meta_at(s, m)
		cap := theory.measure_capacity(meta)
		cap_whole := max(0.0001, f64(cap.num) / f64(max(i32(1), cap.den)))
		bpm := override_bpm > 0.0 ? override_bpm : score.measure_effective_bpm(s, m)
		fpw := shared.frames_per_whole(sr, bpm)
		bar_frames := max(u64(1), u64(cap_whole * fpw + 0.5))

		append(
			&sched,
			Scheduled_Bar {
				measure_idx = m,
				cap         = cap,
				cap_whole   = cap_whole,
				bpm         = bpm,
				start_frame = cur_frame,
				dur_frames  = bar_frames,
			},
		)
		cur_frame += bar_frames

		rb := score.barline_style_at(s, m)
		if (rb == .Repeat_End || rb == .Repeat_Both) &&
		   m >= 0 &&
		   m < score.MAX_MEASURES &&
		   !repeated_at[m] {
			repeated_at[m] = true
			m = repeat_anchor
			continue
		}
		if rb == .Repeat_Start || rb == .Repeat_Both {
			repeat_anchor = m + 1
		}
		m += 1
	}

	return sched
}

@(private)
articulation_playback_profile :: proc "contextless" (
	kind: theory.Articulation_Kind,
) -> (
	set: audio.Articulation_Set,
	dur_ratio: f32,
	gain_mul: f32,
	full_tenuto: bool,
) {
	switch kind {
	case .None:
		return {}, 1.0, 1.0, false
	case .Staccato:
		return {.Staccato}, 1.0, 1.0, false
	case .Staccatissimo:
		return {}, 0.28, 1.06, false
	case .Tenuto:
		return {}, 1.0, 1.06, true
	case .Accent:
		return {.Accent}, 1.0, 1.0, false
	case .Marcato:
		return {.Accent}, 0.80, 1.12, false
	case .Tenuto_Staccato:
		return {}, 0.72, 1.04, false
	case .Accent_Staccato:
		return {.Accent, .Staccato}, 1.0, 1.0, false
	case .Marcato_Staccato:
		return {.Accent, .Staccato}, 0.85, 1.12, false
	case .Tenuto_Accent:
		return {.Accent}, 1.0, 1.0, true
	case .Marcato_Tenuto:
		return {.Accent}, 1.0, 1.12, true
	}
	return {}, 1.0, 1.0, false
}

@(private = "file")
emit_note_event :: proc(
	events: ^[dynamic]audio.Note_Event,
	expr_events: ^[dynamic]audio.Expr_Event,
	ctx: Note_Emit_Ctx,
	pitch: theory.Pitch,
	start_frame, end_frame: u64,
	abs_start_whole, abs_end_whole: f64,
	bpm: f32,
	artic_kind: theory.Articulation_Kind = .None,
	glide_in: theory.Phrase_Kind = .None,
	slur_out: bool = false,
) {
	if end_frame <= start_frame {
		return
	}

	sr := ctx.sample_rate > 0 ? ctx.sample_rate : audio.SAMPLE_RATE
	frames_per_whole := shared.frames_per_whole(sr, bpm)
	raw_dur := max(u64(1), end_frame - start_frame)
	dur_whole := max(0.0, abs_end_whole - abs_start_whole)

	art_set, dur_ratio, art_gain_mul, full_tenuto := articulation_playback_profile(artic_kind)
	if glide_in == .Portamento {
		art_set += {.Portamento}
	}
	else if theory.phrase_is_slur(glide_in) {
		art_set += {.Legato}
	}

	dur_frames: u64
	if slur_out && !(.Staccato in art_set) && dur_ratio >= 0.999 {
		// Overlap next note onset by 2 frames so `mixer_find_legato_voice` finds the active voice pre-release.
		dur_frames = raw_dur + 2
	}
	else {
		gap := full_tenuto ? min(u64(sr) / 180, raw_dur / 24) : min(u64(sr) / 45, raw_dur / 6)
		dur_frames = max(u64(1), raw_dur - gap)
		if dur_ratio < 0.999 {
			dur_frames = max(u64(1), u64(f64(raw_dur) * f64(dur_ratio) + 0.5))
		}
	}

	onset_mul, has_ramp, ramp_delay_w, ramp_dur_w, ramp_target_expr, is_fp, is_sfz :=
		score.evaluate_staff_note_dynamics(
			ctx.s,
			ctx.part_idx,
			ctx.staff_idx,
			abs_start_whole,
			abs_end_whole,
		)

	append(
		events,
		audio.Note_Event {
			start_frame  = start_frame,
			dur_frames   = dur_frames,
			freq_hz      = theory.pitch_to_hz(pitch),
			gain         = audio.DEFAULT_GAIN * onset_mul * art_gain_mul,
			pan          = ctx.pan,
			instrument   = ctx.instrument,
			part_id      = ctx.part_id,
			articulation = art_set,
		},
	)

	if expr_events == nil || ctx.part_id == 0 || dur_frames <= 32 {
		return
	}

	if is_fp {
		hold := min(u64(sr) / 14, dur_frames / 3)
		drop := max(u64(16), min(u64(sr) / 7, dur_frames - hold))
		fp_ratio := clamp(theory.dynamic_gain_mul(.P) / theory.dynamic_gain_mul(.FP), 0.20, 1.0)
		append(
			expr_events,
			audio.Expr_Event{start_frame = start_frame, dur_frames = 0, part_id = ctx.part_id, target_expr = 1.0},
			audio.Expr_Event {
				start_frame = start_frame + max(u64(1), hold),
				dur_frames  = drop,
				part_id     = ctx.part_id,
				target_expr = fp_ratio,
			},
		)
		return
	}

	if has_ramp {
		delay_frames := u64(max(0.0, ramp_delay_w * frames_per_whole) + 0.5)
		ramp_frames := max(u64(16), u64(max(0.0, ramp_dur_w * frames_per_whole) + 0.5))
		append(
			expr_events,
			audio.Expr_Event{start_frame = start_frame, dur_frames = 0, part_id = ctx.part_id, target_expr = 1.0},
			audio.Expr_Event {
				start_frame = start_frame + max(u64(1), delay_frames),
				dur_frames  = ramp_frames,
				part_id     = ctx.part_id,
				target_expr = ramp_target_expr,
			},
		)
		return
	}

	if is_sfz && shared.instrument_sustains(ctx.instrument) {
		hold := min(u64(sr) / 16, dur_frames / 4)
		decay := max(u64(16), dur_frames - hold)
		append(
			expr_events,
			audio.Expr_Event{start_frame = start_frame, dur_frames = 0, part_id = ctx.part_id, target_expr = 1.0},
			audio.Expr_Event {
				start_frame = start_frame + max(u64(1), hold),
				dur_frames  = decay,
				part_id     = ctx.part_id,
				target_expr = 0.72,
			},
		)
		return
	}

	// Emit a gentle breath/bow phrasing arch on sustained wind, brass, string, and vocal notes (>= half note).
	if shared.instrument_sustains(ctx.instrument) && dur_whole >= 0.45 {
		rise_frames := max(u64(16), (dur_frames * 45) / 100)
		fall_frames := max(u64(16), dur_frames - rise_frames)
		append(
			expr_events,
			audio.Expr_Event{start_frame = start_frame, dur_frames = 0, part_id = ctx.part_id, target_expr = 0.88},
			audio.Expr_Event {
				start_frame = start_frame + 1,
				dur_frames  = rise_frames,
				part_id     = ctx.part_id,
				target_expr = 1.09,
			},
			audio.Expr_Event {
				start_frame = start_frame + rise_frames,
				dur_frames  = fall_frames,
				part_id     = ctx.part_id,
				target_expr = 0.93,
			},
		)
	}
}

@(private = "file")
flush_pending_tie :: proc(
	t: ^Pending_Tie,
	events: ^[dynamic]audio.Note_Event,
	expr_events: ^[dynamic]audio.Expr_Event,
	ctx: Note_Emit_Ctx,
) {
	if !t.active {
		return
	}
	emit_note_event(
		events,
		expr_events,
		ctx,
		t.pitch,
		t.start_frame,
		t.end_frame,
		t.abs_start_whole,
		t.abs_end_whole,
		t.bpm,
		t.artic,
		t.glide_in,
		t.slur_out,
	)
	t.active = false
}

@(private = "file")
open_pending_tie :: proc(
	ties: ^[16]Pending_Tie,
	events: ^[dynamic]audio.Note_Event,
	expr_events: ^[dynamic]audio.Expr_Event,
	ctx: Note_Emit_Ctx,
	pitch: theory.Pitch,
	start_frame, end_frame: u64,
	abs_start_whole, abs_end_whole: f64,
	bpm: f32,
	artic: theory.Articulation_Kind,
	glide_in: theory.Phrase_Kind,
	slur_out: bool,
) {
	slot := -1
	for &t, i in ties {
		if !t.active {
			slot = i
			break
		}
	}
	if slot < 0 {
		flush_pending_tie(&ties[0], events, expr_events, ctx)
		slot = 0
	}
	ties[slot] = Pending_Tie {
		active          = true,
		pitch           = pitch,
		start_frame     = start_frame,
		end_frame       = end_frame,
		abs_start_whole = abs_start_whole,
		abs_end_whole   = abs_end_whole,
		bpm             = bpm,
		artic           = artic,
		glide_in        = glide_in,
		slur_out        = slur_out,
	}
}

@(private = "file")
peek_next_scheduled_entry :: proc(
	staff: ^score.Staff,
	sched: []Scheduled_Bar,
	s_idx, v_idx, e_idx: int,
) -> (
	next_m: int,
	next_off: theory.Rational,
	next_entry: ^theory.Entry,
	ok: bool,
) {
	cur_m := sched[s_idx].measure_idx
	if cur_m < len(staff.measures) && v_idx < len(staff.measures[cur_m].voices) {
		entries := staff.measures[cur_m].voices[v_idx].entries[:]
		if e_idx + 1 < len(entries) {
			off := theory.Rational{0, 1}
			for i in 0 ..= e_idx {
				off = theory.rational_add(off, entries[i].duration)
			}
			return cur_m, off, &staff.measures[cur_m].voices[v_idx].entries[e_idx + 1], true
		}
	}
	if s_idx + 1 < len(sched) {
		nm := sched[s_idx + 1].measure_idx
		if nm == cur_m + 1 && nm < len(staff.measures) && v_idx < len(staff.measures[nm].voices) {
			if len(staff.measures[nm].voices[v_idx].entries) > 0 {
				return nm, {0, 1}, &staff.measures[nm].voices[v_idx].entries[0], true
			}
		}
	}
	return 0, {}, nil, false
}

resolve_part_instrument :: proc "contextless" (part: score.Part) -> audio.Instrument {
	return shared.resolve_sound_instrument(part.sound, part.name)
}

bake_score_playback :: proc(
	s: ^score.Score,
	start_measure: int,
	sample_rate: i32,
	override_bpm: f32 = 0.0,
) -> (
	events: [dynamic]audio.Note_Event,
	expr_events: [dynamic]audio.Expr_Event,
) {
	sched := build_playback_schedule(s, start_measure, sample_rate, override_bpm)
	defer delete(sched)
	if len(sched) == 0 {
		return events, expr_events
	}

	sr := sample_rate > 0 ? sample_rate : audio.SAMPLE_RATE
	p_lo, p_hi := score.visible_part_range(s)
	vis_count := max(1, p_hi - p_lo)
	next_line_id: int = 1

	for p_idx in p_lo ..< p_hi {
		part := &s.parts[p_idx]
		inst := resolve_part_instrument(part^)
		part_pan := vis_count > 1 ? (-0.38 + 0.76 * (f32(p_idx - p_lo) / f32(vis_count - 1))) : f32(0.0)
		for &staff, st_idx in part.staves {
			max_voices := 0
			for sb in sched {
				if sb.measure_idx < len(staff.measures) {
					max_voices = max(max_voices, len(staff.measures[sb.measure_idx].voices))
				}
			}

			for v_idx in 0 ..< max_voices {
				line_id: u8 = next_line_id <= 255 ? u8(next_line_id) : 0
				next_line_id += 1
				emit_ctx := Note_Emit_Ctx {
					s           = s,
					part_idx    = p_idx,
					staff_idx   = st_idx,
					sample_rate = sr,
					instrument  = inst,
					pan         = part_pan,
					part_id     = line_id,
				}

				ties: [16]Pending_Tie
				has_prev_pitched := false
				prev_pitched_m := 0
				prev_pitched_off := theory.Rational{0, 1}
				prev_pitched_end_frame: u64 = 0

				for sb, s_idx in sched {
					m_idx := sb.measure_idx
					if m_idx >= len(staff.measures) {
						for &t in ties {
							flush_pending_tie(&t, &events, &expr_events, emit_ctx)
						}
						has_prev_pitched = false
						continue
					}

					sm := &staff.measures[m_idx]
					fpw := shared.frames_per_whole(sr, sb.bpm)
					bar_abs_w := score.staff_pos_to_whole(&staff, m_idx, {0, 1})

					if v_idx < len(sm.voices) {
						cur_off := theory.Rational{0, 1}
						for &entry, e_idx in sm.voices[v_idx].entries {
							off_w := f64(cur_off.num) / f64(max(i32(1), cur_off.den))
							dur_w := f64(entry.duration.num) / f64(max(i32(1), entry.duration.den))
							if dur_w <= 0.0 {
								continue
							}
							entry_start_frame := sb.start_frame + u64(max(0.0, off_w * fpw) + 0.5)
							entry_end_frame := max(
								entry_start_frame + 1,
								sb.start_frame + u64(max(0.0, (off_w + dur_w) * fpw) + 0.5),
							)
							abs_start_w := bar_abs_w + off_w
							abs_end_w := abs_start_w + dur_w

							for &t in ties {
								if t.active && t.end_frame != entry_start_frame {
									flush_pending_tie(&t, &events, &expr_events, emit_ctx)
								}
							}

							entry_glide_in := theory.Phrase_Kind.None
							if len(entry.notes) == 1 &&
							   has_prev_pitched &&
							   prev_pitched_end_frame == entry_start_frame {
								entry_glide_in = score.evaluate_staff_phrase_transition(
									&staff,
									prev_pitched_m,
									prev_pitched_off,
									m_idx,
									cur_off,
								)
							}

							entry_slur_out := false
							if len(entry.notes) == 1 {
								if nm, noff, ne, has_ne := peek_next_scheduled_entry(
									&staff,
									sched[:],
									s_idx,
									v_idx,
									e_idx,
								); has_ne && len(ne.notes) == 1 {
									is_same_tie :=
										entry.notes[0].tie_start &&
										ne.notes[0].tie_end &&
										entry.notes[0].pitch == ne.notes[0].pitch
									if !is_same_tie &&
									   score.evaluate_staff_phrase_transition(
										   &staff,
										   m_idx,
										   cur_off,
										   nm,
										   noff,
									   ) != .None {
										entry_slur_out = true
									}
								}
							}

							for note in entry.notes {
								if note.tie_end {
									matched := false
									for &t in ties {
										if t.active &&
										   t.pitch == note.pitch &&
										   t.end_frame == entry_start_frame {
											t.end_frame = entry_end_frame
											t.abs_end_whole = abs_end_w
											t.slur_out = entry_slur_out
											if !note.tie_start {
												flush_pending_tie(&t, &events, &expr_events, emit_ctx)
											}
											matched = true
											break
										}
									}
									if !matched {
										if note.tie_start {
											open_pending_tie(
												&ties,
												&events,
												&expr_events,
												emit_ctx,
												note.pitch,
												entry_start_frame,
												entry_end_frame,
												abs_start_w,
												abs_end_w,
												sb.bpm,
												entry.articulation,
												entry_glide_in,
												entry_slur_out,
											)
										}
										else {
											emit_note_event(
												&events,
												&expr_events,
												emit_ctx,
												note.pitch,
												entry_start_frame,
												entry_end_frame,
												abs_start_w,
												abs_end_w,
												sb.bpm,
												entry.articulation,
												entry_glide_in,
												entry_slur_out,
											)
										}
									}
								}
								else if note.tie_start {
									open_pending_tie(
										&ties,
										&events,
										&expr_events,
										emit_ctx,
										note.pitch,
										entry_start_frame,
										entry_end_frame,
										abs_start_w,
										abs_end_w,
										sb.bpm,
										entry.articulation,
										entry_glide_in,
										entry_slur_out,
									)
								}
								else {
									emit_note_event(
										&events,
										&expr_events,
										emit_ctx,
										note.pitch,
										entry_start_frame,
										entry_end_frame,
										abs_start_w,
										abs_end_w,
										sb.bpm,
										entry.articulation,
										entry_glide_in,
										entry_slur_out,
									)
								}
							}

							for &t in ties {
								if t.active && t.end_frame != entry_end_frame {
									flush_pending_tie(&t, &events, &expr_events, emit_ctx)
								}
							}

							if len(entry.notes) > 0 {
								has_prev_pitched = true
								prev_pitched_m = m_idx
								prev_pitched_off = cur_off
								prev_pitched_end_frame = entry_end_frame
							}
							else {
								has_prev_pitched = false
							}

							cur_off = theory.rational_add(cur_off, entry.duration)
						}
					}
					else {
						has_prev_pitched = false
					}

					// Flush ties and melodic continuity across non-sequential repeat jumps
					if s_idx + 1 < len(sched) && sched[s_idx + 1].measure_idx != m_idx + 1 {
						for &t in ties {
							flush_pending_tie(&t, &events, &expr_events, emit_ctx)
						}
						has_prev_pitched = false
					}
				}

				for &t in ties {
					flush_pending_tie(&t, &events, &expr_events, emit_ctx)
				}
			}
		}
	}

	slice.sort_by(events[:], proc(a, b: audio.Note_Event) -> bool {
		return a.start_frame < b.start_frame
	})
	slice.sort_by(expr_events[:], proc(a, b: audio.Expr_Event) -> bool {
		return a.start_frame < b.start_frame
	})
	return events, expr_events
}
