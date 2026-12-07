## Proyecto Fobos — sonido. Usa los sonidos del WAD (DS*) si hay uno cargado; si no, los sintetiza
## al arrancar (sonidos propios, procedurales). Los mods pueden reemplazar cualquiera con
## mods/<mod>/sounds/DSPISTOL.ogg (o .wav). Posicional en 3D con un grupo de reproductores.
class_name SoundBank
extends Node3D

const S := 1.0 / 32.0
const RATE := 22050
var wad: WadStack = null
var mod_files := {}
var cache := {}
var players3d := []
var players2d := []
var by_origin := {}
var next3d := 0
var next2d := 0
var volume_db := 0.0
var music: AudioStreamPlayer
var mus: MusicPlayer
var music_volume := 0.7
var current_song := ""

func setup(w: WadStack, mods: Dictionary) -> void:
	wad = w; mod_files = mods
	for i in 24:
		var p := AudioStreamPlayer3D.new()
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.unit_size = 160.0 * S
		p.max_distance = 1200.0 * S
		p.panning_strength = 1.0
		add_child(p); players3d.append(p)
	for i in 8:
		var q := AudioStreamPlayer.new()
		add_child(q); players2d.append(q)
	music = AudioStreamPlayer.new()
	music.volume_db = -8.0
	add_child(music)
	mus = MusicPlayer.new()
	add_child(mus)

func stream_for(name: String) -> AudioStream:
	if cache.has(name): return cache[name]
	var lump := "DS" + name.to_upper()
	var st: AudioStream = null
	var mp: String = mod_files.get("sounds/" + lump, "")
	if mp != "":
		if mp.to_lower().ends_with(".ogg"): st = AudioStreamOggVorbis.load_from_file(mp)
		elif mp.to_lower().ends_with(".wav"): st = AudioStreamWAV.load_from_file(mp)
	if st == null and wad != null: st = wad.sound(lump)
	if st == null: st = Synth.make(name)
	cache[name] = st
	return st

## ev = {sfx, origin, x, y}
func play_event(ev: Dictionary, listener_z: float) -> void:
	var st := stream_for(ev.sfx)
	if st == null: return
	if ev.get("origin") == null:
		var q: AudioStreamPlayer = players2d[next2d]; next2d = (next2d + 1) % players2d.size()
		q.stream = st; q.volume_db = volume_db; q.play()
		return
	var key = ev.origin.get_instance_id() if ev.origin is Object else str(ev.origin)
	var p: AudioStreamPlayer3D = by_origin.get(key)
	if p == null or p.playing == false or not is_instance_valid(p):
		p = players3d[next3d]; next3d = (next3d + 1) % players3d.size()
	by_origin[key] = p
	p.stream = st
	p.volume_db = volume_db
	p.position = Vector3(ev.x * S, listener_z, -ev.y * S)
	p.play()

## Música de un mapa, por orden: OGG de un mod (music/D_E1M1.ogg) → partitura MUS del WAD →
## tema original de Fobos (nivel incluido y menú) → ambiente sintetizado.
func play_music(map_name: String) -> void:
	var lump := MusicPlayer.lump_for_map(map_name) if map_name != "FOBOS1" else "D_FOBOS1"
	if lump == current_song and (music.playing or mus.playing): return
	current_song = lump
	music.stop(); mus.stop()
	var mp: String = mod_files.get("music/" + lump, mod_files.get("music/D_" + map_name.to_upper(), ""))
	if mp != "" and mp.to_lower().ends_with(".ogg"):
		music.stream = AudioStreamOggVorbis.load_from_file(mp)
		music.play()
		return
	if wad != null and lump != "":
		var l = wad.find(lump)
		if l != null:
			var evs := MusicPlayer.parse_mus(l.data)
			if evs.is_empty(): evs = MusicPlayer.parse_midi(l.data)   # Freedoom trae MIDI
			if not evs.is_empty():
				mus.play_events(evs)
				return
	if map_name == "FOBOS1" or wad == null:
		mus.play_events(MusicPlayer.fobos_theme())
		return
	music.stream = Synth.ambient()
	music.play()

## Para toda la música y los efectos (al salir del juego).
func stop_all() -> void:
	music.stop(); mus.stop()
	for p in players3d: p.stop()
	for p in players2d: p.stop()
	current_song = ""

## Volumen de la música, 0-1.
func set_music_volume(v: float) -> void:
	music_volume = v
	mus.volume = v
	music.volume_db = linear_to_db(maxf(v, 0.001)) - 8.0

# ==================================================================== sintetizador
class Synth:
	static var _amb: AudioStreamWAV = null

	static func _wav(buf: PackedFloat32Array, loop := false) -> AudioStreamWAV:
		var data := PackedByteArray(); data.resize(buf.size() * 2)
		for i in buf.size(): data.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32000.0))
		var w := AudioStreamWAV.new()
		w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = RATE; w.data = data
		if loop:
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD; w.loop_end = buf.size()
		return w

	## ruido filtrado con envolvente: dur s, lp 0..1 (suavizado), decay, tono opcional (Hz inicio→fin)
	static func _layer(buf: PackedFloat32Array, dur: float, gain: float, lp: float, decay: float, f0 := 0.0, f1 := 0.0, wave := "noise", attack := 0.003, start := 0.0, vib := 0.0) -> void:
		var n := int(dur * RATE); var s0 := int(start * RATE)
		var y := 0.0; var ph := 0.0
		for i in n:
			var t := float(i) / RATE
			var env := minf(1.0, t / maxf(attack, 0.0001)) * exp(-t * decay)
			var v := 0.0
			if wave == "noise":
				v = randf_range(-1, 1)
			else:
				var f := lerpf(f0, f1, t / dur) * (1.0 + vib * sin(t * 38.0))
				ph = fmod(ph + f / RATE, 1.0)
				match wave:
					"sin": v = sin(ph * TAU)
					"saw": v = ph * 2.0 - 1.0
					"sq": v = 1.0 if ph < 0.5 else -1.0
			y += (v - y) * lp
			var k := s0 + i
			if k < buf.size(): buf[k] += y * env * gain

	static func _buf(dur: float) -> PackedFloat32Array:
		var b := PackedFloat32Array(); b.resize(int(dur * RATE)); return b

	static func make(name: String) -> AudioStream:
		var b: PackedFloat32Array
		match name:
			"pistol":
				b = _buf(0.35); _layer(b, 0.3, 0.9, 0.6, 22); _layer(b, 0.25, 0.8, 1.0, 18, 140, 50, "sin")
			"shotgn":
				b = _buf(0.7); _layer(b, 0.6, 1.0, 0.45, 9); _layer(b, 0.4, 1.0, 1.0, 10, 110, 40, "sin")
				_layer(b, 0.08, 0.5, 1.0, 40, 0, 0, "noise", 0.001, 0.42); _layer(b, 0.08, 0.5, 1.0, 40, 0, 0, "noise", 0.001, 0.55)
			"dshtgn":
				b = _buf(0.9); _layer(b, 0.8, 1.0, 0.4, 6); _layer(b, 0.5, 1.0, 1.0, 7, 90, 30, "sin")
			"sgcock", "dbopn", "dbload", "dbcls", "swtchn", "swtchx", "pstop":
				b = _buf(0.2); _layer(b, 0.06, 0.8, 0.9, 60); _layer(b, 0.06, 0.6, 0.9, 60, 0, 0, "noise", 0.001, 0.08)
				if name == "swtchx": _layer(b, 0.15, 0.4, 1.0, 10, 600, 300, "sq", 0.003, 0.02)
			"punch":
				b = _buf(0.25); _layer(b, 0.2, 1.0, 0.25, 20); _layer(b, 0.2, 0.8, 1.0, 20, 90, 40, "sin")
			"plasma":
				b = _buf(0.4); _layer(b, 0.35, 0.5, 1.0, 9, 900, 300, "saw"); _layer(b, 0.3, 0.3, 0.5, 12)
			"rlaunc", "firsht":
				b = _buf(0.6); _layer(b, 0.55, 0.8, 0.12, 5, 0, 0, "noise", 0.03); _layer(b, 0.4, 0.4, 1.0, 6, 300, 120, "saw", 0.01)
			"rxplod", "barexp", "firxpl":
				b = _buf(1.3); _layer(b, 1.2, 1.0, 0.2, 3.5); _layer(b, 0.9, 1.0, 1.0, 4, 70, 25, "sin"); _layer(b, 0.3, 0.6, 0.8, 12)
			"bfg":
				b = _buf(1.0); _layer(b, 0.9, 0.6, 1.0, 2, 200, 900, "saw", 0.3); _layer(b, 0.9, 0.3, 0.3, 2, 0, 0, "noise", 0.3)
			"sawup", "sawidl", "sawful", "sawhit":
				b = _buf(0.5); _layer(b, 0.45, 0.6, 1.0, 2, 95 if name == "sawidl" else 140, 110 if name == "sawidl" else 170, "saw", 0.01, 0.0, 0.15)
			"itemup":
				b = _buf(0.18); _layer(b, 0.08, 0.5, 1.0, 20, 880, 880, "sq", 0.002); _layer(b, 0.08, 0.5, 1.0, 20, 1320, 1320, "sq", 0.002, 0.07)
			"wpnup":
				b = _buf(0.4)
				for k in 3: _layer(b, 0.12, 0.45, 1.0, 12, 440 * (1 + k * 0.5), 440 * (1 + k * 0.5), "sq", 0.002, k * 0.1)
			"getpow":
				b = _buf(0.7)
				for k in 5: _layer(b, 0.15, 0.4, 1.0, 10, 330 * pow(1.26, k), 330 * pow(1.26, k), "saw", 0.002, k * 0.1)
			"oof", "noway":
				b = _buf(0.3); _layer(b, 0.25, 0.7, 1.0, 12, 160, 110, "saw", 0.01); _layer(b, 0.2, 0.4, 0.15, 14)
			"plpain":
				b = _buf(0.45); _layer(b, 0.4, 0.7, 1.0, 7, 260, 160, "saw", 0.01, 0.0, 0.08); _layer(b, 0.35, 0.4, 0.2, 8)
			"pldeth", "pdiehi":
				b = _buf(1.0); _layer(b, 0.9, 0.7, 1.0, 3, 380, 90, "saw", 0.01, 0.0, 0.1); _layer(b, 0.8, 0.4, 0.2, 4)
			"doropn", "dorcls", "bdopn", "bdcls", "pstart", "stnmov":
				var d := 0.25 if name in ["bdopn", "bdcls", "stnmov"] else 0.7
				b = _buf(d + 0.1); _layer(b, d, 0.7, 0.05, 2.0, 0, 0, "noise", 0.02); _layer(b, d, 0.4, 1.0, 2.0, 55, 50, "saw", 0.02)
			"telept":
				b = _buf(0.9); _layer(b, 0.8, 0.5, 1.0, 3, 1600, 200, "sin", 0.01); _layer(b, 0.8, 0.3, 0.4, 3)
			"claw", "sgtatk", "skeswg":
				b = _buf(0.35); _layer(b, 0.3, 0.8, 0.3, 10, 0, 0, "noise", 0.04)
			"slop":
				b = _buf(0.6); _layer(b, 0.5, 0.9, 0.08, 6); _layer(b, 0.3, 0.6, 1.0, 8, 120, 50, "sin")
			"hoof", "metal", "bspwlk":
				b = _buf(0.35); _layer(b, 0.3, 0.9, 0.3, 12); _layer(b, 0.3, 0.7, 1.0, 10, 70, 40, "sin")
			_:
				# voces de monstruos: gruñidos con formantes, distintos por nombre
				var h := absi(hash(name))
				var base := 70.0 + float(h % 90)
				var dur := 0.6 if ("sit" in name or "dth" in name or "sklatk" == name) else 0.35
				b = _buf(dur + 0.1)
				var fall := 0.45 if "dth" in name else (1.2 if "pain" in name else 0.85)
				_layer(b, dur, 0.55, 1.0, 3.0, base * 1.6, base * fall, "saw", 0.02, 0.0, 0.12)
				_layer(b, dur, 0.35, 1.0, 3.0, base * 2.4, base * 1.5 * fall, "sq", 0.03, 0.0, 0.07)
				_layer(b, dur, 0.5, 0.12, 3.5, 0, 0, "noise", 0.03)
		# normalizar
		var mx := 0.001
		for v in b: mx = maxf(mx, absf(v))
		for i in b.size(): b[i] = b[i] / mx * 0.9
		return _wav(b)

	## zumbido ambiental en bucle (música por defecto del nivel incluido)
	static func ambient() -> AudioStreamWAV:
		if _amb: return _amb
		var dur := 4.0
		var b := _buf(dur)
		for f in [55.0, 55.4, 82.5, 110.2]:
			var ph := 0.0
			var y := 0.0
			for i in b.size():
				var t := float(i) / RATE
				ph = fmod(ph + f / RATE, 1.0)
				y += ((ph * 2.0 - 1.0) - y) * 0.02
				b[i] += y * 0.25 * (0.75 + 0.25 * sin(t * TAU / dur * 2.0 + f))
		var n := 0.0
		for i in b.size():
			n += (randf_range(-1, 1) - n) * 0.01
			b[i] += n * 0.6
		_amb = _wav(b, true)
		return _amb
