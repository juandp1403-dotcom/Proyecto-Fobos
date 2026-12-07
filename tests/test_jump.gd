## Pruebas del salto, del apuntado vertical (src/core/player.gd) y del indicador de usar (game.usable_line_ahead),
## sobre el Hangar de Fobos.
## godot --headless --path . -s tests/test_jump.gd
extends SceneTree

var fails := 0
const IDLE := {"forwardmove": 0, "sidemove": 0, "angleturn": 0.0, "attack": false, "use": false, "weapon": -1}

func _init() -> void:
	Defs.load_defs()
	var g := _game()
	var p := g.player
	var floor_z := p.mo.floorz
	# 1) un salto: sube JUMP_MOMZ + … + 1 = 36 unidades y vuelve al suelo
	var cmd := IDLE.duplicate(); cmd.jump = true
	g.tick(cmd)
	var peak := 0.0
	var landed := -1
	for i in 40:
		g.tick(IDLE)
		peak = maxf(peak, p.mo.z - floor_z)
		if landed < 0 and i > 2 and p.mo.z <= p.mo.floorz: landed = i
	_check(peak >= 30.0 and peak <= 40.0, "el salto sube ~36 unidades (%.1f)" % peak)
	_check(landed > 0 and landed < 25, "vuelve al suelo en menos de 25 tics (%d)" % landed)
	# 2) mantener Espacio no da saltos seguidos: espera JUMP_DELAY tics
	g = _game(); p = g.player
	var jumps := 0
	var was_ground := true
	for i in 60:
		g.tick(cmd)
		if was_ground and p.mo.momz > 0: jumps += 1
		was_ground = p.mo.z <= p.mo.floorz
	_check(jumps >= 3 and jumps <= 4, "con Espacio pulsado 60 tics hay 3-4 saltos (uno al aterrizar), no uno por tic (%d)" % jumps)
	# 3) sin salto en la orden (demos, pruebas viejas) no se salta
	g = _game(); p = g.player
	for i in 20: g.tick(IDLE)
	_check(p.mo.z == p.mo.floorz, "sin 'jump' el jugador no se despega del suelo")
	# 4) autoapuntado vertical: un imp por encima de la mira se alcanza; sin autoapuntado y con la mira recta, no
	g = _game(); p = g.player
	var imp := g.spawn_mobj(p.mo.x, p.mo.y + 200, p.mo.floorz + 40, Defs.MT.TROOP)
	imp.flags |= Mobj.NOGRAVITY
	p.autoaim = true; p.pitch = 0.0
	var s1 := p.bullet_slope()
	_check(g.linetarget == imp and s1 > 0.05, "con autoapuntado el disparo sube hacia el imp (pendiente %.2f)" % s1)
	p.autoaim = false
	var s2 := p.bullet_slope()
	_check(is_zero_approx(s2), "sin autoapuntado y con la mira recta el disparo va horizontal")
	p.pitch = atan(s1)
	_check(is_equal_approx(p.bullet_slope(), s1), "mirando hacia arriba (vista libre) el disparo sigue a la mira")
	# 5) indicador "E · usar": la puerta al norte de la sala de inicio (x 896..960, y 416)
	g = _game(); p = g.player
	p.mo.x = 928; p.mo.y = 380; p.mo.sector = g.level.sector_at(928, 380); p.mo.angle = PI / 2
	var u := g.usable_line_ahead(p)
	_check(not u.is_empty() and u.key == "", "mirando a la puerta a 36 unidades hay algo que usar, sin llave")
	p.mo.angle = -PI / 2
	_check(g.usable_line_ahead(p).is_empty(), "de espaldas a la puerta no hay nada que usar")
	p.mo.angle = PI / 2; p.mo.y = 300; p.mo.sector = g.level.sector_at(928, 300)
	_check(g.usable_line_ahead(p).is_empty(), "a 116 unidades (más que USERANGE = 64) tampoco")
	print("RESULTADO: ", "todo bien" if fails == 0 else "%d fallos" % fails)
	quit(fails)

func _game() -> DoomGame:
	return DoomGame.new(Level.new(Maps.compile(Maps.hangar())), {"skill": 2})

func _check(ok: bool, what: String) -> void:
	print(("  ok  " if ok else "FALLO ") + what)
	if not ok: fails += 1
