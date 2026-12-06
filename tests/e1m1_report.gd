## Informe de un mapa del WAD del jugador (design/gdd/e1m1.md §2): estructura, things por dificultad,
## especiales de línea y de sector (y si están portados) y texturas o flats que faltan.
## godot --headless --path . -s tests/e1m1_report.gd -- ruta/doom1.wad [E1M1]
## El WAD no se incluye en el proyecto: lo pone quien ejecuta la prueba.
extends SceneTree

const SECTOR_OK := [0, 1, 2, 3, 4, 5, 7, 8, 9, 10, 11, 12, 13, 14, 16, 17]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		print("uso: -- ruta.wad [MAPA]"); quit(1); return
	var wad := WadStack.new()
	var buf := FileAccess.get_file_as_bytes(args[0])
	print("IWAD ", args[0].get_file(), " ", buf.size(), " bytes, sha1 ", _sha1(buf), " → ", wad.add_wad(buf, args[0].get_file()))
	var map: String = args[1] if args.size() > 1 else "E1M1"
	var raw: Dictionary = Level.parse_wad_map(map, wad.get_map(map))
	raw.sky = "SKY1"
	var lv := Level.new(raw)
	print("== ", map, ": things ", raw.things.size(), " · vértices ", raw.vertices.size(), " · líneas ", raw.lines.size(), " · lados ", raw.sides.size(), " · sectores ", raw.sectors.size())
	# things por dificultad (lo que de verdad aparece, con la regla de G_InitNew / P_SpawnMapThing)
	var skills := ["fácil (0-1)", "medio (2)", "difícil (3-4)"]
	for k in 3:
		var g := DoomGame.new(Level.new(raw), {"skill": [1, 2, 3][k]})
		var by := {}
		for mo in g.mobjs:
			var nm: String = Defs.SPRITES[mo.sprite]
			by[nm] = by.get(nm, 0) + 1
		var names := by.keys(); names.sort()
		print("-- ", skills[k], ": kills ", g.totalkills, " · items ", g.totalitems, " · secretos ", g.totalsecret, " · desconocidos ", g.unknown_things)
		print("   ", " ".join(names.map(func(n): return "%s×%d" % [n, by[n]])))
	# especiales de línea
	var ls := {}
	for l in raw.lines:
		if l.special: ls[int(l.special)] = ls.get(int(l.special), 0) + 1
	var missing_l := []
	var out := []
	for s in ls:
		var ok: bool = Specials.TABLE.has(s) or s in [11, 51, 52, 124, 48]   # salidas y scroll se tratan aparte
		out.append("%d×%d%s" % [s, ls[s], "" if ok else " (FALTA)"])
		if not ok: missing_l.append(s)
	print("especiales de línea: ", " ".join(out))
	# especiales de sector
	var ss := {}
	for s in raw.sectors:
		if s.special: ss[int(s.special)] = ss.get(int(s.special), 0) + 1
	var missing_s := []
	out = []
	for s in ss:
		out.append("%d×%d%s" % [s, ss[s], "" if s in SECTOR_OK else " (FALTA)"])
		if not s in SECTOR_OK: missing_s.append(s)
	print("especiales de sector: ", " ".join(out))
	# texturas y flats
	var tex := {}
	for sd in raw.sides:
		for w in ["top", "mid", "bottom"]:
			if sd[w] != "-" and sd[w] != "": tex[sd[w]] = true
	var flats := {}
	for s in raw.sectors:
		flats[s.floorpic] = true; flats[s.ceilpic] = true
	var bad_t := tex.keys().filter(func(t): return wad.wall_texture(t) == null)
	var bad_f := flats.keys().filter(func(f): return f != "F_SKY1" and wad.flat(f) == null)
	print("texturas ", tex.size(), " (faltan ", bad_t, ") · flats ", flats.size(), " (faltan ", bad_f, ")")
	print("música D_%s: %s" % [map, "sí" if wad.has("D_" + map) else "no"])
	var fails := missing_l.size() + missing_s.size() + bad_t.size() + bad_f.size()
	print("RESULTADO: ", "todo bien" if fails == 0 else "%d problemas" % fails)
	lv = null
	quit(0 if fails == 0 else 1)

func _sha1(b: PackedByteArray) -> String:
	var h := HashingContext.new(); h.start(HashingContext.HASH_SHA1); h.update(b)
	return h.finish().hex_encode()
