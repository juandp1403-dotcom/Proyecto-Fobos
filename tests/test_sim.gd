extends SceneTree
## Prueba sin ventana: carga el Hangar, avanza tics con entrada simulada y comprueba la física de DOOM.
func _init():
	Defs.load_defs()
	var lv := Level.new(Maps.compile(Maps.hangar()))
	var g := DoomGame.new(lv, {"skill": 3})
	var p := g.player
	print("mobjs ", g.mobjs.size(), " kills ", g.totalkills, " items ", g.totalitems, " secrets ", g.totalsecret, " unknown ", g.unknown_things)
	print("player at ", p.mo.x, ",", p.mo.y, " z ", p.mo.z, " angle ", rad_to_deg(p.mo.angle), " weapon state ", Defs.STATE_NAMES[p.psp[0].state])
	# 1) correr hacia delante: velocidad punta de DOOM (15.1 u/tic)
	var vmax := 0.0
	for i in 40:
		g.tick({"forwardmove": 0x32, "sidemove": 0, "angleturn": 0.0, "attack": false, "use": false, "weapon": -1})
		vmax = maxf(vmax, Vector2(p.mo.momx, p.mo.momy).length())
	print("vmax ", snappedf(vmax, 0.01), " pos y ", snappedf(p.mo.y, 0.1), " sector floor ", p.mo.sector.floorheight)
	# 2) disparar 30 tics
	var shots := 0
	for i in 60:
		g.tick({"forwardmove": 0, "sidemove": 0, "angleturn": 0.0, "attack": true, "use": false, "weapon": -1})
		for e in g.events:
			if e.t == "shot": shots += 1
		g.events.clear()
	print("shots ", shots, " ammo ", p.ammo, " weapon ", Defs.STATE_NAMES[p.psp[0].state])
	# 3) usar la puerta: está al norte de la sala de inicio, en x = 896..960
	var doorsec = lv.sector_at(928, 416)
	print("door sector floor/ceil before ", doorsec.floorheight, "/", doorsec.ceilingheight)
	for i in 200:
		var side := 0
		if p.mo.x < 920: side = 0x28
		elif p.mo.x > 936: side = -0x28
		g.tick({"forwardmove": 0x32, "sidemove": side, "angleturn": 0.0, "attack": false, "use": i % 10 == 0, "weapon": -1})
	print("door ceiling ", doorsec.ceilingheight, " player x ", snappedf(p.mo.x,0.1), " y ", snappedf(p.mo.y, 0.1), " thinkers ", g.thinkers.size())
	# 4) correr 600 tics más y contar eventos de monstruos
	var sounds := {}
	var t0 := Time.get_ticks_usec()
	for i in 600:
		g.tick({"forwardmove": 0x32, "sidemove": 0, "angleturn": 0.01, "attack": i % 3 == 0, "use": i % 20 == 0, "weapon": -1})
		for e in g.events:
			if e.t == "sound": sounds[e.sfx] = sounds.get(e.sfx, 0) + 1
		g.events.clear()
	print("usec/tic ", (Time.get_ticks_usec() - t0) / 600)
	print("health ", p.health, " kills ", p.killcount, " leveltime ", g.leveltime, " sounds ", sounds)
	quit()
