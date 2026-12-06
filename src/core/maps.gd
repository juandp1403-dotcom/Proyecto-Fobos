## Proyecto Fobos — niveles incluidos (diseño original, NO copiado de DOOM) y su compilador.
## Un nivel se dibuja como una rejilla de caracteres y se compila al formato de mapa de DOOM
## (vértices, linedefs, sidedefs, sectores, things), así el motor lo trata igual que un WAD.
## Para crear tu propio nivel: copia HANGAR, cambia las filas y la leyenda. GPL-2.0-or-later.
class_name Maps
extends RefCounted

static func compile(def: Dictionary) -> Dictionary:
	var C: int = def.cell
	var R: Array = def.rows
	var H := R.size()
	var W := 0
	for r in R: W = maxi(W, r.length())
	var L: Dictionary = def.legend
	var ch := func(r: int, c: int) -> String:
		if r < 0 or c < 0 or r >= H or c >= W: return "#"
		var row: String = R[r]
		return row[c] if c < row.length() else "#"
	var is_open := func(k: String) -> bool:
		return k != "#" and k != " " and L.has(k) and not L[k].get("solid", false)

	# 1) regiones = sectores
	var reg := []
	for r in H:
		var row := PackedInt32Array(); row.resize(W); row.fill(-1); reg.append(row)
	var sectors := []
	var reg_char := []
	var tags := {}
	var next_tag := 1
	for k in L:
		if L[k].get("tagged", false): tags[k] = next_tag; next_tag += 1
	for r in H:
		for c in W:
			var k: String = ch.call(r, c)
			if not is_open.call(k) or reg[r][c] >= 0: continue
			var id := sectors.size()
			var d: Dictionary = L[k]
			var fl: int = d.get("floor", 0)
			sectors.append({"floor": fl, "ceil": fl if d.has("door") else d.get("ceil", 128), "floorpic": d.get("fpic", "FBFLOOR"), "ceilpic": d.get("cpic", "FBCEIL"),
				"light": d.get("light", 160), "special": d.get("special", 0), "tag": tags.get(k, 0)})
			reg_char.append(k)
			var stack := [Vector2i(r, c)]
			reg[r][c] = id
			while stack.size() > 0:
				var p: Vector2i = stack.pop_back()
				for dd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var q: Vector2i = p + dd
					if q.x >= 0 and q.y >= 0 and q.x < H and q.y < W and ch.call(q.x, q.y) == k and reg[q.x][q.y] == -1:
						reg[q.x][q.y] = id
						stack.append(q)

	# 2) vértices en esquinas de celda (fila 0 = norte)
	var vmap := {}
	var vertices := []
	var V := func(r: int, c: int) -> int:
		var key := r * 10000 + c
		if not vmap.has(key):
			vmap[key] = vertices.size()
			vertices.append(Vector2(c * C, (H - r) * C))
		return vmap[key]
	var reg_at := func(r: int, c: int) -> int:
		if r < 0 or c < 0 or r >= H or c >= W: return -1
		return reg[r][c]
	var special_of := func(d: Dictionary) -> bool:
		return d.has("door") or d.has("lift") or d.has("trigger")

	# 3) aristas unitarias orientadas (sector delantero a la derecha, como en DOOM)
	var segs := []
	var orient := func(a: Vector2i, b: Vector2i, right: int, left: int, ch_left: String, ch_right: String) -> Dictionary:
		var front := right; var back := left; var solid := ch_left
		var aa := a; var bb := b
		if right < 0:
			front = left; back = -1; aa = b; bb = a; solid = ch_right
		elif left >= 0:
			if special_of.call(L[reg_char[right]]) and not special_of.call(L[reg_char[left]]):
				front = left; back = right; aa = b; bb = a
		return {"a": aa, "b": bb, "front": front, "back": back, "solid": solid}
	for r in H + 1:
		for c in W:
			var n: int = reg_at.call(r - 1, c)
			var s: int = reg_at.call(r, c)
			if n == s: continue
			segs.append(orient.call(Vector2i(r, c), Vector2i(r, c + 1), s, n, ch.call(r - 1, c), ch.call(r, c)))
	for c in W + 1:
		for r in H:
			var w: int = reg_at.call(r, c - 1)
			var e: int = reg_at.call(r, c)
			if w == e: continue
			segs.append(orient.call(Vector2i(r + 1, c), Vector2i(r, c), e, w, ch.call(r, c - 1), ch.call(r, c)))

	# 4) fusionar aristas colineales contiguas con los mismos lados
	var keyf := func(s: Dictionary) -> String:
		return "%s|%d|%d|%s" % [str(s.b - s.a), s.front, s.back, s.solid]
	var by_start := {}
	for s in segs: by_start[str(s.a) + "|" + keyf.call(s)] = s
	var consumed := {}
	var merged := []
	for s in segs:
		if consumed.has(s): continue
		var start: Dictionary = s
		var dirv: Vector2i = s.b - s.a
		while true:
			var p = by_start.get(str(start.a - dirv) + "|" + keyf.call(start))
			if p != null and not consumed.has(p) and p != s and p.b == start.a: start = p
			else: break
		var cur: Dictionary = start
		var end_v: Vector2i = start.b
		consumed[cur] = true
		while true:
			var nx = by_start.get(str(end_v) + "|" + keyf.call(cur))
			if nx == null or consumed.has(nx): break
			consumed[nx] = true
			end_v = nx.b; cur = nx
		merged.append({"a": start.a, "b": end_v, "front": start.front, "back": start.back, "solid": start.solid})

	# 5) linedefs + sidedefs
	var lines := []
	var sides := []
	var add_side := func(sec: int, top: String, bottom: String, mid: String) -> int:
		sides.append({"xoff": 0, "yoff": 0, "top": top, "bottom": bottom, "mid": mid, "sector": sec})
		return sides.size() - 1
	for m in merged:
		var fd: Dictionary = L[reg_char[m.front]]
		var flags := 0; var special := 0; var tag := 0
		var fs: int; var bs := -1
		if m.back < 0:
			var sd: Dictionary = L.get(m.solid, {})
			var tex: String = sd.wall if sd.get("solid", false) and sd.has("wall") else (fd.door.track if fd.has("door") else fd.get("wall", "FBWALL1"))
			if sd.get("solid", false) and sd.has("wall_special"): special = sd.wall_special
			flags |= Level.ML_BLOCKING
			if fd.has("door"): flags |= Level.ML_DONTPEGBOTTOM
			fs = add_side.call(m.front, "-", "-", tex)
		else:
			var bk: String = reg_char[m.back]
			var bd: Dictionary = L[bk]
			flags |= Level.ML_TWOSIDED
			var up_f: String = bd.door.tex if bd.has("door") else fd.get("upper", fd.get("wall", "FBWALL1"))
			var lo_f: String = bd.lift.side if bd.has("lift") else fd.get("lower", fd.get("wall", "FBWALL1"))
			var up_b: String = fd.door.tex if fd.has("door") else bd.get("upper", bd.get("wall", "FBWALL1"))
			var lo_b: String = fd.lift.side if fd.has("lift") else bd.get("lower", bd.get("wall", "FBWALL1"))
			fs = add_side.call(m.front, up_f, lo_f, "-")
			bs = add_side.call(m.back, up_b, lo_b, "-")
			if bd.has("door"):
				special = bd.door.get("special", 1)
				if bd.door.get("secret", false): flags |= Level.ML_SECRET
			if bd.has("lift"):
				special = bd.lift.high_special if fd.get("floor", 0) >= bd.get("floor", 0) else bd.lift.low_special
				tag = tags[bk]
			if bd.has("trigger"):
				special = bd.trigger.special; tag = tags[bd.trigger.target]
			if fd.has("trigger") and special == 0:
				special = fd.trigger.special; tag = tags[fd.trigger.target]
			if bd.get("window", false) or fd.get("window", false): flags |= Level.ML_BLOCKING
		lines.append({"v1": V.call(m.a.x, m.a.y), "v2": V.call(m.b.x, m.b.y), "flags": flags, "special": special, "tag": tag, "front": fs, "back": bs})

	# 6) polígonos (una celda = un cuadrado convexo) para suelos, techos y localizar sectores
	var polys := []
	for r in H:
		for c in W:
			var id: int = reg[r][c]
			if id < 0: continue
			polys.append({"sector": id, "pts": PackedVector2Array([Vector2(c * C, (H - r) * C), Vector2((c + 1) * C, (H - r) * C), Vector2((c + 1) * C, (H - r - 1) * C), Vector2(c * C, (H - r - 1) * C)])})

	# 7) things (coordenadas de celda → centro)
	var things := []
	for t in def.things:
		things.append({"x": roundi((t.c + 0.5 + t.get("dx", 0.0)) * C), "y": roundi((H - t.r - 0.5 - t.get("dy", 0.0)) * C), "angle": t.get("a", 90), "type": t.t, "options": t.get("o", 7)})
	return {"name": def.name, "title": def.title, "vertices": vertices, "lines": lines, "sides": sides, "sectors": sectors, "things": things, "polys": polys, "sky": def.get("sky", "SKY1"), "music": def.get("music", "")}

# ------------------------------------------------------------------------------------------
# "Hangar de Fobos": nivel original con el ritmo de E1M1 (no es una copia).
# Inicio → pasillo de nukage con puente en zigzag → patio a cielo abierto con ascensor y
# saliente secreto → escaleras → sala de ordenadores → sala de salida con plataforma de Imps.
# ------------------------------------------------------------------------------------------
static func hangar() -> Dictionary:
	var room := {"floor": 0, "ceil": 128, "light": 176, "fpic": "FBFLOOR", "cpic": "FBCEIL", "wall": "FBWALL1"}
	var m := room.duplicate(); m.light = 192
	var a := room.duplicate(); a.merge({"floor": 16, "light": 240, "fpic": "FBPLAT", "lower": "FBSTEP"}, true)
	return {
		"name": "FOBOS1", "title": "Hangar de Fobos", "cell": 64, "sky": "SKY1", "music": "",
		"rows": [
			"######################################",
			"###eeeeeeeeeee########################",
			"###eeePPPPPeeeX#######################",
			"###eeePPPPPeeeX#######################",
			"###eeeeeeeeeee########################",
			"###eTTTTTTTTTe########################",
			"###eeeeeeeeeee########################",
			"#######D##############################",
			"#######k###########KKKKKKKK###########",
			"#######kkkkkkkkkkkkKKKKKKKK###########",
			"#######k###########KKKKKKKK###########",
			"#######3###########KKKKKKKK###########",
			"#######2##############################",
			"#######1##############################",
			"###hhhhbhhhhhhhhh#####################",
			"###hnnnbnnnnnnnnh#####################",
			"###hnnnbbbbbbnnnhcccccccccccc#########",
			"#zShnnnnnnnnbnnnhcccccccccccc#########",
			"###hnnbbbbbbbnnncccccrrrrrrrc#########",
			"###hnnbnnnnnnnnnccccLLrrrsssc#########",
			"###fnnbbbbbbbbbnccccLLrrrsssc#########",
			"###hnnnnnnnnnnbnhccccccrrrrrc#########",
			"###hhhhhhhhhhhbhhcccccccccccc#########",
			"##############D#######################",
			"#########mmmmmmmmmmwwooooo############",
			"#########mmmmmmmmmmwwooooo############",
			"#########mmmmaammmmwwooooo############",
			"#########mmmmaammmmwwooooo############",
			"#########mmmmmmmmmmwwooooo############",
			"######################################"
		],
		"legend": {
			"#": {"solid": true},
			"m": m, "a": a,
			"w": {"floor": 48, "ceil": 104, "light": 192, "fpic": "FBFLOOR", "cpic": "FBCEIL", "wall": "FBWALL2", "lower": "FBWALL2", "upper": "FBWALL1", "window": true},
			"o": {"floor": -96, "ceil": 320, "light": 208, "fpic": "FBDIRT", "cpic": "F_SKY1", "wall": "FBROCK"},
			"D": {"floor": 0, "light": 160, "fpic": "FBPLAT", "cpic": "FBPLAT", "door": {"tex": "FBDOOR", "track": "FBTRAK", "special": 1}},
			"h": {"floor": 0, "ceil": 168, "light": 160, "fpic": "FBGRATE", "cpic": "FBCEIL2", "wall": "FBWALL2"},
			"f": {"floor": 0, "ceil": 168, "light": 176, "fpic": "FBGRATE", "cpic": "FBCEIL2", "wall": "FBWALL2", "special": 1},
			"b": {"floor": 0, "ceil": 168, "light": 160, "fpic": "FBGRATE", "cpic": "FBCEIL2", "wall": "FBWALL2", "lower": "FBPIPE"},
			"n": {"floor": -24, "ceil": 168, "light": 144, "fpic": "NUKAGE1", "cpic": "FBCEIL2", "wall": "FBWALL2", "lower": "FBPIPE", "special": 7},
			"S": {"floor": 0, "light": 160, "fpic": "FBFLOOR", "cpic": "FBFLOOR", "door": {"tex": "FBSECR", "track": "FBWALL2", "special": 31, "secret": true}},
			"z": {"floor": 0, "ceil": 96, "light": 255, "fpic": "FBPLAT", "cpic": "FBCEIL", "wall": "FBWALL1", "special": 9},
			"c": {"floor": 0, "ceil": 320, "light": 208, "fpic": "FBDIRT", "cpic": "F_SKY1", "wall": "FBROCK", "lower": "FBROCK"},
			"r": {"floor": 96, "ceil": 320, "light": 208, "fpic": "FBPLAT", "cpic": "F_SKY1", "wall": "FBROCK", "lower": "FBWALL1"},
			"s": {"floor": 96, "ceil": 320, "light": 224, "fpic": "FBPLAT", "cpic": "F_SKY1", "wall": "FBROCK", "lower": "FBWALL1", "special": 9},
			"L": {"floor": 96, "ceil": 320, "light": 208, "fpic": "FBLIFTF", "cpic": "F_SKY1", "wall": "FBROCK", "tagged": true, "lift": {"side": "FBLIFT", "low_special": 62, "high_special": 88}},
			"1": {"floor": 16, "ceil": 168, "light": 144, "fpic": "FBFLOOR", "cpic": "FBCEIL", "wall": "FBWALL1", "lower": "FBSTEP"},
			"2": {"floor": 32, "ceil": 168, "light": 136, "fpic": "FBFLOOR", "cpic": "FBCEIL", "wall": "FBWALL1", "lower": "FBSTEP"},
			"3": {"floor": 48, "ceil": 168, "light": 128, "fpic": "FBFLOOR", "cpic": "FBCEIL", "wall": "FBWALL1", "lower": "FBSTEP"},
			"k": {"floor": 48, "ceil": 152, "light": 112, "fpic": "FBFLOOR", "cpic": "FBCEIL", "wall": "FBWALL1"},
			"K": {"floor": 48, "ceil": 176, "light": 192, "fpic": "FBFLOOR", "cpic": "FBCEIL", "wall": "FBCOMP", "lower": "FBSTEP"},
			"e": {"floor": 48, "ceil": 176, "light": 160, "fpic": "FBFLOOR", "cpic": "FBCEIL", "wall": "FBWALL2", "lower": "FBLIFT"},
			"T": {"floor": 48, "ceil": 176, "light": 160, "fpic": "FBFLOOR", "cpic": "FBCEIL", "wall": "FBWALL2", "trigger": {"special": 38, "target": "P"}},
			"P": {"floor": 112, "ceil": 176, "light": 176, "fpic": "FBPLAT", "cpic": "FBCEIL", "wall": "FBWALL2", "lower": "FBLIFT", "tagged": true},
			"X": {"solid": true, "wall": "SW1EXIT", "wall_special": 11}
		},
		# t = doomednum de DOOM, r/c = fila/columna, a = ángulo, o = dificultad (1 fácil, 2 normal, 4 difícil)
		"things": [
			{"t": 1, "r": 28, "c": 13, "a": 90},
			{"t": 2018, "r": 26, "c": 13, "dx": 0.5},
			{"t": 2007, "r": 25, "c": 10}, {"t": 2007, "r": 25, "c": 17}, {"t": 2011, "r": 28, "c": 10},
			{"t": 3004, "r": 21, "c": 4, "a": 0}, {"t": 3004, "r": 15, "c": 13, "a": 270}, {"t": 3004, "r": 22, "c": 9, "a": 90, "o": 6},
			{"t": 2035, "r": 19, "c": 11}, {"t": 2035, "r": 18, "c": 4},
			{"t": 2014, "r": 14, "c": 4}, {"t": 2014, "r": 14, "c": 5}, {"t": 2014, "r": 14, "c": 6}, {"t": 2012, "r": 22, "c": 4},
			{"t": 9, "r": 17, "c": 23, "a": 180}, {"t": 9, "r": 21, "c": 18, "a": 180, "o": 6},
			{"t": 3001, "r": 18, "c": 24, "a": 180}, {"t": 3001, "r": 21, "c": 25, "a": 180, "o": 6},
			{"t": 2008, "r": 16, "c": 20}, {"t": 2008, "r": 22, "c": 21}, {"t": 2035, "r": 16, "c": 27},
			{"t": 2019, "r": 19, "c": 26, "dx": 0.5, "dy": 0.5}, {"t": 2001, "r": 22, "c": 26}, {"t": 2013, "r": 17, "c": 1},
			{"t": 3004, "r": 9, "c": 12, "a": 180}, {"t": 2015, "r": 9, "c": 9}, {"t": 2015, "r": 9, "c": 10},
			{"t": 3004, "r": 8, "c": 21, "a": 180}, {"t": 9, "r": 10, "c": 25, "a": 180, "o": 6}, {"t": 3001, "r": 11, "c": 23, "a": 180},
			{"t": 2002, "r": 9, "c": 26}, {"t": 2048, "r": 10, "c": 20}, {"t": 2012, "r": 11, "c": 19},
			{"t": 3001, "r": 2, "c": 7, "a": 270}, {"t": 3001, "r": 3, "c": 9, "a": 270}, {"t": 3001, "r": 2, "c": 10, "a": 270, "o": 6},
			{"t": 3004, "r": 1, "c": 4, "a": 270}, {"t": 2049, "r": 4, "c": 12}, {"t": 2012, "r": 6, "c": 12},
			{"t": 2028, "r": 24, "c": 9}, {"t": 2028, "r": 24, "c": 18}, {"t": 2028, "r": 6, "c": 3}, {"t": 2028, "r": 6, "c": 13}
		]
	}
