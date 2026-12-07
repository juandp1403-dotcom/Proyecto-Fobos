## Proyecto Fobos — simulación. Port de p_*.c de linuxdoom-1.10 (id Software, GPL-2.0).
## Unidades de mapa de DOOM; 35 tics por segundo; misma tabla de aleatorios (P_Random / M_Random).
## Las funciones A_* de los monstruos se llaman por nombre desde las tablas de estados.
## GPL-2.0-or-later.
class_name DoomGame
extends RefCounted

const TICRATE := 35
const FRICTION := 0xE800 / 65536.0
const STOPSPEED := 0x1000 / 65536.0
const MAXMOVE := 30.0
const GRAVITY := 1.0
const VIEWHEIGHT := 41.0
const USERANGE := 64.0
const MELEERANGE := 64.0
const MISSILERANGE := 2048.0
const MAXRADIUS := 32.0
const SKULLSPEED := 20.0
const BASETHRESHOLD := 100
const SKY := "F_SKY1"

var level: Level
var skill := 2
var fast := false
var respawn := false
var mobjs: Array = []
var thinkers: Array = []
var events: Array = []
var leveltime := 0
var totalkills := 0
var totalitems := 0
var totalsecret := 0
var buttons: Array = []
var scrollers: Array = []
var exited = null
var player: DoomPlayer
var tm := {}
var floatok := false
var linetarget: Mobj = null
var prndindex := 0
var rndindex := 0
var unknown_things := 0
static var warned := {}

func _init(lv: Level, opts: Dictionary = {}) -> void:
	Defs.load_defs()
	level = lv
	skill = opts.get("skill", 2)
	fast = opts.get("fast", false) or skill == 4
	respawn = opts.get("respawn", false) or skill == 4
	prndindex = 0; rndindex = 0
	player = DoomPlayer.new(self, opts.get("carry", null))
	player.autoaim = opts.get("autoaim", true)
	_spawn_specials()
	_spawn_map_things()

# ------------------------------------------------------------------ aleatorios (m_random.c)
func P() -> int:
	prndindex = (prndindex + 1) & 255
	return Defs.RNDTABLE[prndindex]
func M() -> int:
	rndindex = (rndindex + 1) & 255
	return Defs.RNDTABLE[rndindex]
## (P_Random()-P_Random()) << shift, en BAM → radianes
func bam_spread(shift: int) -> float:
	return float(P() - P()) * pow(2.0, shift) / 4294967296.0 * TAU

static func normang(a: float) -> float: return fposmod(a, TAU)
static func angto(x1: float, y1: float, x2: float, y2: float) -> float: return fposmod(atan2(y2 - y1, x2 - x1), TAU)
static func aprox_dist(dx: float, dy: float) -> float:
	dx = absf(dx); dy = absf(dy)
	return dx + dy - minf(dx, dy) * 0.5

# ------------------------------------------------------------------ spawn
func spawn_mobj(x: float, y: float, z, type: int) -> Mobj:
	var mo := Mobj.new(self, x, y, z, type)
	mobjs.append(mo)
	return mo

func _spawn_map_things() -> void:
	var bit := 1 if skill <= 1 else (2 if skill == 2 else 4)
	for mt in level.things:
		if mt.type == 1: _spawn_player(mt); continue
		if mt.type <= 4 or mt.type == 11: continue
		if mt.options & 16: continue
		if not (mt.options & bit): continue
		if not Defs.BYDOOMED.has(int(mt.type)): unknown_things += 1; continue
		var t: int = Defs.BYDOOMED[int(mt.type)]
		var info: Dictionary = Defs.MOBJINFO[t]
		if info.flags & Mobj.COUNTKILL: totalkills += 1
		if info.flags & Mobj.COUNTITEM: totalitems += 1
		var mo := spawn_mobj(mt.x, mt.y, "ceiling" if info.flags & Mobj.SPAWNCEILING else "floor", t)
		mo.spawnpoint = mt
		if mo.tics > 0: mo.tics = 1 + (P() % mo.tics)
		mo.angle = normang(deg_to_rad(int(mt.angle) / 45 * 45))
		if mt.options & 8: mo.flags |= Mobj.AMBUSH

func _spawn_player(mt: Dictionary) -> void:
	var mo := spawn_mobj(mt.x, mt.y, "floor", Defs.MT.PLAYER)
	mo.player = player
	mo.health = player.health
	mo.angle = normang(deg_to_rad(int(mt.angle) / 45 * 45))
	player.mo = mo
	player.viewheight = VIEWHEIGHT
	player.viewz = mo.z + VIEWHEIGHT
	player.pviewz = player.viewz
	player.setup_psprites()

# ------------------------------------------------------------------ eventos para la vista
func sound(origin, sfx) -> void:
	if typeof(sfx) == TYPE_STRING: sfx = Defs.SFX.get(sfx, 0)
	if not sfx: return
	var ev := {"t": "sound", "sfx": Defs.SFX_NAMES[sfx], "origin": origin}
	if origin != null:
		if origin is Mobj: ev.x = origin.x; ev.y = origin.y
		else: ev.x = origin.x; ev.y = origin.y
	events.append(ev)
func fx(kind: String, x: float, y: float, z: float, extra := {}) -> void:
	var e := {"t": "fx", "kind": kind, "x": x, "y": y, "z": z}
	e.merge(extra)
	events.append(e)
func message(text: String) -> void: events.append({"t": "msg", "text": text})

# ------------------------------------------------------------------ tic (P_Ticker)
func tick(cmd: Dictionary) -> void:
	if exited != null: return
	for mo in mobjs:
		mo.px = mo.x; mo.py = mo.y; mo.pz = mo.z; mo.pangle = mo.angle
	player.pviewz = player.viewz; player.pviewbob = player.viewbob
	player.cmd = cmd
	player.think()
	var i := 0
	while i < mobjs.size():
		var mo: Mobj = mobjs[i]
		if not mo.removed: _mobj_thinker(mo)
		i += 1
	i = 0
	while i < thinkers.size():
		var t = thinkers[i]
		if not t.removed: t.think()
		i += 1
	_update_specials()
	mobjs = mobjs.filter(func(m): return not m.removed)
	thinkers = thinkers.filter(func(t): return not t.removed)
	leveltime += 1

func _mobj_thinker(mo: Mobj) -> void:
	if mo.momx != 0 or mo.momy != 0 or (mo.flags & Mobj.SKULLFLY):
		xy_movement(mo)
		if mo.removed: return
	if mo.z != mo.floorz or mo.momz != 0:
		z_movement(mo)
		if mo.removed: return
	if mo.tics != -1:
		mo.tics -= 1
		if mo.tics == 0: set_state(mo, Defs.STATES[mo.state][4])
	elif (mo.flags & Mobj.COUNTKILL) and respawn:
		mo.movecount += 1
		if mo.movecount >= 12 * 35 and not (leveltime & 31) and P() <= 4: _nightmare_respawn(mo)

## P_SetMobjState
func set_state(mo: Mobj, st: int) -> bool:
	for guard in 1000:
		if st == 0:
			mo.state = 0; mo.removed = true; return false
		var s: Array = Defs.STATES[st]
		mo.state = st; mo.tics = s[2]; mo.sprite = s[0]; mo.frame = s[1]; mo.fullbright = s[5]
		if s[3] != null:
			var fn: String = s[3]
			if has_method(fn): call(fn, mo)
			else: _stub(fn)
		if mo.removed: return false
		if mo.state != st: return true
		st = s[4]
		if mo.tics != 0: break
	return true

static func _stub(fn: String) -> void:
	if not warned.has(fn):
		warned[fn] = true
		push_warning("[Fobos] acción sin portar: " + fn)

# ================================================================== física (p_map.c, p_mobj.c)
func check_position(thing: Mobj, x: float, y: float) -> bool:
	tm = {"thing": thing, "x": x, "y": y, "flags": thing.flags, "box": [x - thing.radius, y - thing.radius, x + thing.radius, y + thing.radius],
		"spechit": [], "ceilingline": null}
	var sec = level.sector_at(x, y)
	tm.sector = sec
	tm.floorz = sec.floorheight; tm.dropoffz = sec.floorheight; tm.ceilingz = sec.ceilingheight
	if thing.flags & Mobj.NOCLIP: return true
	for mo in mobjs:
		if mo == thing or mo.removed: continue
		if not _pit_check_thing(mo): return false
	return level.lines_in_box(tm.box, _pit_check_line)

func _pit_check_line(ld) -> bool:
	var b: Array = tm.box
	if b[2] <= ld.bbox[0] or b[0] >= ld.bbox[2] or b[3] <= ld.bbox[1] or b[1] >= ld.bbox[3]: return true
	if Level.box_on_line_side(b, ld) != -1: return true
	if ld.backsector == null: return false
	if not (tm.flags & Mobj.MISSILE):
		if ld.flags & Level.ML_BLOCKING: return false
		if tm.thing.player == null and (ld.flags & Level.ML_BLOCKMONSTERS): return false
	var o := line_opening(ld)
	if o.top < tm.ceilingz:
		tm.ceilingz = o.top; tm.ceilingline = ld
	if o.bottom > tm.floorz: tm.floorz = o.bottom
	if o.lowfloor < tm.dropoffz: tm.dropoffz = o.lowfloor
	if ld.special: tm.spechit.append(ld)
	return true

func _pit_check_thing(thing: Mobj) -> bool:
	var tmt: Mobj = tm.thing
	if not (thing.flags & (Mobj.SOLID | Mobj.SPECIAL | Mobj.SHOOTABLE)): return true
	var bd := thing.radius + tmt.radius
	if absf(thing.x - tm.x) >= bd or absf(thing.y - tm.y) >= bd: return true
	if tmt.flags & Mobj.SKULLFLY:
		var dmg: int = ((P() % 8) + 1) * tmt.info.damage
		damage_mobj(thing, tmt, tmt, dmg)
		tmt.flags &= ~Mobj.SKULLFLY
		tmt.momx = 0; tmt.momy = 0; tmt.momz = 0
		set_state(tmt, tmt.info.spawnstate)
		return false
	if tmt.flags & Mobj.MISSILE:
		if tmt.z > thing.z + thing.height: return true
		if tmt.z + tmt.height < thing.z: return true
		var src: Mobj = tmt.target
		if src != null and (src.type == thing.type or (src.type == Defs.MT.KNIGHT and thing.type == Defs.MT.BRUISER) or (src.type == Defs.MT.BRUISER and thing.type == Defs.MT.KNIGHT)):
			if thing == src: return true
			if thing.type != Defs.MT.PLAYER: return false   # explota sin daño
		if not (thing.flags & Mobj.SHOOTABLE): return not (thing.flags & Mobj.SOLID)
		var dmg2: int = ((P() % 8) + 1) * tmt.info.damage
		damage_mobj(thing, tmt, tmt.target, dmg2)
		return false
	if thing.flags & Mobj.SPECIAL:
		var solid := thing.flags & Mobj.SOLID
		if tm.flags & Mobj.PICKUP: touch_special_thing(thing, tmt)
		return not solid
	return not (thing.flags & Mobj.SOLID)

func try_move(thing: Mobj, x: float, y: float) -> bool:
	floatok = false
	if not check_position(thing, x, y): return false
	if not (thing.flags & Mobj.NOCLIP):
		if tm.ceilingz - tm.floorz < thing.height: return false
		floatok = true
		if not (thing.flags & Mobj.TELEPORT) and tm.ceilingz - thing.z < thing.height: return false
		if not (thing.flags & Mobj.TELEPORT) and tm.floorz - thing.z > 24: return false
		if not (thing.flags & (Mobj.DROPOFF | Mobj.FLOAT)) and tm.floorz - tm.dropoffz > 24: return false
	var ox := thing.x; var oy := thing.y
	thing.floorz = tm.floorz; thing.ceilingz = tm.ceilingz
	thing.x = x; thing.y = y; thing.sector = tm.sector
	if not (thing.flags & (Mobj.TELEPORT | Mobj.NOCLIP)):
		var sh: Array = tm.spechit
		for i in range(sh.size() - 1, -1, -1):
			var ld = sh[i]
			var side := Level.point_on_line_side(x, y, ld)
			var oldside := Level.point_on_line_side(ox, oy, ld)
			if side != oldside and ld.special: cross_special_line(ld, oldside, thing)
	return true

## Versión moderna de P_SlideMove: proyecta el movimiento sobre la pared que bloquea.
func slide_move(mo: Mobj) -> void:
	var r := mo.radius
	var nx := mo.x + mo.momx; var ny := mo.y + mo.momy
	var st := {"best": null, "bd": INF}
	level.lines_in_box([minf(mo.x, nx) - r - 1, minf(mo.y, ny) - r - 1, maxf(mo.x, nx) + r + 1, maxf(mo.y, ny) + r + 1], func(ld):
		if Level.box_on_line_side([nx - r, ny - r, nx + r, ny + r], ld) != -1: return true
		var blocks: bool = ld.backsector == null or (ld.flags & Level.ML_BLOCKING) != 0
		if not blocks:
			var o := line_opening(ld)
			blocks = o.range < mo.height or o.bottom - mo.z > 24 or o.top - mo.z < mo.height
		if not blocks: return true
		var d: float = absf((mo.x - ld.a.x) * ld.dy - (mo.y - ld.a.y) * ld.dx) / ld.len
		if d < st.bd:
			st.bd = d; st.best = ld
		return true)
	if st.best != null:
		var ld = st.best
		var ux: float = ld.dx / ld.len
		var uy: float = ld.dy / ld.len
		var dot := mo.momx * ux + mo.momy * uy
		var sx := ux * dot; var sy := uy * dot
		if try_move(mo, mo.x + sx, mo.y + sy):
			mo.momx = sx; mo.momy = sy
			return
	if try_move(mo, mo.x, mo.y + mo.momy): mo.momx = 0; return   # escalonado (stairstep) de DOOM
	if try_move(mo, mo.x + mo.momx, mo.y): mo.momy = 0; return
	mo.momx = 0; mo.momy = 0

func xy_movement(mo: Mobj) -> void:
	if mo.momx == 0 and mo.momy == 0:
		if mo.flags & Mobj.SKULLFLY:
			mo.flags &= ~Mobj.SKULLFLY
			mo.momz = 0
			set_state(mo, mo.info.spawnstate)
		return
	mo.momx = clampf(mo.momx, -MAXMOVE, MAXMOVE)
	mo.momy = clampf(mo.momy, -MAXMOVE, MAXMOVE)
	var xmove := mo.momx; var ymove := mo.momy
	while true:
		var ptx: float; var pty: float
		if absf(xmove) > MAXMOVE / 2 or absf(ymove) > MAXMOVE / 2:
			ptx = mo.x + xmove / 2; pty = mo.y + ymove / 2; xmove /= 2; ymove /= 2
		else:
			ptx = mo.x + xmove; pty = mo.y + ymove; xmove = 0; ymove = 0
		if not try_move(mo, ptx, pty):
			if mo.player != null:
				slide_move(mo)
			elif mo.flags & Mobj.MISSILE:
				var cl = tm.ceilingline
				if cl != null and cl.backsector != null and cl.backsector.ceilingpic == SKY:
					mo.removed = true
					return
				explode_missile(mo)
			else:
				mo.momx = 0; mo.momy = 0
			break
		if xmove == 0 and ymove == 0: break
	if mo.flags & (Mobj.MISSILE | Mobj.SKULLFLY): return
	if mo.z > mo.floorz: return
	if mo.flags & Mobj.CORPSE:
		if (absf(mo.momx) > 0.25 or absf(mo.momy) > 0.25) and mo.floorz != mo.sector.floorheight: return
	var cmd = mo.player.cmd if mo.player != null else null
	var idle: bool = cmd == null or (cmd.forwardmove == 0 and cmd.sidemove == 0)
	if absf(mo.momx) < STOPSPEED and absf(mo.momy) < STOPSPEED and idle:
		if mo.player != null and mo.state >= Defs.S("S_PLAY_RUN1") and mo.state <= Defs.S("S_PLAY_RUN4"): set_state(mo, Defs.S("S_PLAY"))
		mo.momx = 0; mo.momy = 0
	else:
		mo.momx *= FRICTION; mo.momy *= FRICTION

func z_movement(mo: Mobj) -> void:
	var p = mo.player
	if p != null and mo.z < mo.floorz:
		p.viewheight -= mo.floorz - mo.z
		p.deltaviewheight = (VIEWHEIGHT - p.viewheight) / 8.0
	mo.z += mo.momz
	if (mo.flags & Mobj.FLOAT) and mo.target != null and not (mo.flags & Mobj.SKULLFLY) and not (mo.flags & Mobj.INFLOAT):
		var dist := aprox_dist(mo.x - mo.target.x, mo.y - mo.target.y)
		var delta := (mo.target.z + mo.height / 2) - mo.z
		if delta < 0 and dist < -(delta * 3): mo.z -= 4
		elif delta > 0 and dist < delta * 3: mo.z += 4
	if mo.z <= mo.floorz:
		if mo.flags & Mobj.SKULLFLY: mo.momz = -mo.momz
		if mo.momz < 0:
			if p != null and mo.momz < -GRAVITY * 8:
				p.deltaviewheight = mo.momz / 8.0
				sound(mo, "oof")
			mo.momz = 0
		mo.z = mo.floorz
		if (mo.flags & Mobj.MISSILE) and not (mo.flags & Mobj.NOCLIP):
			explode_missile(mo); return
	elif not (mo.flags & Mobj.NOGRAVITY):
		if mo.momz == 0: mo.momz = -GRAVITY * 2
		else: mo.momz -= GRAVITY
	if mo.z + mo.height > mo.ceilingz:
		if mo.momz > 0: mo.momz = 0
		mo.z = mo.ceilingz - mo.height
		if mo.flags & Mobj.SKULLFLY: mo.momz = -mo.momz
		if (mo.flags & Mobj.MISSILE) and not (mo.flags & Mobj.NOCLIP):
			if mo.sector.ceilingpic == SKY:
				mo.removed = true; return
			explode_missile(mo)

# ------------------------------------------------------------------ trazados (p_maputl.c)
## Intersecciones ordenadas de un segmento con líneas (y things).
func intercepts(x1: float, y1: float, x2: float, y2: float, with_things: bool) -> Array:
	var out := []
	var dx := x2 - x1; var dy := y2 - y1
	level.lines_in_box([minf(x1, x2), minf(y1, y2), maxf(x1, x2), maxf(y1, y2)], func(ld):
		var den: float = ld.dy * dx - ld.dx * dy
		if absf(den) < 1e-9: return true
		var t: float = ((ld.a.x - x1) * ld.dy - (ld.a.y - y1) * ld.dx) / den
		var u: float = ((ld.a.x - x1) * dy - (ld.a.y - y1) * dx) / den
		if t >= 0 and t <= 1 and u >= 0 and u <= 1: out.append({"t": t, "line": ld})
		return true)
	if with_things:
		var len2 := maxf(dx * dx + dy * dy, 1.0)
		for mo in mobjs:
			if mo.removed: continue
			var tc: float = ((mo.x - x1) * dx + (mo.y - y1) * dy) / len2
			if tc < 0 or tc > 1.0001: continue
			var cx: float = x1 + dx * tc - mo.x; var cy: float = y1 + dy * tc - mo.y
			var d2: float = cx * cx + cy * cy
			if d2 > mo.radius * mo.radius: continue
			var back: float = sqrt(mo.radius * mo.radius - d2) / sqrt(len2)
			out.append({"t": maxf(0.0, tc - back), "thing": mo})
	out.sort_custom(func(a, b): return a.t < b.t)
	return out

## P_AimLineAttack: pendiente hacia el primer objetivo disparable (autoapuntado vertical).
func aim_line_attack(t1: Mobj, angle: float, distance: float) -> float:
	var x2 := t1.x + cos(angle) * distance; var y2 := t1.y + sin(angle) * distance
	var shootz := t1.z + t1.height / 2 + 8
	var top := 100.0 / 160.0; var bot := -100.0 / 160.0
	linetarget = null
	for ic in intercepts(t1.x, t1.y, x2, y2, true):
		var dist: float = ic.t * distance
		if ic.has("line"):
			var ld = ic.line
			if not (ld.flags & Level.ML_TWOSIDED) or ld.backsector == null: return 0.0
			var o := line_opening(ld)
			if o.bottom >= o.top: return 0.0
			if dist < 1: continue
			if ld.frontsector.floorheight != ld.backsector.floorheight: bot = maxf(bot, (o.bottom - shootz) / dist)
			if ld.frontsector.ceilingheight != ld.backsector.ceilingheight: top = minf(top, (o.top - shootz) / dist)
			if top <= bot: return 0.0
			continue
		var th: Mobj = ic.thing
		if th == t1 or not (th.flags & Mobj.SHOOTABLE): continue
		var d := maxf(dist, 1.0)
		var tt := (th.z + th.height - shootz) / d
		var tb := (th.z - shootz) / d
		if tt < bot or tb > top: continue
		tt = minf(tt, top); tb = maxf(tb, bot)
		linetarget = th
		return (tt + tb) / 2
	return 0.0

## P_LineAttack (+ impactos en suelo y techo para la vista libre: extensión de Fobos).
func line_attack(t1: Mobj, angle: float, distance: float, slope: float, damage: int) -> void:
	var ca := cos(angle); var sa := sin(angle)
	var x2 := t1.x + ca * distance; var y2 := t1.y + sa * distance
	var shootz := t1.z + t1.height / 2 + 8
	var sec = t1.sector
	for ic in intercepts(t1.x, t1.y, x2, y2, true):
		var dist: float = ic.t * distance
		if _hit_plane(sec, t1, ca, sa, shootz, slope, dist): return
		if ic.has("line"):
			var ld = ic.line
			if ld.special: shoot_special_line(t1, ld)
			var z := shootz + slope * dist
			var blocked: bool = not (ld.flags & Level.ML_TWOSIDED) or ld.backsector == null
			if not blocked:
				var o := line_opening(ld)
				if z < o.bottom or z > o.top: blocked = true
			if not blocked:
				sec = ld.backsector if Level.point_on_line_side(t1.x, t1.y, ld) == 0 else ld.frontsector
				continue
			if ld.frontsector.ceilingpic == SKY and z > ld.frontsector.ceilingheight: return
			if ld.backsector != null and ld.backsector.ceilingpic == SKY and z > ld.backsector.ceilingheight: return
			var f := maxf(0.0, dist - 4) / distance
			var side := 1.0 if Level.point_on_line_side(t1.x, t1.y, ld) == 0 else -1.0
			_spawn_puff(t1.x + (x2 - t1.x) * f, t1.y + (y2 - t1.y) * f, z, Vector3(ld.dy / ld.len * side, -ld.dx / ld.len * side, 0))
			return
		var th: Mobj = ic.thing
		if th == t1 or not (th.flags & Mobj.SHOOTABLE): continue
		var zt := shootz + slope * dist
		if zt > th.z + th.height or zt < th.z: continue
		var f2 := maxf(0.0, dist - 10) / distance
		var hx := t1.x + (x2 - t1.x) * f2; var hy := t1.y + (y2 - t1.y) * f2
		if th.flags & Mobj.NOBLOOD: _spawn_puff(hx, hy, zt, Vector3.ZERO)
		else: _spawn_blood(hx, hy, zt, damage)
		if damage: damage_mobj(th, t1, t1, damage)
		return
	_hit_plane(sec, t1, ca, sa, shootz, slope, distance)

func _hit_plane(sec, t1: Mobj, ca: float, sa: float, shootz: float, slope: float, dist: float) -> bool:
	var z1 := shootz + slope * dist
	if slope < 0 and z1 < sec.floorheight:
		var d: float = (sec.floorheight - shootz) / slope
		_spawn_puff(t1.x + ca * d, t1.y + sa * d, sec.floorheight + 1, Vector3(0, 0, 1)); return true
	if slope > 0 and z1 > sec.ceilingheight:
		if sec.ceilingpic == SKY: return true
		var d2: float = (sec.ceilingheight - shootz) / slope
		_spawn_puff(t1.x + ca * d2, t1.y + sa * d2, sec.ceilingheight - 1, Vector3(0, 0, -1)); return true
	return false

func _spawn_puff(x: float, y: float, z: float, n: Vector3) -> void:
	z += (P() - P()) / 64.0
	var th := spawn_mobj(x, y, z, Defs.MT.PUFF)
	th.momz = 1
	th.tics -= P() & 3
	if th.tics < 1: th.tics = 1
	fx("puff", x, y, z, {"n": n})

func _spawn_blood(x: float, y: float, z: float, damage: int) -> void:
	z += (P() - P()) / 64.0
	var th := spawn_mobj(x, y, z, Defs.MT.BLOOD)
	th.momz = 2
	th.tics -= P() & 3
	if th.tics < 1: th.tics = 1
	if damage <= 12 and damage >= 9: set_state(th, Defs.S("S_BLOOD2"))
	elif damage < 9: set_state(th, Defs.S("S_BLOOD3"))
	fx("blood", x, y, z, {"amount": damage})

## P_CheckSight: tabla REJECT + trazado con pendientes.
func check_sight(t1, t2) -> bool:
	if not level.check_reject(t1.sector, t2.sector): return false
	var sz: float = t1.z + t1.height - t1.height / 4
	var total := maxf(Vector2(t2.x - t1.x, t2.y - t1.y).length(), 1.0)
	var top: float = (t2.z + t2.height - sz) / total
	var bot: float = (t2.z - sz) / total
	for ic in intercepts(t1.x, t1.y, t2.x, t2.y, false):
		var ld = ic.line
		if ld.backsector == null or not (ld.flags & Level.ML_TWOSIDED): return false
		var o := line_opening(ld)
		if o.bottom >= o.top: return false
		var frac: float = ic.t * total
		if frac < 0.5: continue
		if ld.frontsector.floorheight != ld.backsector.floorheight: bot = maxf(bot, (o.bottom - sz) / frac)
		if ld.frontsector.ceilingheight != ld.backsector.ceilingheight: top = minf(top, (o.top - sz) / frac)
		if top <= bot: return false
	return true

func radius_attack(spot: Mobj, source: Mobj, damage: int) -> void:
	var dist := damage + MAXRADIUS
	for th in mobjs.duplicate():
		if th.removed or not (th.flags & Mobj.SHOOTABLE): continue
		if th.type == Defs.MT.CYBORG or th.type == Defs.MT.SPIDER: continue
		var d: float = maxf(absf(th.x - spot.x), absf(th.y - spot.y))
		if d > dist: continue
		var di := maxi(0, int(floor(d - th.radius)))
		if di >= damage: continue
		if check_sight(th, spot): damage_mobj(th, spot, source, damage - di)

func use_lines(p) -> void:
	var mo: Mobj = p.mo
	var x2 := mo.x + cos(mo.angle) * USERANGE; var y2 := mo.y + sin(mo.angle) * USERANGE
	for ic in intercepts(mo.x, mo.y, x2, y2, false):
		var ld = ic.line
		if not ld.special:
			var o := line_opening(ld)
			if ld.backsector == null or o.range <= 0:
				sound(mo, "noway"); return
			continue
		use_special_line(mo, ld, Level.point_on_line_side(mo.x, mo.y, ld))
		return

## Llave que pide cada puerta o interruptor con cerradura ("b", "y", "r").
const LOCK_KEY := {26: "b", 32: "b", 99: "b", 133: "b", 27: "y", 34: "y", 136: "y", 137: "y", 28: "r", 33: "r", 134: "r", 135: "r"}

## Lo que activaría USAR ahora mismo (mismo recorrido que use_lines, sin activar nada): {"line", "key"}
## o {} si no hay nada usable a su alcance. "key" es la llave que falta ("" si no hace falta o ya la tiene).
## Para el indicador "E · usar" de la interfaz.
func usable_line_ahead(p) -> Dictionary:
	var mo: Mobj = p.mo
	var x2 := mo.x + cos(mo.angle) * USERANGE; var y2 := mo.y + sin(mo.angle) * USERANGE
	for ic in intercepts(mo.x, mo.y, x2, y2, false):
		var ld = ic.line
		if not ld.special:
			if ld.backsector == null or line_opening(ld).range <= 0: return {}
			continue
		if Level.point_on_line_side(mo.x, mo.y, ld) and ld.special != 124: return {}
		var sp = Specials.TABLE.get(int(ld.special))
		if sp == null or (sp.trig != "S" and sp.trig != "D"): return {}
		var need: String = LOCK_KEY.get(int(ld.special), "")
		if need != "" and (p.cards.get(need, false) or p.cards.get(need.to_upper(), false)): need = ""
		return {"line": ld, "key": need}
	return {}

func noise_alert(target: Mobj, emitter: Mobj) -> void:
	Level.validcount += 1
	_recursive_sound(emitter.sector, 0, target, Level.validcount)

func _recursive_sound(sec, blocks: int, target: Mobj, vc: int) -> void:
	if sec.validcount == vc and sec.soundtraversed <= blocks + 1: return
	sec.validcount = vc; sec.soundtraversed = blocks + 1; sec.soundtarget = target
	for ld in sec.lines:
		if not (ld.flags & Level.ML_TWOSIDED) or ld.backsector == null: continue
		if line_opening(ld).range <= 0: continue
		var other = ld.backsector if ld.frontsector == sec else ld.frontsector
		if ld.flags & Level.ML_SOUNDBLOCK:
			if blocks == 0: _recursive_sound(other, 1, target, vc)
		else:
			_recursive_sound(other, blocks, target, vc)

static func line_opening(ld) -> Dictionary:
	var f = ld.frontsector; var b = ld.backsector
	if b == null: return {"top": 0.0, "bottom": 0.0, "range": 0.0, "lowfloor": 0.0}
	var top := minf(f.ceilingheight, b.ceilingheight)
	var bottom := maxf(f.floorheight, b.floorheight)
	return {"top": top, "bottom": bottom, "range": top - bottom, "lowfloor": minf(f.floorheight, b.floorheight)}

# ================================================================== interacciones (p_inter.c)
func damage_mobj(target: Mobj, inflictor, source, damage: int) -> void:
	if not (target.flags & Mobj.SHOOTABLE) or target.health <= 0: return
	if target.flags & Mobj.SKULLFLY:
		target.momx = 0; target.momy = 0; target.momz = 0
	var p = target.player
	if p != null and skill == 0: damage >>= 1
	if inflictor != null and not (target.flags & Mobj.NOCLIP) and (source == null or source.player == null or source.player.readyweapon != 7):
		var ang := angto(inflictor.x, inflictor.y, target.x, target.y)
		var thrust: float = damage * 0.125 * 100.0 / target.info.mass
		if damage < 40 and damage > target.health and target.z - inflictor.z > 64 and (P() & 1):
			ang += PI; thrust *= 4
		target.momx += cos(ang) * thrust; target.momy += sin(ang) * thrust
	if p != null:
		if target.sector.special == 11 and damage >= target.health: damage = target.health - 1
		if damage < 1000 and (p.god or p.powers.invul > 0): return
		if p.armortype:
			var saved := damage / 3 if p.armortype == 1 else damage / 2
			if p.armorpoints <= saved:
				saved = p.armorpoints; p.armortype = 0
			p.armorpoints -= saved; damage -= saved
		p.health = maxi(0, p.health - damage)
		p.attacker = source
		p.damagecount = mini(100, p.damagecount + damage)
		events.append({"t": "hurt", "amount": damage, "from": Vector2(inflictor.x, inflictor.y) if inflictor != null else null})
	target.health -= damage
	if target.health <= 0:
		kill_mobj(source, target); return
	if P() < target.info.painchance and not (target.flags & Mobj.SKULLFLY):
		target.flags |= Mobj.JUSTHIT
		set_state(target, target.info.painstate)
	target.reactiontime = 0
	if (not target.threshold or target.type == Defs.MT.VILE) and source != null and source != target and source.type != Defs.MT.VILE:
		target.target = source
		target.threshold = BASETHRESHOLD
		if target.state == target.info.spawnstate and target.info.seestate: set_state(target, target.info.seestate)

func kill_mobj(source, target: Mobj) -> void:
	target.flags &= ~(Mobj.SHOOTABLE | Mobj.FLOAT | Mobj.SKULLFLY)
	if target.type != Defs.MT.SKULL: target.flags &= ~Mobj.NOGRAVITY
	target.flags |= Mobj.CORPSE | Mobj.DROPOFF
	target.height /= 4
	if target.flags & Mobj.COUNTKILL: player.killcount += 1
	if target.player != null:
		target.flags &= ~Mobj.SOLID
		target.player.playerstate = "dead"
		target.player.drop_weapon()
	var gib: bool = target.health < -target.info.spawnhealth and target.info.xdeathstate != 0
	set_state(target, target.info.xdeathstate if gib else target.info.deathstate)
	if gib: fx("gib", target.x, target.y, target.z + 20, {"type": target.type})
	events.append({"t": "death", "mo": target, "gib": gib})
	target.tics -= P() & 3
	if target.tics < 1: target.tics = 1
	var item := -1
	if target.type == Defs.MT.WOLFSS or target.type == Defs.MT.POSSESSED: item = Defs.MT.CLIP
	elif target.type == Defs.MT.SHOTGUY: item = Defs.MT.SHOTGUN
	elif target.type == Defs.MT.CHAINGUY: item = Defs.MT.CHAINGUN
	if item >= 0:
		var mo := spawn_mobj(target.x, target.y, "floor", item)
		mo.flags |= Mobj.DROPPED

## Pista al recoger cartuchos sin escopeta (en DOOM los cartuchos solos no dan el arma).
func _need_shotgun(p) -> String:
	return "" if p.weaponowned[2] or p.weaponowned[8] else " Necesitas una escopeta: la sueltan los sargentos."

func touch_special_thing(special: Mobj, toucher: Mobj) -> void:
	var delta := special.z - toucher.z
	if delta > toucher.height or delta < -8: return
	var p = toucher.player
	if p == null or toucher.health <= 0: return
	var spr: String = Defs.SPRITES[special.sprite]
	var snd := "itemup"
	var msg := ""
	var dropped := (special.flags & Mobj.DROPPED) != 0
	match spr:
		"ARM1":
			if not p.give_armor(1): return
			msg = "Recogiste la armadura."
		"ARM2":
			if not p.give_armor(2): return
			msg = "¡Recogiste la megaarmadura!"
		"BON1":
			p.health = mini(200, p.health + 1); toucher.health = p.health; msg = "Recogiste una poción de salud."
		"BON2":
			p.armorpoints = mini(200, p.armorpoints + 1)
			if not p.armortype: p.armortype = 1
			msg = "Recogiste un casco de armadura."
		"SOUL":
			p.health = mini(200, p.health + 100); toucher.health = p.health; msg = "¡Supercarga!"; snd = "getpow"
		"MEGA":
			p.health = 200; toucher.health = 200; p.give_armor(2); msg = "¡Megaesfera!"; snd = "getpow"
		"BKEY", "YKEY", "RKEY", "BSKU", "YSKU", "RSKU":
			var k: String = {"BKEY": "b", "YKEY": "y", "RKEY": "r", "BSKU": "B", "YSKU": "Y", "RSKU": "R"}[spr]
			if p.cards.get(k, false): return
			p.cards[k] = true; msg = "Recogiste una llave."
		"STIM":
			if not p.give_body(10): return
			msg = "Recogiste un estimulante."
		"MEDI":
			var low: bool = p.health < 25
			if not p.give_body(25): return
			msg = "Recogiste un botiquín que REALMENTE necesitabas." if low else "Recogiste un botiquín."
		"PINV":
			if not p.give_power("invul"): return
			msg = "¡Invulnerabilidad!"; snd = "getpow"
		"PSTR":
			if not p.give_power("strength"): return
			msg = "¡Berserker!"; snd = "getpow"
			if p.readyweapon != 0: p.pendingweapon = 0
		"PINS":
			if not p.give_power("invis"): return
			msg = "Invisibilidad parcial."; snd = "getpow"
		"SUIT":
			if not p.give_power("ironfeet"): return
			msg = "Traje antirradiación."; snd = "getpow"
		"PMAP":
			if not p.give_power("allmap"): return
			msg = "Mapa del ordenador."; snd = "getpow"
		"PVIS":
			if not p.give_power("infrared"): return
			msg = "Visor de amplificación de luz."; snd = "getpow"
		"CLIP":
			if not p.give_ammo(0, 0 if dropped else 1): return
			msg = "Recogiste un cargador."
		"AMMO":
			if not p.give_ammo(0, 5): return
			msg = "Recogiste una caja de balas."
		"ROCK":
			if not p.give_ammo(3, 1): return
			msg = "Recogiste un cohete."
		"BROK":
			if not p.give_ammo(3, 5): return
			msg = "Recogiste una caja de cohetes."
		"CELL":
			if not p.give_ammo(2, 1): return
			msg = "Recogiste una batería."
		"CELP":
			if not p.give_ammo(2, 5): return
			msg = "Recogiste un pack de baterías."
		"SHEL":
			if not p.give_ammo(1, 1): return
			msg = "Recogiste 4 cartuchos." + _need_shotgun(p)
		"SBOX":
			if not p.give_ammo(1, 5): return
			msg = "Recogiste una caja de cartuchos." + _need_shotgun(p)
		"BPAK":
			if not p.backpack:
				for i in 4: p.maxammo[i] *= 2
				p.backpack = true
			for i in 4: p.give_ammo(i, 1)
			msg = "Recogiste una mochila llena de munición."
		"BFUG":
			if not p.give_weapon(6, dropped): return
			msg = "¡Tienes la BFG9000! ¡Oh, sí!"; snd = "wpnup"
		"MGUN":
			if not p.give_weapon(3, dropped): return
			msg = "¡Tienes la ametralladora!"; snd = "wpnup"
		"CSAW":
			if not p.give_weapon(7, dropped): return
			msg = "¡Una motosierra! ¡Encuentra carne!"; snd = "wpnup"
		"LAUN":
			if not p.give_weapon(4, dropped): return
			msg = "¡Tienes el lanzacohetes!"; snd = "wpnup"
		"PLAS":
			if not p.give_weapon(5, dropped): return
			msg = "¡Tienes el rifle de plasma!"; snd = "wpnup"
		"SHOT":
			if not p.give_weapon(2, dropped): return
			msg = "¡Tienes la escopeta!"; snd = "wpnup"
		"SGN2":
			if not p.give_weapon(8, dropped): return
			msg = "¡Tienes la superescopeta!"; snd = "wpnup"
		_:
			return
	if special.flags & Mobj.COUNTITEM: p.itemcount += 1
	special.removed = true
	p.bonuscount += 6
	sound(null, snd)
	if msg != "": message(msg)
	events.append({"t": "pickup", "sprite": spr})

# ================================================================== misiles (p_mobj.c)
func spawn_missile(source: Mobj, dest: Mobj, type: int) -> Mobj:
	var th := spawn_mobj(source.x, source.y, source.z + 32, type)
	if th.info.seesound: sound(th, th.info.seesound)
	th.target = source
	var an := angto(source.x, source.y, dest.x, dest.y)
	if dest.flags & Mobj.SHADOW: an += bam_spread(20)
	th.angle = normang(an)
	var speed: float = th.info.speed * (2.0 if fast and type in [Defs.MT.TROOPSHOT, Defs.MT.BRUISERSHOT, Defs.MT.HEADSHOT] else 1.0)
	th.momx = cos(an) * speed; th.momy = sin(an) * speed
	var dist := maxf(aprox_dist(dest.x - source.x, dest.y - source.y) / speed, 1.0)
	th.momz = (dest.z - source.z) / dist
	_check_missile_spawn(th)
	return th

## P_SpawnPlayerMissile; con vista libre y sin objetivo autoapuntado se usa la inclinación de la cámara.
func spawn_player_missile(source: Mobj, type: int) -> Mobj:
	var p = source.player
	var an := source.angle
	var slope := aim_line_attack(source, an, 1024)
	if linetarget == null:
		an = source.angle + TAU / 64; slope = aim_line_attack(source, an, 1024)
	if linetarget == null:
		an = source.angle - TAU / 64; slope = aim_line_attack(source, an, 1024)
	if linetarget == null:
		an = source.angle; slope = 0
	if p != null and (not p.autoaim or linetarget == null):
		an = source.angle; slope = tan(p.pitch)
	var th := spawn_mobj(source.x, source.y, source.z + 32, type)
	if th.info.seesound: sound(th, th.info.seesound)
	th.target = source; th.angle = an
	var sp: float = th.info.speed
	th.momx = cos(an) * sp; th.momy = sin(an) * sp; th.momz = sp * slope
	_check_missile_spawn(th)
	return th

func _check_missile_spawn(th: Mobj) -> void:
	th.tics -= P() & 3
	if th.tics < 1: th.tics = 1
	th.x += th.momx / 2; th.y += th.momy / 2; th.z += th.momz / 2
	th.sector = level.sector_at(th.x, th.y)
	if not try_move(th, th.x, th.y): explode_missile(th)

func explode_missile(mo: Mobj) -> void:
	mo.momx = 0; mo.momy = 0; mo.momz = 0
	set_state(mo, Defs.MOBJINFO[mo.type].deathstate)
	mo.tics -= P() & 3
	if mo.tics < 1: mo.tics = 1
	mo.flags &= ~Mobj.MISSILE
	if mo.info.deathsound: sound(mo, mo.info.deathsound)
	fx("impact", mo.x, mo.y, mo.z, {"type": mo.type})

func _nightmare_respawn(mo: Mobj) -> void:
	var sp = mo.spawnpoint
	if sp == null: return
	if not check_position(mo, sp.x, sp.y): return
	fx("tfog", mo.x, mo.y, mo.z)
	var nm := spawn_mobj(sp.x, sp.y, "floor", mo.type)
	nm.spawnpoint = sp; nm.angle = deg_to_rad(sp.angle)
	if sp.options & 8: nm.flags |= Mobj.AMBUSH
	nm.reactiontime = 18
	mo.removed = true

# ================================================================== especiales (p_spec.c y compañía)
func _spawn_specials() -> void:
	for sec in level.sectors:
		match int(sec.special):
			1: add_thinker(Specials.LightFlash.new(self, sec))
			2: add_thinker(Specials.StrobeFlash.new(self, sec, 15, false))
			3: add_thinker(Specials.StrobeFlash.new(self, sec, 35, false))
			4:
				add_thinker(Specials.StrobeFlash.new(self, sec, 15, false)); sec.special = 4
			8: add_thinker(Specials.GlowLight.new(self, sec))
			9: totalsecret += 1
			10: add_thinker(Specials.Door.new(self, sec, "close30", 2))
			12: add_thinker(Specials.StrobeFlash.new(self, sec, 35, true))
			13: add_thinker(Specials.StrobeFlash.new(self, sec, 15, true))
			14: add_thinker(Specials.Door.new(self, sec, "raiseIn5", 2))
			17: add_thinker(Specials.FireFlicker.new(self, sec))
	scrollers = level.lines.filter(func(l): return l.special == 48)

func add_thinker(t):
	thinkers.append(t)
	return t

func _update_specials() -> void:
	for l in scrollers: l.frontside.xoff += 1
	for b in buttons:
		b.timer -= 1
		if b.timer <= 0:
			b.side[b.where] = b.tex
			sound(b.soundorg, "swtchn")
			b.done = true
			events.append({"t": "tex"})
	buttons = buttons.filter(func(b): return not b.done)

func player_in_special_sector(p) -> void:
	var sec = p.mo.sector
	if p.mo.z != sec.floorheight: return
	var lt := leveltime
	match int(sec.special):
		5:
			if p.powers.ironfeet <= 0 and not (lt & 31): damage_mobj(p.mo, null, null, 10)
		7:
			if p.powers.ironfeet <= 0 and not (lt & 31): damage_mobj(p.mo, null, null, 5)
		16, 4:
			if (p.powers.ironfeet <= 0 or P() < 5) and not (lt & 31): damage_mobj(p.mo, null, null, 20)
		9:
			p.secretcount += 1; sec.special = 0; message("¡Encontraste un secreto!"); events.append({"t": "secret"})
		11:
			p.god = false
			if not (lt & 31): damage_mobj(p.mo, null, null, 20)
			if p.health <= 10: exit_level(false)

func change_switch_texture(line, use_again: bool) -> void:
	if not use_again: line.special = 0
	var sd = line.frontside
	for where in ["top", "mid", "bottom"]:
		var t: String = sd[where]
		if t.begins_with("SW1") or t.begins_with("SW2"):
			var nt := ("SW2" if t[2] == "1" else "SW1") + t.substr(3)
			sound(line.frontsector.soundorg, "swtchx" if "EXIT" in t else "swtchn")
			if use_again: buttons.append({"side": sd, "where": where, "tex": t, "timer": 35, "soundorg": line.frontsector.soundorg, "done": false})
			sd[where] = nt
			events.append({"t": "tex"})
			return

func tagged(tag: int) -> Array:
	return level.sectors.filter(func(s): return s.tag == tag)

func exit_level(secret: bool) -> void:
	exited = {"secret": secret}
	events.append({"t": "exit", "secret": secret})

func use_special_line(thing: Mobj, line, side: int) -> bool:
	if side and line.special != 124: return false   # P_UseSpecialLine: solo desde delante
	if thing.player == null:
		if line.flags & Level.ML_SECRET: return false
		if not line.special in [1, 32, 33, 34]: return false
	var sp = Specials.TABLE.get(int(line.special))
	if sp == null or (sp.trig != "S" and sp.trig != "D"): return false
	var ok = sp.fn.call(self, line, thing, side)
	if sp.trig == "S" and ok != false: change_switch_texture(line, sp.rep)
	return true

func cross_special_line(line, side: int, thing: Mobj) -> void:
	var sp = Specials.TABLE.get(int(line.special))
	if sp == null or sp.trig != "W": return
	if thing.player == null:
		if thing.type in [Defs.MT.ROCKET, Defs.MT.PLASMA, Defs.MT.BFG, Defs.MT.TROOPSHOT, Defs.MT.HEADSHOT, Defs.MT.BRUISERSHOT]: return
		if not line.special in [39, 97, 125, 126, 4, 10, 88]: return
	elif line.special == 125 or line.special == 126: return
	sp.fn.call(self, line, thing, side)
	if not sp.rep: line.special = 0

func shoot_special_line(thing: Mobj, line) -> void:
	var sp = Specials.TABLE.get(int(line.special))
	if sp == null or sp.trig != "G": return
	if thing.player == null and line.special != 46: return
	sp.fn.call(self, line, thing, 0)
	change_switch_texture(line, sp.rep)

## T_MovePlane (p_floor.c) + P_ChangeSector, port literal. Devuelve "ok" | "crushed" | "pastdest".
func move_plane(sec, speed: float, dest: float, crush: bool, is_ceil: bool, dir: int) -> String:
	var key := "ceilingheight" if is_ceil else "floorheight"
	var last: float = sec[key]
	if dir < 0:
		if last - speed < dest:
			sec[key] = dest
			if change_sector(sec, crush):
				sec[key] = last; change_sector(sec, crush)
			return "pastdest"
		sec[key] = last - speed
		if change_sector(sec, crush):
			if is_ceil and crush: return "crushed"
			sec[key] = last; change_sector(sec, crush)
			return "crushed"
		return "ok"
	if last + speed > dest:
		sec[key] = dest
		if change_sector(sec, crush):
			sec[key] = last; change_sector(sec, crush)
		return "pastdest"
	sec[key] = last + speed
	if change_sector(sec, crush) and not is_ceil:
		if crush: return "crushed"
		sec[key] = last; change_sector(sec, crush)
		return "crushed"
	return "ok"

func change_sector(sec, crush: bool) -> bool:
	var nofit := false
	var saved_tm := tm
	for th in mobjs.duplicate():
		if th.removed: continue
		if th.x + th.radius < sec.bbox[0] or th.x - th.radius > sec.bbox[2] or th.y + th.radius < sec.bbox[1] or th.y - th.radius > sec.bbox[3]: continue
		var onfloor: bool = th.z == th.floorz
		check_position(th, th.x, th.y)
		th.floorz = tm.floorz; th.ceilingz = tm.ceilingz
		if onfloor: th.z = th.floorz
		elif th.z + th.height > th.ceilingz: th.z = th.ceilingz - th.height
		if th.ceilingz - th.floorz >= th.height: continue
		if th.health <= 0 and (th.flags & Mobj.CORPSE):
			set_state(th, Defs.S("S_GIBS"))
			th.flags &= ~Mobj.SOLID; th.height = 0; th.radius = 0
			continue
		if th.flags & Mobj.DROPPED:
			th.removed = true; continue
		if not (th.flags & Mobj.SHOOTABLE): continue
		nofit = true
		if crush and not (leveltime & 3):
			damage_mobj(th, null, null, 10)
			_spawn_blood(th.x, th.y, th.z + th.height / 2, 10)
	tm = saved_tm
	return nofit

# ================================================================== IA de monstruos (p_enemy.c)
const OPPOSITE := [4, 5, 6, 7, 0, 1, 2, 3, 8]
const DIAGS := [3, 1, 5, 7]    # NW, NE, SW, SE indexado por ((dy<0)<<1)+(dx>0)
const XSPEED := [1.0, 47000.0 / 65536, 0.0, -47000.0 / 65536, -1.0, -47000.0 / 65536, 0.0, 47000.0 / 65536]
const YSPEED := [0.0, 47000.0 / 65536, 1.0, 47000.0 / 65536, 0.0, -47000.0 / 65536, -1.0, -47000.0 / 65536]

func _check_melee_range(actor: Mobj) -> bool:
	var pl: Mobj = actor.target
	if pl == null: return false
	if aprox_dist(pl.x - actor.x, pl.y - actor.y) >= MELEERANGE - 20 + pl.info.radius: return false
	return check_sight(actor, pl)

func _check_missile_range(actor: Mobj) -> bool:
	if not check_sight(actor, actor.target): return false
	if actor.flags & Mobj.JUSTHIT:
		actor.flags &= ~Mobj.JUSTHIT; return true
	if actor.reactiontime: return false
	var dist := aprox_dist(actor.x - actor.target.x, actor.y - actor.target.y) - 64
	if not actor.info.meleestate: dist -= 128
	var d := int(floor(dist))
	if actor.type == Defs.MT.VILE and d > 14 * 64: return false
	if actor.type == Defs.MT.UNDEAD:
		if d < 196: return false
		d >>= 1
	if actor.type in [Defs.MT.CYBORG, Defs.MT.SPIDER, Defs.MT.SKULL]: d >>= 1
	d = mini(d, 200)
	if actor.type == Defs.MT.CYBORG and d > 160: d = 160
	if P() < d: return false
	return true

func _p_move(actor: Mobj) -> bool:
	if actor.movedir == 8: return false
	var tx: float = actor.x + actor.info.speed * XSPEED[actor.movedir]
	var ty: float = actor.y + actor.info.speed * YSPEED[actor.movedir]
	if not try_move(actor, tx, ty):
		if (actor.flags & Mobj.FLOAT) and floatok:
			if actor.z < tm.floorz: actor.z += 4
			else: actor.z -= 4
			actor.flags |= Mobj.INFLOAT
			return true
		var sh: Array = tm.spechit
		if sh.is_empty(): return false
		actor.movedir = 8
		var good := false
		for i in range(sh.size() - 1, -1, -1):
			if use_special_line(actor, sh[i], 0): good = true
		return good
	actor.flags &= ~Mobj.INFLOAT
	if not (actor.flags & Mobj.FLOAT): actor.z = actor.floorz
	return true

func _try_walk(actor: Mobj) -> bool:
	if not _p_move(actor): return false
	actor.movecount = P() & 15
	return true

func _new_chase_dir(actor: Mobj) -> void:
	var olddir := actor.movedir
	var turnaround: int = OPPOSITE[olddir]
	var dx := actor.target.x - actor.x
	var dy := actor.target.y - actor.y
	var d := [8, 0 if dx > 10 else (4 if dx < -10 else 8), 6 if dy < -10 else (2 if dy > 10 else 8)]
	if d[1] != 8 and d[2] != 8:
		actor.movedir = DIAGS[(2 if dy < 0 else 0) + (1 if dx > 0 else 0)]
		if actor.movedir != turnaround and _try_walk(actor): return
	if P() > 200 or absf(dy) > absf(dx):
		var t = d[1]; d[1] = d[2]; d[2] = t
	if d[1] == turnaround: d[1] = 8
	if d[2] == turnaround: d[2] = 8
	if d[1] != 8:
		actor.movedir = d[1]
		if _try_walk(actor): return
	if d[2] != 8:
		actor.movedir = d[2]
		if _try_walk(actor): return
	if olddir != 8:
		actor.movedir = olddir
		if _try_walk(actor): return
	if P() & 1:
		for t in range(0, 8):
			if t != turnaround:
				actor.movedir = t
				if _try_walk(actor): return
	else:
		for t in range(7, -1, -1):
			if t != turnaround:
				actor.movedir = t
				if _try_walk(actor): return
	if turnaround != 8:
		actor.movedir = turnaround
		if _try_walk(actor): return
	actor.movedir = 8

func _look_for_players(actor: Mobj, allaround: bool) -> bool:
	var pm: Mobj = player.mo
	if pm == null or player.health <= 0: return false
	if not check_sight(actor, pm): return false
	if not allaround:
		var an := normang(angto(actor.x, actor.y, pm.x, pm.y) - actor.angle)
		if an > PI / 2 and an < 3 * PI / 2:
			if aprox_dist(pm.x - actor.x, pm.y - actor.y) > MELEERANGE: return false
	actor.target = pm
	return true

func _face(actor: Mobj) -> void:
	if actor.target == null: return
	actor.flags &= ~Mobj.AMBUSH
	actor.angle = angto(actor.x, actor.y, actor.target.x, actor.target.y)
	if actor.target.flags & Mobj.SHADOW: actor.angle = normang(actor.angle + bam_spread(21))

func _see_sound(actor: Mobj) -> void:
	var s: int = actor.info.seesound
	if not s: return
	var n: String = Defs.SFX_NAMES[s]
	if n in ["posit1", "posit2", "posit3"]: s = Defs.SFX.posit1 + P() % 3
	elif n in ["bgsit1", "bgsit2"]: s = Defs.SFX.bgsit1 + P() % 2
	sound(null if actor.type in [Defs.MT.SPIDER, Defs.MT.CYBORG] else actor, s)

func A_Look(a: Mobj) -> void:
	a.threshold = 0
	var targ = a.sector.soundtarget
	var seen := false
	if targ != null and (targ.flags & Mobj.SHOOTABLE):
		a.target = targ
		if a.flags & Mobj.AMBUSH:
			if check_sight(a, targ): seen = true
		else: seen = true
	if not seen and not _look_for_players(a, false): return
	_see_sound(a)
	set_state(a, a.info.seestate)

func A_Chase(a: Mobj) -> void:
	if a.reactiontime: a.reactiontime -= 1
	if a.threshold:
		if a.target == null or a.target.health <= 0: a.threshold = 0
		else: a.threshold -= 1
	if a.movedir < 8:
		a.angle = normang(round(a.angle / (PI / 4)) * (PI / 4))
		var delta := normang(a.angle - a.movedir * PI / 4)
		if delta > 1e-4 and delta < PI: a.angle = normang(a.angle - PI / 4)
		elif delta > 1e-4: a.angle = normang(a.angle + PI / 4)
	if a.target == null or not (a.target.flags & Mobj.SHOOTABLE):
		if _look_for_players(a, true): return
		set_state(a, a.info.spawnstate); return
	if a.flags & Mobj.JUSTATTACKED:
		a.flags &= ~Mobj.JUSTATTACKED
		if not fast: _new_chase_dir(a)
		return
	if a.info.meleestate and _check_melee_range(a):
		if a.info.attacksound: sound(a, a.info.attacksound)
		set_state(a, a.info.meleestate); return
	if a.info.missilestate:
		if not (not fast and a.movecount) and _check_missile_range(a):
			set_state(a, a.info.missilestate)
			a.flags |= Mobj.JUSTATTACKED
			return
	a.movecount -= 1
	if a.movecount < 0 or not _p_move(a): _new_chase_dir(a)
	if a.info.activesound and P() < 3: sound(a, a.info.activesound)

func A_FaceTarget(a: Mobj) -> void: _face(a)

func A_PosAttack(a: Mobj) -> void:
	if a.target == null: return
	_face(a)
	var slope := aim_line_attack(a, a.angle, MISSILERANGE)
	sound(a, "pistol")
	var an := a.angle + bam_spread(20)
	line_attack(a, an, MISSILERANGE, slope, ((P() % 5) + 1) * 3)
	fx("mflash", a.x, a.y, a.z + 40, {"mo": a})

func A_SPosAttack(a: Mobj) -> void:
	if a.target == null: return
	sound(a, "shotgn"); _face(a)
	var slope := aim_line_attack(a, a.angle, MISSILERANGE)
	for i in 3:
		var an := a.angle + bam_spread(20)
		line_attack(a, an, MISSILERANGE, slope, ((P() % 5) + 1) * 3)
	fx("mflash", a.x, a.y, a.z + 40, {"mo": a})

func A_CPosAttack(a: Mobj) -> void:
	if a.target == null: return
	sound(a, "shotgn"); _face(a)
	var slope := aim_line_attack(a, a.angle, MISSILERANGE)
	var an := a.angle + bam_spread(20)
	line_attack(a, an, MISSILERANGE, slope, ((P() % 5) + 1) * 3)
	fx("mflash", a.x, a.y, a.z + 40, {"mo": a})

func A_CPosRefire(a: Mobj) -> void:
	_face(a)
	if P() < 40: return
	if a.target == null or a.target.health <= 0 or not check_sight(a, a.target): set_state(a, a.info.seestate)

func A_SpidRefire(a: Mobj) -> void:
	_face(a)
	if P() < 10: return
	if a.target == null or a.target.health <= 0 or not check_sight(a, a.target): set_state(a, a.info.seestate)

func A_TroopAttack(a: Mobj) -> void:
	if a.target == null: return
	_face(a)
	if _check_melee_range(a):
		sound(a, "claw"); damage_mobj(a.target, a, a, (P() % 8 + 1) * 3); return
	spawn_missile(a, a.target, Defs.MT.TROOPSHOT)

func A_SargAttack(a: Mobj) -> void:
	if a.target == null: return
	_face(a)
	if _check_melee_range(a): damage_mobj(a.target, a, a, ((P() % 10) + 1) * 4)

func A_HeadAttack(a: Mobj) -> void:
	if a.target == null: return
	_face(a)
	if _check_melee_range(a):
		damage_mobj(a.target, a, a, (P() % 6 + 1) * 10); return
	spawn_missile(a, a.target, Defs.MT.HEADSHOT)

func A_CyberAttack(a: Mobj) -> void:
	if a.target == null: return
	_face(a); spawn_missile(a, a.target, Defs.MT.ROCKET)

func A_BruisAttack(a: Mobj) -> void:
	if a.target == null: return
	if _check_melee_range(a):
		sound(a, "claw"); damage_mobj(a.target, a, a, (P() % 8 + 1) * 10); return
	spawn_missile(a, a.target, Defs.MT.BRUISERSHOT)

func A_BspiAttack(a: Mobj) -> void:
	if a.target == null: return
	_face(a); spawn_missile(a, a.target, Defs.MT.ARACHPLAZ)

func A_SkullAttack(a: Mobj) -> void:
	if a.target == null: return
	var dest := a.target
	a.flags |= Mobj.SKULLFLY
	sound(a, a.info.attacksound); _face(a)
	a.momx = cos(a.angle) * SKULLSPEED; a.momy = sin(a.angle) * SKULLSPEED
	var dist := maxf(aprox_dist(dest.x - a.x, dest.y - a.y) / SKULLSPEED, 1.0)
	a.momz = (dest.z + dest.height / 2 - a.z) / dist

func A_PainAttack(a: Mobj) -> void:
	if a.target == null: return
	_face(a); _pain_shoot_skull(a, a.angle)

func A_PainDie(a: Mobj) -> void:
	A_Fall(a)
	_pain_shoot_skull(a, a.angle + PI / 2); _pain_shoot_skull(a, a.angle + PI); _pain_shoot_skull(a, a.angle + 3 * PI / 2)

func _pain_shoot_skull(actor: Mobj, angle: float) -> void:
	var count := 0
	for m in mobjs:
		if m.type == Defs.MT.SKULL and not m.removed: count += 1
	if count > 20: return
	var prestep: float = 4 + 3 * (actor.info.radius + Defs.MOBJINFO[Defs.MT.SKULL].radius) / 2.0
	var n := spawn_mobj(actor.x + cos(angle) * prestep, actor.y + sin(angle) * prestep, actor.z + 8, Defs.MT.SKULL)
	if not try_move(n, n.x, n.y):
		damage_mobj(n, actor, actor, 10000); return
	n.target = actor.target
	A_SkullAttack(n)

func A_Pain(a: Mobj) -> void:
	if a.info.painsound: sound(a, a.info.painsound)

func A_Scream(a: Mobj) -> void:
	var s: int = a.info.deathsound
	if not s: return
	var n: String = Defs.SFX_NAMES[s]
	if n in ["podth1", "podth2", "podth3"]: s = Defs.SFX.podth1 + P() % 3
	elif n in ["bgdth1", "bgdth2"]: s = Defs.SFX.bgdth1 + P() % 2
	sound(null if a.type in [Defs.MT.SPIDER, Defs.MT.CYBORG] else a, s)

func A_XScream(a: Mobj) -> void: sound(a, "slop")
func A_Fall(a: Mobj) -> void: a.flags &= ~Mobj.SOLID
func A_Explode(a: Mobj) -> void:
	radius_attack(a, a.target, 128)
	fx("explode", a.x, a.y, a.z + 16, {"type": a.type})

func A_BossDeath(a: Mobj) -> void:
	var n := level.name
	var ok: bool = (n == "E1M8" and a.type == Defs.MT.BRUISER) or (n == "E2M8" and a.type == Defs.MT.CYBORG) or (n == "E3M8" and a.type == Defs.MT.SPIDER) or (n == "E4M6" and a.type == Defs.MT.CYBORG) or (n == "E4M8" and a.type == Defs.MT.SPIDER)
	if not ok or player.health <= 0: return
	for o in mobjs:
		if o != a and o.type == a.type and o.health > 0: return
	if a.type == Defs.MT.BRUISER: Specials.ev_floor(self, {"tag": 666, "frontsector": null}, "lowerFloorToLowest")
	else: exit_level(false)

func A_Hoof(a: Mobj) -> void: sound(a, "hoof"); A_Chase(a)
func A_Metal(a: Mobj) -> void: sound(a, "metal"); A_Chase(a)
func A_BabyMetal(a: Mobj) -> void: sound(a, "bspwlk"); A_Chase(a)
func A_PlayerScream(a: Mobj) -> void: sound(a, "pdiehi" if a.health < -50 else "pldeth")
func A_SkelWhoosh(a: Mobj) -> void: _face(a); sound(a, "skeswg")
func A_SkelFist(a: Mobj) -> void:
	if a.target == null: return
	_face(a)
	if _check_melee_range(a):
		sound(a, "skepch"); damage_mobj(a.target, a, a, ((P() % 10) + 1) * 6)
func A_SkelMissile(a: Mobj) -> void:
	if a.target == null: return
	_face(a); a.z += 16
	var m := spawn_missile(a, a.target, Defs.MT.TRACER)
	a.z -= 16
	m.x += m.momx; m.y += m.momy; m.tracer = a.target
func A_Tracer(_a: Mobj) -> void: pass
func A_FatRaise(a: Mobj) -> void: _face(a); sound(a, "manatk")
func A_FatAttack1(a: Mobj) -> void:
	_face(a)
	if a.target: spawn_missile(a, a.target, Defs.MT.FATSHOT)
func A_FatAttack2(a: Mobj) -> void: A_FatAttack1(a)
func A_FatAttack3(a: Mobj) -> void: A_FatAttack1(a)
func A_VileChase(a: Mobj) -> void: A_Chase(a)
func A_VileStart(a: Mobj) -> void: sound(a, "vilatk")
func A_BFGSpray(mo: Mobj) -> void:
	for i in 40:
		var an := mo.angle - PI / 4 + (PI / 2) / 40 * i
		aim_line_attack(mo.target, an, 1024)
		if linetarget == null: continue
		fx("bfgspray", linetarget.x, linetarget.y, linetarget.z + linetarget.height / 4)
		var dmg := 0
		for j in 15: dmg += (P() & 7) + 1
		damage_mobj(linetarget, mo.target, mo.target, dmg)
