package main

import "audio"
import "audio/dsp"
import "core:math"
import "core:os"
import "core:strings"
import "core:testing"
import "visuals/layer"
import "visuals/score"
import "visuals/theory"

@(test)
test_all_sample_scores_roundtrip_and_tie_engraving :: proc(t: ^testing.T) {
	sample_paths := [?]string {
		"tests/baroque_trio.toml",
		"tests/brass.toml",
		"tests/choral.toml",
		"tests/guitar_harp_nocturne.toml",
		"tests/orchestral_fanfare.toml",
		"tests/single.toml",
		"tests/strings.toml",
		"tests/wind_serenade.toml",
		"tests/woodwinds.toml",
	}

	font_bytes, font_err := os.read_entire_file("Bravura.otf", context.allocator)
	testing.expect(t, font_err == nil, "Bravura.otf should be readable")
	defer delete(font_bytes)

	fonts := layer.Fonts{}
	fonts.music.font_bytes = font_bytes

	tmp_a := "/tmp/notation_test_rt_a.toml"
	tmp_b := "/tmp/notation_test_rt_b.toml"
	tmp_pdf := "/tmp/notation_test_out.pdf"
	defer os.remove(tmp_a)
	defer os.remove(tmp_b)
	defer os.remove(tmp_pdf)

	// 1. Always test deterministic in-memory demo score sparse-default omission
	{
		demo := score.make_demo()
		defer score.destroy(&demo)
		testing.expect(t, score.save(&demo, tmp_a), "Failed to save make_demo()")
		demo_bytes, demo_err := os.read_entire_file(tmp_a, context.allocator)
		defer delete(demo_bytes)
		testing.expect(t, demo_err == nil, "Saved demo TOML should be readable")
		testing.expect(
			t,
			!strings.contains(string(demo_bytes), "tempo:") && !strings.contains(string(demo_bytes), "slurs ="),
			"Default score must omit tempo: and slurs = on save",
		)
	}

	// 2. Round-trip any local sample scores present in `tests/`
	for path in sample_paths {
		orig_bytes, orig_err := os.read_entire_file(path, context.allocator)
		if orig_err != nil {
			continue
		}
		defer delete(orig_bytes)

		s1, ok1 := score.load(path)
		testing.expectf(t, ok1, "Failed to load %s", path)
		if !ok1 {
			continue
		}
		defer score.destroy(&s1)

		testing.expectf(t, score.save(&s1, tmp_a), "Failed first save for %s", path)
		s2, ok2 := score.load(tmp_a)
		testing.expectf(t, ok2, "Failed reload for %s", path)
		defer score.destroy(&s2)
		testing.expectf(t, score.save(&s2, tmp_b), "Failed second save for %s", path)

		bytes_a, err_a := os.read_entire_file(tmp_a, context.allocator)
		bytes_b, err_b := os.read_entire_file(tmp_b, context.allocator)
		defer delete(bytes_a)
		defer delete(bytes_b)
		testing.expect(t, err_a == nil && err_b == nil, "Temp round-trip files should be readable")
		testing.expectf(
			t,
			string(bytes_a) == string(bytes_b),
			"Round-trip TOML serialization not idempotent for %s",
			path,
		)
		orig_has_tempo := strings.contains(string(orig_bytes), "tempo:") || strings.contains(string(orig_bytes), "bpm")
		orig_has_slurs := strings.contains(string(orig_bytes), "slurs")
		testing.expectf(
			t,
			strings.contains(string(bytes_a), "tempo:") == orig_has_tempo &&
				strings.contains(string(bytes_a), "slurs =") == orig_has_slurs,
			"Sample %s should preserve sparse default omission for tempo and slurs",
			path,
		)

		layout := score.compute_score_layout(&s1, &fonts.music)
		cmds: [dynamic]layer.Pdf_Cmd
		defer delete(cmds)
		pdf_layer := layer.Layer {
			space    = .World,
			visible  = true,
			pdf_cmds = &cmds,
		}
		score.draw_score(&pdf_layer, &s1, &layout, &fonts)
		testing.expectf(t, len(cmds) > 0, "Expected PDF commands for %s", path)

		if path == "tests/guitar_harp_nocturne.toml" {
			curve_cnt := 0
			for cmd in cmds {
				if _, is_curve := cmd.(layer.Pdf_Curve); is_curve {
					curve_cnt += 1
				}
			}
			testing.expect(
				t,
				curve_cnt >= 1,
				"guitar_harp_nocturne.toml contains a tie (B3~ ~B3) and must emit a Pdf_Curve tie arc",
			)
			testing.expect(t, score.export_pdf(&s1, &fonts, tmp_pdf), "PDF export should succeed")
		}

		gl_layer := layer.Layer {
			space   = .World,
			visible = true,
		}
		defer delete(gl_layer.verts)
		score.draw_score(&gl_layer, &s1, &layout, &fonts)
		testing.expectf(t, len(gl_layer.verts) > 0, "Expected GL vertices for %s", path)

		evs, exs := bake_score_playback(&s1, 0, audio.SAMPLE_RATE)
		defer delete(evs)
		defer delete(exs)
		testing.expectf(t, len(evs) > 0, "Expected baked playback events for %s", path)
	}

	fonts.music.font_bytes = nil
}

@(test)
test_tie_toggling_and_edit_hygiene :: proc(t: ^testing.T) {
	s := score.make_demo()
	defer score.destroy(&s)

	c4 := theory.Pitch{step = .C, octave = 4, alter = 0}

	// Append C4 quarter, then append another C4 quarter with `is_tied = true`
	mut1, _ := score.apply_note_target(
		&s,
		score.Note_Target{kind = .Append_Entry, part_idx = 0, staff_idx = 0, measure_idx = 0, pitch = c4, effective_dur = {1, 4}},
		.Quarter,
		false,
		false,
		.None,
		.None,
		false,
	)
	mut2, _ := score.apply_note_target(
		&s,
		score.Note_Target{kind = .Append_Entry, part_idx = 0, staff_idx = 0, measure_idx = 0, pitch = c4, effective_dur = {1, 4}},
		.Quarter,
		false,
		false,
		.None,
		.None,
		true,
	)
	// Append a quarter rest at entry 2
	mut3, _ := score.apply_note_target(
		&s,
		score.Note_Target{kind = .Append_Entry, part_idx = 0, staff_idx = 0, measure_idx = 0, effective_dur = {1, 4}},
		.Quarter,
		false,
		true,
		.None,
	)
	testing.expect(t, mut1 && mut2 && mut3, "Note entry should succeed")

	v := &s.parts[0].staves[0].measures[0].voices[0]
	testing.expect(t, v.entries[0].notes[0].tie_start, "First C4 should have tie_start set")
	testing.expect(t, v.entries[1].notes[0].tie_end, "Second C4 should have tie_end set")

	// Toggling tie on entry 1 (followed by a rest at entry 2) should populate entry 2 with tied C4
	sn1 := score.Selected_Note{active = true, part_idx = 0, staff_idx = 0, measure_idx = 0, voice_idx = 0, entry_idx = 1, note_idx = 0}
	testing.expect(t, score.toggle_selected_note_tie(&s, sn1), "Tying into rest should succeed")
	testing.expect(t, v.entries[1].notes[0].tie_start, "Entry 1 should now tie forward")
	testing.expect(t, len(v.entries[2].notes) == 1 && v.entries[2].notes[0].tie_end, "Rest at entry 2 should become tied C4")

	// Stepping entry 1's pitch up/down must cleanly unlink both entry 0's tie_start and entry 2's tie_end
	testing.expect(t, score.step_selected_note_pitch(&s, &sn1, -1), "Pitch step should succeed")
	testing.expect(t, !v.entries[0].notes[0].tie_start, "Orphaned tie_start on entry 0 should be cleaned")
	testing.expect(t, !v.entries[1].notes[0].tie_start && !v.entries[1].notes[0].tie_end, "Stepped note ties should be cleared")
	testing.expect(t, !v.entries[2].notes[0].tie_end, "Orphaned tie_end on entry 2 should be cleaned")
}

@(test)
test_slurs_portamento_toml_and_legato_dsp_retargeting :: proc(t: ^testing.T) {
	s := score.make_demo()
	defer score.destroy(&s)
	s.parts[0].sound = .Flute

	pitches := [4]theory.Pitch {
		{step = .C, octave = 5, alter = 0},
		{step = .D, octave = 5, alter = 0},
		{step = .E, octave = 5, alter = 0},
		{step = .G, octave = 5, alter = 0},
	}
	for p in pitches {
		score.apply_note_target(
			&s,
			score.Note_Target{kind = .Append_Entry, part_idx = 0, staff_idx = 0, measure_idx = 0, pitch = p, effective_dur = {1, 4}},
			.Quarter,
			false,
			false,
			.None,
		)
	}

	// Slur beats 1-2 (C5 -> D5) and Portamento beats 3-4 (E5 -> G5)
	sel_slur := score.Selection {
		active        = true,
		start_staff   = 0,
		end_staff     = 0,
		start_measure = 0,
		end_measure   = 0,
		start_beat    = {0, 1},
		end_beat      = {1, 2},
	}
	sel_port := score.Selection {
		active        = true,
		start_staff   = 0,
		end_staff     = 0,
		start_measure = 0,
		end_measure   = 0,
		start_beat    = {1, 2},
		end_beat      = {1, 1},
	}
	testing.expect(t, score.apply_selection_phrase(&s, sel_slur, .Slur), "Applying slur should succeed")
	testing.expect(t, score.apply_selection_phrase(&s, sel_port, .Portamento), "Applying portamento should succeed")
	s.parts[0].staves[0].phrases[0].dy = -0.35

	// Round-trip via TOML
	tmp_path := "/tmp/notation_test_slurs.toml"
	defer os.remove(tmp_path)
	testing.expect(t, score.save(&s, tmp_path), "Saving score with slurs should succeed")
	loaded, l_ok := score.load(tmp_path)
	testing.expect(t, l_ok, "Loading score with slurs should succeed")
	defer score.destroy(&loaded)

	testing.expect(t, len(loaded.parts[0].staves[0].phrases) == 2, "Expected 2 phrase marks after reload")
	testing.expect(t, loaded.parts[0].staves[0].phrases[0].kind == .Slur, "First mark should be Slur")
	testing.expect(t, abs(loaded.parts[0].staves[0].phrases[0].dy - (-0.35)) < 0.001, "Custom slur dy offset should round-trip")
	testing.expect(t, loaded.parts[0].staves[0].phrases[1].kind == .Portamento, "Second mark should be Portamento")

	// Verify playback baking emits overlapping outgoing note + .Legato and .Portamento flags
	evs, exs := bake_score_playback(&loaded, 0, audio.SAMPLE_RATE)
	defer delete(evs)
	defer delete(exs)
	testing.expect(t, len(evs) == 4, "Expected 4 note events")
	if len(evs) == 4 {
		testing.expect(t, evs[0].start_frame + evs[0].dur_frames > evs[1].start_frame, "Slurred note 0 must overlap note 1 onset")
		testing.expect(t, .Legato in evs[1].articulation, "Note 1 must carry .Legato")
		testing.expect(t, !(.Legato in evs[2].articulation), "Note 2 starts new phrase without .Legato")
		testing.expect(t, evs[2].start_frame + evs[2].dur_frames > evs[3].start_frame, "Portamento note 2 must overlap note 3 onset")
		testing.expect(t, .Portamento in evs[3].articulation, "Note 3 must carry .Portamento")

		// Headless DSP Mixer verification: ensure legato retargets the single active voice rather than spawning a 2nd voice
		m := new(audio.Mixer)
		defer free(m)
		m.sample_rate = f32(audio.SAMPLE_RATE)
		m.rng_state = dsp.RNG_SEED_DEFAULT
		dsp.reverb_init(&m.reverb, m.sample_rate)
		m.events = evs[:]
		m.expr_events = exs[:]
		m.playing = true

		target_check_frame := evs[1].start_frame + 16
		non_silent := false
		all_finite := true
		for m.frame_cursor <= target_check_frame {
			l, r := audio.mixer_step_frame(m)
			if math.is_nan(l) || math.is_inf(l, 0) || math.is_nan(r) || math.is_inf(r, 0) {
				all_finite = false
			}
			if abs(l) > 1e-5 || abs(r) > 1e-5 {
				non_silent = true
			}
		}
		active_cnt := 0
		gliding_cnt := 0
		for &v in m.voices {
			if v.stage != .Idle {
				active_cnt += 1
				if v.glide_mul > 0.0 {
					gliding_cnt += 1
				}
			}
		}
		testing.expect(t, all_finite && non_silent, "Mixer output must be finite and non-silent")
		testing.expect(t, active_cnt == 1 && gliding_cnt == 1, "Legato transition must retarget the existing single voice with pitch glide")
	}
}

@(test)
test_tempo_and_repeat_unrolling_timeline :: proc(t: ^testing.T) {
	s := score.make_demo()
	defer score.destroy(&s)

	// Set initial tempo = 150 BPM on bars 0..3, then override bars 2..3 to 100 BPM
	testing.expect(t, score.apply_score_tempo(&s, {}, 150.0), "Setting score tempo should succeed")
	sel_tail := score.Selection {
		active        = true,
		start_staff   = 0,
		end_staff     = 0,
		start_measure = 2,
		end_measure   = 3,
	}
	testing.expect(t, score.apply_score_tempo(&s, sel_tail, 100.0), "Setting mid-score tempo should succeed")

	// Forward repeat at bar 1 (right barline of bar 0 = Repeat_Start), end repeat at bar 2 (right barline of bar 2 = Repeat_End)
	score.set_measure_barline(&s, 0, .Repeat_Start)
	score.set_measure_barline(&s, 2, .Repeat_End)

	// Round-trip via TOML
	tmp_path := "/tmp/notation_test_tempo_rep.toml"
	defer os.remove(tmp_path)
	testing.expect(t, score.save(&s, tmp_path), "Saving tempo/repeat score should succeed")
	loaded, ok := score.load(tmp_path)
	testing.expect(t, ok, "Reloading tempo/repeat score should succeed")
	defer score.destroy(&loaded)

	testing.expect(t, abs(score.measure_effective_bpm(&loaded, 0) - 150.0) < 0.05, "Bar 0 BPM should be 150")
	testing.expect(t, abs(score.measure_effective_bpm(&loaded, 1) - 150.0) < 0.05, "Bar 1 BPM should be 150")
	testing.expect(t, abs(score.measure_effective_bpm(&loaded, 2) - 100.0) < 0.05, "Bar 2 BPM should be 100")
	testing.expect(t, abs(score.measure_effective_bpm(&loaded, 3) - 100.0) < 0.05, "Bar 3 BPM should be 100")

	// Schedule must unroll [0, 1, 2, 1, 2, 3]
	sched := build_playback_schedule(&loaded, 0, 48000)
	defer delete(sched)
	expected_bars := [6]int{0, 1, 2, 1, 2, 3}
	testing.expect(t, len(sched) == len(expected_bars), "Repeat schedule should unroll to 6 bars")
	if len(sched) == len(expected_bars) {
		for exp_m, idx in expected_bars {
			testing.expectf(t, sched[idx].measure_idx == exp_m, "Sched[%d] expected bar %d, got %d", idx, exp_m, sched[idx].measure_idx)
		}
		// At 48 kHz in 4/4: 150 BPM -> 4 * (60/150) * 48000 = 76800 frames; 100 BPM -> 4 * (60/100) * 48000 = 115200 frames
		testing.expect(t, sched[0].dur_frames == 76800, "150 BPM 4/4 bar should be 76800 frames")
		testing.expect(t, sched[2].dur_frames == 115200, "100 BPM 4/4 bar should be 115200 frames")
	}
}

@(test)
test_measure_limit_256_and_history_phrases :: proc(t: ^testing.T) {
	s := score.make_demo()
	defer score.destroy(&s)

	hist: score.History
	defer score.history_destroy(&hist)

	pre := score.history_capture(&s, {}, .Select, {})
	sel := score.select_all_measures(&s)
	score.apply_selection_phrase(&s, sel, .Slur_Above)
	score.apply_score_tempo(&s, {}, 136.0)
	score.history_record_pre(&hist, pre)

	testing.expect(t, len(s.parts[0].staves[0].phrases) == 1, "Phrase should exist before undo")
	tool := score.Editor_Tool{mode = .Select}
	testing.expect(t, score.history_undo(&hist, &s, &sel, &tool), "Undo should succeed")
	testing.expect(t, len(s.parts[0].staves[0].phrases) == 0, "Phrase should be removed after undo")
	testing.expect(t, abs(score.measure_effective_bpm(&s, 0) - 120.0) < 0.05, "Tempo should revert to 120 after undo")
	testing.expect(t, score.history_redo(&hist, &s, &sel, &tool), "Redo should succeed")
	testing.expect(t, len(s.parts[0].staves[0].phrases) == 1, "Phrase should be restored after redo")
	testing.expect(t, abs(score.measure_effective_bpm(&s, 0) - 136.0) < 0.05, "Tempo should restore to 136 after redo")

	// Verify insert_measure scales beyond the old 64-bar ceiling
	for score.measure_count(&s) < 80 {
		ok := score.insert_measure(&s, score.measure_count(&s))
		testing.expect(t, ok, "insert_measure should succeed past 64 measures up to MAX_MEASURES")
		if !ok {
			break
		}
	}
	testing.expect(t, score.measure_count(&s) == 80, "Score should reach 80 measures")
}
