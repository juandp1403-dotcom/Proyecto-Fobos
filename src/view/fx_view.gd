## Proyecto Fobos — partículas (chispas, sangre, explosiones, vísceras, teletransporte) y un grupo
## fijo de luces dinámicas que se reparten cada frame entre fogonazos, proyectiles y explosiones.
class_name FxView
extends Node3D

const S := 1.0 / 32.0
const MAX_P := 900
const N_LIGHTS := 8

var mm: MultiMesh
var mmi: MultiMeshInstance3D
var parts := []       # {p: Vector3, v: Vector3, life, max, size, c: Color, g: float, grow}
var lights := []
var requests := []
var transient := []   # {p, c, energy, range, life, max}
var cam: Camera3D

func _ready() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0, 0, 0), vec4(0, length(MODEL_MATRIX[1].xyz), 0, 0), vec4(0, 0, 1, 0), vec4(0, 0, 0, 1));
}
void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float a = clamp(1.0 - d, 0.0, 1.0);
	ALBEDO = COLOR.rgb * a * a * 2.0;
	ALPHA = 1.0;
}
"""
	var mat := ShaderMaterial.new(); mat.shader = sh
	var q := QuadMesh.new(); q.size = Vector2(1, 1); q.material = mat
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = q
	mm.instance_count = MAX_P
	mm.visible_instance_count = 0
	mmi = MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 16384.0
	add_child(mmi)
	for i in N_LIGHTS:
		var l := OmniLight3D.new()
		l.light_energy = 0.0
		l.shadow_enabled = false
		l.omni_attenuation = 1.6
		add_child(l)
		lights.append(l)

static func doom_to_godot(x: float, y: float, z: float) -> Vector3:
	return Vector3(x * S, z * S, -y * S)

func spawn(pos: Vector3, n: int, color: Color, speed: float, life: float, size: float, gravity := 0.0, spread := 1.0, grow := 0.0, dir := Vector3.ZERO) -> void:
	for i in n:
		if parts.size() >= MAX_P: parts.pop_front()
		var v := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * randf_range(0.3, 1.0) * speed * spread
		v += dir * speed
		var l := life * randf_range(0.6, 1.2)
		parts.append({"p": pos, "v": v, "life": l, "max": l, "size": size * randf_range(0.7, 1.3), "c": color, "g": gravity, "grow": grow})

func flash(pos: Vector3, color: Color, energy: float, rng: float, life: float) -> void:
	transient.append({"p": pos, "c": color, "e": energy, "r": rng, "life": life, "max": life})

func request_light(pos: Vector3, color: Color, energy: float, rng: float) -> void:
	requests.append({"p": pos, "c": color, "e": energy, "r": rng})

## Eventos "fx" de la simulación.
func on_event(e: Dictionary) -> void:
	var p := doom_to_godot(e.x, e.y, e.z)
	match e.kind:
		"puff":
			var n: Vector3 = e.get("n", Vector3.ZERO)
			var dir := Vector3(n.x, n.z, -n.y)
			spawn(p, 6, Color(1.0, 0.8, 0.4), 2.5, 0.25, 0.05, -4.0, 0.7, 0.0, dir * 0.6)
			spawn(p, 3, Color(0.35, 0.33, 0.3), 0.6, 0.6, 0.18, 0.5, 1.0, 0.25)
		"blood":
			spawn(p, 8 + mini(int(e.get("amount", 10)), 20), Color(0.55, 0.02, 0.02), 2.2, 0.55, 0.07, -9.0)
		"gib":
			spawn(p, 40, Color(0.6, 0.03, 0.03), 5.0, 0.9, 0.12, -10.0)
			spawn(p, 14, Color(0.35, 0.08, 0.06), 3.0, 1.2, 0.2, -10.0)
		"explode":
			spawn(p, 50, Color(1.0, 0.55, 0.15), 5.0, 0.55, 0.35, 1.0, 1.0, 0.8)
			spawn(p, 25, Color(0.35, 0.3, 0.28), 2.0, 1.4, 0.5, 0.8, 1.0, 0.6)
			flash(p, Color(1.0, 0.6, 0.25), 8.0, 12.0, 0.45)
		"impact":
			var c := _missile_color(int(e.get("type", 0)))
			spawn(p, 22, c, 3.5, 0.4, 0.2, 0.0, 1.0, 0.4)
			flash(p, c, 4.0, 7.0, 0.3)
		"tfog":
			spawn(p + Vector3(0, 1.0, 0), 40, Color(0.3, 1.0, 0.4), 1.5, 0.8, 0.12, 1.5)
			flash(p + Vector3(0, 1, 0), Color(0.3, 1.0, 0.4), 4.0, 8.0, 0.6)
		"mflash":
			flash(p, Color(1.0, 0.75, 0.4), 3.5, 7.0, 0.08)
		"bfgspray":
			spawn(p, 20, Color(0.3, 1.0, 0.3), 3.0, 0.6, 0.25, 0.0)

static func _missile_color(t: int) -> Color:
	if t == Defs.MT.get("PLASMA", -1): return Color(0.3, 0.6, 1.0)
	if t == Defs.MT.get("BFG", -1) or t == Defs.MT.get("BRUISERSHOT", -1): return Color(0.3, 1.0, 0.3)
	if t == Defs.MT.get("HEADSHOT", -1): return Color(1.0, 0.25, 0.6)
	return Color(1.0, 0.5, 0.15)

func _process(dt: float) -> void:
	var i := 0
	var count := 0
	while i < parts.size():
		var q = parts[i]
		q.life -= dt
		if q.life <= 0:
			parts.remove_at(i); continue
		q.v.y += q.g * dt     # g < 0 cae, g > 0 sube (humo)
		q.v *= 0.985
		q.p += q.v * dt
		var k: float = q.life / q.max
		var sz: float = q.size * (1.0 + (1.0 - k) * q.grow * 3.0)
		mm.set_instance_transform(count, Transform3D(Basis.IDENTITY.scaled(Vector3(sz, sz, sz)), q.p))
		mm.set_instance_color(count, q.c * k)
		count += 1
		i += 1
	mm.visible_instance_count = count
	# luces: transitorias + solicitadas, las más cercanas a la cámara
	var all := []
	var j := 0
	while j < transient.size():
		var tl = transient[j]
		tl.life -= dt
		if tl.life <= 0: transient.remove_at(j); continue
		all.append({"p": tl.p, "c": tl.c, "e": tl.e * (tl.life / tl.max), "r": tl.r})
		j += 1
	all.append_array(requests)
	requests.clear()
	if cam:
		var cp := cam.global_position
		all.sort_custom(func(a, b): return a.p.distance_squared_to(cp) < b.p.distance_squared_to(cp))
	for k in N_LIGHTS:
		var l: OmniLight3D = lights[k]
		if k < all.size():
			l.position = all[k].p; l.light_color = all[k].c; l.light_energy = all[k].e; l.omni_range = all[k].r
			l.visible = true
		else:
			l.light_energy = 0.0
			l.visible = false     # apagada del todo: no entra en el reparto de luces por clúster
