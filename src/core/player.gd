## Proyecto Fobos — jugador y armas (port de p_user.c y p_pspr.c). GPL-2.0-or-later.
## El arma son dos "psprites" (arma y fogonazo) que recorren los estados de info.c; la vista 3D
## del arma solo lee su estado y su posición (sx, sy).
class_name DoomPlayer
extends RefCounted

const VIEWHEIGHT := 41.0
const MAXBOB := 16.0
const MELEERANGE := 64.0
const MISSILERANGE := 2048.0
const AMMO := {"clip": 0, "shell": 1, "cell": 2, "misl": 3, "noammo": 5}
const WEAPON_NAMES := ["Puño", "Pistola", "Escopeta", "Ametralladora", "Lanzacohetes", "Rifle de plasma", "BFG 9000", "Motosierra", "Superescopeta"]

var g
var mo: Mobj = null
var health := 100
var armorpoints := 0
var armortype := 0
var ammo := [50, 0, 0, 0]
var maxammo := [200, 50, 300, 50]
var backpack := false
var weaponowned := [true, true, false, false, false, false, false, false, false]
var readyweapon := 1
var pendingweapon := -1
var psp := [{"state": 0, "tics": 0, "sx": 1.0, "sy": 32.0}, {"state": 0, "tics": 0, "sx": 0.0, "sy": 0.0}]
var refire := 0
var attackdown := false
var usedown := false
var damagecount := 0
var bonuscount := 0
var extralight := 0
var cards := {}
var killcount := 0
var itemcount := 0
var secretcount := 0
var viewz := 0.0
var pviewz := 0.0
var viewheight := VIEWHEIGHT
var deltaviewheight := 0.0
var bob := 0.0
## Parte de viewz que es balanceo al andar (P_CalcHeight). La vista la puede atenuar (opción de comodidad).
var viewbob := 0.0
var pviewbob := 0.0
var powers := {"invul": 0, "strength": 0, "invis": 0, "ironfeet": 0, "allmap": 0, "infrared": 0}
var playerstate := "live"
var attacker = null
var god := false
## Salto: velocidad vertical inicial (unidades/tic), tics de espera entre saltos y hueco mínimo sobre la cabeza.
const JUMP_MOMZ := 8.0
const JUMP_DELAY := 18
const JUMP_HEADROOM := 8.0
var jump_wait := 0
var pitch := 0.0
var autoaim := true
var cmd := {}
var deathtime := -1

func _init(game, carry) -> void:
	g = game
	if carry != null:
		for k in ["health", "armorpoints", "armortype", "ammo", "maxammo", "backpack", "weaponowned", "readyweapon"]:
			set(k, carry[k].duplicate() if carry[k] is Array else carry[k])

func carry_state() -> Dictionary:
	return {"health": health, "armorpoints": armorpoints, "armortype": armortype, "ammo": ammo.duplicate(), "maxammo": maxammo.duplicate(),
		"backpack": backpack, "weaponowned": weaponowned.duplicate(), "readyweapon": readyweapon}

func setup_psprites() -> void:
	psp[0] = {"state": 0, "tics": 0, "sx": 1.0, "sy": 128.0}
	psp[1] = {"state": 0, "tics": 0, "sx": 0.0, "sy": 0.0}
	pendingweapon = readyweapon
	bring_up_weapon()

# ------------------------------------------------------------------ dar cosas (p_inter.c)
func give_body(n: int) -> bool:
	if health >= 100: return false
	health = mini(100, health + n); mo.health = health
	return true

func give_armor(t: int) -> bool:
	if armorpoints >= t * 100: return false
	armortype = t; armorpoints = t * 100
	return true

func give_power(p: String) -> bool:
	match p:
		"invul": powers.invul = 30 * 35; return true
		"invis": powers.invis = 60 * 35; mo.flags |= Mobj.SHADOW; return true
		"infrared": powers.infrared = 120 * 35; return true
		"ironfeet": powers.ironfeet = 60 * 35; return true
		"strength":
			give_body(100); powers.strength = 1; return true
	if powers[p]: return false
	powers[p] = 1
	return true

func give_ammo(a: int, num: int) -> bool:
	if ammo[a] == maxammo[a]: return false
	var clip: int = [10, 4, 20, 1][a]
	var n: int = num * clip if num else clip / 2
	if g.skill == 0 or g.skill == 4: n *= 2
	var old: int = ammo[a]
	ammo[a] = mini(maxammo[a], ammo[a] + n)
	if old: return true
	match a:   # cambio automático de arma al recibir munición, como el original
		0:
			if readyweapon == 0: pendingweapon = 3 if weaponowned[3] else 1
		1:
			if (readyweapon == 0 or readyweapon == 1) and weaponowned[2]: pendingweapon = 2
		2:
			if (readyweapon == 0 or readyweapon == 1) and weaponowned[5]: pendingweapon = 5
		3:
			if readyweapon == 0 and weaponowned[4]: pendingweapon = 4
	return true

func give_weapon(w: int, dropped: bool) -> bool:
	var am: int = AMMO[Defs.WEAPONINFO[w].ammo]
	var gaveammo := false
	if am != 5: gaveammo = give_ammo(am, 1 if dropped else 2)
	var gaveweapon := false
	if not weaponowned[w]:
		gaveweapon = true; weaponowned[w] = true; pendingweapon = w
		g.events.append({"t": "newweapon"})
	return gaveweapon or gaveammo

func drop_weapon() -> void:
	set_psprite(0, Defs.WEAPONINFO[readyweapon].down)

# ------------------------------------------------------------------ P_PlayerThink
func think() -> void:
	if mo.flags & Mobj.JUSTATTACKED:
		cmd.angleturn = 0.0; cmd.forwardmove = 0xC800 / 512; cmd.sidemove = 0
		mo.flags &= ~Mobj.JUSTATTACKED
	if playerstate == "dead":
		death_think(); return
	if mo.reactiontime: mo.reactiontime -= 1
	else: move_player()
	calc_height()
	if mo.sector.special: g.player_in_special_sector(self)
	if cmd.get("weapon", -1) >= 0:
		var nw: int = cmd.weapon
		if nw == 0 and weaponowned[7] and not (readyweapon == 7 and powers.strength): nw = 7
		if nw == 2 and weaponowned[8] and readyweapon != 8: nw = 8
		if weaponowned[nw] and nw != readyweapon: pendingweapon = nw
	if cmd.get("use", false):
		if not usedown:
			g.use_lines(self); usedown = true
	else: usedown = false
	move_psprites()
	if powers.strength: powers.strength += 1
	if powers.invul: powers.invul -= 1
	if powers.invis:
		powers.invis -= 1
		if not powers.invis: mo.flags &= ~Mobj.SHADOW
	if powers.infrared: powers.infrared -= 1
	if powers.ironfeet: powers.ironfeet -= 1
	if damagecount: damagecount -= 1
	if bonuscount: bonuscount -= 1

func move_player() -> void:
	mo.angle = fposmod(mo.angle + cmd.get("angleturn", 0.0), TAU)
	var onground := mo.z <= mo.floorz
	# salto (no existe en DOOM; añadido para alcanzar cornisas). Con JUMP_MOMZ = 8 y la gravedad de 1
	# por tic se sube 8+7+…+1 = 36 unidades: lo justo para subir a un escalón de hasta ~36.
	if jump_wait > 0: jump_wait -= 1
	if cmd.get("jump", false) and onground and jump_wait == 0 and mo.ceilingz - mo.floorz > mo.height + JUMP_HEADROOM:
		mo.momz = JUMP_MOMZ
		jump_wait = JUMP_DELAY
	var fm: float = cmd.get("forwardmove", 0)
	var sm: float = cmd.get("sidemove", 0)
	if fm and onground:
		var m := fm * 2048.0 / 65536.0
		mo.momx += cos(mo.angle) * m; mo.momy += sin(mo.angle) * m
	if sm and onground:
		var m2 := sm * 2048.0 / 65536.0
		var a := mo.angle - PI / 2
		mo.momx += cos(a) * m2; mo.momy += sin(a) * m2
	if (fm or sm) and mo.state == Defs.S("S_PLAY"): g.set_state(mo, Defs.S("S_PLAY_RUN1"))

## P_CalcHeight
func calc_height() -> void:
	bob = minf((mo.momx * mo.momx + mo.momy * mo.momy) / 4.0, MAXBOB)
	if mo.z > mo.floorz:
		viewz = minf(mo.z + viewheight, mo.ceilingz - 4)
		viewbob = 0.0
		return
	var b := bob / 2.0 * sin(g.leveltime * TAU / 20.0)
	viewbob = b
	if playerstate == "live":
		viewheight += deltaviewheight
		if viewheight > VIEWHEIGHT:
			viewheight = VIEWHEIGHT; deltaviewheight = 0
		if viewheight < VIEWHEIGHT / 2:
			viewheight = VIEWHEIGHT / 2
			if deltaviewheight <= 0: deltaviewheight = 1.0 / 65536
		if deltaviewheight:
			deltaviewheight += 0.25
			if not deltaviewheight: deltaviewheight = 1.0 / 65536
	viewz = mo.z + viewheight + b
	if viewz > mo.ceilingz - 4: viewz = mo.ceilingz - 4

func death_think() -> void:
	move_psprites()
	if viewheight > 6: viewheight -= 1
	if viewheight < 6: viewheight = 6
	deltaviewheight = 0
	calc_height()
	if attacker != null and attacker != mo:
		var ang: float = DoomGame.angto(mo.x, mo.y, attacker.x, attacker.y)
		var delta := fposmod(ang - mo.angle, TAU)
		var five := deg_to_rad(5)
		if delta < five or delta > TAU - five:
			mo.angle = ang
			if damagecount: damagecount -= 1
		elif delta < PI: mo.angle = fposmod(mo.angle + five, TAU)
		else: mo.angle = fposmod(mo.angle - five, TAU)
	elif damagecount: damagecount -= 1
	if deathtime < 0: deathtime = g.leveltime
	if (cmd.get("use", false) or cmd.get("jump", false)) and g.leveltime > deathtime + 10: g.events.append({"t": "reborn"})

# ------------------------------------------------------------------ psprites (p_pspr.c)
func set_psprite(pos: int, st: int) -> void:
	var p: Dictionary = psp[pos]
	for guard in 100:
		if st == 0:
			p.state = 0; p.tics = -1; return
		var s: Array = Defs.STATES[st]
		p.state = st; p.tics = s[2]
		if s[3] != null:
			var fn: String = s[3]
			if has_method(fn): call(fn, p)
			else: DoomGame._stub(fn)
			if p.state == 0 or p.state != st: return
		st = s[4]
		if p.tics != 0: return

func move_psprites() -> void:
	for i in 2:
		var p: Dictionary = psp[i]
		if p.state and p.tics != -1:
			p.tics -= 1
			if p.tics == 0: set_psprite(i, Defs.STATES[p.state][4])
	psp[1].sx = psp[0].sx; psp[1].sy = psp[0].sy

func bring_up_weapon() -> void:
	if pendingweapon < 0: pendingweapon = readyweapon
	if pendingweapon == 7: g.sound(mo, "sawup")
	var ns: int = Defs.WEAPONINFO[pendingweapon].up
	pendingweapon = -1
	psp[0].sy = 128.0
	set_psprite(0, ns)

func check_ammo() -> bool:
	var am: int = AMMO[Defs.WEAPONINFO[readyweapon].ammo]
	var count := 40 if readyweapon == 6 else (2 if readyweapon == 8 else 1)
	if am == 5 or ammo[am] >= count: return true
	var o := weaponowned; var a := ammo
	if o[5] and a[2]: pendingweapon = 5
	elif o[8] and a[1] > 2: pendingweapon = 8
	elif o[3] and a[0]: pendingweapon = 3
	elif o[2] and a[1]: pendingweapon = 2
	elif a[0]: pendingweapon = 1
	elif o[7]: pendingweapon = 7
	elif o[4] and a[3]: pendingweapon = 4
	elif o[6] and a[2] > 40: pendingweapon = 6
	else: pendingweapon = 0
	set_psprite(0, Defs.WEAPONINFO[readyweapon].down)
	return false

func fire_weapon() -> void:
	if not check_ammo(): return
	g.set_state(mo, Defs.S("S_PLAY_ATK1"))
	set_psprite(0, Defs.WEAPONINFO[readyweapon].atk)
	g.noise_alert(mo, mo)

func use_ammo(n := 1) -> void:
	var am: int = AMMO[Defs.WEAPONINFO[readyweapon].ammo]
	if am != 5: ammo[am] = maxi(0, ammo[am] - n)

## P_BulletSlope con vista libre: autoapuntado si está activo y encuentra objetivo; si no, la mira.
func bullet_slope() -> float:
	var an := mo.angle
	var slope: float = g.aim_line_attack(mo, an, 1024)
	if g.linetarget == null:
		slope = g.aim_line_attack(mo, mo.angle + TAU / 64, 1024)
	if g.linetarget == null:
		slope = g.aim_line_attack(mo, mo.angle - TAU / 64, 1024)
	if not autoaim or g.linetarget == null: return tan(pitch)
	return slope

func gun_shot(slope: float, accurate: bool) -> void:
	var dmg: int = 5 * (g.P() % 3 + 1)
	var an := mo.angle
	if not accurate: an += g.bam_spread(18)
	g.line_attack(mo, an, MISSILERANGE, slope, dmg)

# ------------------------------------------------------------------ acciones de armas (A_*)
func A_WeaponReady(p: Dictionary) -> void:
	if mo.state == Defs.S("S_PLAY_ATK1") or mo.state == Defs.S("S_PLAY_ATK2"): g.set_state(mo, Defs.S("S_PLAY"))
	if readyweapon == 7 and p.state == Defs.S("S_SAW"): g.sound(mo, "sawidl")
	if pendingweapon >= 0 or not health:
		set_psprite(0, Defs.WEAPONINFO[readyweapon].down); return
	if cmd.get("attack", false):
		if not attackdown or (readyweapon != 4 and readyweapon != 6):
			attackdown = true; fire_weapon(); return
	else: attackdown = false
	var ang: float = 128.0 * g.leveltime * TAU / 8192.0
	p.sx = 1.0 + bob * cos(ang)
	p.sy = 32.0 + bob * absf(sin(fmod(ang, PI)))

func A_ReFire(_p) -> void:
	if cmd.get("attack", false) and pendingweapon < 0 and health:
		refire += 1; fire_weapon()
	else:
		refire = 0; check_ammo()

func A_CheckReload(_p) -> void: check_ammo()

func A_Lower(p: Dictionary) -> void:
	p.sy += 6
	if p.sy < 128: return
	if playerstate == "dead":
		p.sy = 128.0; return
	if not health:
		set_psprite(0, 0); return
	if pendingweapon >= 0: readyweapon = pendingweapon
	bring_up_weapon()

func A_Raise(p: Dictionary) -> void:
	p.sy -= 6
	if p.sy > 32: return
	p.sy = 32.0
	set_psprite(0, Defs.WEAPONINFO[readyweapon].ready)

func A_GunFlash(_p) -> void:
	g.set_state(mo, Defs.S("S_PLAY_ATK2"))
	set_psprite(1, Defs.WEAPONINFO[readyweapon].flash)

func A_Light0(_p) -> void: extralight = 0
func A_Light1(_p) -> void: extralight = 1
func A_Light2(_p) -> void: extralight = 2

func A_Punch(_p) -> void:
	var dmg: int = (g.P() % 10 + 1) << 1
	if powers.strength: dmg *= 10
	var an: float = mo.angle + g.bam_spread(18)
	var slope: float = g.aim_line_attack(mo, an, MELEERANGE)
	g.line_attack(mo, an, MELEERANGE, slope, dmg)
	if g.linetarget != null:
		g.sound(mo, "punch")
		mo.angle = DoomGame.angto(mo.x, mo.y, g.linetarget.x, g.linetarget.y)

func A_Saw(_p) -> void:
	var dmg: int = 2 * (g.P() % 10 + 1)
	var an: float = mo.angle + g.bam_spread(18)
	var slope: float = g.aim_line_attack(mo, an, MELEERANGE + 1)
	g.line_attack(mo, an, MELEERANGE + 1, slope, dmg)
	if g.linetarget == null:
		g.sound(mo, "sawful"); return
	g.sound(mo, "sawhit")
	var ang := DoomGame.angto(mo.x, mo.y, g.linetarget.x, g.linetarget.y)
	var d := fposmod(ang - mo.angle, TAU)
	if d > PI:
		mo.angle = fposmod(ang + TAU / 21, TAU) if d < TAU - TAU / 20 else fposmod(mo.angle - TAU / 20, TAU)
	else:
		mo.angle = fposmod(ang - TAU / 21, TAU) if d > TAU / 20 else fposmod(mo.angle + TAU / 20, TAU)
	mo.flags |= Mobj.JUSTATTACKED

func A_FirePistol(_p) -> void:
	g.sound(mo, "pistol"); g.set_state(mo, Defs.S("S_PLAY_ATK2")); use_ammo()
	set_psprite(1, Defs.WEAPONINFO[readyweapon].flash)
	gun_shot(bullet_slope(), refire == 0)
	g.events.append({"t": "shot", "w": 1})

func A_FireShotgun(_p) -> void:
	g.sound(mo, "shotgn"); g.set_state(mo, Defs.S("S_PLAY_ATK2")); use_ammo()
	set_psprite(1, Defs.WEAPONINFO[readyweapon].flash)
	var sl := bullet_slope()
	for i in 7: gun_shot(sl + ((g.M() - 128) / 128.0 * 0.015 if i else 0.0), false)
	g.events.append({"t": "shot", "w": 2})

func A_FireShotgun2(_p) -> void:
	g.sound(mo, "dshtgn"); g.set_state(mo, Defs.S("S_PLAY_ATK2")); use_ammo(2)
	set_psprite(1, Defs.WEAPONINFO[readyweapon].flash)
	var sl := bullet_slope()
	for i in 20:
		var dmg: int = 5 * (g.P() % 3 + 1)
		var an: float = mo.angle + g.bam_spread(19)
		g.line_attack(mo, an, MISSILERANGE, sl + (g.P() - g.P()) / 2048.0, dmg)
	g.events.append({"t": "shot", "w": 8})

func A_OpenShotgun2(_p) -> void: g.sound(mo, "dbopn")
func A_LoadShotgun2(_p) -> void: g.sound(mo, "dbload")
func A_CloseShotgun2(p) -> void:
	g.sound(mo, "dbcls"); A_ReFire(p)

func A_FireCGun(p: Dictionary) -> void:
	g.sound(mo, "pistol")
	if not ammo[0]: return
	g.set_state(mo, Defs.S("S_PLAY_ATK2")); use_ammo()
	set_psprite(1, Defs.WEAPONINFO[readyweapon].flash + (p.state - Defs.S("S_CHAIN1")))
	gun_shot(bullet_slope(), refire == 0)
	g.events.append({"t": "shot", "w": 3})

func A_FireMissile(_p) -> void:
	use_ammo(); g.spawn_player_missile(mo, Defs.MT.ROCKET); g.events.append({"t": "shot", "w": 4})

func A_FirePlasma(_p) -> void:
	use_ammo()
	set_psprite(1, Defs.WEAPONINFO[readyweapon].flash + (g.P() & 1))
	g.spawn_player_missile(mo, Defs.MT.PLASMA); g.events.append({"t": "shot", "w": 5})

func A_BFGsound(_p) -> void: g.sound(mo, "bfg")
func A_FireBFG(_p) -> void:
	use_ammo(40); g.spawn_player_missile(mo, Defs.MT.BFG); g.events.append({"t": "shot", "w": 6})
