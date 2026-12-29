extends Node

## Gerenciador de áudio 100% procedural (AudioStreamWAV 16-bit mono, zero arquivos externos).
## Sintetiza passos por superfície, SFX de ações, ambiência por bioma e música suave.
## Nota: intencionalmente sem class_name para não colidir com o singleton AudioManager.

const SAMPLE_RATE: int = 22050
const SFX_POOL_SIZE: int = 6

var _sfx_streams: Dictionary = {}
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0

var _music_player: AudioStreamPlayer
var _amb_wind: AudioStreamPlayer
var _amb_water: AudioStreamPlayer
var _amb_birds: AudioStreamPlayer
var _amb_snow: AudioStreamPlayer

var _master_vol: float = 0.85
var _music_vol: float = 0.45
var _sfx_vol: float = 0.80

var _target_wind: float = 0.25
var _target_water: float = 0.0
var _target_birds: float = 0.20
var _target_snow: float = 0.0

var _cur_wind: float = 0.0
var _cur_water: float = 0.0
var _cur_birds: float = 0.0
var _cur_snow: float = 0.0


func _ready() -> void:
	_build_sfx_pool()
	_synthesize_all_clips()
	_start_ambient_loops()

	if GameState != null:
		GameState.settings_changed.connect(apply_volumes)
	apply_volumes()


func _build_sfx_pool() -> void:
	for i in range(SFX_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_sfx_pool.append(p)

	_music_player = AudioStreamPlayer.new()
	add_child(_music_player)

	_amb_wind = AudioStreamPlayer.new()
	_amb_water = AudioStreamPlayer.new()
	_amb_birds = AudioStreamPlayer.new()
	_amb_snow = AudioStreamPlayer.new()
	add_child(_amb_wind)
	add_child(_amb_water)
	add_child(_amb_birds)
	add_child(_amb_snow)


func _synthesize_all_clips() -> void:
	_sfx_streams["step_grass"] = _make_filtered_noise(0.11, 0.22, 0.14, 1.0, false)
	_sfx_streams["step_sand"] = _make_filtered_noise(0.12, 0.16, 0.35, 1.1, false)
	_sfx_streams["step_stone"] = _make_stone_tap(0.09)
	_sfx_streams["step_snow"] = _make_filtered_noise(0.14, 0.14, 0.60, 0.9, false)
	_sfx_streams["step_water"] = _make_splash(0.22)

	_sfx_streams["jump"] = _make_tone_sweep(0.14, 180.0, 360.0, 0.20)
	_sfx_streams["land"] = _make_tone_sweep(0.12, 130.0, 58.0, 0.24)
	_sfx_streams["chop"] = _make_chop_sound()
	_sfx_streams["mine"] = _make_mine_sound()
	_sfx_streams["pickup"] = _make_chord_blip([523.25, 659.25, 783.99], 0.20, 0.18)
	_sfx_streams["build"] = _make_build_sound()
	_sfx_streams["discover"] = _make_chord_blip([392.0, 523.25, 659.25, 783.99], 0.55, 0.20)
	_sfx_streams["ui_click"] = _make_tone_sweep(0.055, 620.0, 480.0, 0.12)
	_sfx_streams["dig"] = _make_filtered_noise(0.18, 0.18, 0.42, 0.85, false)
	_sfx_streams["cast"] = _make_tone_sweep(0.20, 290.0, 680.0, 0.16)
	_sfx_streams["fish_bite"] = _make_chord_blip([880.0, 1174.66, 1318.5], 0.34, 0.24)
	_sfx_streams["smelt"] = _make_chord_blip([440.0, 554.37, 659.25, 880.0], 0.42, 0.20)

	_sfx_streams["amb_wind"] = _make_wind_loop(3.0, 0.08, 0.20)
	_sfx_streams["amb_water"] = _make_water_loop(2.6, 0.22)
	_sfx_streams["amb_birds"] = _make_birds_loop(6.0, 0.16)
	_sfx_streams["amb_snow"] = _make_wind_loop(3.0, 0.15, 0.14)
	_sfx_streams["music_explore"] = _make_music_loop(16.0, 0.18)


func _start_ambient_loops() -> void:
	_amb_wind.stream = _sfx_streams["amb_wind"]
	_amb_wind.volume_db = -80.0
	_amb_wind.play()

	_amb_water.stream = _sfx_streams["amb_water"]
	_amb_water.volume_db = -80.0
	_amb_water.play()

	_amb_birds.stream = _sfx_streams["amb_birds"]
	_amb_birds.volume_db = -80.0
	_amb_birds.play()

	_amb_snow.stream = _sfx_streams["amb_snow"]
	_amb_snow.volume_db = -80.0
	_amb_snow.play()

	_music_player.stream = _sfx_streams["music_explore"]
	_music_player.volume_db = -80.0
	_music_player.play()


func apply_volumes() -> void:
	if GameState != null:
		_master_vol = clampf(float(GameState.settings.get("master_volume", 0.85)), 0.0, 1.0)
		_music_vol = clampf(float(GameState.settings.get("music_volume", 0.45)), 0.0, 1.0)
		_sfx_vol = clampf(float(GameState.settings.get("sfx_volume", 0.80)), 0.0, 1.0)

	var music_lin: float = _master_vol * _music_vol * 0.55
	_music_player.volume_db = _lin_to_db(music_lin)


func set_environment_state(
	biome_id: int,
	water_proximity: float,
	wind_level: float,
	is_raining: bool,
	is_night: bool
) -> void:
	_target_wind = clampf(0.14 + wind_level * 0.72 + (0.35 if is_raining else 0.0), 0.0, 1.0)
	_target_water = clampf(water_proximity * 0.85 + (0.55 if is_raining else 0.0), 0.0, 1.0)

	var cold_biome: bool = (biome_id == 4 or biome_id == 5) # TAIGA or SNOWY
	_target_snow = 0.65 if cold_biome else 0.0

	var forest_like: bool = (biome_id == 0 or biome_id == 1 or biome_id == 6 or biome_id == 7)
	if is_night or is_raining or biome_id == 3 or biome_id == 5:
		_target_birds = 0.0
	elif forest_like:
		_target_birds = 0.48
	else:
		_target_birds = 0.18


func _process(delta: float) -> void:
	var blend: float = 1.0 - exp(-2.2 * delta)
	_cur_wind = lerpf(_cur_wind, _target_wind, blend)
	_cur_water = lerpf(_cur_water, _target_water, blend)
	_cur_birds = lerpf(_cur_birds, _target_birds, blend)
	_cur_snow = lerpf(_cur_snow, _target_snow, blend)

	var amb_gain: float = _master_vol * _sfx_vol * 0.45
	_amb_wind.volume_db = _lin_to_db(_cur_wind * amb_gain)
	_amb_water.volume_db = _lin_to_db(_cur_water * amb_gain)
	_amb_birds.volume_db = _lin_to_db(_cur_birds * amb_gain)
	_amb_snow.volume_db = _lin_to_db(_cur_snow * amb_gain * 0.85)


func play_sfx(sfx_name: String, pitch_jitter: float = 0.08) -> void:
	if not _sfx_streams.has(sfx_name):
		return
	var gain: float = _master_vol * _sfx_vol
	if gain <= 0.005:
		return
	var p: AudioStreamPlayer = _sfx_pool[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_pool.size()
	p.stream = _sfx_streams[sfx_name]
	p.volume_db = _lin_to_db(gain * 0.85)
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.play()


func play_footstep(surface: String) -> void:
	var key: String = "step_grass"
	match surface:
		"sand":
			key = "step_sand"
		"stone":
			key = "step_stone"
		"snow":
			key = "step_snow"
		"water":
			key = "step_water"
		_:
			key = "step_grass"
	play_sfx(key, 0.12)


func _lin_to_db(lin: float) -> float:
	if lin <= 0.0005:
		return -80.0
	return clampf(linear_to_db(lin), -80.0, 0.0)


func _wrap_wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var count: int = samples.size()
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in range(count):
		var v: int = clampi(int(round(clampf(samples[i], -1.0, 1.0) * 32767.0)), -32768, 32767)
		bytes.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = count
	return wav


func _make_filtered_noise(duration: float, alpha: float, amp: float, decay: float, loop: bool) -> AudioStreamWAV:
	var count: int = int(duration * float(SAMPLE_RATE))
	var out := PackedFloat32Array()
	out.resize(count)
	var lp: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 4201 + count
	for i in range(count):
		var t: float = float(i) / float(maxi(count - 1, 1))
		var env: float = sin(PI * t) * pow(1.0 - t, decay)
		var raw: float = rng.randf_range(-1.0, 1.0)
		lp = lp + alpha * (raw - lp)
		out[i] = lp * env * amp * 2.4
	return _wrap_wav(out, loop)


func _make_stone_tap(duration: float) -> AudioStreamWAV:
	var count: int = int(duration * float(SAMPLE_RATE))
	var out := PackedFloat32Array()
	out.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8102
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = exp(-t * 48.0)
		var click: float = sin(TAU * 420.0 * t) * 0.45 + sin(TAU * 910.0 * t) * 0.25 + rng.randf_range(-0.4, 0.4)
		out[i] = click * env * 0.36
	return _wrap_wav(out, false)


func _make_splash(duration: float) -> AudioStreamWAV:
	var count: int = int(duration * float(SAMPLE_RATE))
	var out := PackedFloat32Array()
	out.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3309
	var lp: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var norm: float = t / duration
		var env: float = sin(PI * clampf(norm * 2.5, 0.0, 1.0)) * exp(-t * 10.0)
		lp = lp + 0.30 * (rng.randf_range(-1.0, 1.0) - lp)
		var bubble: float = sin(TAU * (300.0 + norm * 420.0) * t) * 0.16
		out[i] = (lp * 1.4 + bubble) * env * 0.45
	return _wrap_wav(out, false)


func _make_tone_sweep(duration: float, f0: float, f1: float, amp: float) -> AudioStreamWAV:
	var count: int = int(duration * float(SAMPLE_RATE))
	var out := PackedFloat32Array()
	out.resize(count)
	var phase: float = 0.0
	for i in range(count):
		var norm: float = float(i) / float(maxi(count - 1, 1))
		var freq: float = lerpf(f0, f1, norm)
		phase += TAU * freq / float(SAMPLE_RATE)
		var env: float = sin(PI * norm) * (1.0 - norm * 0.4)
		out[i] = sin(phase) * env * amp
	return _wrap_wav(out, false)


func _make_chop_sound() -> AudioStreamWAV:
	var duration: float = 0.18
	var count: int = int(duration * float(SAMPLE_RATE))
	var out := PackedFloat32Array()
	out.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5511
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = exp(-t * 28.0)
		var thud: float = sin(TAU * lerpf(190.0, 75.0, minf(t * 9.0, 1.0)) * t) * 0.65
		var crack: float = rng.randf_range(-0.6, 0.6) * exp(-t * 60.0)
		out[i] = (thud + crack) * env * 0.55
	return _wrap_wav(out, false)


func _make_mine_sound() -> AudioStreamWAV:
	var duration: float = 0.22
	var count: int = int(duration * float(SAMPLE_RATE))
	var out := PackedFloat32Array()
	out.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 6617
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var ring: float = (sin(TAU * 1380.0 * t) * 0.38 + sin(TAU * 2120.0 * t) * 0.22) * exp(-t * 18.0)
		var hit: float = rng.randf_range(-0.7, 0.7) * exp(-t * 70.0)
		out[i] = (ring + hit) * 0.42
	return _wrap_wav(out, false)


func _make_build_sound() -> AudioStreamWAV:
	var duration: float = 0.28
	var count: int = int(duration * float(SAMPLE_RATE))
	var out := PackedFloat32Array()
	out.resize(count)
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var hit1: float = sin(TAU * 160.0 * t) * exp(-t * 32.0) * 0.55
		var hit2: float = 0.0
		if t > 0.11:
			var t2: float = t - 0.11
			hit2 = sin(TAU * 240.0 * t2) * exp(-t2 * 26.0) * 0.62
		out[i] = (hit1 + hit2) * 0.62
	return _wrap_wav(out, false)


func _make_chord_blip(freqs: Array, duration: float, amp: float) -> AudioStreamWAV:
	var count: int = int(duration * float(SAMPLE_RATE))
	var out := PackedFloat32Array()
	out.resize(count)
	var step_len: float = duration / float(maxi(freqs.size(), 1))
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var val: float = 0.0
		for n in range(freqs.size()):
			var start_t: float = float(n) * step_len * 0.55
			if t >= start_t:
				var dt: float = t - start_t
				var env: float = minf(dt * 40.0, 1.0) * exp(-dt * 6.5)
				val += sin(TAU * float(freqs[n]) * dt) * env
		out[i] = (val / float(maxi(freqs.size(), 1))) * amp * 1.4
	return _wrap_wav(out, false)


func _make_wind_loop(duration: float, alpha: float, amp: float) -> AudioStreamWAV:
	var count: int = int(duration * float(SAMPLE_RATE))
	var out := PackedFloat32Array()
	out.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001 + int(alpha * 1000.0)
	var lp: float = 0.0
	for i in range(count):
		var norm: float = float(i) / float(count)
		var swell: float = 0.65 + 0.35 * sin(TAU * norm)
		var raw: float = rng.randf_range(-1.0, 1.0)
		lp = lp + alpha * (raw - lp)
		out[i] = lp * swell * amp * 3.0
	# Crossfade suave nas pontas para loop sem estalo
	var fade: int = mini(2048, count / 8)
	for i in range(fade):
		var w: float = float(i) / float(fade)
		var tail_idx: int = count - fade + i
		out[i] = lerpf(out[tail_idx], out[i], w)
	return _wrap_wav(out, true)


func _make_water_loop(duration: float, amp: float) -> AudioStreamWAV:
	var count: int = int(duration * float(SAMPLE_RATE))
	var out := PackedFloat32Array()
	out.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9102
	var lp1: float = 0.0
	var lp2: float = 0.0
	for i in range(count):
		var norm: float = float(i) / float(count)
		var raw: float = rng.randf_range(-1.0, 1.0)
		lp1 = lp1 + 0.25 * (raw - lp1)
		lp2 = lp2 + 0.06 * (raw - lp2)
		var shimmer: float = 0.72 + 0.28 * sin(TAU * norm * 3.0)
		out[i] = (lp1 - lp2 * 0.6) * shimmer * amp * 2.2
	var fade: int = mini(2048, count / 8)
	for i in range(fade):
		var w: float = float(i) / float(fade)
		out[i] = lerpf(out[count - fade + i], out[i], w)
	return _wrap_wav(out, true)


func _make_birds_loop(duration: float, amp: float) -> AudioStreamWAV:
	var count: int = int(duration * float(SAMPLE_RATE))
	var out := PackedFloat32Array()
	out.resize(count)
	var chirps := [
		{ "t0": 0.45, "dur": 0.14, "f0": 2300.0, "f1": 3100.0 },
		{ "t0": 0.64, "dur": 0.11, "f0": 2700.0, "f1": 2150.0 },
		{ "t0": 2.40, "dur": 0.18, "f0": 1950.0, "f1": 2850.0 },
		{ "t0": 4.20, "dur": 0.12, "f0": 2550.0, "f1": 3250.0 },
		{ "t0": 4.38, "dur": 0.12, "f0": 2850.0, "f1": 2250.0 },
	]
	for c in chirps:
		var start_i: int = int(float(c["t0"]) * float(SAMPLE_RATE))
		var len_i: int = int(float(c["dur"]) * float(SAMPLE_RATE))
		var phase: float = 0.0
		for k in range(len_i):
			var idx: int = start_i + k
			if idx >= count:
				break
			var norm: float = float(k) / float(maxi(len_i - 1, 1))
			var freq: float = lerpf(float(c["f0"]), float(c["f1"]), sin(norm * PI * 0.5))
			phase += TAU * freq / float(SAMPLE_RATE)
			var env: float = sin(PI * norm) * sin(PI * norm)
			out[idx] += sin(phase) * env * amp
	return _wrap_wav(out, true)


func _make_music_loop(duration: float, amp: float) -> AudioStreamWAV:
	var count: int = int(duration * float(SAMPLE_RATE))
	var out := PackedFloat32Array()
	out.resize(count)
	# Progressão suave pentatônica em Dó maior (4 acordes x 4s)
	var chords := [
		[261.63, 329.63, 392.00], # C
		[220.00, 261.63, 329.63], # Am
		[174.61, 220.00, 261.63], # F
		[196.00, 246.94, 293.66], # G
	]
	var chord_len: float = duration / float(chords.size())
	var melody_notes := [523.25, 659.25, 587.33, 440.0, 523.25, 392.0, 440.0, 523.25]
	var note_len: float = duration / float(melody_notes.size())

	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var ci: int = mini(int(t / chord_len), chords.size() - 1)
		var ct: float = fmod(t, chord_len) / chord_len
		var pad_env: float = sin(PI * ct) * 0.65 + 0.25
		var pad: float = 0.0
		for f in chords[ci]:
			pad += sin(TAU * float(f) * t) + 0.22 * sin(TAU * float(f) * 2.0 * t)
		pad /= float(chords[ci].size()) * 1.4

		var ni: int = mini(int(t / note_len), melody_notes.size() - 1)
		var nt: float = fmod(t, note_len)
		var bell_env: float = minf(nt * 12.0, 1.0) * exp(-nt * 2.2)
		var bell: float = sin(TAU * float(melody_notes[ni]) * nt) * bell_env * 0.42

		out[i] = (pad * pad_env * 0.55 + bell) * amp

	var fade: int = mini(4096, count / 10)
	for i in range(fade):
		var w: float = float(i) / float(fade)
		out[i] = lerpf(out[count - fade + i], out[i], w)
	return _wrap_wav(out, true)
