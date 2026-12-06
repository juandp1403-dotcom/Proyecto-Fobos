## Proyecto Fobos — vista de los things: modelos 3D animados según el estado de DOOM, sprites del WAD
## como respaldo, modelos .glb de mods y luz del sector por instancia. GPL-2.0-or-later.
class_name ThingsView
extends Node3D

const S := 1.0 / 32.0
# fotogramas por sprite: [fin de andar, fin de ataque, fin de dolor, fin de muerte] (índices de letra, exclusivos)
const FRAMES := {
	"POSS": [4, 6, 7, 12], "SPOS": [4, 6, 7, 12], "CPOS": [4, 6, 7, 14], "SSWV": [4, 7, 8, 13], "PLAY": [4, 6, 7, 14],
	"TROO": [4, 7, 8, 13], "SARG": [4, 7, 8, 14], "BOSS": [4, 7, 8, 15], "BOS2": [4, 7, 8, 15], "SKUL": [2, 4, 5, 11],
	"HEAD": [1, 4, 6, 12], "PAIN": [3, 6, 8, 14], "CYBR": [4, 6, 7, 16], "SPID": [6, 8, 9, 19]}
const SKIP := ["TNT1", "PUFF", "BLUD", "TFOG", "IFOG"]
## Distancias (en unidades de DOOM) del nivel de detalle: más allá, los objetos no se dibujan y los
## monstruos se animan a medio ritmo (a esa distancia no se nota y ahorra tiempo de CPU).
const ITEM_DRAW_DIST := 1600.0
const HALF_RATE_DIST := 1200.0

var game: DoomGame
var bank: TextureBank
var fx: FxView
var glb_models := {}         # sprite -> Node3D plantilla (mods)
var cam: Camera3D

func setup(g: DoomGame, tb: TextureBank, f: FxView, glbs: Dictionary) -> void:
	game = g; bank = tb; fx = f; glb_models = glbs

func _make_view(mo: Mobj) -> Node3D:
	var spr: String = Defs.SPRITES[mo.sprite]
	var root := Node3D.new()
	var model: Node3D = null
	if glb_models.has(spr):
		model = glb_models[spr].duplicate()
		model.set_meta("kind", "glb")
		var aabb := _aabb(model)
		if aabb.size.y > 0.001: model.scale = Vector3.ONE * (mo.info.height * S / aabb.size.y)
	else:
		model = Models.build(spr)
		if model != null: Models.merge_parts(model, spr)
	if model != null:
		root.add_child(model)
		var kind: String = model.get_meta("kind", "")
		if kind in ["humanoid", "beast", "prop", "glb"]:
			root.add_child(_blob_shadow(mo.info.radius * S * 1.5))
		elif model.has_meta("shadow"):
			root.add_child(_blob_shadow(model.get_meta("shadow")))
		root.set_meta("model", model)
		root.set_meta("mats", _own_materials(model))
		if kind == "item":      # los objetos pequeños no se dibujan a una distancia en la que ya no se distinguen
			for gi in _meshes(root): gi.visibility_range_end = ITEM_DRAW_DIST * S
	elif bank.wad != null or bank.mod_files.size() > 0:
		var sp := Sprite3D.new()
		sp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		sp.pixel_size = S
		sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		root.add_child(sp)
		root.set_meta("sprite", sp)
		root.set_meta("frames", bank.wad.sprite_frames(spr) if bank.wad else [])
		root.set_meta("spr", spr)
	root.set_meta("spr_name", spr)
	add_child(root)
	return root

static var _shadow_mat: ShaderMaterial
static var _shadow_mesh: QuadMesh
## Sombra de contacto barata: un disco oscuro con borde suave pegado al suelo (sin mapas de sombra).
func _blob_shadow(radius: float) -> MeshInstance3D:
	if _shadow_mat == null:
		var sh := Shader.new()
		sh.code = """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	ALBEDO = vec3(0.0);
	ALPHA = (1.0 - smoothstep(0.35, 1.0, d)) * 0.6;
}"""
		_shadow_mat = ShaderMaterial.new(); _shadow_mat.shader = sh
		_shadow_mesh = QuadMesh.new(); _shadow_mesh.size = Vector2.ONE
		_shadow_mesh.orientation = PlaneMesh.FACE_Y
	var mi := MeshInstance3D.new()
	mi.name = "blob_shadow"
	mi.mesh = _shadow_mesh
	mi.material_override = _shadow_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3(radius * 2.0, 1, radius * 2.0)
	mi.position.y = 0.02
	return mi

## Duplica los materiales del modelo para poder darle su propia luz (sin "instance uniforms",
## que en el renderizador de compatibilidad tienen un límite bajo).
func _own_materials(model: Node) -> Array:
	var dup := {}
	for m in _meshes(model):
		if m is GeometryInstance3D and m.material_override is ShaderMaterial:
			var orig: ShaderMaterial = m.material_override
			if not dup.has(orig): dup[orig] = orig.duplicate()
			m.material_override = dup[orig]
		elif m is MeshInstance3D and m.mesh != null:
			for i in m.mesh.get_surface_count():
				var so: Material = m.get_surface_override_material(i)
				if so is ShaderMaterial:
					if not dup.has(so): dup[so] = so.duplicate()
					m.set_surface_override_material(i, dup[so])
	return dup.values()

func _meshes(n: Node) -> Array:
	var out := []
	if n is GeometryInstance3D: out.append(n)
	for c in n.get_children(): out.append_array(_meshes(c))
	return out

func _aabb(n: Node) -> AABB:
	var r := AABB()
	var first := true
	for m in _meshes(n):
		if m is MeshInstance3D and m.mesh:
			var a: AABB = m.get_aabb()
			a.position += m.position
			r = a if first else r.merge(a)
			first = false
	return r

## Brillo como en DOOM: banda del sector + oscurecimiento por distancia.
static func doom_light(lightlevel: int, dist_units: float, extralight := 0) -> float:
	var band := clampf(lightlevel / 16.0 + extralight, 0.0, 15.0)
	var startmap := (15.0 - band) * 4.0
	var level := clampf(startmap - minf(1280.0 / maxf(dist_units, 1.0), 23.5), 0.0, 31.0)
	return 1.0 - level / 32.0

## Datos que no cambian por vista (nodos, materiales, metas), para no buscarlos cada fotograma.
var vcache := {}

func _cache_for(v: Node3D, mo: Mobj) -> Dictionary:
	if vcache.has(v): return vcache[v]
	var c := {"model": null, "kind": "", "mats": [], "last": Vector4(-1, -1, -1, -1), "j": {}, "flash": null,
		"light": null, "spin": false, "float": false, "pose": {}, "claws": false, "legs": [],
		"lx": INF, "ly": INF, "lz": INF, "la": INF, "lod": false, "feet": false, "rad": 1.0}
	if v.has_meta("model"):
		var m: Node3D = v.get_meta("model")
		c.model = m
		c.kind = m.get_meta("kind", "")
		c.mats = v.get_meta("mats")
		c.light = m.get_meta("light") if m.has_meta("light") else null
		c.spin = m.get_meta("spin", false); c.float = m.get_meta("float", false)
		c.pose = m.get_meta("pose", {}); c.claws = m.get_meta("claws", false)
		c.lod = c.kind == "item"
		c.feet = c.kind == "humanoid" or c.kind == "beast"
		c.rad = maxf(mo.info.radius, mo.info.height) * S + 0.5
		if c.kind == "humanoid":
			c.j = humanoid_joints(m)
			c.flash = m.find_child("flash", true, false)
		elif c.kind == "beast" or c.kind == "floater":
			for path in ["body", "body/head", "body/head/jaw"]: c.j[path] = m.get_node_or_null(path)
			if c.j.body:
				for leg in c.j.body.get_children():
					if str(leg.name).begins_with("leg_"): c.legs.append(leg)
	vcache[v] = c
	return c

## Planos del cono de visión de la cámara (normales hacia fuera), una vez por fotograma.
var _frustum: Array[Plane] = []
func _in_view(p: Vector3, r: float) -> bool:
	for pl in _frustum:
		if pl.distance_to(p) > r: return false
	return true

var _frame := 0

func update_views(alpha: float, t: float, dt: float) -> void:
	_frame += 1
	var seen := {}
	var cam_pos := cam.global_position if cam else Vector3.ZERO
	_frustum = cam.get_frustum() if cam else ([] as Array[Plane])
	var extralight: int = game.player.extralight
	var pmo: Mobj = game.player.mo
	for mo: Mobj in game.mobjs:
		if mo.removed or mo == pmo or mo.state == 0: continue
		var spr: String = Defs.SPRITES[mo.sprite]
		if spr in SKIP: continue
		var v: Node3D = mo.view
		if v == null or not is_instance_valid(v) or (v.get_meta("spr_name") != spr and not _same_family(v.get_meta("spr_name"), spr)):
			if v != null and is_instance_valid(v):
				vcache.erase(v); v.queue_free()
			mo.view = _make_view(mo)
			v = mo.view
		seen[v] = true
		var c := _cache_for(v, mo)
		# colocar solo si se mueve: mover un nodo propaga la transformada a todas sus piezas
		var moving: bool = mo.x != mo.px or mo.y != mo.py or mo.z != mo.pz
		if moving or mo.x != c.lx or mo.y != c.ly or mo.z != c.lz:
			v.position = Vector3(lerpf(mo.px, mo.x, alpha) * S, lerpf(mo.pz, mo.z, alpha) * S, -lerpf(mo.py, mo.y, alpha) * S)
			# mientras se mueve se recoloca cada fotograma (interpolación); quieto, una vez más y ya
			c.lx = INF if moving else mo.x; c.ly = mo.y; c.lz = mo.z
		if mo.angle != c.la:
			v.rotation.y = mo.angle - PI / 2; c.la = mo.angle
		var model: Node3D = c.model
		if model != null:
			if c.light != null and fx:
				var missile: bool = c.kind == "missile"
				fx.request_light(v.position + Vector3(0, 0.0 if missile else 0.4, 0), c.light, 2.5 if missile else 0.8, 6.0 if missile else 3.0)
			var dist := cam_pos.distance_to(v.position) / S
			# fuera de cámara (o un objeto ya demasiado lejos para dibujarse): no se anima ni se ilumina
			if c.kind != "missile":
				if c.lod and dist > ITEM_DRAW_DIST: continue
				if not _frustum.is_empty() and not _in_view(v.position + Vector3(0, mo.info.height * S * 0.5, 0), c.rad): continue
				if dist > HALF_RATE_DIST and (_frame + mo.id) % 2 == 1: continue
			var light: float = 1.0 if mo.fullbright else doom_light(mo.sector.lightlevel, dist, extralight) * 1.12
			_animate(c, mo, spr, t, dt)
			var flash := 0.35 if (mo.info.painstate and mo.state == mo.info.painstate) else 0.0
			var h: float = v.position.y if c.feet else -100.0
			var last: Vector4 = c.last
			if absf(light - last.x) > 0.015 or flash != last.y or h != last.w:
				var params := Vector4(light, flash, 1.0, h)
				c.last = params
				for mat: ShaderMaterial in c.mats: mat.set_shader_parameter("obj_params", params)
			if mo.flags & Mobj.SHADOW: model.visible = (int(t * 30.0) % 3) != 0
		elif v.has_meta("sprite"):
			var dist2 := cam_pos.distance_to(v.position) / S
			_update_sprite(v, mo, spr, 1.0 if mo.fullbright else doom_light(mo.sector.lightlevel, dist2, extralight) * 1.12)
	if get_child_count() != seen.size():
		for ch in get_children():
			if not seen.has(ch):
				vcache.erase(ch); ch.queue_free()

static func _same_family(a: String, b: String) -> bool:
	return (a == "BAR1" and b == "BEXP") or (a == "BEXP" and b == "BAR1")

func _update_sprite(v: Node3D, mo: Mobj, spr: String, light: float) -> void:
	var sp: Sprite3D = v.get_meta("sprite")
	var frames: Array = v.get_meta("frames")
	if mo.frame >= frames.size() or frames[mo.frame] == null:
		sp.visible = false; return
	var vx := cam.global_position.x / S; var vy := -cam.global_position.z / S
	var view_ang := fposmod(atan2(mo.y - vy, mo.x - vx), TAU)
	var rot := int(floor(fposmod(view_ang - mo.angle + PI / 8 * 9, TAU) / (PI / 4))) & 7
	var rr = frames[mo.frame].rot[rot]
	if rr == null: rr = frames[mo.frame].rot[0]
	if rr == null: sp.visible = false; return
	var img = bank.sprite_image(rr.name)
	if img == null: sp.visible = false; return
	sp.visible = true
	sp.texture = img.tex
	sp.flip_h = rr.flip
	sp.offset = Vector2((img.w / 2.0 - img.left) * (-1.0 if rr.flip else 1.0), 0)
	sp.position = Vector3(0, (img.top - img.h / 2.0) * S, 0)
	sp.modulate = Color(light, light, light, 0.35 if mo.flags & Mobj.SHADOW else 1.0)
	sp.rotation.y = -v.rotation.y

# ------------------------------------------------------------------ animación procedural
func _animate(c: Dictionary, mo: Mobj, spr: String, t: float, dt: float) -> void:
	var m: Node3D = c.model
	var kind: String = c.kind
	var st: Array = Defs.STATES[mo.state]
	var frac := 1.0 - (float(mo.tics) / maxf(1.0, st[2])) if st[2] > 0 else 0.0
	var f: int = mo.frame
	var fr: Array = FRAMES.get(spr, [4, 6, 7, 12])
	var dead: bool = (mo.flags & Mobj.CORPSE) != 0 or mo.health <= 0 or (FRAMES.has(spr) and f >= fr[2])   # cadáveres decorativos
	var cat := "walk"
	if dead: cat = "death"
	elif mo.state == mo.info.spawnstate or (mo.info.spawnstate and st[3] == "A_Look"): cat = "idle"
	elif f >= fr[0] and f < fr[1]: cat = "attack"
	elif f >= fr[1] and f < fr[2]: cat = "pain"
	var gib: bool = dead and f >= fr[3] and spr != "SKUL"
	if kind == "glb":
		_animate_glb(m, cat, t); return
	match kind:
		"humanoid": _anim_humanoid(c, mo, cat, f, fr, frac, gib, t)
		"beast": _anim_beast(c, cat, f, fr, frac, t)
		"floater": _anim_floater(c, cat, f, fr, t)
		"prop":
			if spr == "BEXP":
				var k := float(f) / 4.0
				m.scale = Vector3.ONE * (1.0 + k * 0.6)
				m.visible = f < 2
			else:
				m.scale = Vector3.ONE; m.visible = true
		"item":
			if c.spin: m.rotation.y += dt * 1.6
			if c.float: m.position.y = sin(t * 2.0) * 0.06
		"missile":
			var vel := Vector3(mo.momx, mo.momz, -mo.momy)
			if vel.length() > 0.1:
				m.get_parent().look_at(m.get_parent().global_position + vel.normalized(), Vector3.UP if absf(vel.normalized().y) < 0.99 else Vector3.RIGHT)
				m.get_parent().rotation.y += 0.0
			m.visible = mo.flags & Mobj.MISSILE

func _animate_glb(m: Node3D, cat: String, _t: float) -> void:
	var ap: AnimationPlayer = m.find_child("AnimationPlayer", true, false)
	if ap == null: return
	for name in [cat, "idle"]:
		if ap.has_animation(name):
			if ap.current_animation != name: ap.play(name)
			return

## Pose de reposo del modelo (encorvado, rodillas flexionadas, brazos listos). Cada modelo la define
## en su meta "pose"; la animación suma sus giros encima.
const JOINTS := {"hips": "hips", "torso": "hips/torso", "head": "hips/torso/head", "arm_l": "hips/torso/arm_l",
	"arm_r": "hips/torso/arm_r", "fore_l": "hips/torso/arm_l/fore_l", "fore_r": "hips/torso/arm_r/fore_r",
	"leg_l": "hips/leg_l", "leg_r": "hips/leg_r", "shin_l": "hips/leg_l/shin_l", "shin_r": "hips/leg_r/shin_r"}

## Articulaciones de un modelo humanoide, por nombre corto (se buscan una sola vez por modelo).
static func humanoid_joints(m: Node3D) -> Dictionary:
	var j := {}
	for k in JOINTS: j[k] = m.get_node_or_null(JOINTS[k])
	return j

## Pose de reposo del modelo (encorvado, rodillas flexionadas, brazos listos). Cada modelo la define
## en su meta "pose"; la animación suma sus giros encima. `j` son sus articulaciones (humanoid_joints).
static func rest_humanoid(m: Node3D, j: Dictionary = {}, p: Dictionary = {}, claws := false) -> void:
	if j.is_empty():
		j = humanoid_joints(m); p = m.get_meta("pose", {}); claws = m.get_meta("claws", false)
	m.rotation = Vector3.ZERO; m.position = Vector3.ZERO
	j.hips.position.y = p.get("hip_y", 0.78 if claws else 0.82)
	j.hips.rotation = Vector3.ZERO
	j.torso.rotation = Vector3(p.get("hunch", -0.25 if claws else 0.0), 0, 0)
	j.head.rotation = Vector3(p.get("head", 0.0), 0, 0)
	var arm: Vector3 = p.get("arm", Vector3.ZERO)
	j.arm_l.rotation = Vector3(arm.x, 0, -arm.z)
	j.arm_r.rotation = Vector3(arm.x, 0, arm.z)
	var fore: float = p.get("fore", 0.0)
	j.fore_l.rotation = Vector3(fore, 0, 0)
	j.fore_r.rotation = Vector3(fore, 0, 0)
	var knee: float = p.get("knee", 0.0)
	j.leg_l.rotation = Vector3(knee * 0.5, 0, 0)          # muslo adelante
	j.leg_r.rotation = Vector3(knee * 0.5, 0, 0)
	j.shin_l.rotation = Vector3(-knee, 0, 0)              # espinilla atrás
	j.shin_r.rotation = Vector3(-knee, 0, 0)

func _anim_humanoid(c: Dictionary, mo: Mobj, cat: String, f: int, fr: Array, frac: float, gib: bool, t: float) -> void:
	var m: Node3D = c.model; var j: Dictionary = c.j
	var hips: Node3D = j.hips; var torso: Node3D = j.torso
	var al: Node3D = j.arm_l; var ar: Node3D = j.arm_r
	var fl: Node3D = j.fore_l; var fr2: Node3D = j.fore_r
	var ll: Node3D = j.leg_l; var lr: Node3D = j.leg_r
	var sl: Node3D = j.shin_l; var sr: Node3D = j.shin_r
	var head: Node3D = j.head
	var flash: Node3D = c.flash
	var claws: bool = c.claws
	m.visible = not gib
	if gib: return
	if cat == "idle" and c.get("cat", "") == "idle":
		# en reposo solo respiran torso y cabeza: no hace falta recolocar todo el esqueleto
		torso.rotation.x = c.pose.get("hunch", -0.25 if claws else 0.0) + sin(t * 2.0) * 0.03
		head.rotation.y = sin(t * 0.7 + mo.id) * 0.25
		return
	c.cat = cat
	rest_humanoid(m, j, c.pose, claws)
	if flash: flash.visible = false
	match cat:
		"idle":
			torso.rotation.x += sin(t * 2.0) * 0.03
			head.rotation.y += sin(t * 0.7 + mo.id) * 0.25
		"walk":
			var ph := (f % 4 + frac) / 4.0 * TAU
			ll.rotation.x += sin(ph) * 0.65; lr.rotation.x += -sin(ph) * 0.65
			sl.rotation.x -= maxf(0.0, -sin(ph)) * 0.9; sr.rotation.x -= maxf(0.0, sin(ph)) * 0.9
			al.rotation.x += -sin(ph) * (0.4 if claws else 0.15); ar.rotation.x += sin(ph) * (0.4 if claws else 0.08)
			hips.position.y += absf(sin(ph)) * 0.04
		"attack":
			var k := float(f - fr[0]) / maxf(1.0, fr[1] - fr[0] - 1)
			if claws:
				ar.rotation.x += lerpf(-2.9, 1.0, k); ar.rotation.z += 0.3; fr2.rotation.x += lerpf(0.6, -0.4, k)
				al.rotation.x += 0.5
				if flash: flash.visible = k < 0.9
			else:
				ar.rotation.x += 1.0; fr2.rotation.x += -0.9; al.rotation.x += 0.9; al.rotation.y += -0.5; fl.rotation.x += -0.3; torso.rotation.x += 0.12
				if flash: flash.visible = f == fr[1] - 1 and frac < 0.6
		"pain":
			torso.rotation.x += 0.4; head.rotation.x += 0.35
			al.rotation.x += 0.5; ar.rotation.x += 0.5
		"death":
			var dk := clampf((f - fr[2] + frac) / maxf(1.0, fr[3] - fr[2] - 1), 0.0, 1.0)
			m.rotation.x = dk * PI / 2 * 0.98
			m.position.y = 0.06 * dk
			m.position.z = 0.3 * dk
			al.rotation.x += -dk * 1.5; ar.rotation.x += -dk * 1.2
			ll.rotation.x += dk * 0.3

func _anim_beast(c: Dictionary, cat: String, f: int, fr: Array, frac: float, t: float) -> void:
	var m: Node3D = c.model
	var body: Node3D = c.j.body; var head: Node3D = c.j["body/head"]; var jaw: Node3D = c.j["body/head/jaw"]
	m.rotation = Vector3.ZERO; m.visible = true
	body.position.y = 0.75
	if jaw: jaw.rotation.x = -0.22 - sin(t * 3.0) * 0.04     # boca entreabierta, jadeando
	match cat:
		"walk", "idle":
			var ph := ((f % 4) + frac) / 4.0 * TAU if cat == "walk" else t
			var i := 0
			for leg: Node3D in c.legs:
				leg.rotation.x = sin(ph + (PI if i % 3 == 0 else 0.0)) * (0.6 if cat == "walk" else 0.0)
				i += 1
			body.position.y += absf(sin(ph)) * 0.05
		"attack":
			if jaw: jaw.rotation.x = -0.22 - 0.75 * sin(clampf(float(f - fr[0]) / 3.0 + frac / 3.0, 0, 1) * PI)
			if head: head.position.z = -0.42 - 0.1
		"pain":
			body.rotation.x = 0.25
		"death":
			var dk := clampf((f - fr[2] + frac) / maxf(1.0, fr[3] - fr[2] - 1), 0.0, 1.0)
			m.rotation.z = dk * PI / 2
			body.position.y = 0.75 - dk * 0.35

func _anim_floater(c: Dictionary, cat: String, f: int, fr: Array, t: float) -> void:
	var m: Node3D = c.model
	var body: Node3D = c.j.body
	m.rotation = Vector3.ZERO; m.visible = true; m.scale = Vector3.ONE
	match cat:
		"idle", "walk": body.position.y = 0.95 + sin(t * 2.0) * 0.05 if body.position.y > 0.7 else 0.6 + sin(t * 3.0) * 0.04
		"attack": m.scale = Vector3.ONE * 1.08
		"pain": m.rotation.z = 0.3
		"death":
			var dk := clampf(float(f - fr[2]) / maxf(1.0, fr[3] - fr[2] - 1), 0.0, 1.0)
			m.scale = Vector3(1 + dk * 0.3, maxf(0.15, 1 - dk), 1 + dk * 0.3)
			if f >= fr[3] - 1: m.visible = false
