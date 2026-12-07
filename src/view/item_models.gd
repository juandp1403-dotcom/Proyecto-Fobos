## Proyecto Fobos — modelos 3D procedurales de los objetos (pickups y decoración). Arte propio,
## sin assets de DOOM. Cada objeto se identifica por su sprite de 4 letras (MEDI = botiquín…).
## Metas que lee ThingsView: "spin" (gira), "float" (flota), "light" (luz dinámica de ese color),
## "static_light" (luz fija) y "shadow" (radio en metros de la sombra de contacto).
## Un mod puede sustituir cualquiera con mods/<mod>/models/<SPRITE>.glb. GPL-2.0-or-later.
class_name ItemModels
extends RefCounted

# ------------------------------------------------------------------ materiales
const RIM_COLOR := Color(0.85, 0.87, 0.92)   # contorno neutro: el cálido de los monstruos tiñe de naranja las piezas pequeñas
const RIM_STRENGTH := 0.14
static var _mats := {}
static func _m(c: Color, rough := 0.6, metal := 0.2, glow := Color(0, 0, 0), gs := 0.0) -> ShaderMaterial:
	var key := "%s|%s|%s|%s|%s" % [c, rough, metal, glow, gs]
	if not _mats.has(key):
		var m: ShaderMaterial = Models.mat(c, glow, gs, rough, metal).duplicate()
		m.set_shader_parameter("rim_color", RIM_COLOR)
		m.set_shader_parameter("rim_strength", RIM_STRENGTH)
		_mats[key] = m
	return _mats[key]
static func white() -> ShaderMaterial: return _m(Color(0.82, 0.83, 0.8), 0.4, 0.1)
static func red() -> ShaderMaterial: return _m(Color(0.72, 0.05, 0.04), 0.45, 0.1)
static func gunmetal() -> ShaderMaterial: return _m(Color(0.16, 0.17, 0.18), 0.32, 0.85)
static func steel() -> ShaderMaterial: return _m(Color(0.42, 0.44, 0.46), 0.28, 0.9)
static func brass() -> ShaderMaterial: return _m(Color(0.78, 0.58, 0.22), 0.25, 0.95)
static func olive() -> ShaderMaterial: return _m(Color(0.26, 0.3, 0.18), 0.75, 0.15)
static func rubber() -> ShaderMaterial: return _m(Color(0.07, 0.07, 0.075), 0.9, 0.0)
static func glow(c: Color, s := 3.0) -> StandardMaterial3D: return Models.glow_mat(c, s)

static func _root(shadow: float, spin := false) -> Node3D:
	var r := Node3D.new()
	r.set_meta("kind", "item")
	r.set_meta("shadow", shadow)
	if spin: r.set_meta("spin", true)
	return r

# ------------------------------------------------------------------ fábrica
## Escala de legibilidad: los objetos de DOOM son sprites mayores que su tamaño real; los pequeños
## se agrandan para que se distingan a distancia de juego. Ajustable por sprite.
const PICKUP_SCALE := {
	"CLIP": 1.4, "SHEL": 1.45, "STIM": 1.35, "MEDI": 1.2, "BON1": 1.4, "BON2": 1.4, "ROCK": 1.35, "CELL": 1.35,
	"BKEY": 1.25, "RKEY": 1.25, "YKEY": 1.25, "BSKU": 1.2, "RSKU": 1.2, "YSKU": 1.2, "PMAP": 1.3, "PVIS": 1.35,
	"AMMO": 1.15, "SBOX": 1.15, "BROK": 1.1, "CELP": 1.1, "BPAK": 1.15, "PSTR": 1.2}

## Modelo del sprite (o null si no tiene), ya con su escala de legibilidad.
static func build(spr: String) -> Node3D:
	var r := _build(spr)
	if r != null and PICKUP_SCALE.has(spr):
		var k: float = PICKUP_SCALE[spr]
		r.scale = Vector3.ONE * k
		r.set_meta("shadow", float(r.get_meta("shadow", 0.2)) * k)
	return r

static func _build(spr: String) -> Node3D:
	match spr:
		"MEDI": return medikit(false)
		"PSTR": return medikit(true)
		"STIM": return stimpack()
		"BON1": return health_vial()
		"BON2": return armor_shard()
		"ARM1": return armor_vest(Color(0.16, 0.55, 0.2), Color(0.35, 1.0, 0.4))
		"ARM2": return armor_vest(Color(0.14, 0.26, 0.72), Color(0.35, 0.6, 1.0))
		"SOUL": return energy_sphere(Color(0.25, 0.45, 1.0), false)
		"MEGA": return energy_sphere(Color(0.9, 0.92, 1.0), true)
		"PINV": return energy_sphere(Color(0.3, 1.0, 0.35), true)
		"PINS": return energy_sphere(Color(0.65, 0.25, 1.0), false)
		"CLIP": return magazine()
		"AMMO": return ammo_can()
		"SHEL": return shells()
		"SBOX": return shell_box()
		"ROCK": return rocket_single()
		"BROK": return rocket_crate()
		"CELL": return cell(false)
		"CELP": return cell(true)
		"BPAK": return backpack()
		"BKEY", "RKEY", "YKEY": return keycard(_key_color(spr))
		"BSKU", "RSKU", "YSKU": return key_crystal(_key_color(spr))
		"SUIT": return hazmat_suit()
		"PMAP": return map_tablet()
		"PVIS": return goggles()
		"SHOT", "SGN2", "MGUN", "LAUN", "PLAS", "BFUG", "CSAW":
			var r := _root(0.32, true)
			var w := WeaponModels.build({"SHOT": 2, "SGN2": 8, "MGUN": 3, "LAUN": 4, "PLAS": 5, "BFUG": 6, "CSAW": 7}[spr], false)
			w.position = Vector3(0, 0.25, 0); w.rotation = Vector3(0, PI / 2, 0); w.scale = Vector3.ONE * 1.3
			_neutral_rim(w)
			r.add_child(w)
			r.set_meta("float", true)
			return r
		"COLU": return floor_lamp()
		"TLMP", "TLP2": return tech_lamp(spr == "TLP2")
		"ELEC": return tech_column()
		"CAND": return candle()
		"CBRA": return candelabra()
		"COL1", "COL2", "COL3", "COL4", "COL5", "COL6": return column(spr)
		"POL5": return gore_pool()
		"TRE1": return burnt_tree()
		"TRE2": return big_tree()
		"SMIT": return stalagmite()
		"TRED", "TGRN", "TBLU": return torch({"TRED": Color(1.0, 0.25, 0.12), "TGRN": Color(0.3, 1.0, 0.35), "TBLU": Color(0.3, 0.5, 1.0)}[spr], 2.1)
		"SMRT", "SMGT", "SMBT": return torch({"SMRT": Color(1.0, 0.25, 0.12), "SMGT": Color(0.3, 1.0, 0.35), "SMBT": Color(0.3, 0.5, 1.0)}[spr], 1.1)
	return null

## Las armas usan los materiales de la vista en primera persona (contorno cálido): en el suelo
## se duplican con el contorno neutro de los objetos.
static func _neutral_rim(n: Node) -> void:
	if n is MeshInstance3D and n.material_override is ShaderMaterial:
		var m: ShaderMaterial = n.material_override.duplicate()
		m.set_shader_parameter("rim_color", RIM_COLOR)
		m.set_shader_parameter("rim_strength", RIM_STRENGTH)
		n.material_override = m
	for c in n.get_children(): _neutral_rim(c)

static func _key_color(spr: String) -> Color:
	return {"B": Color(0.2, 0.42, 1.0), "R": Color(1.0, 0.16, 0.1), "Y": Color(1.0, 0.82, 0.12)}[spr[0]]

# ------------------------------------------------------------------ salud
## Botiquín de campaña: maletín con asa, cierres y cruz en relieve. El berserk es negro con cruz brillante.
static func medikit(berserk: bool) -> Node3D:
	var r := _root(0.36)
	var shell := _m(Color(0.1, 0.1, 0.11), 0.35, 0.6) if berserk else white()
	var cross: Material = _m(Color(0.9, 0.05, 0.03), 0.4, 0.1, Color(1, 0.05, 0.02), 2.2) if berserk else red()
	Models.rbox(r, Vector3(0.6, 0.28, 0.42), 0.06, shell, Vector3(0, 0.15, 0))
	Models.rbox(r, Vector3(0.62, 0.035, 0.44), 0.015, gunmetal(), Vector3(0, 0.215, 0))          # junta de la tapa
	Models.rbox(r, Vector3(0.26, 0.03, 0.08), 0.012, cross, Vector3(0, 0.297, 0))               # cruz superior
	Models.rbox(r, Vector3(0.08, 0.03, 0.26), 0.012, cross, Vector3(0, 0.297, 0))
	Models.rbox(r, Vector3(0.2, 0.065, 0.025), 0.01, cross, Vector3(0, 0.13, -0.212))           # cruz frontal
	Models.rbox(r, Vector3(0.065, 0.2, 0.025), 0.01, cross, Vector3(0, 0.13, -0.212))
	Models.rbox(r, Vector3(0.24, 0.035, 0.05), 0.015, rubber(), Vector3(0, 0.36, 0))             # asa
	for x in [-0.11, 0.11]: Models.rbox(r, Vector3(0.035, 0.07, 0.045), 0.01, gunmetal(), Vector3(x, 0.32, 0))
	for x in [-0.22, 0.22]: Models.rbox(r, Vector3(0.06, 0.07, 0.03), 0.01, steel(), Vector3(x, 0.215, -0.215))  # cierres
	for x in [-0.25, 0.25]:
		for z in [-0.17, 0.17]: Models.cyl(r, 0.025, 0.03, 0.02, rubber(), Vector3(x, 0.01, z))
	if berserk: r.set_meta("light", Color(1, 0.1, 0.05))
	return r

## Estimulante: estuche acolchado con banda roja y un inyector de líquido verde encima.
static func stimpack() -> Node3D:
	var r := _root(0.24)
	Models.rbox(r, Vector3(0.34, 0.15, 0.24), 0.05, white(), Vector3(0, 0.08, 0))
	Models.rbox(r, Vector3(0.35, 0.05, 0.25), 0.02, red(), Vector3(0, 0.085, 0))
	var inj := Node3D.new(); inj.position = Vector3(0, 0.185, 0); inj.rotation = Vector3(0, 0, PI / 2); r.add_child(inj)
	Models.lathe(inj, "injector", PackedVector2Array([Vector2(0, -0.15), Vector2(0.02, -0.15), Vector2(0.025, -0.12), Vector2(0.025, 0.1), Vector2(0.012, 0.12), Vector2(0.004, 0.16), Vector2(0, 0.16)]), steel(), Vector3.ZERO, Vector3.ZERO, 12)
	Models.cyl(inj, 0.028, 0.028, 0.16, _m(Color(0.2, 0.9, 0.3), 0.15, 0.0, Color(0.3, 1.0, 0.35), 1.6), Vector3(0, -0.01, 0), Vector3.ZERO, 12)
	return r

## Bonus de salud: vial de cristal con líquido azul luminoso, tapón y base metálicos.
static func health_vial() -> Node3D:
	var r := _root(0.12, true)
	r.set_meta("float", true)
	Models.lathe(r, "vial_base", PackedVector2Array([Vector2(0, 0.0), Vector2(0.075, 0.0), Vector2(0.08, 0.02), Vector2(0.07, 0.04), Vector2(0, 0.04)]), steel(), Vector3.ZERO, Vector3.ZERO, 16)
	Models.lathe(r, "vial_glass", PackedVector2Array([Vector2(0, 0.04), Vector2(0.065, 0.04), Vector2(0.07, 0.1), Vector2(0.07, 0.2), Vector2(0.05, 0.25), Vector2(0.03, 0.27), Vector2(0, 0.27)]), _m(Color(0.25, 0.5, 1.0), 0.1, 0.0, Color(0.3, 0.55, 1.0), 2.2), Vector3.ZERO, Vector3.ZERO, 16)
	Models.lathe(r, "vial_cap", PackedVector2Array([Vector2(0, 0.26), Vector2(0.035, 0.26), Vector2(0.038, 0.31), Vector2(0.02, 0.33), Vector2(0, 0.33)]), gunmetal(), Vector3.ZERO, Vector3.ZERO, 12)
	Models.ring(r, 0.068, 0.082, steel(), Vector3(0, 0.15, 0))
	r.set_meta("light", Color(0.3, 0.5, 1.0))
	return r

# ------------------------------------------------------------------ armadura
## Bonus de armadura: fragmento de casco con visor luminoso.
static func armor_shard() -> Node3D:
	var r := _root(0.16, true)
	r.set_meta("float", true)
	var shell := _m(Color(0.3, 0.38, 0.3), 0.3, 0.75)
	Models.lathe(r, "helmet_dome", PackedVector2Array([Vector2(0, 0.0), Vector2(0.17, 0.0), Vector2(0.17, 0.06), Vector2(0.15, 0.13), Vector2(0.1, 0.19), Vector2(0.04, 0.22), Vector2(0, 0.225)]), shell, Vector3(0, 0.05, 0), Vector3.ZERO, 18)
	Models.rbox(r, Vector3(0.26, 0.045, 0.06), 0.02, glow(Color(0.3, 1.0, 0.4), 2.2), Vector3(0, 0.13, -0.135))
	Models.rbox(r, Vector3(0.05, 0.1, 0.2), 0.02, gunmetal(), Vector3(0, 0.25, 0.02))         # cresta
	r.set_meta("light", Color(0.3, 1.0, 0.4))
	return r

## Chaleco de combate: pectorales en ángulo sobre un forro, espaldar, hombreras, segmentos
## abdominales, cuello acolchado y un chevrón luminoso en el esternón.
static func armor_vest(c: Color, light: Color) -> Node3D:
	var r := _root(0.42, true)
	var shell := _m(c, 0.28, 0.65, c, 0.06)
	var under := _m(Color(0.1, 0.1, 0.1).lerp(c, 0.15), 0.8, 0.1)
	var trim := gunmetal()
	Models.rbox(r, Vector3(0.48, 0.6, 0.2), 0.09, under, Vector3(0, 0.55, 0))                     # forro
	for sx in [-1.0, 1.0]:
		Models.rbox(r, Vector3(0.25, 0.27, 0.07), 0.05, shell, Vector3(sx * 0.12, 0.67, -0.1), Vector3(0.08, sx * 0.28, 0))   # pectorales
		Models.rbox(r, Vector3(0.2, 0.1, 0.25), 0.045, shell, Vector3(sx * 0.3, 0.83, 0.0), Vector3(0, 0, sx * -0.42))       # hombreras
		Models.rbox(r, Vector3(0.18, 0.02, 0.24), 0.008, trim, Vector3(sx * 0.31, 0.79, 0.0), Vector3(0, 0, sx * -0.42))
		Models.rbox(r, Vector3(0.035, 0.36, 0.21), 0.012, trim, Vector3(sx * 0.245, 0.5, 0.0))                             # correas laterales
	for i in 3:
		Models.rbox(r, Vector3(0.36 - i * 0.03, 0.07, 0.05), 0.022, shell, Vector3(0, 0.47 - i * 0.08, -0.095))             # abdomen
	Models.rbox(r, Vector3(0.44, 0.5, 0.06), 0.04, shell, Vector3(0, 0.6, 0.095))                   # espaldar
	Models.ring(r, 0.075, 0.125, under, Vector3(0, 0.86, 0.0))                                      # cuello
	var g := glow(light, 2.6)
	for sx in [-1.0, 1.0]:
		Models.rbox(r, Vector3(0.09, 0.022, 0.015), 0.008, g, Vector3(sx * 0.033, 0.58, -0.142), Vector3(0, 0, sx * 0.6))
	Models.rbox(r, Vector3(0.08, 0.035, 0.015), 0.006, trim, Vector3(0, 0.235, -0.1))               # hebilla
	r.set_meta("light", light)
	return r

# ------------------------------------------------------------------ esferas de poder
## Esfera de energía con núcleo, halo y anillos que giran (Supercarga, Megaesfera, Invulnerabilidad, Invisibilidad).
static func energy_sphere(c: Color, two_rings: bool) -> Node3D:
	var r := _root(0.24, true)
	r.set_meta("float", true)
	var y := 0.55
	Models.sph(r, 0.15, glow(c, 3.2), Vector3(0, y, 0))
	Models.sph(r, 0.23, glow(c * 0.3, 1.0), Vector3(0, y, 0))
	Models.ring(r, 0.28, 0.3, glow(c, 2.0), Vector3(0, y, 0), Vector3(0.5, 0, 0.2))
	if two_rings: Models.ring(r, 0.31, 0.33, glow(c * 0.8, 1.6), Vector3(0, y, 0), Vector3(-0.6, 0, -0.4))
	for k in 4:
		var a := TAU * k / 4.0
		Models.sph(r, 0.022, glow(c, 4.0), Vector3(cos(a) * 0.26, y + sin(a * 2.0) * 0.09, sin(a) * 0.26))
	r.set_meta("light", c)
	return r

# ------------------------------------------------------------------ munición
## Cargador: cuerpo pavonado ligeramente curvo, base y dos balas de latón asomando.
static func magazine() -> Node3D:
	var r := _root(0.18)
	Models.rbox(r, Vector3(0.13, 0.3, 0.26), 0.03, gunmetal(), Vector3(0, 0.17, 0), Vector3(0.14, 0, 0))
	# ventana lateral con los cartuchos de latón visibles
	for side in [-1.0, 1.0]:
		Models.rbox(r, Vector3(0.012, 0.18, 0.05), 0.005, brass(), Vector3(side * 0.066, 0.17, 0.03), Vector3(0.14, 0, 0))
	Models.rbox(r, Vector3(0.16, 0.04, 0.29), 0.015, steel(), Vector3(0, 0.02, 0.0))
	var tip := PackedVector2Array([Vector2(0, 0), Vector2(0.022, 0), Vector2(0.022, 0.04), Vector2(0.012, 0.072), Vector2(0, 0.08)])
	Models.lathe(r, "bullet_tip2", tip, brass(), Vector3(0, 0.315, 0.0), Vector3(0.14, 0, 0), 12)
	Models.lathe(r, "bullet_tip2", tip, brass(), Vector3(0, 0.312, 0.055), Vector3(0.14, 0, 0), 12)
	return r

## Caja de munición militar: lata con tapa, asa, cierres y placa amarilla.
static func ammo_can() -> Node3D:
	var r := _root(0.38)
	Models.rbox(r, Vector3(0.6, 0.27, 0.34), 0.04, olive(), Vector3(0, 0.14, 0))
	Models.rbox(r, Vector3(0.62, 0.06, 0.36), 0.025, _m(Color(0.2, 0.24, 0.14), 0.7, 0.2), Vector3(0, 0.29, 0))
	Models.rbox(r, Vector3(0.22, 0.03, 0.05), 0.012, rubber(), Vector3(0, 0.345, 0))
	for x in [-0.09, 0.09]: Models.rbox(r, Vector3(0.03, 0.04, 0.04), 0.01, gunmetal(), Vector3(x, 0.325, 0))
	Models.rbox(r, Vector3(0.3, 0.08, 0.012), 0.005, _m(Color(0.85, 0.7, 0.12), 0.5, 0.1), Vector3(0, 0.15, -0.172))
	for x in [-0.26, 0.26]: Models.rbox(r, Vector3(0.05, 0.1, 0.03), 0.01, steel(), Vector3(x, 0.24, -0.175))
	return r

static func _shell(r: Node3D, pos: Vector3, rot := Vector3.ZERO) -> void:
	Models.lathe(r, "shell_hull", PackedVector2Array([Vector2(0, 0.035), Vector2(0.038, 0.035), Vector2(0.038, 0.21), Vector2(0.03, 0.225), Vector2(0, 0.225)]), _m(Color(0.5, 0.025, 0.02), 0.62, 0.0), pos, rot, 12)
	Models.lathe(r, "shell_base", PackedVector2Array([Vector2(0, 0), Vector2(0.043, 0), Vector2(0.043, 0.01), Vector2(0.039, 0.012), Vector2(0.039, 0.04), Vector2(0, 0.04)]), brass(), pos, rot, 12)

## Cuatro cartuchos de escopeta de pie.
static func shells() -> Node3D:
	var r := _root(0.16)
	for p in [Vector2(-0.05, -0.04), Vector2(0.05, -0.04), Vector2(-0.05, 0.05), Vector2(0.05, 0.05)]:
		_shell(r, Vector3(p.x, 0, p.y))
	return r

## Caja de cartuchos: cartón rojo con etiqueta y la fila de cartuchos asomando.
static func shell_box() -> Node3D:
	var r := _root(0.34)
	var card := _m(Color(0.55, 0.1, 0.06), 0.9, 0.0)
	Models.rbox(r, Vector3(0.52, 0.2, 0.3), 0.02, card, Vector3(0, 0.1, 0))
	Models.rbox(r, Vector3(0.3, 0.1, 0.01), 0.004, _m(Color(0.88, 0.85, 0.75), 0.8, 0.0), Vector3(0, 0.11, -0.152))
	Models.rbox(r, Vector3(0.12, 0.03, 0.011), 0.004, red(), Vector3(0, 0.11, -0.156))
	for i in 5:
		for j in 2: _shell(r, Vector3(-0.2 + i * 0.1, 0.07, -0.06 + j * 0.12))
	return r

static func _rocket(r: Node3D, pos: Vector3, rot: Vector3) -> void:
	var n := Node3D.new(); n.position = pos; n.rotation = rot; r.add_child(n)
	Models.lathe(n, "rocket_body", PackedVector2Array([Vector2(0, -0.22), Vector2(0.035, -0.22), Vector2(0.05, -0.18), Vector2(0.05, 0.12), Vector2(0.04, 0.2), Vector2(0.015, 0.26), Vector2(0, 0.27)]), _m(Color(0.42, 0.44, 0.38), 0.4, 0.6), Vector3.ZERO, Vector3.ZERO, 14)
	Models.cyl(n, 0.052, 0.052, 0.05, red(), Vector3(0, 0.1, 0), Vector3.ZERO, 14)
	for k in 4:
		Models.rbox(n, Vector3(0.008, 0.09, 0.07), 0.003, gunmetal(), Vector3(cos(TAU * k / 4) * 0.06, -0.17, sin(TAU * k / 4) * 0.06), Vector3(0, -TAU * k / 4, 0))

## Cohete suelto, tumbado.
static func rocket_single() -> Node3D:
	var r := _root(0.2)
	_rocket(r, Vector3(0, 0.055, 0), Vector3(0, 0, PI / 2))
	return r

## Caja de cohetes: caja de madera con flejes y tres cohetes encima.
static func rocket_crate() -> Node3D:
	var r := _root(0.42)
	var wood := _m(Color(0.36, 0.26, 0.15), 0.85, 0.0)
	Models.rbox(r, Vector3(0.64, 0.24, 0.42), 0.02, wood, Vector3(0, 0.12, 0))
	for x in [-0.22, 0.22]: Models.rbox(r, Vector3(0.04, 0.25, 0.43), 0.008, gunmetal(), Vector3(x, 0.12, 0))
	Models.rbox(r, Vector3(0.26, 0.07, 0.01), 0.003, _m(Color(0.85, 0.7, 0.12), 0.5, 0.1), Vector3(0, 0.13, -0.212))
	for z in [-0.12, 0.0, 0.12]: _rocket(r, Vector3(0.02, 0.29, z), Vector3(0, 0, PI / 2))
	return r

## Célula de energía: bote metálico con anillos y tapa luminosos. El paquete lleva tres en una carcasa.
static func cell(pack: bool) -> Node3D:
	var r := _root(0.3 if pack else 0.14)
	var c := Color(0.25, 0.8, 1.0)
	var positions := [Vector3(-0.15, 0, 0), Vector3(0, 0, 0), Vector3(0.15, 0, 0)] if pack else [Vector3.ZERO]
	if pack:
		Models.rbox(r, Vector3(0.52, 0.08, 0.22), 0.03, gunmetal(), Vector3(0, 0.04, 0))
		Models.rbox(r, Vector3(0.52, 0.05, 0.22), 0.02, gunmetal(), Vector3(0, 0.27, 0))
		for x in [-0.25, 0.25]: Models.rbox(r, Vector3(0.03, 0.26, 0.2), 0.01, steel(), Vector3(x, 0.15, 0))
	for p in positions:
		var base: Vector3 = p + Vector3(0, 0.06 if pack else 0.0, 0)
		Models.lathe(r, "cell_body", PackedVector2Array([Vector2(0, 0), Vector2(0.055, 0), Vector2(0.06, 0.015), Vector2(0.06, 0.18), Vector2(0.045, 0.2), Vector2(0, 0.2)]), steel(), base, Vector3.ZERO, 16)
		Models.ring(r, 0.058, 0.068, glow(c, 2.4), base + Vector3(0, 0.06, 0))
		Models.ring(r, 0.058, 0.068, glow(c, 2.4), base + Vector3(0, 0.13, 0))
		Models.cyl(r, 0.03, 0.03, 0.025, glow(c, 3.0), base + Vector3(0, 0.21, 0), Vector3.ZERO, 12)
	r.set_meta("light", c)
	return r

# ------------------------------------------------------------------ equipo
## Mochila: cuerpo, solapa, bolsillos, correas y saco de dormir enrollado encima.
static func backpack() -> Node3D:
	var r := _root(0.32)
	var cloth := _m(Color(0.32, 0.26, 0.16), 0.9, 0.0)
	var cloth2 := _m(Color(0.26, 0.21, 0.13), 0.9, 0.0)
	Models.rbox(r, Vector3(0.42, 0.46, 0.24), 0.08, cloth, Vector3(0, 0.25, 0))
	Models.rbox(r, Vector3(0.44, 0.16, 0.26), 0.06, cloth2, Vector3(0, 0.45, -0.005))
	Models.rbox(r, Vector3(0.3, 0.18, 0.08), 0.04, cloth2, Vector3(0, 0.18, -0.14))
	for sx in [-1.0, 1.0]:
		Models.rbox(r, Vector3(0.08, 0.2, 0.16), 0.035, cloth2, Vector3(sx * 0.24, 0.2, 0))
		Models.rbox(r, Vector3(0.05, 0.4, 0.02), 0.01, rubber(), Vector3(sx * 0.11, 0.27, 0.125))
	Models.rbox(r, Vector3(0.05, 0.03, 0.012), 0.005, steel(), Vector3(0, 0.38, -0.135))
	Models.cyl(r, 0.08, 0.08, 0.46, _m(Color(0.2, 0.28, 0.2), 0.95, 0.0), Vector3(0, 0.58, 0.02), Vector3(0, 0, PI / 2), 14)
	return r

## Tarjeta de acceso: tarjeta con banda luminosa del color de la llave y chip.
static func keycard(c: Color) -> Node3D:
	var r := _root(0.12, true)
	r.set_meta("float", true)
	Models.rbox(r, Vector3(0.22, 0.32, 0.025), 0.025, _m(Color(0.85, 0.86, 0.88), 0.3, 0.3), Vector3(0, 0.4, 0))
	Models.rbox(r, Vector3(0.226, 0.08, 0.03), 0.01, glow(c, 2.6), Vector3(0, 0.48, 0))
	Models.rbox(r, Vector3(0.06, 0.05, 0.03), 0.006, brass(), Vector3(-0.05, 0.36, 0))
	Models.rbox(r, Vector3(0.226, 0.015, 0.03), 0.004, glow(c, 1.8), Vector3(0, 0.3, 0))
	r.set_meta("light", c)
	return r

## Llave de cristal (llaves de calavera de DOOM): cristal facetado luminoso sobre un engaste.
static func key_crystal(c: Color) -> Node3D:
	var r := _root(0.12, true)
	r.set_meta("float", true)
	Models.lathe(r, "crystal", PackedVector2Array([Vector2(0, 0), Vector2(0.09, 0.14), Vector2(0.07, 0.3), Vector2(0, 0.42)]), glow(c, 2.4), Vector3(0, 0.25, 0), Vector3.ZERO, 6)
	Models.ring(r, 0.08, 0.1, brass(), Vector3(0, 0.39, 0))
	r.set_meta("light", c)
	return r

## Traje antirradiación plegado: el traje doblado en capas con cinturón, el casco con visor
## luminoso encima, el depósito de aire al lado y los guantes. Compacto para leerse como objeto.
static func hazmat_suit() -> Node3D:
	var r := _root(0.32, true)
	var suit := _m(Color(0.66, 0.68, 0.18), 0.72, 0.05)
	var suit_dark := _m(Color(0.5, 0.52, 0.13), 0.75, 0.05)
	var rub := rubber()
	var vis := Color(0.5, 1.0, 0.4)
	# traje doblado: tres capas ligeramente desplazadas
	Models.rbox(r, Vector3(0.46, 0.09, 0.34), 0.04, suit_dark, Vector3(0, 0.045, 0))
	Models.rbox(r, Vector3(0.44, 0.09, 0.32), 0.04, suit, Vector3(0.01, 0.13, -0.005), Vector3(0, 0.05, 0))
	Models.rbox(r, Vector3(0.42, 0.08, 0.3), 0.04, suit_dark, Vector3(-0.005, 0.21, 0.0), Vector3(0, -0.04, 0))
	# franja reflectante y cinturón
	Models.rbox(r, Vector3(0.465, 0.02, 0.345), 0.008, _m(Color(0.8, 0.8, 0.78), 0.3, 0.4), Vector3(0, 0.09, 0))
	Models.rbox(r, Vector3(0.06, 0.27, 0.35), 0.012, rub, Vector3(0.14, 0.13, 0))
	Models.rbox(r, Vector3(0.07, 0.05, 0.02), 0.006, steel(), Vector3(0.14, 0.15, -0.178))
	# casco con visor y collarín
	Models.ring(r, 0.1, 0.13, rub, Vector3(-0.04, 0.27, 0.0))
	Models.sph(r, 0.14, suit, Vector3(-0.04, 0.39, 0.0))
	Models.sph(r, 0.1, glow(vis, 1.5), Vector3(-0.04, 0.41, -0.1), Vector3(1.05, 0.7, 0.6))
	Models.cyl(r, 0.035, 0.03, 0.05, rub, Vector3(-0.04, 0.33, -0.13), Vector3(PI / 2, 0, 0), 10)
	# depósito de aire tumbado y guantes
	Models.cap(r, 0.055, 0.34, steel(), Vector3(0.0, 0.055, 0.24), Vector3(0, 0, PI / 2))
	Models.cyl(r, 0.058, 0.058, 0.03, _m(Color(0.75, 0.12, 0.05), 0.5, 0.2), Vector3(0.1, 0.055, 0.24), Vector3(0, 0, PI / 2), 12)
	Models.rbox(r, Vector3(0.09, 0.035, 0.13), 0.017, rub, Vector3(0.2, 0.27, 0.04), Vector3(0, 0.4, 0))
	r.set_meta("light", vis)
	return r

## Mapa de la computadora: tableta con pantalla verde y rejilla.
static func map_tablet() -> Node3D:
	var r := _root(0.18, true)
	r.set_meta("float", true)
	var dev := Node3D.new(); dev.position = Vector3(0, 0.45, 0); dev.rotation = Vector3(-0.25, 0, 0); r.add_child(dev)
	Models.rbox(dev, Vector3(0.36, 0.26, 0.035), 0.025, gunmetal(), Vector3.ZERO)
	Models.rbox(dev, Vector3(0.3, 0.2, 0.01), 0.005, glow(Color(0.15, 0.6, 0.25), 1.6), Vector3(0, 0, -0.019))
	var line := glow(Color(0.4, 1.0, 0.5), 2.6)
	for i in 4: Models.box(dev, Vector3(0.28, 0.006, 0.004), line, Vector3(0, -0.075 + i * 0.05, -0.025))
	for i in 5: Models.box(dev, Vector3(0.006, 0.18, 0.004), line, Vector3(-0.12 + i * 0.06, 0, -0.025))
	r.set_meta("light", Color(0.3, 1.0, 0.4))
	return r

## Gafas de amplificación de luz: dos visores con lentes ámbar y cinta.
static func goggles() -> Node3D:
	var r := _root(0.16, true)
	r.set_meta("float", true)
	var dev := Node3D.new(); dev.position = Vector3(0, 0.45, 0); r.add_child(dev)
	for sx in [-1.0, 1.0]:
		Models.lathe(dev, "goggle_tube", PackedVector2Array([Vector2(0, -0.06), Vector2(0.045, -0.06), Vector2(0.05, -0.04), Vector2(0.05, 0.04), Vector2(0.04, 0.06), Vector2(0, 0.06)]), gunmetal(), Vector3(sx * 0.07, 0, 0), Vector3(PI / 2, 0, 0), 14)
		Models.cyl(dev, 0.036, 0.036, 0.01, glow(Color(1.0, 0.75, 0.2), 2.6), Vector3(sx * 0.07, 0, -0.062), Vector3(PI / 2, 0, 0), 14)
	Models.rbox(dev, Vector3(0.06, 0.03, 0.04), 0.01, gunmetal(), Vector3(0, 0, 0))
	Models.ring(dev, 0.13, 0.145, rubber(), Vector3(0, 0, 0.06), Vector3(0, 0, 0))
	r.set_meta("light", Color(1.0, 0.8, 0.3))
	return r

# ------------------------------------------------------------------ decoración
## Lámpara de pie: base pesada, columna y globo luminoso en una jaula.
static func floor_lamp() -> Node3D:
	var r := _root(0.3)
	Models.lathe(r, "lamp_short", PackedVector2Array([Vector2(0, 0), Vector2(0.22, 0), Vector2(0.22, 0.05), Vector2(0.12, 0.1), Vector2(0.05, 0.14), Vector2(0.04, 1.0), Vector2(0.08, 1.04), Vector2(0.08, 1.08), Vector2(0, 1.08)]), steel(), Vector3.ZERO, Vector3.ZERO, 16)
	Models.sph(r, 0.14, glow(Color(1.0, 0.92, 0.75), 4.0), Vector3(0, 1.2, 0))
	for k in 4:
		Models.box(r, Vector3(0.015, 0.3, 0.015), gunmetal(), Vector3(cos(TAU * k / 4 + 0.78) * 0.15, 1.2, sin(TAU * k / 4 + 0.78) * 0.15))
	Models.ring(r, 0.13, 0.16, gunmetal(), Vector3(0, 1.34, 0))
	r.set_meta("light", Color(1.0, 0.9, 0.7)); r.set_meta("static_light", true)
	return r

## Lámpara técnica alta: poste con base ensanchada y cabezal con tubo luminoso.
static func tech_lamp(short: bool) -> Node3D:
	var r := _root(0.3)
	var h := 1.6 if short else 2.3
	Models.lathe(r, "tlamp%s" % h, PackedVector2Array([Vector2(0, 0), Vector2(0.24, 0), Vector2(0.24, 0.06), Vector2(0.1, 0.16), Vector2(0.06, 0.24), Vector2(0.05, h), Vector2(0, h)]), gunmetal(), Vector3.ZERO, Vector3.ZERO, 16)
	Models.cyl(r, 0.1, 0.1, 0.06, steel(), Vector3(0, h + 0.03, 0), Vector3.ZERO, 16)
	Models.cyl(r, 0.07, 0.07, 0.3, glow(Color(0.85, 0.95, 1.0), 4.0), Vector3(0, h + 0.21, 0), Vector3.ZERO, 16)
	Models.cyl(r, 0.11, 0.09, 0.05, steel(), Vector3(0, h + 0.38, 0), Vector3.ZERO, 16)
	for k in 3:
		Models.box(r, Vector3(0.02, 0.3, 0.02), gunmetal(), Vector3(cos(TAU * k / 3) * 0.09, h + 0.21, sin(TAU * k / 3) * 0.09))
	r.set_meta("light", Color(0.85, 0.93, 1.0)); r.set_meta("static_light", true)
	return r

## Columna técnica: fuste con paneles y una franja luminosa vertical.
static func tech_column() -> Node3D:
	var r := _root(0.35)
	Models.lathe(r, "tech_column", PackedVector2Array([Vector2(0, 0), Vector2(0.3, 0), Vector2(0.3, 0.12), Vector2(0.22, 0.2), Vector2(0.2, 2.2), Vector2(0.26, 2.3), Vector2(0.26, 2.42), Vector2(0, 2.42)]), gunmetal(), Vector3.ZERO, Vector3.ZERO, 12)
	for k in 4:
		var a := TAU * k / 4
		Models.rbox(r, Vector3(0.16, 1.7, 0.05), 0.02, steel(), Vector3(cos(a) * 0.2, 1.2, sin(a) * 0.2), Vector3(0, -a + PI / 2, 0))
		Models.box(r, Vector3(0.03, 1.5, 0.02), glow(Color(0.3, 0.8, 1.0), 2.6), Vector3(cos(a) * 0.23, 1.2, sin(a) * 0.23), Vector3(0, -a + PI / 2, 0))
	r.set_meta("light", Color(0.3, 0.8, 1.0)); r.set_meta("static_light", true)
	return r

## Vela con llama.
static func candle() -> Node3D:
	var r := _root(0.08)
	Models.lathe(r, "candle", PackedVector2Array([Vector2(0, 0), Vector2(0.045, 0), Vector2(0.04, 0.26), Vector2(0.03, 0.29), Vector2(0, 0.28)]), _m(Color(0.86, 0.8, 0.62), 0.8, 0.0), Vector3.ZERO, Vector3.ZERO, 12)
	Models.sph(r, 0.03, glow(Color(1.0, 0.7, 0.25), 4.0), Vector3(0, 0.33, 0), Vector3(0.8, 1.6, 0.8))
	r.set_meta("light", Color(1.0, 0.7, 0.3)); r.set_meta("static_light", true)
	return r

## Candelabro: pie, columna y tres brazos con velas.
static func candelabra() -> Node3D:
	var r := _root(0.25)
	Models.lathe(r, "candelabra", PackedVector2Array([Vector2(0, 0), Vector2(0.2, 0), Vector2(0.18, 0.05), Vector2(0.06, 0.12), Vector2(0.035, 0.2), Vector2(0.03, 1.2), Vector2(0, 1.2)]), brass(), Vector3.ZERO, Vector3.ZERO, 16)
	for k in 3:
		var x := (k - 1) * 0.18
		if k != 1: Models.rbox(r, Vector3(0.18, 0.025, 0.025), 0.01, brass(), Vector3(x * 0.5, 1.18, 0))
		Models.cyl(r, 0.035, 0.035, 0.14, _m(Color(0.86, 0.8, 0.62), 0.8, 0.0), Vector3(x, 1.27, 0), Vector3.ZERO, 10)
		Models.sph(r, 0.025, glow(Color(1.0, 0.7, 0.25), 4.0), Vector3(x, 1.38, 0), Vector3(0.8, 1.6, 0.8))
	r.set_meta("light", Color(1.0, 0.7, 0.3)); r.set_meta("static_light", true)
	return r

## Charco de sangre y vísceras: manchas planas superpuestas, restos de carne y un par de costillas.
## Sin sombra de contacto (ya está pegado al suelo).
static func gore_pool() -> Node3D:
	var r := Node3D.new()
	r.set_meta("kind", "item")
	var blood := _no_rim(_m(Color(0.2, 0.0, 0.0), 0.12, 0.0))
	var dark := _no_rim(_m(Color(0.09, 0.0, 0.0), 0.2, 0.0))
	var flesh := _no_rim(_m(Color(0.42, 0.08, 0.07), 0.5, 0.0))
	var bone := _no_rim(_m(Color(0.62, 0.56, 0.46), 0.6, 0.0))
	Models.sph(r, 0.5, dark, Vector3(0, 0.0, 0), Vector3(1.0, 0.02, 0.8))
	Models.sph(r, 0.34, blood, Vector3(0.18, 0.006, -0.1), Vector3(1.1, 0.03, 0.9))
	Models.sph(r, 0.26, blood, Vector3(-0.22, 0.006, 0.16), Vector3(1.0, 0.03, 1.2))
	for p in [[Vector3(0.05, 0.04, 0.02), Vector3(1.4, 0.6, 1.0)], [Vector3(-0.14, 0.035, -0.12), Vector3(1.0, 0.5, 1.3)], [Vector3(0.24, 0.03, 0.14), Vector3(0.9, 0.5, 0.9)]]:
		Models.sph(r, 0.075, flesh, p[0], p[1])
	for k in 3:
		Models.cap(r, 0.012, 0.3, bone, Vector3(-0.05 + k * 0.07, 0.03, -0.02), Vector3(0.3, 0.5 + k * 0.15, PI / 2 - 0.25))
	return r

static func _no_rim(m: ShaderMaterial) -> ShaderMaterial:
	var key := "norim|%s" % m.get_instance_id()
	if not _mats.has(key):
		var d: ShaderMaterial = m.duplicate()
		d.set_shader_parameter("rim_strength", 0.0)
		_mats[key] = d
	return _mats[key]

## Antorcha: poste metálico con cuenco y llama del color indicado (alta o baja).
static func torch(c: Color, h: float) -> Node3D:
	var r := _root(0.22)
	Models.lathe(r, "torch%s" % h, PackedVector2Array([Vector2(0, 0), Vector2(0.16, 0), Vector2(0.16, 0.05), Vector2(0.06, 0.12), Vector2(0.04, 0.2), Vector2(0.035, h - 0.1), Vector2(0.13, h), Vector2(0.11, h + 0.04), Vector2(0, h + 0.02)]), gunmetal(), Vector3.ZERO, Vector3.ZERO, 14)
	Models.sph(r, 0.1, glow(c, 4.0), Vector3(0, h + 0.12, 0), Vector3(1.0, 1.7, 1.0))
	Models.sph(r, 0.06, glow(c.lightened(0.6), 5.0), Vector3(0, h + 0.1, 0), Vector3(1.0, 1.5, 1.0))
	r.set_meta("light", c); r.set_meta("static_light", true)
	return r

## Columna de piedra con basa y capitel (colores según la variante).
static func column(spr: String) -> Node3D:
	var r := _root(0.5)
	var cc := Color(0.3, 0.52, 0.3) if spr in ["COL1", "COL2"] else (Color(0.58, 0.2, 0.15) if spr in ["COL3", "COL4"] else Color(0.58, 0.54, 0.45))
	var stone := _m(cc, 0.85, 0.0)
	Models.lathe(r, "column", PackedVector2Array([Vector2(0, 0), Vector2(0.5, 0), Vector2(0.5, 0.1), Vector2(0.42, 0.16), Vector2(0.38, 0.22), Vector2(0.36, 1.14), Vector2(0.42, 1.2), Vector2(0.5, 1.24), Vector2(0.5, 1.32), Vector2(0, 1.32)]), stone, Vector3.ZERO, Vector3.ZERO, 20)
	if spr in ["COL2", "COL4"]:
		Models.ring(r, 0.36, 0.42, gunmetal(), Vector3(0, 0.68, 0))
	return r

# ------------------------------------------------------------------ vegetación y roca
## Rama: cápsula que sale de `base` con giro `yaw` e inclinación `tilt` (0 = vertical). Devuelve su punta.
static func _branch(r: Node3D, base: Vector3, yaw: float, tilt: float, length: float, radius: float, m: Material) -> Vector3:
	var dir := Vector3(-sin(tilt) * cos(yaw), cos(tilt), sin(tilt) * sin(yaw))
	Models.cap(r, radius, length + radius * 2.0, m, base + dir * length * 0.5, Vector3(0, yaw, tilt))
	return base + dir * length

## Árbol quemado (TRE1): tronco carbonizado y retorcido, ramas secas y alguna brasa en las grietas.
static func burnt_tree() -> Node3D:
	var r := _root(0.3)
	var bark := _m(Color(0.09, 0.075, 0.065), 0.95, 0.0)
	var char_ := _m(Color(0.05, 0.045, 0.04), 1.0, 0.0)
	Models.lathe(r, "burnt_trunk", PackedVector2Array([Vector2(0, 0), Vector2(0.3, 0), Vector2(0.2, 0.12), Vector2(0.15, 0.5), Vector2(0.13, 1.1), Vector2(0.09, 1.6), Vector2(0.05, 1.95), Vector2(0, 2.0)]), bark, Vector3.ZERO, Vector3.ZERO, 9)
	for k in 4:   # raíces
		var a := TAU * k / 4 + 0.4
		_branch(r, Vector3(0, 0.22, 0), a, 1.95, 0.4, 0.06, char_)
	var b1 := _branch(r, Vector3(0, 1.05, 0), 0.3, 0.9, 0.62, 0.055, bark)
	_branch(r, b1, 0.9, 0.5, 0.36, 0.03, char_)
	var b2 := _branch(r, Vector3(0, 1.4, 0), 2.6, 0.75, 0.55, 0.045, bark)
	_branch(r, b2, 2.0, 0.25, 0.32, 0.025, char_)
	var b3 := _branch(r, Vector3(0, 1.75, 0), 4.4, 0.6, 0.45, 0.035, bark)
	_branch(r, b3, 4.9, 1.1, 0.25, 0.02, char_)
	_branch(r, Vector3(0, 1.9, 0), 1.5, 0.3, 0.35, 0.03, char_)
	var ember := glow(Color(1.0, 0.35, 0.08), 2.2)
	for e in [[Vector3(0.14, 0.45, 0.03), Vector3(0.5, 1.6, 0.5)], [Vector3(-0.08, 0.9, 0.1), Vector3(0.5, 1.4, 0.5)], [Vector3(0.03, 1.3, -0.12), Vector3(0.5, 1.2, 0.5)]]:
		Models.sph(r, 0.03, ember, e[0], e[1])
	return r

## Árbol grande (TRE2): tronco grueso y muerto con raíces que agarran el suelo y una copa de ramas abiertas.
static func big_tree() -> Node3D:
	var r := _root(0.75)
	var bark := _m(Color(0.2, 0.15, 0.11), 0.92, 0.0)
	var dark := _m(Color(0.12, 0.09, 0.07), 0.95, 0.0)
	Models.lathe(r, "big_trunk", PackedVector2Array([Vector2(0, 0), Vector2(0.62, 0), Vector2(0.42, 0.2), Vector2(0.32, 0.6), Vector2(0.28, 1.6), Vector2(0.24, 2.4), Vector2(0.18, 3.0), Vector2(0.1, 3.5), Vector2(0, 3.6)]), bark, Vector3.ZERO, Vector3.ZERO, 11)
	for k in 6:   # raíces
		var a := TAU * k / 6 + 0.25
		var e := _branch(r, Vector3(0, 0.45, 0), a, 1.85, 0.7, 0.12, dark)
		_branch(r, e - Vector3(0, 0.04, 0), a + 0.5, 1.62, 0.32, 0.06, dark)
	for k in 5:   # ramas de la copa, cada una con dos ramitas
		var a := TAU * k / 5 + 0.7
		var y := 2.0 + k * 0.28
		var e := _branch(r, Vector3(0, y, 0), a, 0.95 - k * 0.08, 1.0 - k * 0.07, 0.085 - k * 0.008, bark)
		var f := _branch(r, e, a + 0.6, 0.45, 0.55, 0.04, dark)
		_branch(r, e, a - 0.7, 0.8, 0.45, 0.035, dark)
		_branch(r, f, a + 1.2, 0.3, 0.3, 0.02, dark)
	return r

## Estalagmita (SMIT): roca en capas que se afila hacia arriba, con dos menores en la base.
static func stalagmite() -> Node3D:
	var r := _root(0.35)
	var rock := _m(Color(0.33, 0.27, 0.22), 0.9, 0.0)
	var rock2 := _m(Color(0.25, 0.2, 0.17), 0.95, 0.0)
	Models.lathe(r, "stalagmite", PackedVector2Array([Vector2(0, 0), Vector2(0.42, 0), Vector2(0.38, 0.12), Vector2(0.3, 0.2), Vector2(0.28, 0.45), Vector2(0.21, 0.55), Vector2(0.19, 0.85), Vector2(0.12, 0.98), Vector2(0.09, 1.25), Vector2(0.03, 1.5), Vector2(0, 1.55)]), rock, Vector3.ZERO, Vector3(0.04, 0, -0.05), 10)
	Models.lathe(r, "stalagmite_s", PackedVector2Array([Vector2(0, 0), Vector2(0.18, 0), Vector2(0.12, 0.18), Vector2(0.06, 0.42), Vector2(0, 0.5)]), rock2, Vector3(0.36, 0, 0.12), Vector3(0, 0, -0.2), 8)
	Models.lathe(r, "stalagmite_t", PackedVector2Array([Vector2(0, 0), Vector2(0.13, 0), Vector2(0.08, 0.14), Vector2(0.04, 0.3), Vector2(0, 0.34)]), rock2, Vector3(-0.28, 0, -0.24), Vector3(0.15, 0, 0.12), 8)
	return r

