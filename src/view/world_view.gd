## Proyecto Fobos — geometría 3D del nivel: paredes, suelos, techos y cielo. GPL-2.0-or-later.
## Cada vértice guarda QUÉ sector y QUÉ altura (suelo/techo) lo define; el shader lee las alturas
## reales de sector_data cada frame. Así puertas y ascensores se mueven sin reconstruir mallas.
class_name WorldView
extends Node3D

const S := 1.0 / 32.0        # unidades de DOOM → metros
const SKY := "F_SKY1"

var level: Level
var bank: TextureBank
var sector_img: Image
var sector_tex: ImageTexture
var world_shader: Shader = preload("res://shaders/world.gdshader")
var sky_shader: Shader = preload("res://shaders/sky.gdshader")
var materials := {}           # clave -> ShaderMaterial
var anim_mats := []           # [{mat, frames}]
var scroll_mats := []         # [{mat, side}]
var liquid_mats := []
var mesh_instance: MeshInstance3D
var sky_name := "SKY1"
var glow := 1.0
var macro_tex: Texture2D = preload("res://assets/textures/MACRO.png")

func setup(lv: Level, tb: TextureBank) -> void:
	level = lv
	bank = tb
	sky_name = lv.sky
	sector_img = Image.create(maxi(1, lv.sectors.size()), 1, false, Image.FORMAT_RGBAF)
	_write_sectors(0.0)
	sector_tex = ImageTexture.create_from_image(sector_img)
	rebuild()

func _write_sectors(_alpha: float) -> void:
	for s in level.sectors:
		sector_img.set_pixel(s.index, 0, Color(s.floorheight, s.ceilingheight, s.lightlevel, 0.0))

## Llamar cada frame: sube alturas y luces de los sectores, anima texturas.
func update_frame(leveltime: int, t: float) -> void:
	_write_sectors(0.0)
	sector_tex.update(sector_img)
	var frame := leveltime / 8
	for a in anim_mats:
		a.mat.set_shader_parameter("albedo_tex", a.frames[frame % a.frames.size()])
		if a.get("liquid", false): a.mat.set_shader_parameter("emission_tex", a.frames[frame % a.frames.size()])
	for sm in scroll_mats:
		sm.mat.set_shader_parameter("scroll", Vector2(sm.side.xoff, 0.0))
	for m in liquid_mats:
		m.set_shader_parameter("time_anim", t)

func _material(name: String, kind: String, masked := false, scroll_side = null) -> ShaderMaterial:
	var key := "%s|%s|%s|%s" % [kind, name, masked, scroll_side != null]
	if scroll_side == null and materials.has(key): return materials[key]
	var m := ShaderMaterial.new()
	if name == SKY:
		m.shader = sky_shader
		var st := bank.get_tex(sky_name, "sky")
		m.set_shader_parameter("sky_tex", st.albedo)
		m.set_shader_parameter("sector_data", sector_tex)
		m.set_shader_parameter("world_scale", S)
		materials[key] = m
		return m
	var tx := bank.get_tex(name, kind)
	m.shader = world_shader
	m.set_shader_parameter("sector_data", sector_tex)
	m.set_shader_parameter("albedo_tex", tx.albedo)
	m.set_shader_parameter("world_scale", S)
	m.set_shader_parameter("glow", glow)
	m.set_shader_parameter("macro_tex", macro_tex)
	m.set_shader_parameter("tex_size", Vector2(tx.w, tx.h))
	if tx.get("rough"): m.set_shader_parameter("rough_tex", tx.rough); m.set_shader_parameter("has_rough", true)
	if tx.normal: m.set_shader_parameter("normal_tex", tx.normal); m.set_shader_parameter("has_normal", true)
	if tx.emission: m.set_shader_parameter("emission_tex", tx.emission); m.set_shader_parameter("has_emission", true)
	m.set_shader_parameter("masked", masked and tx.masked)
	if tx.liquid:
		m.set_shader_parameter("liquid", true); liquid_mats.append(m)
	if tx.frames.size() > 1: anim_mats.append({"mat": m, "frames": tx.frames, "liquid": tx.liquid})
	if scroll_side != null: scroll_mats.append({"mat": m, "side": scroll_side})
	else: materials[key] = m
	return m

# ------------------------------------------------------------------ construcción de mallas
class Batch:
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var tan := PackedFloat32Array()
	var uv := PackedVector2Array()
	var c0 := PackedFloat32Array()
	var c1 := PackedFloat32Array()
	var c2 := PackedFloat32Array()
	var idx := PackedInt32Array()
	func vert(p: Vector3, n: Vector3, t: Vector3, u: Vector2, a: Array, b: Array, hoff := 0.0) -> int:
		pos.append(p); nrm.append(n); tan.append_array([t.x, t.y, t.z, 1.0]); uv.append(u)
		c0.append_array(a); c1.append_array(b); c2.append_array([hoff, 0.0, 0.0, 0.0])
		return pos.size() - 1

func rebuild() -> void:
	if mesh_instance: mesh_instance.queue_free()
	anim_mats.clear(); scroll_mats.clear(); liquid_mats.clear(); materials.clear()
	var batches := {}     # material -> Batch
	var get_batch := func(m: ShaderMaterial) -> Batch:
		if not batches.has(m): batches[m] = Batch.new()
		return batches[m]
	# paredes
	for ln in level.lines:
		if ln.frontside == null: continue
		_line_side(ln, ln.frontside, ln.frontsector, ln.backsector, false, get_batch)
		if ln.backside != null and ln.backsector != null:
			_line_side(ln, ln.backside, ln.backsector, ln.frontsector, true, get_batch)
	# suelos y techos
	for p in level.polys:
		var sec = p.sector
		var pts: PackedVector2Array = p.pts
		if Level._area(pts) > 0:      # orientación común (horaria en coordenadas de DOOM)
			pts = pts.duplicate(); pts.reverse()
		for is_ceil in [false, true]:
			var pic: String = sec.ceilingpic if is_ceil else sec.floorpic
			var m := _material(pic, "flat")
			var b: Batch = get_batch.call(m)
			var tx := bank.get_tex(pic, "flat") if pic != SKY else {"w": 64.0, "h": 64.0}
			var base := b.pos.size()
			var n := Vector3(0, -1 if is_ceil else 1, 0)
			for v in pts:
				b.vert(Vector3(v.x * S, 0, -v.y * S), n, Vector3(1, 0, 0), Vector2(v.x / tx.w, -v.y / tx.h),
					[sec.index, 1.0 if is_ceil else 0.0, 0.0, 0.0], [0.0, sec.index, 0.0, 2.0 if is_ceil else 1.0])
			for k in range(1, pts.size() - 1):
				if is_ceil: b.idx.append_array([base, base + k + 1, base + k])
				else: b.idx.append_array([base, base + k, base + k + 1])
	var mesh := ArrayMesh.new()
	var fmt := Mesh.ARRAY_FORMAT_VERTEX | Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TANGENT | Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_INDEX \
		| Mesh.ARRAY_FORMAT_CUSTOM0 | Mesh.ARRAY_FORMAT_CUSTOM1 | Mesh.ARRAY_FORMAT_CUSTOM2 \
		| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) \
		| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)
	for m in batches:
		var b: Batch = batches[m]
		if b.idx.is_empty(): continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = b.pos; arr[Mesh.ARRAY_NORMAL] = b.nrm; arr[Mesh.ARRAY_TANGENT] = b.tan
		arr[Mesh.ARRAY_TEX_UV] = b.uv; arr[Mesh.ARRAY_CUSTOM0] = b.c0; arr[Mesh.ARRAY_CUSTOM1] = b.c1; arr[Mesh.ARRAY_CUSTOM2] = b.c2; arr[Mesh.ARRAY_INDEX] = b.idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, fmt)
		mesh.surface_set_material(mesh.get_surface_count() - 1, m)
	mesh_instance = MeshInstance3D.new()
	mesh_instance.mesh = mesh
	mesh_instance.extra_cull_margin = 16384.0   # las alturas reales las pone el shader
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh_instance)

## Un lado de una línea: pared media (una cara) o superior/inferior/media enmascarada (dos caras).
## Reglas de alineado vertical (pegging) de r_segs.c.
func _line_side(ln, sd, fs, bs, reverse: bool, get_batch: Callable) -> void:
	var a: Vector2 = ln.b if reverse else ln.a
	var b: Vector2 = ln.a if reverse else ln.b
	var contrast := -1.0 if a.y == b.y else (1.0 if a.x == b.x else 0.0)
	var length: float = ln.len
	var scroll_side = sd if ln.special == 48 and not reverse else null
	if bs == null:
		if sd.mid == "-" or sd.mid == "": return
		var tx := bank.get_tex(sd.mid, "wall")
		var vref := [fs.index, 0.0, sd.yoff + tx.h] if ln.flags & Level.ML_DONTPEGBOTTOM else [fs.index, 1.0, float(sd.yoff)]
		_quad(get_batch.call(_material(sd.mid, "wall", false, scroll_side)), a, b, length, sd, tx, [fs.index, 1.0], [fs.index, 0.0], vref, fs.index, contrast)
		return
	# superior
	var both_sky: bool = fs.ceilingpic == SKY and bs.ceilingpic == SKY
	if not both_sky and sd.top != "-" and sd.top != "":
		var tx := bank.get_tex(sd.top, "wall")
		var vref := [fs.index, 1.0, float(sd.yoff)] if ln.flags & Level.ML_DONTPEGTOP else [bs.index, 1.0, sd.yoff + tx.h]
		_quad(get_batch.call(_material(sd.top, "wall", false, scroll_side)), a, b, length, sd, tx, [fs.index, 1.0], [bs.index, 1.0], vref, fs.index, contrast)
	# inferior
	if sd.bottom != "-" and sd.bottom != "":
		var tx := bank.get_tex(sd.bottom, "wall")
		var vref := [fs.index, 1.0, float(sd.yoff)] if ln.flags & Level.ML_DONTPEGBOTTOM else [bs.index, 0.0, float(sd.yoff)]
		_quad(get_batch.call(_material(sd.bottom, "wall", false, scroll_side)), a, b, length, sd, tx, [bs.index, 0.0], [fs.index, 0.0], vref, fs.index, contrast)
	# media enmascarada (rejas, etc.): una sola altura de textura, sin repetir hacia arriba
	if sd.mid != "-" and sd.mid != "":
		var tx := bank.get_tex(sd.mid, "wall")
		var lowceil = fs if fs.ceilingheight <= bs.ceilingheight else bs
		var hifloor = fs if fs.floorheight >= bs.floorheight else bs
		var top_ref: Array; var bot_ref: Array; var vref: Array
		if ln.flags & Level.ML_DONTPEGBOTTOM:
			bot_ref = [hifloor.index, 0.0]; vref = [hifloor.index, 0.0, tx.h + sd.yoff]
			top_ref = [hifloor.index, 0.0, tx.h]
		else:
			top_ref = [lowceil.index, 1.0]; vref = [lowceil.index, 1.0, float(sd.yoff)]
			bot_ref = [lowceil.index, 1.0, -tx.h]
		_quad(get_batch.call(_material(sd.mid, "wall", true, scroll_side)), a, b, length, sd, tx, top_ref, bot_ref, vref, fs.index, contrast)

## Quad de pared. top/bot = [sector, 0 suelo | 1 techo, (desplazamiento opcional)]
func _quad(bt: Batch, a: Vector2, b: Vector2, length: float, sd, tx: Dictionary, top: Array, bot: Array, vref: Array, light_sec: int, contrast: float) -> void:
	var dir := (b - a) / maxf(length, 0.001)
	var n := Vector3(dir.y, 0, dir.x)           # normal a la derecha de a→b, en ejes de Godot (z = -y)
	var t := Vector3(dir.x, 0, -dir.y)
	var u0: float = sd.xoff / tx.w
	var u1: float = (sd.xoff + length) / tx.w
	var pa := Vector3(a.x * S, 0, -a.y * S)
	var pb := Vector3(b.x * S, 0, -b.y * S)
	var toff: float = top[2] if top.size() > 2 else 0.0
	var boff: float = bot[2] if bot.size() > 2 else 0.0
	var vr := [vref[0], vref[1]]
	var base := bt.pos.size()
	# CUSTOM0: sector y tipo de la altura + referencia de V; CUSTOM1: desplazamiento de V, luz, contraste, tipo;
	# CUSTOM2.x: desplazamiento fijo de la altura (paredes medias enmascaradas)
	bt.vert(pa, n, t, Vector2(u0, 0), [top[0], top[1], vr[0], vr[1]], [vref[2], light_sec, contrast, 0.0], toff)
	bt.vert(pb, n, t, Vector2(u1, 0), [top[0], top[1], vr[0], vr[1]], [vref[2], light_sec, contrast, 0.0], toff)
	bt.vert(pb, n, t, Vector2(u1, 0), [bot[0], bot[1], vr[0], vr[1]], [vref[2], light_sec, contrast, 0.0], boff)
	bt.vert(pa, n, t, Vector2(u0, 0), [bot[0], bot[1], vr[0], vr[1]], [vref[2], light_sec, contrast, 0.0], boff)
	bt.idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
