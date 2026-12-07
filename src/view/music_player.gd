## Proyecto Fobos — música. Reproduce las partituras MUS del WAD (D_E1M1…) con un sintetizador
## propio de formas de onda (una por familia de instrumentos General MIDI) y percusión sintetizada,
## y trae un tema original para el nivel incluido. Cada nota es un AudioStreamPlayer con la onda en
## bucle y pitch_scale, así que mezcla el motor y GDScript solo lleva el secuenciador y las envolventes.
## Formato MUS: https://doomwiki.org/wiki/MUS (140 tics por segundo, canal 15 = percusión).
class_name MusicPlayer
extends Node

const MIX := 44100
const PERIOD := 128                       # muestras por ciclo de las ondas en bucle
const BASE_FREQ := float(MIX) / PERIOD    # 344,53 Hz
const TICK_HZ := 140.0
const NVOICES := 24
const PERC_CH := 15
const MIX_GAIN := 1.0            # ganancia general de los instrumentos melódicos (la percusión va aparte)

## Envolventes por familia (programa GM / 8): [ataque s, caída s, sostenido 0-1, liberación s]
const ENV := [[0.004, 0.7, 0.12, 0.25], [0.002, 0.35, 0.0, 0.2], [0.01, 0.1, 0.9, 0.08], [0.003, 0.5, 0.2, 0.2],
	[0.004, 0.45, 0.55, 0.1], [0.07, 0.3, 0.8, 0.3], [0.06, 0.3, 0.8, 0.3], [0.025, 0.2, 0.8, 0.15],
	[0.025, 0.2, 0.8, 0.12], [0.035, 0.2, 0.8, 0.15], [0.004, 0.2, 0.75, 0.1], [0.2, 0.5, 0.8, 0.5],
	[0.05, 0.5, 0.6, 0.4], [0.005, 0.4, 0.3, 0.2], [0.002, 0.3, 0.0, 0.15], [0.01, 0.3, 0.5, 0.2]]
const ENV_DIST := [0.004, 1.6, 0.6, 0.1]  # guitarra saturada (programas 29 y 30), la base del rock de DOOM

## Nombres de la música de DOOM II por número de mapa (MAP01 = D_RUNNIN…).
const DOOM2_MUSIC := ["RUNNIN", "STALKS", "COUNTD", "BETWEE", "DOOM", "THE_DA", "SHAWN", "DDTBLU", "IN_CIT", "DEAD",
	"STLKS2", "THEDA2", "DOOM2", "DDTBL2", "RUNNI2", "DEAD2", "STLKS3", "ROMERO", "SHAWN2", "MESSAG",
	"COUNT2", "DDTBL3", "AMPIE", "THEDA3", "ADRIAN", "MESSG2", "ROMER2", "TENSE", "SHAWN3", "OPENIN", "EVIL", "ULTIMA"]

static var _waves := {}
static var _drums := {}

var volume := 0.8
var events: Array = []      # [tipo, canal, a, b, retraso_en_tics]
var pos := 0
var wait := 0.0
var playing := false
var voices: Array = []
var ch_prog := PackedInt32Array()
var ch_vol := PackedInt32Array()
var ch_vel := PackedInt32Array()
var ch_bend := PackedFloat32Array()

func _ready() -> void:
	for i in NVOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		voices.append({"p": p, "on": false, "ch": -1, "note": -1, "t": 0.0, "rel": false, "amp": 0.0, "gain": 0.0, "env": ENV[0], "drum": false, "age": 0})
	_reset_channels()

func _reset_channels() -> void:
	ch_prog.resize(16); ch_vol.resize(16); ch_vel.resize(16); ch_bend.resize(16)
	for c in 16:
		ch_prog[c] = 0; ch_vol[c] = 100; ch_vel[c] = 100; ch_bend[c] = 0.0

## Nombre del lump de música de un mapa: D_E1M1 o, en DOOM II, D_RUNNIN…
static func lump_for_map(map_name: String) -> String:
	if map_name.begins_with("MAP"):
		var n := int(map_name.substr(3))
		if n >= 1 and n <= DOOM2_MUSIC.size(): return "D_" + DOOM2_MUSIC[n - 1]
		return ""
	return "D_" + map_name.to_upper()

func play_events(evs: Array) -> void:
	stop()
	events = evs
	if events.is_empty(): return
	pos = 0; wait = 0.0
	_reset_channels()
	playing = true

func stop() -> void:
	playing = false
	for v in voices:
		v.on = false
		v.p.stop()

## Lee una canción MIDI estándar (formato 0 o 1, la música de Freedoom) y la pasa a los mismos eventos
## que parse_mus: el canal 10 de percusión del MIDI pasa al 15 de MUS, el volumen (CC 7) al control 3
## y la inflexión de 14 bits a 0-255. Devuelve [] si no es MIDI.
static func parse_midi(d: PackedByteArray) -> Array:
	if d.size() < 14 or d[0] != 0x4D or d[1] != 0x54 or d[2] != 0x68 or d[3] != 0x64: return []
	var ntracks := (d[10] << 8) | d[11]
	var division := (d[12] << 8) | d[13]
	if division & 0x8000 or division == 0: return []   # tiempo SMPTE: no se usa en la música de DOOM
	var raw := []      # [tick absoluto, orden, evento MUS sin retraso | ["tempo", µs]]
	var p := 8 + ((d[4] << 24) | (d[5] << 16) | (d[6] << 8) | d[7])
	var order := 0
	for t in ntracks:
		if p + 8 > d.size() or d.slice(p, p + 4).get_string_from_ascii() != "MTrk": break
		var tlen := (d[p + 4] << 24) | (d[p + 5] << 16) | (d[p + 6] << 8) | d[p + 7]
		var q := p + 8
		var end := mini(q + tlen, d.size())
		p = end
		var tick := 0
		var status := 0
		while q < end:
			var delta := 0
			while q < end:
				var x: int = d[q]; q += 1
				delta = (delta << 7) | (x & 127)
				if not (x & 128): break
			tick += delta
			if q >= end: break
			var b: int = d[q]
			if b & 0x80: status = b; q += 1
			if status == 0xFF:
				var mtype: int = d[q]; q += 1
				var mlen := 0
				while q < end:
					var x: int = d[q]; q += 1
					mlen = (mlen << 7) | (x & 127)
					if not (x & 128): break
				if mtype == 0x51 and mlen == 3: raw.append([tick, order, ["tempo", (d[q] << 16) | (d[q + 1] << 8) | d[q + 2]]])
				q += mlen
				if mtype == 0x2F: break
				continue
			if status == 0xF0 or status == 0xF7:
				var slen := 0
				while q < end:
					var x: int = d[q]; q += 1
					slen = (slen << 7) | (x & 127)
					if not (x & 128): break
				q += slen
				continue
			var kind := status & 0xF0
			var ch := status & 15
			if ch == 9: ch = PERC_CH
			elif ch == PERC_CH: ch = 9
			var a: int = d[q] if q < end else 0
			var c: int = d[q + 1] if q + 1 < end else 0
			match kind:
				0x80: raw.append([tick, order, [0, ch, a, -1]]); q += 2
				0x90: raw.append([tick, order, [1 if c > 0 else 0, ch, a, c if c > 0 else -1]]); q += 2
				0xA0: q += 2
				0xB0:
					if a == 7: raw.append([tick, order, [4, ch, 3, c]])
					elif a == 120 or a == 123: raw.append([tick, order, [3, ch, 11, 0]])
					q += 2
				0xC0: raw.append([tick, order, [4, ch, 0, a]]); q += 1
				0xD0: q += 1
				0xE0: raw.append([tick, order, [2, ch, (((c << 7) | a) >> 6), 0]]); q += 2
				_: q += 1
			order += 1
	raw.sort_custom(func(x, y): return x[0] < y[0] or (x[0] == y[0] and x[1] < y[1]))
	# ticks → tics de 140 Hz con el mapa de tempo (por defecto 120 ppm = 500000 µs la negra)
	var out := []
	var us_per_q := 500000.0
	var last_tick := 0
	var time := 0.0
	var times := []
	for r in raw:
		time += float(r[0] - last_tick) * us_per_q / division / 1e6
		last_tick = r[0]
		if r[2][0] is String: us_per_q = float(r[2][1]); continue
		out.append(r[2]); times.append(time)
	for i in out.size():
		var nxt: float = times[i + 1] if i + 1 < out.size() else times[i]
		out[i].append((nxt - times[i]) * TICK_HZ)
	out.append([6, 0, 0, 0, TICK_HZ])
	return out

## Lee una partitura MUS. Devuelve la lista de eventos o [] si no es MUS.
static func parse_mus(d: PackedByteArray) -> Array:
	if d.size() < 16 or d[0] != 0x4D or d[1] != 0x55 or d[2] != 0x53 or d[3] != 0x1A: return []
	var p: int = d.decode_u16(6)
	var out := []
	var n := d.size()
	while p < n:
		var b: int = d[p]; p += 1
		var t := (b >> 4) & 7
		var ch := b & 15
		var a := 0
		var c := -1
		match t:
			0:
				if p >= n: break
				a = d[p] & 127; p += 1
			1:
				if p >= n: break
				var nb: int = d[p]; p += 1
				a = nb & 127
				if nb & 128 and p < n:
					c = d[p] & 127; p += 1
			2, 3:
				if p >= n: break
				a = d[p]; p += 1
			4:
				if p + 1 >= n: break
				a = d[p] & 127; c = d[p + 1] & 127; p += 2
			6:
				out.append([6, 0, 0, 0, 0]); return out
			7:
				p += 1
		var delay := 0
		if b & 0x80:
			while p < n:
				var x: int = d[p]; p += 1
				delay = delay * 128 + (x & 127)
				if not (x & 128): break
		out.append([t, ch, a, c, delay])
	return out

func _process(dt: float) -> void:
	if not playing: return
	wait -= dt * TICK_HZ
	var guard := 0
	while wait <= 0.0 and guard < 512:
		guard += 1
		var ev: Array = events[pos]
		_exec(ev)
		wait += ev[4]
		pos += 1
		if pos >= events.size() or ev[0] == 6:
			pos = 0
			_all_off()
			_reset_channels()
			if wait <= 0.0: wait = 1.0
	_update_envelopes(dt)

func _exec(ev: Array) -> void:
	var ch: int = ev[1]
	match ev[0]:
		0: _note_off(ch, ev[2])
		1:
			if ev[3] >= 0: ch_vel[ch] = ev[3]
			_note_on(ch, ev[2], ch_vel[ch])
		2:
			ch_bend[ch] = (float(ev[2]) - 128.0) / 64.0     # ±2 semitonos
			for v in voices:
				if v.on and v.ch == ch and not v.drum: v.p.pitch_scale = _pitch(v.note + ch_bend[ch])
		3:
			if ev[2] == 10 or ev[2] == 11: _all_off()
		4:
			match ev[2]:
				0: ch_prog[ch] = ev[3]
				3: ch_vol[ch] = ev[3]

static func _pitch(note: float) -> float:
	return clampf(440.0 * pow(2.0, (note - 69.0) / 12.0) / BASE_FREQ, 0.02, 15.0)

func _pick_voice() -> Dictionary:
	var best: Dictionary = voices[0]
	for v in voices:
		if not v.on: return v
		if v.rel and not best.rel: best = v
		elif v.rel == best.rel and v.age < best.age: best = v
	return best

var _age := 0
func _note_on(ch: int, note: int, vel: int) -> void:
	if vel == 0: _note_off(ch, note); return
	var v := _pick_voice()
	_age += 1
	v.age = _age
	v.on = true; v.ch = ch; v.note = note; v.t = 0.0; v.rel = false
	var gain := pow(vel / 127.0, 1.4) * (ch_vol[ch] / 127.0)
	if ch == PERC_CH:
		v.drum = true
		v.p.stream = drum_for(note)
		v.p.pitch_scale = 1.0
		v.gain = gain * 0.5
		v.amp = 1.0
		v.env = [0.0, 0.0, 1.0, 0.05]
	else:
		v.drum = false
		var prog: int = ch_prog[ch]
		var dist := prog == 29 or prog == 30
		v.p.stream = wave_for(-1 if dist else prog / 8)
		v.p.pitch_scale = _pitch(note + ch_bend[ch])
		v.env = ENV_DIST if dist else ENV[prog / 8]
		v.gain = gain * (0.17 if dist else 0.2) * MIX_GAIN
		v.amp = 0.0
	v.p.volume_db = linear_to_db(maxf(v.gain * v.amp * volume, 0.00001))
	v.p.play()

func _note_off(ch: int, note: int) -> void:
	for v in voices:
		if v.on and v.ch == ch and v.note == note and not v.rel:
			v.rel = true
			if v.drum: v.rel = false    # la percusión suena hasta el final de su muestra

func _all_off() -> void:
	for v in voices:
		if v.on and not v.drum: v.rel = true

func _update_envelopes(dt: float) -> void:
	for v in voices:
		if not v.on: continue
		v.t += dt
		if v.drum:
			if not v.p.playing: v.on = false
			continue
		var e: Array = v.env
		if v.rel:
			v.amp *= exp(-dt / maxf(e[3], 0.01))
			if v.amp < 0.002:
				v.on = false; v.p.stop(); continue
		elif v.t < e[0]:
			v.amp = v.t / maxf(e[0], 0.0001)
		else:
			v.amp = e[2] + (1.0 - e[2]) * exp(-(v.t - e[0]) / maxf(e[1], 0.01))
			if e[2] <= 0.0 and v.amp < 0.002:
				v.on = false; v.p.stop(); continue
		v.p.volume_db = linear_to_db(maxf(v.gain * v.amp * volume, 0.00001))

# ------------------------------------------------------------------ síntesis de las ondas
static func _harm(amps: Array) -> PackedFloat32Array:
	var buf := PackedFloat32Array(); buf.resize(PERIOD)
	for i in PERIOD:
		var x := 0.0
		for h in amps.size():
			x += amps[h] * sin(TAU * (h + 1) * i / PERIOD)
		buf[i] = x
	return buf

static func _saw(n: int, tilt := 1.0) -> Array:
	var a := []
	for h in n: a.append(1.0 / pow(h + 1, tilt))
	return a

static func _to_wav(buf: PackedFloat32Array, rate: int, loop: bool) -> AudioStreamWAV:
	var peak := 0.0001
	for x in buf: peak = maxf(peak, absf(x))
	var data := PackedByteArray(); data.resize(buf.size() * 2)
	for i in buf.size(): data.encode_s16(i * 2, int(clampf(buf[i] / peak * 0.9, -1.0, 1.0) * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.data = data
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = buf.size()
	return s

## Onda en bucle de una familia GM (0-15); -1 = guitarra saturada.
static func wave_for(family: int) -> AudioStreamWAV:
	if _waves.has(family): return _waves[family]
	var buf: PackedFloat32Array
	match family:
		-1:
			buf = _harm(_saw(20, 0.9))
			for i in PERIOD: buf[i] = tanh(buf[i] * 2.6)
		0: buf = _harm([1.0, 0.55, 0.32, 0.2, 0.12, 0.08, 0.05])
		1: buf = _harm([1.0, 0.0, 0.45, 0.0, 0.0, 0.3, 0.0, 0.15])
		2: buf = _harm([1.0, 0.8, 0.0, 0.6, 0.0, 0.4, 0.0, 0.3])
		3: buf = _harm([1.0, 0.6, 0.42, 0.25, 0.16, 0.1, 0.06])
		4: buf = _harm([1.0, 0.45, 0.22, 0.1, 0.05])
		5, 6: buf = _harm(_saw(16, 1.1))
		7: buf = _harm([0.7, 1.0, 0.8, 0.6, 0.45, 0.3, 0.2, 0.12, 0.08])
		8: buf = _harm([1.0, 0.05, 0.33, 0.05, 0.2, 0.04, 0.14])
		9: buf = _harm([1.0, 0.2, 0.05])
		10: buf = _harm([1.0, 0.0, 0.33, 0.0, 0.2, 0.0, 0.14, 0.0, 0.11, 0.0, 0.09])
		11: buf = _harm(_saw(10, 1.6))
		_: buf = _harm(_saw(8, 1.3))
	_waves[family] = _to_wav(buf, MIX, true)
	return _waves[family]

## Muestra de percusión para una nota del mapa de percusión General MIDI.
static func drum_for(note: int) -> AudioStreamWAV:
	var kind := "hat"
	if note in [35, 36]: kind = "kick"
	elif note in [38, 40]: kind = "snare"
	elif note == 37: kind = "stick"
	elif note == 39: kind = "clap"
	elif note in [41, 43, 45, 47, 48, 50]: kind = "tom%d" % note
	elif note == 46: kind = "ohat"
	elif note in [49, 52, 55, 57]: kind = "crash"
	elif note in [51, 53, 59]: kind = "ride"
	if _drums.has(kind): return _drums[kind]
	var rate := 22050
	var rng := RandomNumberGenerator.new(); rng.seed = hash(kind)
	var dur: float = {"kick": 0.4, "snare": 0.3, "stick": 0.06, "clap": 0.2, "ohat": 0.45, "crash": 1.6, "ride": 1.0, "hat": 0.08}.get(kind, 0.5)
	var n := int(dur * rate)
	var buf := PackedFloat32Array(); buf.resize(n)
	var ph := 0.0
	var last := 0.0
	for i in n:
		var t := float(i) / rate
		var noise := rng.randf_range(-1.0, 1.0)
		var hp := noise - last; last = noise          # ruido con agudos (filtro paso alto de 1 polo)
		var x := 0.0
		if kind == "kick":
			var f := 45.0 + 110.0 * exp(-t / 0.035)
			ph += TAU * f / rate
			x = sin(ph) * exp(-t / 0.22) + noise * 0.15 * exp(-t / 0.006)
		elif kind == "snare":
			ph += TAU * 185.0 / rate
			x = noise * 0.75 * exp(-t / 0.11) + sin(ph) * 0.55 * exp(-t / 0.06)
		elif kind == "stick":
			x = hp * exp(-t / 0.012)
		elif kind == "clap":
			x = noise * exp(-fmod(t, 0.012) / 0.004) * exp(-t / 0.08) if t < 0.036 else noise * exp(-t / 0.08)
		elif kind.begins_with("tom"):
			var base := 70.0 + (int(kind.substr(3)) - 41) * 16.0
			var f := base * (1.0 + 0.6 * exp(-t / 0.05))
			ph += TAU * f / rate
			x = sin(ph) * exp(-t / 0.25)
		elif kind == "ohat":
			x = hp * 0.6 * exp(-t / 0.2)
		elif kind == "crash":
			x = (hp * 0.7 + noise * 0.3) * exp(-t / 0.7)
		elif kind == "ride":
			ph += TAU * 3200.0 / rate
			x = hp * 0.35 * exp(-t / 0.5) + sin(ph) * 0.2 * exp(-t / 0.4)
		else:
			x = hp * 0.6 * exp(-t / 0.025)
		buf[i] = x
	_drums[kind] = _to_wav(buf, rate, false)
	return _drums[kind]

# ------------------------------------------------------------------ tema original del nivel incluido
## "Hangar de Fobos": tema original de Proyecto Fobos (rock industrial en Re menor, 132 bpm).
## Se genera como una lista de eventos con el mismo formato que una partitura MUS.
static func fobos_theme() -> Array:
	var notes := []      # [inicio, canal, nota, velocidad, duración] en tics de 140 Hz
	var s16 := 16        # una semicorchea ≈ 132 bpm
	var bar := s16 * 16
	var add := func(t: int, ch: int, n: int, vel: int, dur: int): notes.append([t, ch, n, vel, dur])
	# progresión por compases (fundamental de la quinta, en MIDI): Re, Re, Sib, Do / Re, Fa, Do, La
	var prog_a := [38, 38, 34, 36]
	var prog_b := [38, 41, 36, 33]
	# ritmo de la guitarra en semicorcheas (1 = golpe, 0 = silencio), "chug" con acentos desplazados
	var riff := [1, 0, 1, 1, 0, 1, 0, 1, 1, 0, 1, 0, 1, 1, 0, 1]
	var sections := ["intro", "a", "a", "b", "a", "b", "break", "b"]
	var t0 := 0
	for sec in sections:
		var roots: Array = prog_b if sec == "b" else prog_a
		for m in 4:
			var bt: int = t0 + m * bar
			var r: int = roots[m]
			# batería
			if sec != "intro" or m >= 2:
				for k in 16:
					var t: int = bt + k * s16
					if sec == "break":
						if k % 4 == 0: add.call(t, PERC_CH, 36, 110, 8)
						if k == 8 or k == 12: add.call(t, PERC_CH, 40, 100, 8)
						if k % 2 == 0: add.call(t, PERC_CH, 51, 70, 8)
						continue
					if k in [0, 3, 6, 10] or (m == 3 and k in [13, 14]): add.call(t, PERC_CH, 36, 118, 8)
					if k == 4 or k == 12: add.call(t, PERC_CH, 38, 112, 8)
					if k % 2 == 0: add.call(t, PERC_CH, 42 if k != 14 else 46, 78 if k % 4 == 0 else 60, 8)
				if m == 0 and sec != "intro": add.call(bt, PERC_CH, 49, 105, 8)
				if m == 3 and sec != "break":
					for k in [12, 13, 14, 15]: add.call(bt + k * s16, PERC_CH, 47 - (k - 12) * 2, 96, 8)
			# guitarra saturada: quinta + octava
			if sec != "break":
				for k in 16:
					if riff[k] == 0: continue
					var t: int = bt + k * s16
					var dur := s16 - 2
					var vel := 112 if k % 4 == 0 else 96
					for iv in [0, 7, 12]: add.call(t, 0, r + 12 + iv, vel, dur)
			# bajo en corcheas
			for k in 8:
				add.call(bt + k * s16 * 2, 1, r if k != 7 else r + 7, 104, s16 * 2 - 3)
			# colchón de sintetizador (acorde menor sostenido) en la intro y el puente
			if sec in ["intro", "break", "b"]:
				for iv in [12, 19, 24]: add.call(bt, 2, r + 12 + iv, 64 if sec != "intro" else 80, bar - 4)
			# melodía en la sección B: frases cortas sobre la fundamental
			if sec == "b":
				var phrase := [[0, 62, 6], [6, 65, 2], [8, 64, 4], [12, 60, 4]] if m % 2 == 0 else [[0, 62, 4], [4, 69, 4], [8, 67, 6], [14, 65, 2]]
				for ph in phrase:
					add.call(bt + ph[0] * s16, 3, ph[1], 92, ph[2] * s16 - 4)
		t0 += 4 * bar
	# a eventos: programas, notas encendidas y apagadas ordenadas, retrasos
	var ev := []
	for pc in [[0, 30], [1, 33], [2, 89], [3, 81]]: ev.append([0, 4, pc[0], 0, pc[1]])
	for nt in notes:
		ev.append([nt[0], 1, nt[1], nt[2], nt[3]])
		if nt[1] != PERC_CH: ev.append([nt[0] + nt[4], 0, nt[1], nt[2], 0])
	ev.append([t0, 6, 0, 0, 0])
	var order := {4: 0, 0: 1, 1: 2, 6: 3}     # mismo instante: programas, luego apagados, luego notas
	ev.sort_custom(func(x, y): return x[0] < y[0] or (x[0] == y[0] and order[x[1]] < order[y[1]]))
	var out := []
	for i in ev.size():
		var e: Array = ev[i]
		var nxt: int = ev[i + 1][0] if i + 1 < ev.size() else e[0]
		var d: int = nxt - e[0]
		match e[1]:
			4: out.append([4, e[2], 0, e[4], d])
			1: out.append([1, e[2], e[3], e[4], d])
			0: out.append([0, e[2], e[3], -1, d])
			6: out.append([6, 0, 0, 0, 0])
	return out
