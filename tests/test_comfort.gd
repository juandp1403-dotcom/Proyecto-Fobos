## Pruebas de las opciones de comodidad (v0.5.1): el balanceo al andar queda aislado en player.viewbob, para que
## la vista lo atenúe sin tocar la simulación, y el menú de opciones ofrece «Balanceo al andar» y «Correr siempre».
## godot --headless --path . -s tests/test_comfort.gd
extends SceneTree

var fails := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	Defs.load_defs()
	# 1) P_CalcHeight en el suelo, a plena velocidad: viewz = z + altura de vista + viewbob, en cada fase del paso
	var g := DoomGame.new(Level.new(Maps.compile(Maps.hangar())), {"skill": 2})
	var p := g.player
	var worst := 0.0; var peak := 0.0
	for t in 20:
		g.leveltime = t
		p.mo.momx = 16.0; p.mo.momy = 0.0
		p.mo.z = p.mo.floorz; p.viewheight = DoomPlayer.VIEWHEIGHT; p.deltaviewheight = 0.0
		p.calc_height()
		if p.viewz < p.mo.ceilingz - 4:
			worst = maxf(worst, absf(p.viewz - (p.mo.z + p.viewheight) - p.viewbob))
		peak = maxf(peak, absf(p.viewbob))
	_check(worst < 0.001, "viewz = suelo + altura de vista + viewbob (error %.4f)" % worst)
	_check(peak > 7.5 and peak <= 8.0, "a plena carrera el balanceo de DOOM llega a ±8 unidades (%.2f)" % peak)
	# 2) quieto no hay balanceo
	p.mo.momx = 0.0
	p.calc_height()
	_check(absf(p.viewbob) < 0.001, "quieto, viewbob = 0")
	# 3) en el aire tampoco (la vista no se balancea al saltar o caer)
	p.mo.momx = 16.0; p.mo.z = p.mo.floorz + 20.0
	p.calc_height()
	_check(absf(p.viewbob) < 0.001, "en el aire, viewbob = 0")
	# 4) el menú de opciones ofrece las dos opciones nuevas
	var m := MainMenu.new()
	m.settings = {"sens": 1.0, "fov": 90.0, "volume": 0.8, "music": 0.7, "freelook": true, "invert": false, "autoaim": true,
		"glow": true, "fullscreen": false, "map_overlay": false, "winsize": "1280x720", "bob": 0.25, "always_run": false}
	get_root().add_child(m)
	m.open("options")
	var texts := m.items.map(func(it): return it.text)
	_check("BALANCEO AL ANDAR" in texts, "Opciones tiene BALANCEO AL ANDAR")
	_check("CORRER SIEMPRE" in texts, "Opciones tiene CORRER SIEMPRE")
	print("RESULTADO: ", "todo bien" if fails == 0 else "%d fallos" % fails)
	quit(fails)

func _check(ok: bool, what: String) -> void:
	print(("  ok  " if ok else "FALLO ") + what)
	if not ok: fails += 1
