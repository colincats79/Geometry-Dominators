extends SceneTree
## Makes the game's chiptune music and sound effects as .wav files in res://audio/.
## Everything is synthesized from code, so there are no outside assets.
##
## Run from the project folder, then re-import so Godot picks up the new files:
##   Godot_console.exe --headless --path . --script res://tools/generate_audio.gd
##   Godot_console.exe --headless --path . --import
##
## Change a song's bpm / root / prog / seed below to get a different tune.

const RATE := 22050
const Levels := preload("res://scripts/levels.gd")
const MAJOR := [0, 2, 4, 5, 7, 9, 11]
const MINOR := [0, 2, 3, 5, 7, 8, 10]

## Rhythms for one bar of melody: [start step, length in steps], 16 steps per bar.
const RHYTHMS := [
	[[0, 4], [4, 2], [6, 2], [8, 4], [12, 4]],
	[[0, 2], [2, 2], [4, 4], [8, 2], [10, 2], [12, 4]],
	[[0, 6], [6, 2], [8, 6], [14, 2]],
	[[0, 2], [2, 2], [4, 2], [6, 2], [8, 8]],
	[[0, 3], [3, 3], [6, 2], [8, 3], [11, 3], [14, 2]],
]
const ENDING_RHYTHM := [[0, 4], [4, 4], [8, 8]]

var rng := RandomNumberGenerator.new()
var noise := RandomNumberGenerator.new()


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://audio"))
	var songs := [
		{"file": "menu.wav", "bpm": 104.0, "root": 57, "scale": MINOR, "prog": [0, 5, 2, 6],
			"seed": 3, "seconds": 36.0, "drive": false},
		{"file": "level_1.wav", "bpm": 124.0, "root": 60, "scale": MAJOR, "prog": [0, 4, 5, 3],
			"seed": 11, "seconds": Levels.length_seconds(0) + 4.0, "drive": true},
		{"file": "level_2.wav", "bpm": 138.0, "root": 62, "scale": MINOR, "prog": [0, 6, 5, 4],
			"seed": 23, "seconds": Levels.length_seconds(1) + 4.0, "drive": true},
		{"file": "level_3.wav", "bpm": 152.0, "root": 57, "scale": MINOR, "prog": [0, 3, 5, 6],
			"seed": 41, "seconds": Levels.length_seconds(2) + 4.0, "drive": true},
		{"file": "level_4.wav", "bpm": 132.0, "root": 64, "scale": MAJOR, "prog": [0, 5, 3, 4],
			"seed": 57, "seconds": Levels.length_seconds(3) + 4.0, "drive": true},
		{"file": "level_5.wav", "bpm": 146.0, "root": 59, "scale": MINOR, "prog": [0, 5, 6, 4],
			"seed": 73, "seconds": Levels.length_seconds(4) + 4.0, "drive": true},
		{"file": "level_6.wav", "bpm": 158.0, "root": 62, "scale": MINOR, "prog": [0, 3, 4, 6],
			"seed": 91, "seconds": Levels.length_seconds(5) + 4.0, "drive": true},
		{"file": "level_7.wav", "bpm": 140.0, "root": 65, "scale": MAJOR, "prog": [0, 4, 5, 3],
			"seed": 107, "seconds": Levels.length_seconds(6) + 4.0, "drive": true},
	]
	for song in songs:
		var start := Time.get_ticks_msec()
		_save_wav("res://audio/" + song.file, _render_song(song))
		print("%s  %.1fs long  (made in %.1fs)" % [song.file, song.seconds, (Time.get_ticks_msec() - start) / 1000.0])
	_save_wav("res://audio/crash.wav", _render_crash())
	_save_wav("res://audio/win.wav", _render_win())
	print("crash.wav, win.wav done")
	quit()


# --- Songs ------------------------------------------------------------------

func _render_song(s: Dictionary) -> PackedFloat32Array:
	rng.seed = s.seed
	noise.seed = s.seed
	var step: float = 60.0 / s.bpm / 4.0
	var bar := step * 16.0
	var bars := ceili(s.seconds / bar)
	var buf := PackedFloat32Array()
	buf.resize(int(s.seconds * RATE) + RATE)

	var phrase_a := _make_phrase(s, 9)
	var phrase_b := _make_phrase(s, 11)
	var drive: bool = s.drive

	for b in bars:
		var t0 := b * bar
		var chord: int = s.prog[b % 4]
		var intro := b < 2
		var section := (b - 2) / 8  # which 8-bar section after the intro
		var in_b := not intro and section % 2 == 1
		var second_half := not intro and (b - 2) % 8 >= 4

		# Bass: eighth notes on the chord root, with octave hops.
		var root := _midi(s, chord) - 12
		var pattern := [0, 0, 12, 0, 0, 12, 0, 7]
		for i in 8:
			_add_tone(buf, t0 + i * step * 2, step * 1.8, root + pattern[i], 1, 0.32, 0.5, 4.0)

		# Drums.
		for st in 16:
			var t := t0 + st * step
			var kick := st % 8 == 0 or (drive and st % 4 == 0)
			if kick:
				_add_kick(buf, t, 0.55)
			if not intro and st % 8 == 4:
				_add_snare(buf, t, 0.3 if drive else 0.18)
			if st % 4 == 2 or (in_b and drive and st % 2 == 0):
				_add_hat(buf, t, 0.12)

		if intro:
			continue

		# Arpeggio sparkle in the busier parts.
		if in_b or second_half:
			var tones := [0, 2, 4, 7]
			for st in 16:
				var deg: int = chord + tones[st % 4] + 7
				_add_tone(buf, t0 + st * step, step * 0.9, _midi(s, deg), 0, 0.07, 0.125, 9.0)

		# Lead melody.
		var phrase := phrase_b if in_b else phrase_a
		var bar_in_phrase := (b - 2) % 4
		for note in phrase:
			if note[0] / 16 != bar_in_phrase:
				continue
			var start: float = t0 + (note[0] % 16) * step
			_add_tone(buf, start, note[1] * step * 0.92, _midi(s, note[2]), 0, 0.17,
				0.5 if in_b else 0.25, 2.5)

	# Fade the last two seconds.
	var total := int(s.seconds * RATE)
	var fade := 2 * RATE
	for i in buf.size():
		if i >= total:
			buf[i] = 0.0
		elif i > total - fade:
			buf[i] *= float(total - i) / fade
	return buf


## A 4-bar tune: Array of [step 0..63, length in steps, scale degree].
func _make_phrase(s: Dictionary, center: int) -> Array:
	var notes := []
	var deg := center
	for b in 4:
		var chord: int = s.prog[b]
		var rhythm: Array = ENDING_RHYTHM if b == 3 else RHYTHMS[rng.randi() % RHYTHMS.size()]
		for i in rhythm.size():
			if i == 0 or (b == 3 and i == rhythm.size() - 1):
				deg = _nearest_chord_tone(deg, chord)
			else:
				deg = clampi(deg + [-2, -1, -1, 1, 1, 2][rng.randi() % 6], center - 4, center + 5)
			notes.append([b * 16 + rhythm[i][0], rhythm[i][1], deg])
	return notes


func _nearest_chord_tone(deg: int, chord: int) -> int:
	for offset in [0, -1, 1, -2, 2, -3, 3]:
		if posmod(deg + offset - chord, 7) in [0, 2, 4]:
			return deg + offset
	return deg


func _midi(s: Dictionary, degree: int) -> int:
	var scale: Array = s.scale
	return s.root + 12 * floori(degree / 7.0) + scale[posmod(degree, 7)]


# --- Instruments --------------------------------------------------------------

## wave 0 = square (with duty), 1 = triangle.
func _add_tone(buf: PackedFloat32Array, t: float, dur: float, midi: int, wave: int,
		vol: float, duty: float, decay: float) -> void:
	var inc := 440.0 * pow(2.0, (midi - 69) / 12.0) / RATE
	var start := int(t * RATE)
	var n := int(dur * RATE)
	var release := mini(int(0.015 * RATE), n)
	var phase := 0.0
	for i in n:
		var idx := start + i
		if idx >= buf.size():
			break
		var tt := float(i) / RATE
		var env := minf(1.0, tt / 0.004) * exp(-tt * decay)
		if i > n - release:
			env *= float(n - i) / release
		var v: float
		if wave == 0:
			v = 1.0 if phase < duty else -1.0
		else:
			v = 4.0 * absf(phase - 0.5) - 1.0
		buf[idx] += v * env * vol
		phase += inc
		if phase >= 1.0:
			phase -= 1.0


func _add_kick(buf: PackedFloat32Array, t: float, vol: float) -> void:
	var start := int(t * RATE)
	var phase := 0.0
	for i in int(0.18 * RATE):
		var idx := start + i
		if idx >= buf.size():
			break
		var tt := float(i) / RATE
		phase += (45.0 + 110.0 * exp(-tt * 30.0)) / RATE
		buf[idx] += sin(TAU * phase) * exp(-tt * 18.0) * vol


func _add_snare(buf: PackedFloat32Array, t: float, vol: float) -> void:
	var start := int(t * RATE)
	for i in int(0.16 * RATE):
		var idx := start + i
		if idx >= buf.size():
			break
		var tt := float(i) / RATE
		var v := noise.randf_range(-1, 1) * exp(-tt * 22.0) * 0.8 + sin(TAU * 190.0 * tt) * exp(-tt * 35.0) * 0.4
		buf[idx] += v * vol


func _add_hat(buf: PackedFloat32Array, t: float, vol: float) -> void:
	var start := int(t * RATE)
	var last := 0.0
	for i in int(0.04 * RATE):
		var idx := start + i
		if idx >= buf.size():
			break
		var n := noise.randf_range(-1, 1)
		buf[idx] += (n - last) * 0.5 * exp(-float(i) / RATE * 70.0) * vol
		last = n


# --- Sound effects ------------------------------------------------------------

func _render_crash() -> PackedFloat32Array:
	noise.seed = 99
	var buf := PackedFloat32Array()
	buf.resize(int(0.6 * RATE))
	var phase := 0.0
	for i in buf.size():
		var tt := float(i) / RATE
		phase += (380.0 * exp(-tt * 6.0) + 50.0) / RATE
		var square := 1.0 if fmod(phase, 1.0) < 0.5 else -1.0
		buf[i] = (noise.randf_range(-1, 1) * 0.7 + square * 0.4) * exp(-tt * 6.0)
	return buf


func _render_win() -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	buf.resize(int(1.2 * RATE))
	var notes := [72, 76, 79, 84]
	for i in notes.size():
		var dur := 0.6 if i == notes.size() - 1 else 0.1
		_add_tone(buf, i * 0.1, dur, notes[i], 0, 0.5, 0.25, 3.0)
		_add_tone(buf, i * 0.1, dur, notes[i] - 12, 1, 0.4, 0.5, 3.0)
	return buf


# --- Output -------------------------------------------------------------------

func _save_wav(path: String, buf: PackedFloat32Array) -> void:
	var peak := 0.0001
	for v in buf:
		peak = maxf(peak, absf(v))
	var gain := 0.9 / peak
	var data := PackedByteArray()
	data.resize(buf.size() * 2)
	for i in buf.size():
		data.encode_s16(i * 2, int(clampf(buf[i] * gain, -1.0, 1.0) * 32767.0))

	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer("RIFF".to_ascii_buffer())
	f.store_32(36 + data.size())
	f.store_buffer("WAVE".to_ascii_buffer())
	f.store_buffer("fmt ".to_ascii_buffer())
	f.store_32(16)
	f.store_16(1)  # PCM
	f.store_16(1)  # mono
	f.store_32(RATE)
	f.store_32(RATE * 2)
	f.store_16(2)
	f.store_16(16)
	f.store_buffer("data".to_ascii_buffer())
	f.store_32(data.size())
	f.store_buffer(data)
	f.close()
