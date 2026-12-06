extends SceneTree
## Prueba sin ventana de la presentación nueva: lector MUS, tema original, retrato del HUD
## (ST_updateFaceWidget) y líneas vistas del automapa.
## godot --headless --path . -s tests/test_presentation.gd   (sale con código 1 si algo falla)

var fails := 0

func check(cond: bool, what: String) -> void:
	print(("OK    " if cond else "FALLO ") + what)
	if not cond: fails += 1

func _init():
	Defs.load_defs()
	_test_mus()
	_test_theme()
	_test_face()
	_test_automap()
	_test_exit()
	print("RESULTADO: ", "todo bien" if fails == 0 else "%d fallos" % fails)
	quit(1 if fails else 0)

func _test_mus() -> void:
	var d := PackedByteArray([0x4D, 0x55, 0x53, 0x1A, 0, 0, 16, 0, 1, 0, 0, 0, 0, 0, 0, 0])
	d.append_array([0x40, 0, 30])            # canal 0: controlador 0 (programa) = 30
	d.append_array([0x90, 0xBC, 100, 70])    # canal 0: nota 60 con volumen 100, retraso 70 tics
	d.append_array([0x00, 60])               # canal 0: soltar nota 60
	d.append_array([0x60])                   # fin de la partitura
	var ev := MusicPlayer.parse_mus(d)
	check(ev.size() == 4, "MUS: 4 eventos leídos (%d)" % ev.size())
	check(ev.size() == 4 and ev[0] == [4, 0, 0, 30, 0], "MUS: cambio de programa")
	check(ev.size() == 4 and ev[1] == [1, 0, 60, 100, 70], "MUS: nota con volumen y retraso")
	check(ev.size() == 4 and ev[2][0] == 0 and ev[2][2] == 60, "MUS: soltar nota")
	check(ev.size() == 4 and ev[3][0] == 6, "MUS: fin de partitura")
	check(MusicPlayer.parse_mus(PackedByteArray([1, 2, 3])).is_empty(), "MUS: datos que no son MUS → vacío")
	check(MusicPlayer.lump_for_map("E1M1") == "D_E1M1", "música de E1M1 = D_E1M1")
	check(MusicPlayer.lump_for_map("MAP01") == "D_RUNNIN", "música de MAP01 = D_RUNNIN")

func _test_theme() -> void:
	var ev := MusicPlayer.fobos_theme()
	var total := 0
	var on := {}
	var balanced := true
	for e in ev:
		total += e[4]
		if e[0] == 1 and e[1] != MusicPlayer.PERC_CH: on[[e[1], e[2]]] = on.get([e[1], e[2]], 0) + 1
		elif e[0] == 0: on[[e[1], e[2]]] = on.get([e[1], e[2]], 0) - 1
	for k in on:
		if on[k] != 0: balanced = false
	check(ev.size() > 500, "tema: %d eventos" % ev.size())
	check(ev[-1][0] == 6, "tema: termina con fin de partitura")
	check(total == 8 * 4 * 256, "tema: dura 32 compases (%d tics ≈ %d s)" % [total, total / 140])
	check(balanced, "tema: cada nota encendida se apaga")
	check(ev[0][0] == 4, "tema: los programas van antes que las notas")

func _test_face() -> void:
	var lv := Level.new(Maps.compile(Maps.hangar()))
	var g := DoomGame.new(lv, {"skill": 2})
	var p := g.player
	var h := Hud.new()
	h.player = p
	h.reset_face()
	h.tick()
	check(h.face_index >= 0 and h.face_index <= 2, "retrato neutro con 100 de vida (%d)" % h.face_index)
	# atacante a la izquierda (90° en sentido antihorario respecto a la mirada)
	var att := g.spawn_mobj(p.mo.x + cos(p.mo.angle + PI / 2) * 200.0, p.mo.y + sin(p.mo.angle + PI / 2) * 200.0, p.mo.z, 1)
	p.attacker = att
	p.damagecount = 10
	p.health = 45
	h.face_count = 0; h.face_priority = 0
	h.st_oldhealth = 55
	h.tick()
	check(h.face_index == 2 * Hud.FACESTRIDE + Hud.TURNOFFSET + 1, "daño desde la izquierda con 45 de vida → mira a la izquierda, dolor 2 (%d)" % h.face_index)
	check(h.face_lump() == "STFTL20", "nombre del retrato = STFTL20 (%s)" % h.face_lump())
	# arma nueva con bonus → sonrisa
	p.damagecount = 0; p.attacker = null
	h.face_priority = 0; h.face_count = 0
	p.weaponowned[2] = true
	p.bonuscount = 6
	h.tick()
	check(h.face_index % Hud.FACESTRIDE == Hud.EVILGRINOFFSET, "arma nueva → sonrisa (%d)" % h.face_index)
	# muerto
	p.health = 0
	h.face_priority = 0
	h.tick()
	check(h.face_index == Hud.DEADFACE, "vida 0 → retrato de muerte")
	h.free()

func _test_automap() -> void:
	var lv := Level.new(Maps.compile(Maps.hangar()))
	var g := DoomGame.new(lv, {"skill": 2})
	var am := Automap.new()
	root.add_child(am)
	am.setup(g, "FOBOS1")
	var before := 0
	for b in am.mapped: before += b
	am.update_seen()
	var seen := 0
	for b in am.mapped: seen += b
	check(before == 0, "automapa: nada visto al empezar")
	check(seen > 0 and seen < lv.lines.size(), "automapa: se ven %d de %d líneas desde el inicio" % [seen, lv.lines.size()])
	am.queue_free()

func _test_exit() -> void:
	var lv := Level.new(Maps.compile(Maps.hangar()))
	var g := DoomGame.new(lv, {"skill": 2})
	var mo := g.player.mo
	# delante del interruptor de salida (columna 13, fila 2 de la rejilla), mirando al este
	mo.x = 13 * 64 + 32; mo.y = (29 - 2) * 64 + 32; mo.angle = 0.0
	mo.sector = lv.sector_at(mo.x, mo.y); mo.z = mo.sector.floorheight; mo.floorz = mo.z; mo.ceilingz = mo.sector.ceilingheight
	var got_exit := false
	for i in 10:
		g.tick({"forwardmove": 0, "sidemove": 0, "angleturn": 0.0, "attack": false, "use": i == 2, "weapon": -1})
		for e in g.events:
			if e.t == "exit": got_exit = true
		g.events.clear()
	check(got_exit and g.exited != null, "nivel incluido: el interruptor de salida termina el nivel")
