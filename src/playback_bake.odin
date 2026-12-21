package main

import "audio"
import "shared"
import "visuals/score"
import "visuals/theory"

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
	start_pos, end_pos: theory.Rational,
	artic_kind: theory.Articulation_Kind = .None,
) {
	dur := theory.rational_sub(end_pos, start_pos)
	if dur.num <= 0 || dur.den <= 0 || start_pos.den <= 0 {
		return
	}

	sr := ctx.sample_rate > 0 ? ctx.sample_rate : audio.SAMPLE_RATE
	frames_per_whole := shared.frames_per_whole(sr, ctx.bpm)

	start_whole := f64(start_pos.num) / f64(start_pos.den)
	dur_whole := f64(dur.num) / f64(dur.den)

	start_frame := u64(max(0.0, start_whole * frames_per_whole) + 0.5)
	raw_dur := max(u64(1), u64(max(0.0, dur_whole * frames_per_whole) + 0.5))

	art_set, dur_ratio, art_gain_mul, full_tenuto := articulation_playback_profile(artic_kind)
	gap := full_tenuto ? min(u64(sr) / 180, raw_dur / 24) : min(u64(sr) / 45, raw_dur / 6)
	dur_frames := max(u64(1), raw_dur - gap)
	if dur_ratio < 0.999 {
		dur_frames = max(u64(1), u64(f64(raw_dur) * f64(dur_ratio) + 0.5))
	}

	abs_start := ctx.start_bar_abs_whole + start_whole
	abs_end := abs_start + dur_whole
	onset_mul, has_ramp, ramp_delay_w, ramp_dur_w, ramp_target_expr, is_fp, is_sfz :=
		score.evaluate_staff_note_dynamics(
			ctx.s,
			ctx.part_idx,
			ctx.staff_idx,
			abs_start,
			abs_end,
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
open_pending_tie :: proc(
	ties: ^[16]Pending_Tie,
	events: ^[dynamic]audio.Note_Event,
	expr_events: ^[dynamic]audio.Expr_Event,
	ctx: Note_Emit_Ctx,
	pitch: theory.Pitch,
	start_pos, end_pos: theory.Rational,
	artic: theory.Articulation_Kind,
) {
	slot := -1
	for &t, i in ties {
		if !t.active {
			slot = i
			break
		}
	}
	if slot < 0 {
		emit_note_event(
			events,
			expr_events,
			ctx,
			ties[0].pitch,
			ties[0].start_pos,
			ties[0].end_pos,
			ties[0].artic,
		)
		slot = 0
	}
	ties[slot] = Pending_Tie {
		active    = true,
		pitch     = pitch,
		start_pos = start_pos,
		end_pos   = end_pos,
		artic     = artic,
	}
}

resolve_part_instrument :: proc "contextless" (part: score.Part) -> audio.Instrument {
	return shared.resolve_sound_instrument(part.sound, part.name)
}

bake_score_playback :: proc(
	s: ^score.Score,
	start_measure: int,
	sample_rate: i32,
	bpm: f32 = audio.DEFAULT_BPM,
) -> (
	events: [dynamic]audio.Note_Event,
	expr_events: [dynamic]audio.Expr_Event,
) {
	total_bars := score.measure_count(s)
	if total_bars <= 0 {
		return events, expr_events
	}

	start_bar := clamp(start_measure, 0, total_bars - 1)
	p_lo, p_hi := score.visible_part_range(s)
	vis_count := max(1, p_hi - p_lo)
	next_line_id: int = 1

	for p_idx in p_lo ..< p_hi {
		part := &s.parts[p_idx]
		inst := resolve_part_instrument(part^)
		part_pan := vis_count > 1 ? (-0.38 + 0.76 * (f32(p_idx - p_lo) / f32(vis_count - 1))) : f32(0.0)
		for &staff, st_idx in part.staves {
			if start_bar >= len(staff.measures) {
				continue
			}
			start_bar_abs_whole := score.staff_pos_to_whole(&staff, start_bar, {0, 1})

			max_voices := 0
			for m_idx in start_bar ..< len(staff.measures) {
				max_voices = max(max_voices, len(staff.measures[m_idx].voices))
			}

			for v_idx in 0 ..< max_voices {
				line_id: u8 = next_line_id <= 255 ? u8(next_line_id) : 0
				next_line_id += 1
				emit_ctx := Note_Emit_Ctx {
					s                   = s,
					part_idx            = p_idx,
					staff_idx           = st_idx,
					start_bar_abs_whole = start_bar_abs_whole,
					sample_rate         = sample_rate,
					bpm                 = bpm,
					instrument          = inst,
					pan                 = part_pan,
					part_id             = line_id,
				}

				ties: [16]Pending_Tie
				bar_start := theory.Rational{0, 1}

				for m_idx in start_bar ..< len(staff.measures) {
					sm := &staff.measures[m_idx]
					cap := theory.measure_capacity(sm.meta)

					if v_idx < len(sm.voices) {
						cur_off := theory.Rational{0, 1}
						for &entry in sm.voices[v_idx].entries {
							entry_start := theory.rational_add(bar_start, cur_off)
							entry_end := theory.rational_add(entry_start, entry.duration)

							for &t in ties {
								if t.active && theory.rational_cmp(t.end_pos, entry_start) != 0 {
									emit_note_event(
										&events,
										&expr_events,
										emit_ctx,
										t.pitch,
										t.start_pos,
										t.end_pos,
										t.artic,
									)
									t.active = false
								}
							}

							for note in entry.notes {
								if note.tie_end {
									matched := false
									for &t in ties {
										if t.active &&
										   t.pitch == note.pitch &&
										   theory.rational_cmp(t.end_pos, entry_start) == 0 {
											t.end_pos = entry_end
											if !note.tie_start {
												emit_note_event(
													&events,
													&expr_events,
													emit_ctx,
													t.pitch,
													t.start_pos,
													t.end_pos,
													t.artic,
												)
												t.active = false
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
												entry_start,
												entry_end,
												entry.articulation,
											)
										}
										else {
											emit_note_event(
												&events,
												&expr_events,
												emit_ctx,
												note.pitch,
												entry_start,
												entry_end,
												entry.articulation,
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
										entry_start,
										entry_end,
										entry.articulation,
									)
								}
								else {
									emit_note_event(
										&events,
										&expr_events,
										emit_ctx,
										note.pitch,
										entry_start,
										entry_end,
										entry.articulation,
									)
								}
							}

							for &t in ties {
								if t.active && theory.rational_cmp(t.end_pos, entry_end) != 0 {
									emit_note_event(
										&events,
										&expr_events,
										emit_ctx,
										t.pitch,
										t.start_pos,
										t.end_pos,
										t.artic,
									)
									t.active = false
								}
							}

							cur_off = theory.rational_add(cur_off, entry.duration)
						}
					}

					bar_start = theory.rational_add(bar_start, cap)
				}

				for &t in ties {
					if t.active {
						emit_note_event(
							&events,
							&expr_events,
							emit_ctx,
							t.pitch,
							t.start_pos,
							t.end_pos,
							t.artic,
						)
						t.active = false
					}
				}
			}
		}
	}

	return events, expr_events
}

bake_score_events :: proc(
	s: ^score.Score,
	start_measure: int,
	sample_rate: i32,
	bpm: f32 = audio.DEFAULT_BPM,
) -> [dynamic]audio.Note_Event {
	events, expr_events := bake_score_playback(s, start_measure, sample_rate, bpm)
	delete(expr_events)
	return events
}
