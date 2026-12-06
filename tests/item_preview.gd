## Vista previa de los modelos de objetos en cuadrícula (para iterar el arte sin jugar).
## godot --path . -s tests/item_preview.gd -- salida.png MEDI,STIM,BON1 [columnas] [yaw] [zoom]
extends SceneTree

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "user://items.png"
	var sprites: PackedStringArray = (args[1] if args.size() > 1 else "MEDI,STIM,BON1,BON2,ARM1,ARM2").split(",")
	var cols: int = int(args[2]) if args.size() > 2 else 6
	var yaw: float = float(args[3]) if args.size() > 3 else 205.0
	var zoom: float = float(args[4]) if args.size() > 4 else 1.0
	var root := Node3D.new()
	get_root().add_child(root)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.045, 0.045)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.05, 0.05, 0.06)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_hdr_threshold = 1.0
	env.glow_bloom = 0.04
	env.ssao_enabled = true
	var we := WorldEnvironment.new(); we.environment = env; root.add_child(we)
	var rows := int(ceil(sprites.size() / float(cols)))
	var spacing := 1.4
	var floor_m := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(cols * spacing + 2, rows * spacing + 3); floor_m.mesh = pm
	var fmat := StandardMaterial3D.new(); fmat.albedo_color = Color(0.13, 0.12, 0.11); fmat.roughness = 0.9; floor_m.material_override = fmat
	root.add_child(floor_m)
	for i in sprites.size():
		var m: Node3D = Models.build(sprites[i])
		if m == null:
			print("sin modelo: ", sprites[i]); continue
		var holder := Node3D.new()
		holder.position = Vector3((i % cols - (cols - 1) * 0.5) * spacing, 0, (i / cols - (rows - 1) * 0.5) * spacing)
		holder.rotation.y = deg_to_rad(yaw)
		holder.add_child(m); root.add_child(holder)
		for mi in _meshes(m):
			if mi.material_override is ShaderMaterial:
				mi.material_override = mi.material_override.duplicate()
				mi.material_override.set_shader_parameter("obj_params", Vector4(0.85, 0.0, 1.0, 0.0))
		var lbl := Label3D.new(); lbl.text = sprites[i]; lbl.font_size = 40; lbl.pixel_size = 0.004
		lbl.position = holder.position + Vector3(0, 0.02, 0.45); lbl.rotation.x = -PI / 2; lbl.modulate = Color(0.8, 0.7, 0.5)
		root.add_child(lbl)
	var cam := Camera3D.new(); cam.fov = 38; root.add_child(cam); cam.current = true
	var span := maxf(cols * spacing, rows * spacing * 1.6) / zoom
	cam.look_at_from_position(Vector3(0, span * 0.4, span * 0.72 + 0.8), Vector3(0, 0.2, 0))
	var omni := OmniLight3D.new(); omni.position = Vector3(-2, 2.5, 2.5); omni.light_color = Color(1, 0.96, 0.9); omni.omni_range = 10; omni.light_energy = 0.9
	root.add_child(omni)
	for i in 10: await process_frame
	get_root().get_texture().get_image().save_png(out)
	print("preview ", out)
	quit()

func _meshes(n: Node) -> Array:
	var out := []
	if n is GeometryInstance3D: out.append(n)
	for c in n.get_children(): out.append_array(_meshes(c))
	return out
