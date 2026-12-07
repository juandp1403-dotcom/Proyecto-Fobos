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
## Escala del balanceo del arma al andar (1 = el de DOOM). La fija main.gd desde la opción "Balanceo al andar".
var bob_scale := 1.0
var glb_models := {}
var player: DoomPlayer
## Parte de la pantalla (x0, y0, x1, y1; 0..1, y hacia abajo) en la que se dibuja el arma. Las armas
## nunca salen de ella, y dibujar solo ahí ahorra ~40 % de píxeles de esta segunda vista 3D.
const AREA := Rect2(0.28, 0.4, 0.72, 0.6)
const FOV := 58.0
var _screen := Vector2.ZERO

func _ready() -> void:
	stretch = true
	anchor_left = AREA.position.x; anchor_top = AREA.position.y
	anchor_right = AREA.end.x; anchor_bottom = AREA.end.y
	offset_left = 0; offset_top = 0; offset_right = 0; offset_bottom = 0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp = SubViewport.new()
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_DISABLED            # MSAA en una segunda vista a pantalla completa cuesta ~4 ms en gráficas integradas
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	add_child(vp)
	cam = Camera3D.new()
	cam.fov = FOV
	cam.near = 0.01
	cam.projection = Camera3D.PROJECTION_FRUSTUM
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

## Encuadre descentrado: el mismo que daría una cámara de FOV vertical `FOV` a pantalla completa,
## recortado a AREA (así el arma se ve igual que si se dibujara en toda la pantalla).
func _fit_camera() -> void:
	var scr := get_viewport_rect().size
	if scr == _screen or scr.y <= 0: return
	_screen = scr
	var h := cam.near * tan(deg_to_rad(FOV) * 0.5)        # semialto del encuadre completo en el plano cercano
	var hw := h * scr.x / scr.y
	cam.size = 2.0 * h * AREA.size.y
	cam.frustum_offset = Vector2(-hw + hw * (AREA.position.x + AREA.end.x), h - h * (AREA.position.y + AREA.end.y))

func update_view(light: float, dt: float, t: float) -> void:
	_fit_camera()
	var p := player
	var w: int = p.readyweapon
	for k in models: models[k].visible = false
	if p.psp[0].state == 0: flash_light.light_energy = 0.0; return
	var m := _model(w)
	m.visible = true
	var sy: float = p.psp[0].sy
	var sx: float = p.psp[0].sx
	# balanceo al andar atenuado (opción de comodidad); al bajar/subir el arma sy pasa de bob y no se toca
	sx = 1.0 + (sx - 1.0) * bob_scale
	if sy - 32.0 <= p.bob + 0.01: sy = 32.0 + (sy - 32.0) * bob_scale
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
