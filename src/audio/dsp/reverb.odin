package audio_dsp

// Prime-ish delay lengths tuned for 48 kHz (~24–33 ms combs, stereo spread on right channel).
@(private = "file", rodata)
COMB_TUNING_L := [4]int{1187, 1301, 1433, 1559}
@(private = "file", rodata)
COMB_TUNING_R := [4]int{1213, 1327, 1459, 1583}
@(private = "file", rodata)
ALLPASS_TUNING_L := [2]int{241, 557}
@(private = "file", rodata)
ALLPASS_TUNING_R := [2]int{263, 577}

@(private = "file")
DENORMAL_GUARD :: f32(1e-15)

reverb_init :: proc "contextless" (rev: ^Stereo_Reverb, sample_rate: f32) {
	sr_scale := sample_rate > 0.0 ? sample_rate / 48000.0 : 1.0
	for i in 0 ..< 4 {
		rev.combs_l[i].size = clamp(int(f32(COMB_TUNING_L[i]) * sr_scale + 0.5), 64, REVERB_COMB_CAP)
		rev.combs_r[i].size = clamp(int(f32(COMB_TUNING_R[i]) * sr_scale + 0.5), 64, REVERB_COMB_CAP)
		rev.combs_l[i].idx = 0
		rev.combs_r[i].idx = 0
		rev.combs_l[i].filter_store = 0.0
		rev.combs_r[i].filter_store = 0.0
	}
	for i in 0 ..< 2 {
		rev.allpass_l[i].size = clamp(int(f32(ALLPASS_TUNING_L[i]) * sr_scale + 0.5), 32, REVERB_ALLPASS_CAP)
		rev.allpass_r[i].size = clamp(int(f32(ALLPASS_TUNING_R[i]) * sr_scale + 0.5), 32, REVERB_ALLPASS_CAP)
		rev.allpass_l[i].idx = 0
		rev.allpass_r[i].idx = 0
	}
	rev.feedback = 0.77
	rev.damp = 0.32
	rev.wet = 0.10
	rev.initialized = true
}

@(private = "file")
comb_step :: proc "contextless" (c: ^Comb_Filter, input, feedback, damp: f32) -> f32 {
	out := c.buf[c.idx]
	store := out * (1.0 - damp) + c.filter_store * damp
	if abs(store) < DENORMAL_GUARD {
		store = 0.0
	}
	c.filter_store = store
	next_in := input + store * feedback
	if abs(next_in) < DENORMAL_GUARD {
		next_in = 0.0
	}
	c.buf[c.idx] = next_in
	c.idx += 1
	if c.idx >= c.size {
		c.idx = 0
	}
	return out
}

@(private = "file")
allpass_step :: proc "contextless" (ap: ^Allpass_Filter, input: f32) -> f32 {
	buf_out := ap.buf[ap.idx]
	w := input + buf_out * 0.5
	if abs(w) < DENORMAL_GUARD {
		w = 0.0
	}
	ap.buf[ap.idx] = w
	ap.idx += 1
	if ap.idx >= ap.size {
		ap.idx = 0
	}
	// Canonical unitary Schroeder all-pass: |H(e^jw)| == 1.0 across all frequencies.
	return buf_out - w * 0.5
}

// Processes one mono send sample `(dry_l + dry_r) * 0.5` and returns scaled stereo wet reflections.
reverb_step :: proc "contextless" (rev: ^Stereo_Reverb, mono_in: f32, sample_rate: f32) -> (wet_l, wet_r: f32) {
	if !rev.initialized {
		reverb_init(rev, sample_rate)
	}

	send := mono_in * 0.18
	acc_l: f32 = 0.0
	acc_r: f32 = 0.0
	for i in 0 ..< 4 {
		acc_l += comb_step(&rev.combs_l[i], send, rev.feedback, rev.damp)
		acc_r += comb_step(&rev.combs_r[i], send, rev.feedback, rev.damp)
	}

	for i in 0 ..< 2 {
		acc_l = allpass_step(&rev.allpass_l[i], acc_l)
		acc_r = allpass_step(&rev.allpass_r[i], acc_r)
	}

	return acc_l * rev.wet, acc_r * rev.wet
}
