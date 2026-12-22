package main

import "audio"
import "visuals/score"
import "visuals/theory"

compute_score_playhead :: proc(
	aud: ^audio.Engine,
	cursor: Playback_Cursor,
	s: ^score.Score,
) -> score.Playhead {
	if !audio.is_playing(aud) {
		return {}
	}
	sr := aud.sample_rate > 0 ? aud.sample_rate : audio.SAMPLE_RATE
	sched := build_playback_schedule(s, cursor.start_measure, sr, cursor.override_bpm)
	defer delete(sched)
	if len(sched) == 0 {
		return {}
	}

	raw_frame := audio.current_frame(aud)
	lat := u64(audio.BUFFER_FRAMES)
	audible_frame := raw_frame > lat ? (raw_frame - lat) : 0

	for sb in sched {
		if audible_frame >= sb.start_frame && audible_frame < sb.start_frame + sb.dur_frames {
			frac := clamp(
				f32(f64(audible_frame - sb.start_frame) / f64(max(u64(1), sb.dur_frames))),
				0.0,
				0.9999,
			)
			beats := max(1, int(sb.cap.num))
			beat_num := clamp(int(frac * f32(beats)) + 1, 1, beats)
			return score.Playhead {
				active      = true,
				measure_idx = sb.measure_idx,
				beat_frac   = frac,
				beat_num    = beat_num,
			}
		}
	}
	return {}
}

start_score_playback :: proc(
	aud: ^audio.Engine,
	cursor: ^Playback_Cursor,
	s: ^score.Score,
	sel: score.Selection,
) -> bool {
	start_bar := sel.active ? sel.start_measure : 0
	events, expr_events := bake_score_playback(s, start_bar, aud.sample_rate)
	if len(events) == 0 && start_bar > 0 {
		delete(events)
		delete(expr_events)
		start_bar = 0
		events, expr_events = bake_score_playback(s, 0, aud.sample_rate)
	}
	defer delete(events)
	defer delete(expr_events)

	if len(events) == 0 {
		audio.stop(aud)
		return false
	}

	if cursor != nil {
		cursor.start_measure = start_bar
		cursor.override_bpm = 0.0
	}
	audio.play_events(aud, events[:], 0, expr_events[:])
	return true
}

toggle_score_playback :: proc(
	aud: ^audio.Engine,
	cursor: ^Playback_Cursor,
	s: ^score.Score,
	sel: score.Selection,
) {
	if audio.is_playing(aud) {
		audio.stop(aud)
	}
	else {
		start_score_playback(aud, cursor, s, sel)
	}
}

preview_score_note :: proc(
	aud: ^audio.Engine,
	s: ^score.Score,
	part_idx, staff_idx, measure_idx: int,
	beat: theory.Rational,
	pitch: theory.Pitch,
	dur_rat: theory.Rational,
	artic_kind: theory.Articulation_Kind = .None,
) {
	if part_idx < 0 || part_idx >= len(s.parts) {
		return
	}
	bpm := score.measure_effective_bpm(s, measure_idx)
	hz := theory.pitch_to_hz(pitch)
	dur := theory.rational_to_seconds(dur_rat, bpm)
	art_set, dur_ratio, art_gain_mul, _ := articulation_playback_profile(artic_kind)
	if dur_ratio < 0.999 {
		dur *= dur_ratio
	}
	inst := resolve_part_instrument(s.parts[part_idx])
	preview_mul: f32 = 1.0
	if staff_idx >= 0 && staff_idx < len(s.parts[part_idx].staves) {
		st := &s.parts[part_idx].staves[staff_idx]
		pos_w := score.staff_pos_to_whole(st, measure_idx, beat)
		preview_mul, _, _, _, _, _, _ = score.evaluate_staff_note_dynamics(
			s,
			part_idx,
			staff_idx,
			pos_w,
			pos_w + 0.25,
		)
	}
	audio.trigger_note(
		aud,
		hz,
		dur,
		audio.DEFAULT_GAIN * preview_mul * art_gain_mul,
		inst,
		0.0,
		art_set,
	)
}
