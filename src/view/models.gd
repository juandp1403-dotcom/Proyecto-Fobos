## Proyecto Fobos — modelos 3D procedurales (arte propio, sin assets de DOOM). GPL-2.0-or-later.
## Cada thing se identifica por su sprite de 4 letras (TROO = Imp, POSS = Zombi...). Para cambiar
## un modelo sin tocar código, pon mods/<mod>/models/TROO.glb (ver README); se le aplican las
## animaciones "idle", "walk", "attack", "pain" y "death" si las trae.
class_name Models
extends RefCounted

const S := 1.0 / 32.0
static var _mats := {}
static var model_shader: Shader = preload("res://shaders/model.gdshader")

static func mat(color: Color, glow := Color(0, 0, 0), glow_strength := 0.0, rough := 0.6, metal := 0.2) -> ShaderMaterial:
	var key := "%s|%s|%s|%s|%s" % [color, glow, glow_strength, rough, metal]
	if _mats.has(key): return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = model_shader
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("glow_color", glow)
	m.set_shader_parameter("glow_strength", glow_strength)
	m.set_shader_parameter("roughness", rough)
	m.set_shader_parameter("metallic", metal)
	_mats[key] = m
	return m

static func glow_mat(c: Color, strength := 3.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c * strength
	return m

# ------------------------------------------------------------------ piezas
# Las mallas se comparten entre todas las instancias (misma forma = mismo recurso en GPU).
static var _meshes := {}
static func _mesh(key: String, make: Callable) -> Mesh:
	if not _meshes.has(key): _meshes[key] = make.call()
	return _meshes[key]
static func _mi(parent: Node3D, mesh: Mesh, m: Material, pos: Vector3, rot := Vector3.ZERO, nm := "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if nm != "": mi.name = nm
	parent.add_child(mi)
	return mi
static func box(p: Node3D, sz: Vector3, m: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mesh := _mesh("b%s" % sz, func():
		var b := BoxMesh.new(); b.size = sz; return b)
	return _mi(p, mesh, m, pos, rot)
static func sph(p: Node3D, r: float, m: Material, pos: Vector3, scl := Vector3.ONE) -> MeshInstance3D:
	var mesh := _mesh("s%s" % r, func():
		var s := SphereMesh.new(); s.radius = r; s.height = r * 2; s.radial_segments = 16; s.rings = 8; return s)
	var mi := _mi(p, mesh, m, pos); mi.scale = scl
	return mi
static func cap(p: Node3D, r: float, h: float, m: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mesh := _mesh("c%s|%s" % [r, h], func():
		var c := CapsuleMesh.new(); c.radius = r; c.height = maxf(h, r * 2.01); c.radial_segments = 12; c.rings = 4; return c)
	return _mi(p, mesh, m, pos, rot)
static func cyl(p: Node3D, rt: float, rb: float, h: float, m: Material, pos: Vector3, rot := Vector3.ZERO, seg := 16) -> MeshInstance3D:
	var mesh := _mesh("y%s|%s|%s|%s" % [rt, rb, h, seg], func():
		var c := CylinderMesh.new(); c.top_radius = rt; c.bottom_radius = rb; c.height = h; c.radial_segments = seg; c.rings = 1; return c)
	return _mi(p, mesh, m, pos, rot)
## Pincho/garra/cuerno: cono de pocas caras.
static func spike(p: Node3D, r: float, h: float, m: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	return cyl(p, 0.0, r, h, m, pos, rot, 6)
## Caja con bordes redondeados (radio r): las aristas captan la luz y se lee como pieza fabricada.
static func rbox(p: Node3D, sz: Vector3, r: float, m: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mesh := _mesh("rb%s|%s" % [sz, r], func(): return _rounded_box_mesh(sz, r, 3))
	return _mi(p, mesh, m, pos, rot)

## Pieza de revolución: perfil [(radio, altura)...] de abajo arriba girado alrededor del eje Y.
## Las esquinas de más de 40° quedan marcadas; el resto se suaviza.
static func lathe(p: Node3D, key: String, profile: PackedVector2Array, m: Material, pos: Vector3, rot := Vector3.ZERO, seg := 20) -> MeshInstance3D:
	var mesh := _mesh("la%s|%d" % [key, seg], func(): return _lathe_mesh(profile, seg))
	return _mi(p, mesh, m, pos, rot)

## Anillo (toro) acostado en el plano XZ.
static func ring(p: Node3D, r_in: float, r_out: float, m: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mesh := _mesh("to%s|%s" % [r_in, r_out], func():
		var t := TorusMesh.new(); t.inner_radius = r_in; t.outer_radius = r_out; t.rings = 24; t.ring_segments = 8; return t)
	return _mi(p, mesh, m, pos, rot)

static func _rounded_box_mesh(sz: Vector3, r: float, m: int) -> ArrayMesh:
	var h := sz * 0.5
	r = minf(r, minf(h.x, minf(h.y, h.z)) * 0.98)
	var inner := h - Vector3.ONE * r
	# coordenadas por eje: m pasos en cada curva y el tramo plano en medio
	var axis := func(hh: float) -> PackedFloat32Array:
		var a := PackedFloat32Array()
		for i in m + 1: a.append(-hh + r * (1.0 - cos(PI * 0.5 * i / m)))
		for i in m + 1: a.append(hh - r + r * sin(PI * 0.5 * i / m))
		return a
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# caras: [eje normal, signo, eje u, eje v]
	for f in [[0, 1, 2, 1], [0, -1, 2, 1], [1, 1, 0, 2], [1, -1, 0, 2], [2, 1, 0, 1], [2, -1, 0, 1]]:
		var n_ax: int = f[0]; var sg: float = f[1]; var u_ax: int = f[2]; var v_ax: int = f[3]
		var us: PackedFloat32Array = axis.call(h[u_ax])
		var vs: PackedFloat32Array = axis.call(h[v_ax])
		var grid := []
		for i in us.size():
			var row := []
			for j in vs.size():
				var c := Vector3.ZERO
				c[n_ax] = h[n_ax] * sg; c[u_ax] = us[i]; c[v_ax] = vs[j]
				var q := c.clamp(-inner, inner)
				var nrm := (c - q).normalized()
				row.append([q + nrm * r, nrm])
			grid.append(row)
		var out := Vector3.ZERO; out[n_ax] = sg
		for i in us.size() - 1:
			for j in vs.size() - 1:
				var a: Array = grid[i][j]; var b: Array = grid[i + 1][j]; var c2: Array = grid[i + 1][j + 1]; var d: Array = grid[i][j + 1]
				var tris := [[a, b, c2], [a, c2, d]]
				if (b[0] - a[0]).cross(c2[0] - a[0]).dot(out) > 0.0: tris = [[a, c2, b], [a, d, c2]]
				for t in tris:
					for v in t:
						st.set_normal(v[1])
						st.set_uv(Vector2(v[0][u_ax], v[0][v_ax]) * 2.0)
						st.add_vertex(v[0])
	return st.commit()

static func _lathe_mesh(profile: PackedVector2Array, seg: int) -> ArrayMesh:
	var n := profile.size()
	# normal 2D de cada tramo (hacia fuera) y normal por punto con pliegue a más de 40°
	var seg_n := []
	for i in n - 1:
		var d := profile[i + 1] - profile[i]
		seg_n.append(Vector2(d.y, -d.x).normalized() if d.length() > 0.00001 else Vector2(1, 0))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n - 1:
		var p0 := profile[i]; var p1 := profile[i + 1]
		var n0: Vector2 = seg_n[i]; var n1: Vector2 = seg_n[i]
		if i > 0 and (seg_n[i - 1] as Vector2).dot(seg_n[i]) > 0.77: n0 = ((seg_n[i - 1] as Vector2) + seg_n[i]).normalized()
		if i < n - 2 and (seg_n[i + 1] as Vector2).dot(seg_n[i]) > 0.77: n1 = ((seg_n[i + 1] as Vector2) + seg_n[i]).normalized()
		for k in seg:
			var a0 := TAU * k / seg; var a1 := TAU * (k + 1) / seg
			var c0 := Vector2(cos(a0), sin(a0)); var c1 := Vector2(cos(a1), sin(a1))
			var v00 := Vector3(c0.x * p0.x, p0.y, c0.y * p0.x); var v01 := Vector3(c1.x * p0.x, p0.y, c1.y * p0.x)
			var v10 := Vector3(c0.x * p1.x, p1.y, c0.y * p1.x); var v11 := Vector3(c1.x * p1.x, p1.y, c1.y * p1.x)
			var m00 := Vector3(c0.x * n0.x, n0.y, c0.y * n0.x); var m01 := Vector3(c1.x * n0.x, n0.y, c1.y * n0.x)
			var m10 := Vector3(c0.x * n1.x, n1.y, c0.y * n1.x); var m11 := Vector3(c1.x * n1.x, n1.y, c1.y * n1.x)
			for t in [[v00, m00, v11, m11, v10, m10], [v00, m00, v01, m01, v11, m11]]:   # sentido horario = cara frontal en Godot
				for q in 3:
					st.set_normal(t[q * 2 + 1]); st.set_uv(Vector2(float(k) / seg, p0.y)); st.add_vertex(t[q * 2])
	return st.commit()

# ------------------------------------------------------------------ fusión de piezas
## Las piezas de un modelo son decenas de MeshInstance3D: cada una cuesta un objeto que el renderizador
## recorre y cuya transformada se propaga al moverse. merge_parts() junta, bajo cada articulación, las
## piezas fijas sin nombre propio (las de nombre, como "flash" o "chain", las usa la animación) en una
## sola malla con una superficie por material. La malla fusionada se guarda por `key` (el sprite):
## todos los modelos de un mismo sprite son iguales y la comparten.
static var _merged := {}
static func merge_parts(root: Node3D, key: String) -> void:
	_merge_node(root, root, key)

static func _merge_node(root: Node3D, n: Node3D, key: String) -> void:
	var parts: Array[MeshInstance3D] = []
	for c in n.get_children():
		if c is MeshInstance3D and str(c.name).begins_with("@") and c.visible and c.get_child_count() == 0 \
				and c.mesh != null and c.material_override != null:
			parts.append(c)
		elif c is Node3D:
			_merge_node(root, c, key)
	if parts.size() < 2: return
	var ck := key + "|" + str(root.get_path_to(n))
	if not _merged.has(ck) or _merged[ck].count != parts.size():
		_merged[ck] = _bake(parts)
	var baked: Dictionary = _merged[ck]
	for p in parts:
		n.remove_child(p); p.free()
	var mi := MeshInstance3D.new()
	mi.name = "merged"
	mi.mesh = baked.mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in baked.mats.size(): mi.set_surface_override_material(i, baked.mats[i])
	n.add_child(mi)

static var baked_shader: Shader = preload("res://shaders/model_baked.gdshader")
static var _baked_mat: ShaderMaterial

## Junta las piezas en una malla. Las de material de modelo (model.gdshader) van todas a UNA superficie
## con su material escrito en los vértices (model_baked.gdshader): una sola llamada de dibujo. Las demás
## (luces sin sombreado) quedan en una superficie por material.
static func _bake(parts: Array[MeshInstance3D]) -> Dictionary:
	var groups := {}          # material (o "baked") -> [[malla, transformada, material], ...]
	for p in parts:
		var m: Material = p.material_override
		var k = "baked" if m is ShaderMaterial and (m as ShaderMaterial).shader == model_shader else m
		if not groups.has(k): groups[k] = []
		groups[k].append([p.mesh, p.transform, m])
	if _baked_mat == null:
		_baked_mat = ShaderMaterial.new(); _baked_mat.shader = baked_shader
	var out := ArrayMesh.new()
	var mats := []
	for k in groups:
		var baked: bool = k is String
		var verts := PackedVector3Array(); var norms := PackedVector3Array(); var uvs := PackedVector2Array()
		var c0 := PackedFloat32Array(); var c1 := PackedFloat32Array(); var c2 := PackedFloat32Array()
		var idx := PackedInt32Array()
		for g in groups[k]:
			var mesh: Mesh = g[0]; var xf: Transform3D = g[1]
			var nb := xf.basis.inverse().transposed()      # las normales con escala no uniforme
			var pm := _material_params(g[2]) if baked else PackedFloat32Array()
			for s in mesh.get_surface_count():
				var a := mesh.surface_get_arrays(s)
				var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
				var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL] if a[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
				var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
				var base := verts.size()
				for i in v.size():
					verts.append(xf * v[i])
					norms.append((nb * nn[i]).normalized() if i < nn.size() else Vector3.UP)
					uvs.append(uv[i] if i < uv.size() else Vector2.ZERO)
					if baked:
						c0.append_array(pm.slice(0, 4)); c1.append_array(pm.slice(4, 8)); c2.append_array(pm.slice(8, 12))
				if a[Mesh.ARRAY_INDEX] != null:
					for i: int in a[Mesh.ARRAY_INDEX]: idx.append(base + i)
				else:
					for i in v.size(): idx.append(base + i)
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts; arr[Mesh.ARRAY_NORMAL] = norms; arr[Mesh.ARRAY_TEX_UV] = uvs; arr[Mesh.ARRAY_INDEX] = idx
		var flags := 0
		if baked:
			arr[Mesh.ARRAY_CUSTOM0] = c0; arr[Mesh.ARRAY_CUSTOM1] = c1; arr[Mesh.ARRAY_CUSTOM2] = c2
			flags = (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) 				| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) 				| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
		mats.append(_baked_mat if baked else k)
	return {"mesh": out, "mats": mats, "count": parts.size()}

## Parámetros de un material de modelo, ya en espacio lineal (los uniform "source_color" se convierten
## al usarse; en los vértices hay que hacerlo antes): color+rugosidad, brillo+metalicidad, contorno.
static func _material_params(m: ShaderMaterial) -> PackedFloat32Array:
	var col: Color = m.get_shader_parameter("color") if m.get_shader_parameter("color") != null else Color(0.6, 0.6, 0.6)
	var glow: Color = m.get_shader_parameter("glow_color") if m.get_shader_parameter("glow_color") != null else Color(0, 0, 0)
	var gs: float = m.get_shader_parameter("glow_strength") if m.get_shader_parameter("glow_strength") != null else 0.0
	var rough: float = m.get_shader_parameter("roughness") if m.get_shader_parameter("roughness") != null else 0.6
	var metal: float = m.get_shader_parameter("metallic") if m.get_shader_parameter("metallic") != null else 0.2
	var rim: Color = m.get_shader_parameter("rim_color") if m.get_shader_parameter("rim_color") != null else Color(1.0, 0.42, 0.22)
	var rs: float = m.get_shader_parameter("rim_strength") if m.get_shader_parameter("rim_strength") != null else 0.45
	var cl := col.srgb_to_linear(); var gl := glow.srgb_to_linear(); var rl := rim.srgb_to_linear()
	return PackedFloat32Array([cl.r, cl.g, cl.b, rough, gl.r * gs, gl.g * gs, gl.b * gs, metal, rl.r, rl.g, rl.b, rs])

static func joint(p: Node3D, nm: String, pos: Vector3) -> Node3D:
	var n := Node3D.new(); n.name = nm; n.position = pos
	p.add_child(n)
	return n
static func eyes(head: Node3D, c: Color, y: float, z: float, dx := 0.055, r := 0.028) -> void:
	var me := mat(c, c, 6.0)
	sph(head, r, me, Vector3(-dx, y, z), Vector3(1.3, 0.7, 0.6)); sph(head, r, me, Vector3(dx, y, z), Vector3(1.3, 0.7, 0.6))

# ------------------------------------------------------------------ fábrica
## Devuelve un Node3D con meta "kind" o null si no hay modelo para ese sprite.
static func build(spr: String) -> Node3D:
	match spr:
		"POSS": return humanoid(Color(0.26, 0.27, 0.17), Color(0.42, 0.44, 0.36), "rifle", false)
		"SPOS": return humanoid(Color(0.13, 0.13, 0.14), Color(0.4, 0.41, 0.35), "shotgun", true)
		"CPOS": return humanoid(Color(0.32, 0.08, 0.06), Color(0.4, 0.4, 0.34), "chaingun", true)
		"SSWV": return humanoid(Color(0.15, 0.2, 0.4), Color(0.75, 0.6, 0.5), "rifle", true)
		"PLAY": return humanoid(Color(0.2, 0.45, 0.18), Color(0.7, 0.55, 0.45), "rifle", true)
		"TROO": return imp()
		"SARG": return demon(false)
		"BOSS": return baron(Color(0.42, 0.14, 0.08))
		"BOS2": return baron(Color(0.42, 0.32, 0.2))
		"SKUL": return lost_soul()
		"HEAD": return caco(Color(0.75, 0.12, 0.1))
		"PAIN": return caco(Color(0.55, 0.38, 0.25))
		"CYBR": return big_brute(Color(0.45, 0.3, 0.2), 110)
		"SPID": return spider()
		"BAR1", "BEXP": return barrel()
		"BAL1": return orb(Color(1.0, 0.45, 0.1), 6)
		"BAL2": return orb(Color(1.0, 0.2, 0.6), 7)
		"BAL7": return orb(Color(0.3, 1.0, 0.3), 7)
		"PLSS", "PLSE": return orb(Color(0.3, 0.6, 1.0), 5)
		"APLS", "APBX": return orb(Color(0.4, 1.0, 0.3), 5)
		"BFS1", "BFE1": return orb(Color(0.3, 1.0, 0.3), 12)
		"MANF": return orb(Color(1.0, 0.5, 0.2), 8)
		"MISL": return rocket()
		"FATB": return orb(Color(1.0, 0.6, 0.2), 6)
	return item(spr)

# ------------------------------------------------------------------ humanoides (zombis, sargentos)
## Marine poseído: cuerpo anguloso y encorvado, cara podrida gris verdosa con cuencas hundidas y
## pupilas rojas, armadura gastada y manchada de sangre, arma sujeta a la cadera. Nodos fijos:
## hips/torso/head/arm_*/fore_*/leg_*/shin_*/gun/flash (los usa la animación).
static func humanoid(armor: Color, skin: Color, gun: String, helmet: bool) -> Node3D:
	var r := Node3D.new(); r.set_meta("kind", "humanoid")
	r.set_meta("pose", {"hip_y": 0.77, "hunch": -0.22, "head": 0.18, "arm": Vector3(0.35, 0, 0.1), "fore": 1.2, "knee": 0.3})
	var ma := mat(armor, Color(), 0.0, 0.45, 0.45)
	var ma2 := mat(armor.darkened(0.45), Color(), 0.0, 0.55, 0.35)
	var ms := mat(skin, Color(), 0.0, 0.5, 0.0)
	var msd := mat(skin.darkened(0.5), Color(), 0.0, 0.7, 0.0)
	var mdark := mat(Color(0.06, 0.06, 0.07), Color(), 0.0, 0.35, 0.75)
	var mleather := mat(Color(0.14, 0.1, 0.07), Color(), 0.0, 0.8, 0.0)
	var mblood := mat(Color(0.28, 0.02, 0.015), Color(), 0.0, 0.2, 0.0)
	var hips := joint(r, "hips", Vector3(0, 0.82, 0))
	box(hips, Vector3(0.36, 0.16, 0.22), ma2, Vector3(0, -0.02, 0))
	var torso := joint(hips, "torso", Vector3(0, 0.05, 0))
	cyl(torso, 0.27, 0.18, 0.56, ma2, Vector3(0, 0.3, 0), Vector3.ZERO, 6).scale = Vector3(1, 1, 0.62)  # tronco en V
	box(torso, Vector3(0.44, 0.24, 0.3), ma, Vector3(0, 0.43, -0.02), Vector3(0.1, 0, 0))              # placa pectoral
	box(torso, Vector3(0.3, 0.12, 0.27), ma, Vector3(0, 0.22, -0.01))                                    # placa abdominal
	box(torso, Vector3(0.13, 0.17, 0.04), mblood, Vector3(0.09, 0.3, -0.16), Vector3(0, 0, 0.3))        # herida
	box(torso, Vector3(0.06, 0.12, 0.04), mblood, Vector3(-0.12, 0.45, -0.17))
	box(torso, Vector3(0.4, 0.08, 0.28), mleather, Vector3(0, 0.07, 0))                                  # cinturón
	for k in 3: box(torso, Vector3(0.07, 0.11, 0.06), mleather, Vector3(-0.14 + k * 0.14, 0.07, -0.16))
	box(torso, Vector3(0.28, 0.32, 0.12), ma2, Vector3(0, 0.36, 0.18))                                   # mochila
	cyl(torso, 0.06, 0.07, 0.1, msd, Vector3(0, 0.6, -0.02), Vector3.ZERO, 6)                            # cuello
	var head := joint(torso, "head", Vector3(0, 0.66, -0.03))
	sph(head, 0.105, ms, Vector3(0, 0.07, 0), Vector3(0.92, 1.18, 1.02))                              # cráneo
	box(head, Vector3(0.15, 0.035, 0.05), msd, Vector3(0, 0.1, -0.085))                                 # ceja
	box(head, Vector3(0.05, 0.03, 0.03), mat(Color(0.02, 0.01, 0.01)), Vector3(-0.04, 0.075, -0.093))   # cuencas
	box(head, Vector3(0.05, 0.03, 0.03), mat(Color(0.02, 0.01, 0.01)), Vector3(0.04, 0.075, -0.093))
	eyes(head, Color(1, 0.08, 0.02), 0.075, -0.1, 0.04, 0.016)
	box(head, Vector3(0.12, 0.07, 0.1), msd, Vector3(0, -0.01, -0.045))                                 # mandíbula
	box(head, Vector3(0.07, 0.02, 0.02), mblood, Vector3(0, 0.01, -0.1))                                # boca
	box(head, Vector3(0.05, 0.06, 0.02), mblood, Vector3(0.02, -0.03, -0.095))
	if helmet:
		sph(head, 0.135, ma, Vector3(0, 0.12, 0.01), Vector3(1.05, 0.72, 1.12))
		box(head, Vector3(0.21, 0.025, 0.08), ma2, Vector3(0, 0.12, -0.1))
		box(head, Vector3(0.04, 0.1, 0.1), ma2, Vector3(-0.13, 0.06, 0)); box(head, Vector3(0.04, 0.1, 0.1), ma2, Vector3(0.13, 0.06, 0))
	else:
		sph(head, 0.11, mat(Color(0.05, 0.04, 0.03)), Vector3(0, 0.12, 0.015), Vector3(0.95, 0.65, 1.0))
	for side in [-1, 1]:
		var sn := "l" if side < 0 else "r"
		var sh := joint(torso, "arm_" + sn, Vector3(0.29 * side, 0.52, 0))
		box(sh, Vector3(0.13, 0.08, 0.19), ma, Vector3(0.03 * side, 0.02, 0), Vector3(0, 0, 0.45 * side))  # hombrera
		cyl(sh, 0.075, 0.058, 0.33, ma2, Vector3(0, -0.15, 0), Vector3.ZERO, 7)
		var fa := joint(sh, "fore_" + sn, Vector3(0, -0.31, 0))
		sph(fa, 0.06, ma2, Vector3.ZERO)
		cyl(fa, 0.065, 0.05, 0.28, ma, Vector3(0, -0.14, 0), Vector3.ZERO, 7)                              # brazal
		box(fa, Vector3(0.08, 0.08, 0.1), mleather, Vector3(0, -0.3, 0))                                   # guante
		var leg := joint(hips, "leg_" + sn, Vector3(0.12 * side, -0.02, 0))
		cyl(leg, 0.1, 0.075, 0.42, ma2, Vector3(0, -0.2, 0), Vector3.ZERO, 7)
		box(leg, Vector3(0.09, 0.14, 0.08), ma, Vector3(0.07 * side, -0.16, 0))
		var shin := joint(leg, "shin_" + sn, Vector3(0, -0.4, 0))
		box(shin, Vector3(0.12, 0.12, 0.08), ma, Vector3(0, 0.0, -0.06))                                   # rodillera
		cyl(shin, 0.075, 0.06, 0.4, mdark, Vector3(0, -0.19, 0), Vector3.ZERO, 7)
		box(shin, Vector3(0.13, 0.09, 0.26), mdark, Vector3(0, -0.38, -0.05))                              # bota
	# arma: el nodo "gun" sigue la dirección del antebrazo (cañón hacia la mano)
	var g := joint(torso.get_node("arm_r/fore_r"), "gun", Vector3(-0.04, -0.3, 0.0))
	g.rotation.x = -PI / 2
	var mwood := mat(Color(0.22, 0.13, 0.07), Color(), 0.0, 0.7, 0.0)
	match gun:
		"shotgun":
			box(g, Vector3(0.06, 0.07, 0.72), mdark, Vector3(0, 0.03, -0.22)); cyl(g, 0.032, 0.032, 0.28, mwood, Vector3(0, -0.02, -0.3), Vector3(PI / 2, 0, 0), 8)
			box(g, Vector3(0.07, 0.11, 0.28), mwood, Vector3(0, 0.0, 0.2))
		"chaingun":
			for k in 4: cyl(g, 0.02, 0.02, 0.6, mdark, Vector3(cos(k * PI / 2) * 0.04, 0.04 + sin(k * PI / 2) * 0.04, -0.3), Vector3(PI / 2, 0, 0), 6)
			box(g, Vector3(0.16, 0.16, 0.26), mdark, Vector3(0, 0.04, 0.08)); box(g, Vector3(0.12, 0.1, 0.18), mat(Color(0.45, 0.36, 0.15), Color(), 0.0, 0.3, 0.8), Vector3(-0.12, 0.0, 0.06))
		"none":
			pass
		_:
			box(g, Vector3(0.06, 0.09, 0.55), mdark, Vector3(0, 0.03, -0.16)); box(g, Vector3(0.05, 0.15, 0.07), mdark, Vector3(0, -0.06, -0.05))
			box(g, Vector3(0.04, 0.05, 0.2), mdark, Vector3(0, 0.09, -0.13)); box(g, Vector3(0.06, 0.1, 0.18), mwood, Vector3(0, 0.0, 0.17))
	var flash := sph(g, 0.09, glow_mat(Color(1, 0.75, 0.3), 4.0), Vector3(0, 0.03, -0.6))
	flash.name = "flash"; flash.visible = false
	return r

# ------------------------------------------------------------------ Imp
## Delgado, nervudo y encorvado: brazos largos con garras, espinas óseas en hombros, espalda y
## antebrazos, cabeza hundida entre los hombros con la boca abierta y ojos naranjas pequeños.
static func imp() -> Node3D:
	var r := Node3D.new(); r.set_meta("kind", "humanoid"); r.set_meta("claws", true)
	r.set_meta("pose", {"hip_y": 0.74, "hunch": -0.4, "head": 0.3, "arm": Vector3(0.3, 0, 0.22), "fore": 0.55, "knee": 0.42})
	var mb := mat(Color(0.3, 0.19, 0.12), Color(), 0.0, 0.55, 0.0)
	var mb2 := mat(Color(0.17, 0.1, 0.07), Color(), 0.0, 0.6, 0.0)
	var mbone := mat(Color(0.7, 0.64, 0.5), Color(), 0.0, 0.4, 0.0)
	var mmouth := mat(Color(0.16, 0.01, 0.01), Color(0.5, 0.06, 0.0), 0.8)
	var hips := joint(r, "hips", Vector3(0, 0.76, 0))
	cyl(hips, 0.17, 0.13, 0.16, mb2, Vector3(0, -0.03, 0), Vector3.ZERO, 7).scale = Vector3(1, 1, 0.7)
	var torso := joint(hips, "torso", Vector3(0, 0.05, 0))
	cyl(torso, 0.25, 0.14, 0.58, mb, Vector3(0, 0.3, 0), Vector3.ZERO, 7).scale = Vector3(1, 1, 0.68)   # torso en V, cintura estrecha
	for side in [-1, 1]:
		sph(torso, 0.1, mb2, Vector3(0.1 * side, 0.45, -0.12), Vector3(1.2, 0.8, 0.5))                 # pectorales
		sph(torso, 0.13, mb, Vector3(0.2 * side, 0.56, 0.04), Vector3(1.0, 0.8, 1.0))                  # trapecios
		for k in 3: spike(torso, 0.035, 0.18 + k * 0.03, mbone, Vector3((0.2 + k * 0.05) * side, 0.6 + k * 0.02, 0.06 - k * 0.04), Vector3(-0.2, 0, -1.0 * side))
	for i in 3: box(torso, Vector3(0.16, 0.04, 0.03), mb2, Vector3(0, 0.12 + i * 0.07, -0.1))          # abdominales
	for i in 7: spike(torso, 0.035, 0.12 + (i % 3) * 0.04, mbone, Vector3(0, 0.1 + i * 0.075, 0.13), Vector3(1.1, 0, 0))
	var head := joint(torso, "head", Vector3(0, 0.6, -0.08))
	sph(head, 0.115, mb, Vector3(0, 0.04, 0), Vector3(1.0, 0.95, 1.15))
	box(head, Vector3(0.19, 0.045, 0.07), mb2, Vector3(0, 0.08, -0.1), Vector3(0.3, 0, 0))             # ceja prominente
	eyes(head, Color(1, 0.5, 0.02), 0.05, -0.115, 0.045, 0.014)
	var jawn := joint(head, "jaw", Vector3(0, -0.02, -0.02))
	jawn.rotation.x = -0.35
	box(jawn, Vector3(0.14, 0.04, 0.12), mb2, Vector3(0, -0.04, -0.06))
	box(head, Vector3(0.13, 0.06, 0.06), mmouth, Vector3(0, -0.03, -0.1))
	for k in 6:
		spike(head, 0.01, 0.045, mbone, Vector3(-0.05 + k * 0.02, -0.01, -0.12), Vector3(PI, 0, 0))
		spike(jawn, 0.01, 0.04, mbone, Vector3(-0.05 + k * 0.02, -0.02, -0.11))
	for side in [-1, 1]:
		var sn := "l" if side < 0 else "r"
		spike(head, 0.025, 0.11, mbone, Vector3(0.08 * side, 0.1, 0.05), Vector3(0.9, 0, -0.5 * side))
		var sh := joint(torso, "arm_" + sn, Vector3(0.28 * side, 0.52, 0))
		cyl(sh, 0.075, 0.05, 0.42, mb, Vector3(0, -0.2, 0), Vector3.ZERO, 7)
		var fa := joint(sh, "fore_" + sn, Vector3(0, -0.4, 0))
		sph(fa, 0.05, mb2, Vector3.ZERO)
		cyl(fa, 0.06, 0.04, 0.38, mb2, Vector3(0, -0.18, 0), Vector3.ZERO, 7)
		for k in 2: spike(fa, 0.025, 0.12, mbone, Vector3(0.04 * side, -0.08 - k * 0.12, 0.04), Vector3(-1.3, 0, 0))
		box(fa, Vector3(0.09, 0.07, 0.09), mb2, Vector3(0, -0.39, -0.01))                                  # mano
		for k in 4: spike(fa, 0.016, 0.16, mbone, Vector3((k - 1.5) * 0.026, -0.49, -0.03), Vector3(0.35, 0, 0))   # garras
		var leg := joint(hips, "leg_" + sn, Vector3(0.12 * side, -0.02, 0))
		cyl(leg, 0.11, 0.07, 0.44, mb, Vector3(0, -0.2, 0), Vector3.ZERO, 7)
		var shin := joint(leg, "shin_" + sn, Vector3(0, -0.4, 0))
		cyl(shin, 0.07, 0.045, 0.4, mb, Vector3(0, -0.18, 0), Vector3.ZERO, 7)
		spike(shin, 0.03, 0.12, mbone, Vector3(0, -0.02, 0.06), Vector3(1.6, 0, 0))                        # espolón
		for k in 3: spike(shin, 0.018, 0.12, mbone, Vector3((k - 1) * 0.04, -0.38, -0.07), Vector3(PI / 2, 0, 0))
	var ball := sph(torso.get_node("arm_r/fore_r"), 0.12, glow_mat(Color(1, 0.45, 0.1), 4.0), Vector3(0, -0.5, -0.05))
	ball.name = "flash"; ball.visible = false
	return r

# ------------------------------------------------------------------ Demonio / Espectro
## Bestia de carne viva: cuerpo bajo y pesado con jorobas musculares, piel rojo oscuro con venas,
## cabeza enorme casi toda boca, colmillos en dos filas, patas delanteras gruesas con garras.
## Nodos: body/head/jaw/leg_xx.
static func demon(_spectre: bool) -> Node3D:
	var r := Node3D.new(); r.set_meta("kind", "beast")
	var mp := mat(Color(0.5, 0.2, 0.2), Color(), 0.0, 0.35, 0.0)
	var mp2 := mat(Color(0.3, 0.09, 0.09), Color(), 0.0, 0.45, 0.0)
	var mvein := mat(Color(0.18, 0.03, 0.05), Color(), 0.0, 0.3, 0.0)
	var mgum := mat(Color(0.2, 0.02, 0.02), Color(0.45, 0.04, 0.0), 0.7)
	var mt := mat(Color(0.78, 0.72, 0.55), Color(), 0.0, 0.3, 0.0)
	var mhoof := mat(Color(0.08, 0.06, 0.06), Color(), 0.0, 0.4, 0.3)
	var body := joint(r, "body", Vector3(0, 0.75, 0))
	box(body, Vector3(0.62, 0.52, 0.8), mp2, Vector3(0, 0.0, 0.1))
	sph(body, 0.42, mp, Vector3(0, 0.12, -0.12), Vector3(1.15, 0.9, 0.9))         # hombros
	sph(body, 0.3, mp, Vector3(0, 0.08, 0.32), Vector3(1.0, 0.8, 1.0))            # cuartos traseros
	for side in [-1, 1]:
		sph(body, 0.2, mp, Vector3(0.24 * side, 0.22, -0.2), Vector3(1.0, 0.9, 1.2))  # deltoides
		for k in 3: box(body, Vector3(0.02, 0.24, 0.02), mvein, Vector3(0.3 * side, 0.08, -0.18 + k * 0.16), Vector3(0.4 * (k - 1), 0, 0.2 * side))
	for i in 6: spike(body, 0.04, 0.12, mt, Vector3(0, 0.45 - i * 0.025, -0.15 + i * 0.1), Vector3(0.5, 0, 0))   # cresta
	var head := joint(body, "head", Vector3(0, 0.2, -0.45))
	sph(head, 0.27, mp, Vector3(0, 0.1, 0.02), Vector3(1.0, 0.72, 1.0))                          # cráneo
	box(head, Vector3(0.42, 0.16, 0.3), mp, Vector3(0, 0.02, -0.16), Vector3(-0.15, 0, 0))       # hocico
	box(head, Vector3(0.12, 0.05, 0.06), mvein, Vector3(0, 0.1, -0.3))                           # fosas nasales
	box(head, Vector3(0.52, 0.08, 0.22), mp2, Vector3(0, 0.2, -0.1), Vector3(0.25, 0, 0))       # ceño
	eyes(head, Color(1, 0.7, 0.05), 0.15, -0.2, 0.15, 0.018)
	box(head, Vector3(0.46, 0.06, 0.36), mgum, Vector3(0, -0.07, -0.12))                          # paladar
	var jaw := joint(head, "jaw", Vector3(0, -0.06, 0.05))
	box(jaw, Vector3(0.52, 0.13, 0.46), mp2, Vector3(0, -0.08, -0.17))
	box(jaw, Vector3(0.44, 0.04, 0.38), mgum, Vector3(0, -0.01, -0.17))
	for i in 8:
		var x := -0.21 + i * 0.06; var big := 1.8 if i == 0 or i == 7 else 1.0
		spike(head, 0.022, 0.09 * big, mt, Vector3(x, -0.12, -0.29), Vector3(PI, 0, 0))
		spike(jaw, 0.022, 0.08 * big, mt, Vector3(x, 0.03, -0.37))
	for side in [-1, 1]:
		for k in 3: spike(head, 0.018, 0.08, mt, Vector3(0.23 * side, -0.12, -0.2 + k * 0.08), Vector3(PI, 0, 0))
		spike(head, 0.045, 0.2, mt, Vector3(0.2 * side, 0.22, 0.05), Vector3(-0.9, 0, -0.5 * side))   # cuernos hacia atrás
	for side in [-1, 1]:
		for fb in [-1, 1]:
			var front: bool = fb < 0
			var leg := joint(body, "leg_%s%s" % ["l" if side < 0 else "r", "f" if front else "b"], Vector3(0.3 * side, -0.12, 0.32 * fb))
			cyl(leg, 0.14 if front else 0.12, 0.08, 0.5, mp if front else mp2, Vector3(0, -0.22, 0), Vector3.ZERO, 7)
			box(leg, Vector3(0.17, 0.09, 0.2), mhoof, Vector3(0, -0.53, -0.04))
			for k in 3: spike(leg, 0.018, 0.09, mt, Vector3((k - 1) * 0.05, -0.55, -0.15), Vector3(-PI / 2, 0, 0))
	return r

# ------------------------------------------------------------------ Barón / Caballero
## Coloso con torso desnudo y musculado, piel rojiza, cuernos grandes curvados, patas de cabra.
static func baron(skin: Color) -> Node3D:
	var r := humanoid(skin, skin.lightened(0.08), "none", false)
	r.scale = Vector3(1.18, 1.18, 1.18)
	r.set_meta("pose", {"hip_y": 0.78, "hunch": -0.18, "head": 0.15, "arm": Vector3(0.25, 0, 0.25), "fore": 0.6, "knee": 0.35})
	var head: Node3D = r.get_node("hips/torso/head")
	var mh := mat(Color(0.68, 0.62, 0.48), Color(), 0.0, 0.4, 0.0)
	for side in [-1, 1]:
		spike(head, 0.04, 0.22, mh, Vector3(0.1 * side, 0.16, 0.0), Vector3(-0.3, 0, -0.9 * side))
		spike(head, 0.03, 0.16, mh, Vector3(0.22 * side, 0.27, -0.02), Vector3(0.2, 0, -0.1 * side))
		var shin: Node3D = r.get_node("hips/leg_%s/shin_%s" % ["l" if side < 0 else "r", "l" if side < 0 else "r"])
		sph(shin, 0.09, mat(skin.darkened(0.5), Color(), 0.0, 0.9, 0.0), Vector3(0, -0.18, 0.02), Vector3(1, 2.2, 1))   # pelaje
	var torso: Node3D = r.get_node("hips/torso")
	for side in [-1, 1]: box(torso, Vector3(0.2, 0.14, 0.06), mat(skin, Color(), 0.0, 0.4, 0.0), Vector3(0.11 * side, 0.45, -0.17), Vector3(0.15, 0, 0.12 * side))
	var g: Node3D = r.get_node("hips/torso/arm_r/fore_r/gun")
	var f: MeshInstance3D = g.get_node("flash")
	f.mesh = SphereMesh.new(); (f.mesh as SphereMesh).radius = 0.13; (f.mesh as SphereMesh).height = 0.26
	f.material_override = glow_mat(Color(0.3, 1.0, 0.3), 4.0)
	return r

static func lost_soul() -> Node3D:
	var r := Node3D.new(); r.set_meta("kind", "floater")
	var body := joint(r, "body", Vector3(0, 0.6, 0))
	sph(body, 0.22, mat(Color(0.85, 0.82, 0.72)), Vector3.ZERO, Vector3(1, 1.1, 1.1))
	sph(body, 0.06, mat(Color(0, 0, 0)), Vector3(-0.08, 0.03, -0.18)); sph(body, 0.06, mat(Color(0, 0, 0)), Vector3(0.08, 0.03, -0.18))
	sph(body, 0.3, glow_mat(Color(1, 0.4, 0.1), 2.0), Vector3(0, 0.05, 0.1), Vector3(0.9, 1.2, 1.3))
	return r

static func caco(c: Color) -> Node3D:
	var r := Node3D.new(); r.set_meta("kind", "floater")
	var body := joint(r, "body", Vector3(0, 0.95, 0))
	sph(body, 0.9, mat(c, Color(), 0.0, 0.5, 0.1), Vector3.ZERO)
	sph(body, 0.22, mat(Color(0.95, 0.95, 0.9)), Vector3(0, 0.2, -0.78))
	sph(body, 0.1, mat(Color(0.2, 0.8, 0.2), Color(0.2, 1, 0.2), 2.0), Vector3(0, 0.2, -0.95))
	box(body, Vector3(0.9, 0.25, 0.4), mat(Color(0.25, 0.02, 0.05)), Vector3(0, -0.35, -0.65))
	for i in 8: cyl(body, 0.0, 0.08, 0.35, mat(c.darkened(0.3)), Vector3(cos(i * 0.8) * 0.7, 0.6, sin(i * 0.8) * 0.5), Vector3(0.4, 0, 0), 6)
	return r

static func big_brute(c: Color, h: float) -> Node3D:
	var r := humanoid(c, c.lightened(0.15), "chaingun", false)
	r.scale = Vector3.ONE * (h / 56.0)
	return r

static func spider() -> Node3D:
	var r := Node3D.new(); r.set_meta("kind", "beast")
	var body := joint(r, "body", Vector3(0, 1.6, 0))
	sph(body, 1.2, mat(Color(0.75, 0.6, 0.5)), Vector3.ZERO, Vector3(1, 0.8, 1))
	for i in 4:
		var a := i * PI / 2 + PI / 4
		cap(body, 0.15, 2.2, mat(Color(0.3, 0.3, 0.32), Color(), 0.0, 0.4, 0.8), Vector3(cos(a) * 1.4, -0.8, sin(a) * 1.4), Vector3(sin(a) * 0.5, 0, -cos(a) * 0.5))
	return r

# ------------------------------------------------------------------ objetos
static func barrel() -> Node3D:
	var r := Node3D.new(); r.set_meta("kind", "prop")
	var mm := mat(Color(0.3, 0.38, 0.27), Color(), 0.0, 0.5, 0.55)
	var mring := mat(Color(0.16, 0.17, 0.16), Color(), 0.0, 0.3, 0.85)
	var mrust := mat(Color(0.4, 0.2, 0.09), Color(), 0.0, 0.9, 0.2)
	cyl(r, 0.29, 0.29, 0.95, mm, Vector3(0, 0.48, 0), Vector3.ZERO, 20)
	for y in [0.04, 0.3, 0.66, 0.92]: cyl(r, 0.31, 0.31, 0.05, mring, Vector3(0, y, 0), Vector3.ZERO, 20)
	box(r, Vector3(0.14, 0.14, 0.02), mat(Color(0.85, 0.7, 0.1)), Vector3(0, 0.48, -0.29))   # etiqueta
	box(r, Vector3(0.06, 0.3, 0.02), mrust, Vector3(0.12, 0.2, -0.285), Vector3(0, -0.4, 0))
	cyl(r, 0.24, 0.24, 0.02, glow_mat(Color(0.3, 1.0, 0.2), 3.0), Vector3(0, 0.955, 0), Vector3.ZERO, 20)
	sph(r, 0.06, glow_mat(Color(0.35, 1.0, 0.25), 2.0), Vector3(0.08, 0.96, 0.04), Vector3(1, 0.4, 1))
	cyl(r, 0.03, 0.06, 0.12, glow_mat(Color(0.3, 1.0, 0.2), 2.0), Vector3(0.26, 0.86, 0.1), Vector3(0, 0, -0.3), 6)  # rebose
	return r

static func orb(c: Color, radius: float) -> Node3D:
	var r := Node3D.new(); r.set_meta("kind", "missile"); r.set_meta("light", c)
	sph(r, radius * S * 1.3, glow_mat(c, 5.0), Vector3.ZERO)
	sph(r, radius * S * 2.1, glow_mat(c * 0.6, 1.2), Vector3.ZERO)
	return r

static func rocket() -> Node3D:
	var r := Node3D.new(); r.set_meta("kind", "missile"); r.set_meta("light", Color(1, 0.6, 0.2))
	var body := joint(r, "body", Vector3.ZERO)
	cyl(body, 0.06, 0.06, 0.5, mat(Color(0.5, 0.5, 0.45), Color(), 0.0, 0.4, 0.6), Vector3.ZERO, Vector3(PI / 2, 0, 0))
	cyl(body, 0.0, 0.06, 0.12, mat(Color(0.7, 0.1, 0.1)), Vector3(0, 0, -0.31), Vector3(-PI / 2, 0, 0))
	sph(body, 0.09, glow_mat(Color(1, 0.6, 0.2), 5.0), Vector3(0, 0, 0.3))
	return r

## Objetos que se recogen y decoración: ver item_models.gd. Devuelve null si no hay modelo
## (se usará el sprite del WAD).
static func item(spr: String) -> Node3D:
	return ItemModels.build(spr)
