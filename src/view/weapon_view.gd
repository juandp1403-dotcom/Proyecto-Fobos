## Proyecto Fobos — arma en primera persona. Se dibuja en su propio mundo 3D (SubViewport) para no
## atravesar paredes. La pose sale del psprite de DOOM: altura (sy) al subir/bajar el arma,
## balanceo (sx) y el fotograma del sprite (retroceso, corredera, cañones girando).
class_name WeaponView
extends SubViewportContainer

var vp: SubViewport
var cam: Camera3D
var holder: Node3D
var models := {}
var current := -1
var flash_light: OmniLight3D
var recoil := 0.0
var spin := 0.0
var glb_models := {}
var player: DoomPlayer

func _ready() -> void:
	stretch = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp = SubViewport.new()
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X
	add_child(vp)
	cam = Camera3D.new()
	cam.fov = 58.0
	cam.near = 0.01
	vp.add_child(cam)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new(); we.environment = env
	vp.add_child(we)
	holder = Node3D.new()
	vp.add_child(holder)
	flash_light = OmniLight3D.new()
	flash_light.position = Vector3(0.1, 0.05, -0.8)
	flash_light.omni_range = 2.5
	flash_light.light_energy = 0.0
	vp.add_child(flash_light)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, -30, 0)
	key.light_energy = 0.45
	key.light_color = Color(1.0, 0.85, 0.7)
	vp.add_child(key)

func _model(w: int) -> Node3D:
	if models.has(w): return models[w]
	var spr: String = WeaponModels.SPRITES[w]
	var m: Node3D
	if glb_models.has(spr): m = glb_models[spr].duplicate()
	else: m = WeaponModels.build(w)
	holder.add_child(m)
	models[w] = m
	return m

func kick(w: int) -> void:
	recoil = {1: 0.5, 2: 1.0, 3: 0.35, 4: 0.9, 5: 0.25, 6: 1.0, 8: 1.2}.get(w, 0.4)

func update_view(light: float, dt: float, t: float) -> void:
	var p := player
	var w: int = p.readyweapon
	for k in models: models[k].visible = false
	if p.psp[0].state == 0: flash_light.light_energy = 0.0; return
	var m := _model(w)
	m.visible = true
	var sy: float = p.psp[0].sy
	var sx: float = p.psp[0].sx
	var spr_frame: int = Defs.STATES[p.psp[0].state][1]
	var lower := (sy - 32.0) / 96.0
	recoil = move_toward(recoil, 0.0, dt * 6.0)
	var base := Vector3(0.22, -0.24, -0.55)
	if w == 0: base = Vector3(0.0, -0.3, -0.45)
	m.position = base + Vector3((sx - 1.0) * 0.004, -lower * 0.45 - absf(sx - 1.0) * 0.0015, recoil * 0.06)
	m.rotation = Vector3(recoil * 0.12 + lower * -0.4, 0.04 if w != 0 else 0.0, 0)
	# detalles por arma
	var pump := m.get_node_or_null("pump")
	if pump: pump.position.z = 0.12 if spr_frame in [2, 3] else (0.06 if spr_frame == 1 else 0.0)
	var barrels := m.get_node_or_null("barrels")
	if barrels:
		if p.psp[1].state != 0: spin += dt * 25.0
		barrels.rotation.z = spin
	if w == 0:
		var hr := m.get_node_or_null("hand_r")
		if hr: hr.position.z = -0.25 * sin(clampf(spr_frame / 3.0, 0, 1) * PI) if spr_frame > 0 else 0.0
	var firing: bool = p.psp[1].state != 0
	var chain := m.get_node_or_null("chain")
	if chain:   # la cadena corre (despacio al ralentí) y la motosierra vibra al cortar
		chain.position.z = -fmod(t * (2.5 if firing else 0.3), 0.036)
		if firing: m.position += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * 0.004
	var mz := m.get_node_or_null("muzzle")
	if mz:
		mz.visible = firing and w != 0 and w != 7
		if mz.visible: mz.rotation.z = randf() * TAU      # la estrella gira en cada disparo
	# respiración: vaivén leve en reposo (el balanceo al andar ya viene de DOOM en sx/sy)
	m.position += Vector3(sin(t * 1.1) * 0.0025, sin(t * 2.2) * 0.002, 0)
	flash_light.light_energy = 3.0 if firing and w != 0 and w != 7 else 0.0
	flash_light.light_color = Color(0.4, 0.6, 1.0) if w == 5 else (Color(0.4, 1, 0.4) if w == 6 else Color(1, 0.75, 0.4))
	if not m.has_meta("mats"):
		var dup := {}
		for mi in _meshes(m):
			if mi.material_override is ShaderMaterial:
				if not dup.has(mi.material_override): dup[mi.material_override] = mi.material_override.duplicate()
				mi.material_override = dup[mi.material_override]
		for mat in dup.values():   # contorno frío y suave: el arma no debe brillar como los monstruos
			mat.set_shader_parameter("rim_color", Color(0.55, 0.65, 0.85))
			mat.set_shader_parameter("rim_strength", 0.18)
		m.set_meta("mats", dup.values())
	for mat in m.get_meta("mats"): mat.set_shader_parameter("obj_params", Vector4(light + (0.3 if firing else 0.0), 0.0, 1.0, -100.0))

func _meshes(n: Node) -> Array:
	var out := []
	if n is GeometryInstance3D: out.append(n)
	for c in n.get_children(): out.append_array(_meshes(c))
	return out
