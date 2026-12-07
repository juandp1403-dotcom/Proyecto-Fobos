## Proyecto Fobos — especiales de mapa: puertas, ascensores, suelos, techos, luces, teletransportes y salidas.
## Port de p_doors.c, p_plats.c, p_floor.c, p_ceilng.c, p_lights.c, p_telept.c y p_spec.c. GPL-2.0-or-later.
## TABLE asocia cada número de especial con su activación (W cruzar, S interruptor, D puerta manual,
## G disparo), si es repetible y la función. Un mod podría añadir números nuevos aquí.
class_name Specials
extends RefCounted

static var TABLE: Dictionary = _build()

# ------------------------------------------------------------------ utilidades de sector
static func lowest_floor_surr(g, s) -> float:
	var m: float = s.floorheight
	for o in g.level.neighbors(s): m = minf(m, o.floorheight)
	return m
static func highest_floor_surr(g, s) -> float:
	var m := -500.0
	for o in g.level.neighbors(s): m = maxf(m, o.floorheight)
	return m
static func next_highest_floor(g, s) -> float:
	var h: float = s.floorheight
	var best := INF
	for o in g.level.neighbors(s):
		if o.floorheight > h and o.floorheight < best: best = o.floorheight
	return h if best == INF else best
static func lowest_ceil_surr(g, s) -> float:
	var m := 32767.0
	for o in g.level.neighbors(s): m = minf(m, o.ceilingheight)
	return m
static func highest_ceil_surr(g, s) -> float:
	var m := 0.0
	for o in g.level.neighbors(s): m = maxf(m, o.ceilingheight)
	return m
static func min_surr_light(g, s, mx: int) -> int:
	var m := mx
	for o in g.level.neighbors(s): m = mini(m, o.lightlevel)
	return m

# ------------------------------------------------------------------ thinkers
class SectorThinker:
	var g
	var sec
	var removed := false
	func _init(game, sector) -> void:
		g = game; sec = sector
	func done() -> void:
		removed = true
		if sec.thinker == self: sec.thinker = null

class Door extends SectorThinker:
	var type := "normal"
	var speed := 2.0
	var topwait := 150
	var topcountdown := 0
	var direction := 1
	var topheight := 0.0
	func _init(game, sector, t: String, spd: float) -> void:
		super(game, sector)
		type = t; speed = spd
		sec.thinker = self
		topheight = Specials.lowest_ceil_surr(g, sec) - 4
		match type:
			"close30":
				direction = 0; topcountdown = 30 * 35; type = "normal"
			"raiseIn5":
				direction = 2; topcountdown = 5 * 60 * 35
			"close", "blazeClose", "close30ThenOpen":
				direction = -1; topheight = sec.ceilingheight
		if direction == 1 and sec.ceilingheight != topheight: g.sound(sec.soundorg, "bdopn" if speed > 2 else "doropn")
		elif direction == -1: g.sound(sec.soundorg, "bdcls" if speed > 2 else "dorcls")
	func think() -> void:
		match direction:
			0:
				topcountdown -= 1
				if topcountdown == 0:
					if type == "blazeRaise" or type == "normal":
						direction = -1; g.sound(sec.soundorg, "bdcls" if speed > 2 else "dorcls")
					elif type == "close30ThenOpen":
						direction = 1; g.sound(sec.soundorg, "doropn")
			2:
				topcountdown -= 1
				if topcountdown == 0:
					direction = 1; type = "normal"; g.sound(sec.soundorg, "doropn")
			-1:
				var r: String = g.move_plane(sec, speed, sec.floorheight, false, true, -1)
				if r == "pastdest":
					if type == "close30ThenOpen":
						direction = 0; topcountdown = 35 * 30
					else:
						if speed > 2: g.sound(sec.soundorg, "bdcls")
						done()
				elif r == "crushed" and type != "close" and type != "blazeClose":
					direction = 1; g.sound(sec.soundorg, "doropn")
			1:
				var r2: String = g.move_plane(sec, speed, topheight, false, true, 1)
				if r2 == "pastdest":
					if type == "normal" or type == "blazeRaise":
						direction = 0; topcountdown = topwait
					else: done()

class Plat extends SectorThinker:
	var type := ""
	var speed := 1.0
	var low := 0.0
	var high := 0.0
	var wait := 105
	var count := 0
	var status := "down"
	var oldstatus := ""
	var crush := false
	func _init(game, sector, t: String, line, amount := 0) -> void:
		super(game, sector)
		type = t; sec.thinker = self
		var f: float = sec.floorheight
		low = f; high = f
		match type:
			"raiseToNearestAndChange":
				speed = 0.5; sec.floorpic = line.frontsector.floorpic; high = Specials.next_highest_floor(g, sec); wait = 0; status = "up"; sec.special = 0
				g.sound(sec.soundorg, "stnmov"); g.events.append({"t": "flat"})
			"raiseAndChange":
				speed = 0.5; sec.floorpic = line.frontsector.floorpic; high = f + amount; wait = 0; status = "up"
				g.sound(sec.soundorg, "stnmov"); g.events.append({"t": "flat"})
			"downWaitUpStay", "blazeDWUS":
				speed = 8.0 if type == "blazeDWUS" else 4.0
				low = minf(Specials.lowest_floor_surr(g, sec), f); high = f; status = "down"; g.sound(sec.soundorg, "pstart")
			"perpetualRaise":
				speed = 1.0; low = minf(Specials.lowest_floor_surr(g, sec), f); high = maxf(Specials.highest_floor_surr(g, sec), f)
				status = "down" if (g.P() & 1) else "up"; g.sound(sec.soundorg, "pstart")
	func think() -> void:
		match status:
			"up":
				var r: String = g.move_plane(sec, speed, high, crush, false, 1)
				if r == "crushed" and not crush:
					count = wait; status = "down"; g.sound(sec.soundorg, "pstart")
				elif r == "pastdest":
					count = wait; status = "waiting"; g.sound(sec.soundorg, "pstop")
					if type != "perpetualRaise": done()
			"down":
				var r2: String = g.move_plane(sec, speed, low, false, false, -1)
				if r2 == "pastdest":
					count = wait; status = "waiting"; g.sound(sec.soundorg, "pstop")
			"waiting":
				count -= 1
				if count == 0:
					status = "up" if sec.floorheight == low else "down"
					g.sound(sec.soundorg, "pstart")

class Floor extends SectorThinker:
	var type := ""
	var speed := 1.0
	var direction := -1
	var dest := 0.0
	var crush := false
	var texture := ""
	var newspecial := 0
	func _init(game, sector, t: String, line) -> void:
		super(game, sector)
		type = t; sec.thinker = self
		var f: float = sec.floorheight
		dest = f
		match type:
			"lowerFloor": dest = Specials.highest_floor_surr(g, sec)
			"lowerFloorToLowest": dest = Specials.lowest_floor_surr(g, sec)
			"turboLower":
				speed = 4; dest = Specials.highest_floor_surr(g, sec)
				if dest != f: dest += 8
			"raiseFloor", "raiseFloorCrush":
				crush = type == "raiseFloorCrush"; direction = 1
				dest = minf(Specials.lowest_ceil_surr(g, sec), sec.ceilingheight) - (8.0 if crush else 0.0)
			"raiseFloorTurbo":
				direction = 1; speed = 4; dest = Specials.next_highest_floor(g, sec)
			"raiseFloorToNearest":
				direction = 1; dest = Specials.next_highest_floor(g, sec)
			"raiseFloor24":
				direction = 1; dest = f + 24
			"raiseFloor512":
				direction = 1; dest = f + 512
			"raiseFloor24AndChange":
				direction = 1; dest = f + 24; sec.floorpic = line.frontsector.floorpic; sec.special = line.frontsector.special; g.events.append({"t": "flat"})
			"lowerAndChange":
				dest = Specials.lowest_floor_surr(g, sec); texture = sec.floorpic
				for l in sec.lines:
					var o = l.backsector if l.frontsector == sec else l.frontsector
					if o != null and o.floorheight == dest:
						texture = o.floorpic; newspecial = o.special; break
			"raiseToTexture":
				direction = 1; dest = f + 64
			"buildStair":
				direction = 1
	func think() -> void:
		var r: String = g.move_plane(sec, speed, dest, crush, false, direction)
		if not (g.leveltime & 7): g.sound(sec.soundorg, "stnmov")
		if r == "pastdest":
			if type == "lowerAndChange" and texture != "":
				sec.floorpic = texture; sec.special = newspecial; g.events.append({"t": "flat"})
			g.sound(sec.soundorg, "pstop")
			done()

class Ceiling extends SectorThinker:
	var type := ""
	var speed := 1.0
	var direction := -1
	var olddir := -1
	var bottom := 0.0
	var top := 0.0
	var crush := false
	func _init(game, sector, t: String) -> void:
		super(game, sector)
		type = t; sec.thinker = self
		bottom = sec.floorheight; top = sec.ceilingheight
		match type:
			"fastCrushAndRaise":
				crush = true; speed = 2; bottom = sec.floorheight + 8
			"crushAndRaise", "silentCrushAndRaise", "lowerAndCrush":
				crush = true; bottom = sec.floorheight + 8
			"raiseToHighest":
				direction = 1; top = Specials.highest_ceil_surr(g, sec)
	func think() -> void:
		if direction == 0: return
		var raise := type.ends_with("Raise")
		if direction == 1:
			var r: String = g.move_plane(sec, speed, top, false, true, 1)
			if r == "pastdest":
				if raise: direction = -1
				else: done()
		else:
			var r2: String = g.move_plane(sec, speed, bottom, crush, true, -1)
			if r2 == "pastdest":
				if raise:
					direction = 1
					if type == "crushAndRaise": speed = 1
				else: done()
			elif r2 == "crushed" and crush and type != "fastCrushAndRaise":
				speed = 0.125
		if not (g.leveltime & 7) and type != "silentCrushAndRaise": g.sound(sec.soundorg, "stnmov")

class LightFlash extends SectorThinker:
	var mx := 0
	var mn := 0
	var count := 0
	func _init(game, sector) -> void:
		super(game, sector)
		mx = sec.lightlevel; mn = Specials.min_surr_light(g, sec, sec.lightlevel)
		count = (g.P() & 64) + 1; sec.special = 0
	func think() -> void:
		count -= 1
		if count: return
		if sec.lightlevel == mx:
			sec.lightlevel = mn; count = (g.P() & 7) + 1
		else:
			sec.lightlevel = mx; count = (g.P() & 64) + 1

class StrobeFlash extends SectorThinker:
	var dark := 15
	var mx := 0
	var mn := 0
	var count := 0
	func _init(game, sector, darktime: int, sync: bool) -> void:
		super(game, sector)
		dark = darktime; mx = sec.lightlevel; mn = Specials.min_surr_light(g, sec, sec.lightlevel)
		if mn == mx: mn = 0
		if sec.special != 4: sec.special = 0
		count = 1 if sync else (g.P() & 7) + 1
	func think() -> void:
		count -= 1
		if count: return
		if sec.lightlevel == mn:
			sec.lightlevel = mx; count = 5
		else:
			sec.lightlevel = mn; count = dark

class GlowLight extends SectorThinker:
	var mx := 0
	var mn := 0
	var dir := -1
	func _init(game, sector) -> void:
		super(game, sector)
		mn = Specials.min_surr_light(g, sec, sec.lightlevel); mx = sec.lightlevel; sec.special = 0
	func think() -> void:
		if dir == -1:
			sec.lightlevel -= 8
			if sec.lightlevel <= mn:
				sec.lightlevel += 8; dir = 1
		else:
			sec.lightlevel += 8
			if sec.lightlevel >= mx:
				sec.lightlevel -= 8; dir = -1

class FireFlicker extends SectorThinker:
	var mx := 0
	var mn := 0
	var count := 4
	func _init(game, sector) -> void:
		super(game, sector)
		mx = sec.lightlevel; mn = Specials.min_surr_light(g, sec, sec.lightlevel) + 16; sec.special = 0
	func think() -> void:
		count -= 1
		if count: return
		var amount: int = (g.P() & 3) * 16
		sec.lightlevel = mn if mx - amount < mn else mx - amount
		count = 4

# ------------------------------------------------------------------ EV_*
static func ev_vertical_door(g, line, thing) -> bool:
	var p = thing.player
	var need: String = {26: "b", 32: "b", 27: "y", 34: "y", 28: "r", 33: "r"}.get(int(line.special), "")
	if need != "":
		if p == null: return false
		if not p.cards.get(need, false) and not p.cards.get(need.to_upper(), false):
			g.message("Necesitas una llave %s para abrir esta puerta. Está marcada en el automapa (Tab)." % {"b": "azul", "y": "amarilla", "r": "roja"}[need])
			g.sound(null, "oof")
			return false
	var sec = line.backsector
	if sec == null: return false
	if sec.thinker != null:
		var d = sec.thinker
		if d is Door and int(line.special) in [1, 26, 27, 28, 117]:
			if d.direction == -1:
				d.direction = 1; g.sound(sec.soundorg, "doropn")
			else:
				if p == null: return false
				d.direction = -1; g.sound(sec.soundorg, "dorcls")
		return true
	var blaze: bool = line.special == 117 or line.special == 118
	var type := "normal"
	if int(line.special) in [31, 32, 33, 34]:
		type = "open"; line.special = 0
	elif line.special == 118: type = "blazeOpen"
	elif blaze: type = "blazeRaise"
	g.add_thinker(Door.new(g, sec, type, 8.0 if blaze else 2.0))
	return true

static func ev_door(g, line, type: String, speed := 2.0) -> bool:
	var any := false
	for sec in g.tagged(line.tag):
		if sec.thinker != null: continue
		any = true
		g.add_thinker(Door.new(g, sec, type, speed))
	return any

static func ev_locked_door(g, line, thing, type: String, need: String) -> bool:
	var p = thing.player
	if p == null: return false
	if not p.cards.get(need, false) and not p.cards.get(need.to_upper(), false):
		g.message("Necesitas una llave para activar este objeto.")
		g.sound(null, "oof")
		return false
	return ev_door(g, line, type, 8.0)

static func ev_plat(g, line, type: String, amount := 0) -> bool:
	var any := false
	if type == "perpetualRaise":
		for t in g.thinkers:
			if t is Plat and t.status == "stasis" and t.sec.tag == line.tag:
				t.status = t.oldstatus; any = true
	for sec in g.tagged(line.tag):
		if sec.thinker != null: continue
		any = true
		g.add_thinker(Plat.new(g, sec, type, line, amount))
	return any

static func ev_stop_plat(g, line) -> bool:
	for t in g.thinkers:
		if t is Plat and t.sec.tag == line.tag and t.status != "stasis":
			t.oldstatus = t.status; t.status = "stasis"
	return true

static func ev_floor(g, line, type: String) -> bool:
	var any := false
	for sec in g.tagged(line.tag):
		if sec.thinker != null: continue
		any = true
		g.add_thinker(Floor.new(g, sec, type, line))
	return any

static func ev_ceiling(g, line, type: String) -> bool:
	var any := false
	if type.ends_with("Raise"):
		for t in g.thinkers:
			if t is Ceiling and t.sec.tag == line.tag and t.direction == 0:
				t.direction = t.olddir; any = true
	for sec in g.tagged(line.tag):
		if sec.thinker != null: continue
		any = true
		g.add_thinker(Ceiling.new(g, sec, type))
	return any

static func ev_stop_ceiling(g, line) -> bool:
	for t in g.thinkers:
		if t is Ceiling and t.sec.tag == line.tag and t.direction != 0:
			t.olddir = t.direction; t.direction = 0
	return true

static func ev_stairs(g, line, turbo: bool) -> bool:
	var step := 16.0 if turbo else 8.0
	var speed := 4.0 if turbo else 0.25
	for start in g.tagged(line.tag):
		if start.thinker != null: continue
		var sec = start
		var height: float = sec.floorheight + step
		for guard in 256:
			var f = g.add_thinker(Floor.new(g, sec, "buildStair", line))
			f.speed = speed; f.dest = height
			var nxt = null
			for l in sec.lines:
				if l.backsector == null or l.frontsector != sec: continue
				var o = l.backsector
				if o.floorpic != start.floorpic or o.thinker != null: continue
				nxt = o; break
			if nxt == null: break
			height += step; sec = nxt
	return true

static func ev_light(g, line, mode: String, val: int) -> bool:
	for sec in g.tagged(line.tag):
		match mode:
			"brightest":
				var b := 0
				for o in g.level.neighbors(sec): b = maxi(b, o.lightlevel)
				sec.lightlevel = b if b else val
			"min": sec.lightlevel = min_surr_light(g, sec, sec.lightlevel)
			"strobe": g.add_thinker(StrobeFlash.new(g, sec, 35, false))
			_: sec.lightlevel = val
	return true

static func ev_teleport(g, line, side: int, thing) -> bool:
	if thing.flags & Mobj.MISSILE: return false
	if side == 1: return false
	for sec in g.tagged(line.tag):
		for m in g.mobjs:
			if m.type != Defs.MT.TELEPORTMAN or m.sector != sec: continue
			var ox: float = thing.x; var oy: float = thing.y; var oz: float = thing.z
			for o in g.mobjs:
				if o != thing and (o.flags & Mobj.SHOOTABLE) and absf(o.x - m.x) < o.radius + thing.radius and absf(o.y - m.y) < o.radius + thing.radius:
					if thing.player == null: return false
					g.damage_mobj(o, thing, thing, 10000)
			thing.flags |= Mobj.TELEPORT
			var ok: bool = g.try_move(thing, m.x, m.y)
			thing.flags &= ~Mobj.TELEPORT
			if not ok: return false
			thing.z = thing.floorz; thing.px = thing.x; thing.py = thing.y; thing.pz = thing.z
			if thing.player != null:
				thing.player.viewz = thing.z + thing.player.viewheight
				thing.player.pviewz = thing.player.viewz
				thing.reactiontime = 18
			var f1 = g.spawn_mobj(ox, oy, oz, Defs.MT.TFOG); g.sound(f1, "telept"); g.fx("tfog", ox, oy, oz)
			var fx2: float = m.x + cos(m.angle) * 20; var fy2: float = m.y + sin(m.angle) * 20
			var f2 = g.spawn_mobj(fx2, fy2, thing.z, Defs.MT.TFOG); g.sound(f2, "telept"); g.fx("tfog", fx2, fy2, thing.z)
			thing.angle = m.angle; thing.momx = 0; thing.momy = 0; thing.momz = 0
			return true
	return false

# ------------------------------------------------------------------ tabla de especiales
static func _def(t: Dictionary, nums, trig: String, rep: bool, fn: Callable) -> void:
	for n in (nums if nums is Array else [nums]): t[n] = {"trig": trig, "rep": rep, "fn": fn}

static func _build() -> Dictionary:
	var t := {}
	var door := func(type: String, spd := 2.0): return func(g, l, _th, _s): return Specials.ev_door(g, l, type, spd)
	var plat := func(type: String, amount := 0): return func(g, l, _th, _s): return Specials.ev_plat(g, l, type, amount)
	var floor := func(type: String): return func(g, l, _th, _s): return Specials.ev_floor(g, l, type)
	var ceil := func(type: String): return func(g, l, _th, _s): return Specials.ev_ceiling(g, l, type)
	var light := func(mode: String, v: int): return func(g, l, _th, _s): return Specials.ev_light(g, l, mode, v)
	var vdoor := func(g, l, th, _s): return Specials.ev_vertical_door(g, l, th)
	var tele := func(g, l, th, s): return Specials.ev_teleport(g, l, s, th)
	# puertas manuales
	_def(t, [1, 26, 27, 28, 117], "D", true, vdoor)
	_def(t, [31, 32, 33, 34, 118], "D", false, vdoor)
	# puertas con tag
	_def(t, 2, "W", false, door.call("open")); _def(t, 3, "W", false, door.call("close")); _def(t, 4, "W", false, door.call("normal"))
	_def(t, 16, "W", false, door.call("close30ThenOpen"))
	_def(t, 108, "W", false, door.call("blazeRaise", 8.0)); _def(t, 109, "W", false, door.call("blazeOpen", 8.0)); _def(t, 110, "W", false, door.call("blazeClose", 8.0))
	_def(t, 75, "W", true, door.call("close")); _def(t, 76, "W", true, door.call("close30ThenOpen")); _def(t, 86, "W", true, door.call("open")); _def(t, 90, "W", true, door.call("normal"))
	_def(t, 105, "W", true, door.call("blazeRaise", 8.0)); _def(t, 106, "W", true, door.call("blazeOpen", 8.0)); _def(t, 107, "W", true, door.call("blazeClose", 8.0))
	_def(t, 29, "S", false, door.call("normal")); _def(t, 50, "S", false, door.call("close")); _def(t, 103, "S", false, door.call("open"))
	_def(t, 111, "S", false, door.call("blazeRaise", 8.0)); _def(t, 112, "S", false, door.call("blazeOpen", 8.0)); _def(t, 113, "S", false, door.call("blazeClose", 8.0))
	_def(t, 42, "S", true, door.call("close")); _def(t, 61, "S", true, door.call("open")); _def(t, 63, "S", true, door.call("normal"))
	_def(t, 114, "S", true, door.call("blazeRaise", 8.0)); _def(t, 115, "S", true, door.call("blazeOpen", 8.0)); _def(t, 116, "S", true, door.call("blazeClose", 8.0))
	for kd in [[133, false, "b"], [135, false, "r"], [137, false, "y"], [99, true, "b"], [134, true, "r"], [136, true, "y"]]:
		var key: String = kd[2]
		_def(t, kd[0], "S", kd[1], func(g, l, th, _s): return Specials.ev_locked_door(g, l, th, "blazeOpen", key))
	_def(t, 46, "G", true, door.call("open"))
	# ascensores y plataformas
	_def(t, 10, "W", false, plat.call("downWaitUpStay")); _def(t, 88, "W", true, plat.call("downWaitUpStay"))
	_def(t, 21, "S", false, plat.call("downWaitUpStay")); _def(t, 62, "S", true, plat.call("downWaitUpStay"))
	_def(t, 121, "W", false, plat.call("blazeDWUS")); _def(t, 120, "W", true, plat.call("blazeDWUS"))
	_def(t, 122, "S", false, plat.call("blazeDWUS")); _def(t, 123, "S", true, plat.call("blazeDWUS"))
	_def(t, 53, "W", false, plat.call("perpetualRaise")); _def(t, 87, "W", true, plat.call("perpetualRaise"))
	_def(t, 54, "W", false, func(g, l, _th, _s): return Specials.ev_stop_plat(g, l)); _def(t, 89, "W", true, func(g, l, _th, _s): return Specials.ev_stop_plat(g, l))
	_def(t, 22, "W", false, plat.call("raiseToNearestAndChange")); _def(t, 95, "W", true, plat.call("raiseToNearestAndChange"))
	_def(t, 20, "S", false, plat.call("raiseToNearestAndChange")); _def(t, 68, "S", true, plat.call("raiseToNearestAndChange")); _def(t, 47, "G", false, plat.call("raiseToNearestAndChange"))
	_def(t, 14, "S", false, plat.call("raiseAndChange", 32)); _def(t, 15, "S", false, plat.call("raiseAndChange", 24))
	_def(t, 66, "S", true, plat.call("raiseAndChange", 24)); _def(t, 67, "S", true, plat.call("raiseAndChange", 32))
	# suelos
	_def(t, 19, "W", false, floor.call("lowerFloor")); _def(t, 83, "W", true, floor.call("lowerFloor"))
	_def(t, 45, "S", true, floor.call("lowerFloor")); _def(t, 102, "S", false, floor.call("lowerFloor"))
	_def(t, 38, "W", false, floor.call("lowerFloorToLowest")); _def(t, 82, "W", true, floor.call("lowerFloorToLowest"))
	_def(t, 23, "S", false, floor.call("lowerFloorToLowest")); _def(t, 60, "S", true, floor.call("lowerFloorToLowest"))
	_def(t, 36, "W", false, floor.call("turboLower")); _def(t, 98, "W", true, floor.call("turboLower"))
	_def(t, 71, "S", false, floor.call("turboLower")); _def(t, 70, "S", true, floor.call("turboLower"))
	_def(t, 5, "W", false, floor.call("raiseFloor")); _def(t, 91, "W", true, floor.call("raiseFloor"))
	_def(t, 101, "S", false, floor.call("raiseFloor")); _def(t, 64, "S", true, floor.call("raiseFloor")); _def(t, 24, "G", false, floor.call("raiseFloor"))
	_def(t, 56, "W", false, floor.call("raiseFloorCrush")); _def(t, 94, "W", true, floor.call("raiseFloorCrush"))
	_def(t, 55, "S", false, floor.call("raiseFloorCrush")); _def(t, 65, "S", true, floor.call("raiseFloorCrush"))
	_def(t, 119, "W", false, floor.call("raiseFloorToNearest")); _def(t, 128, "W", true, floor.call("raiseFloorToNearest"))
	_def(t, 18, "S", false, floor.call("raiseFloorToNearest")); _def(t, 69, "S", true, floor.call("raiseFloorToNearest"))
	_def(t, 130, "W", false, floor.call("raiseFloorTurbo")); _def(t, 129, "W", true, floor.call("raiseFloorTurbo"))
	_def(t, 131, "S", false, floor.call("raiseFloorTurbo")); _def(t, 132, "S", true, floor.call("raiseFloorTurbo"))
	_def(t, 58, "W", false, floor.call("raiseFloor24")); _def(t, 92, "W", true, floor.call("raiseFloor24"))
	_def(t, 59, "W", false, floor.call("raiseFloor24AndChange")); _def(t, 93, "W", true, floor.call("raiseFloor24AndChange"))
	_def(t, 37, "W", false, floor.call("lowerAndChange")); _def(t, 84, "W", true, floor.call("lowerAndChange"))
	_def(t, 30, "W", false, floor.call("raiseToTexture")); _def(t, 96, "W", true, floor.call("raiseToTexture"))
	_def(t, 140, "S", false, floor.call("raiseFloor512"))
	_def(t, 7, "S", false, func(g, l, _th, _s): return Specials.ev_stairs(g, l, false)); _def(t, 8, "W", false, func(g, l, _th, _s): return Specials.ev_stairs(g, l, false))
	_def(t, 127, "S", false, func(g, l, _th, _s): return Specials.ev_stairs(g, l, true)); _def(t, 100, "W", false, func(g, l, _th, _s): return Specials.ev_stairs(g, l, true))
	# techos y aplastadores
	_def(t, 40, "W", false, ceil.call("raiseToHighest")); _def(t, 41, "S", false, ceil.call("lowerToFloor")); _def(t, 43, "S", true, ceil.call("lowerToFloor"))
	_def(t, 44, "W", false, ceil.call("lowerAndCrush")); _def(t, 72, "W", true, ceil.call("lowerAndCrush"))
	_def(t, 6, "W", false, ceil.call("fastCrushAndRaise")); _def(t, 77, "W", true, ceil.call("fastCrushAndRaise"))
	_def(t, 25, "W", false, ceil.call("crushAndRaise")); _def(t, 73, "W", true, ceil.call("crushAndRaise"))
	_def(t, 49, "S", false, ceil.call("crushAndRaise")); _def(t, 141, "W", false, ceil.call("silentCrushAndRaise"))
	_def(t, 57, "W", false, func(g, l, _th, _s): return Specials.ev_stop_ceiling(g, l)); _def(t, 74, "W", true, func(g, l, _th, _s): return Specials.ev_stop_ceiling(g, l))
	# luces
	_def(t, 12, "W", false, light.call("brightest", 0)); _def(t, 80, "W", true, light.call("brightest", 0))
	_def(t, 13, "W", false, light.call("set", 255)); _def(t, 81, "W", true, light.call("set", 255))
	_def(t, 35, "W", false, light.call("set", 35)); _def(t, 79, "W", true, light.call("set", 35))
	_def(t, 104, "W", false, light.call("min", 0)); _def(t, 17, "W", false, light.call("strobe", 0))
	_def(t, 138, "S", true, light.call("set", 255)); _def(t, 139, "S", true, light.call("set", 35))
	# teletransportes y salidas
	_def(t, 39, "W", false, tele); _def(t, 97, "W", true, tele); _def(t, 125, "W", false, tele); _def(t, 126, "W", true, tele)
	_def(t, 11, "S", false, func(g, _l, _th, _s): g.exit_level(false); return true)
	_def(t, 51, "S", false, func(g, _l, _th, _s): g.exit_level(true); return true)
	_def(t, 52, "W", false, func(g, _l, _th, _s): g.exit_level(false); return true)
	_def(t, 124, "W", false, func(g, _l, _th, _s): g.exit_level(true); return true)
	return t
