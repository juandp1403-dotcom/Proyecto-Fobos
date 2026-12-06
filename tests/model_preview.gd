## Vista previa de los modelos de enemigos (para iterar el arte sin jugar).
## xvfb-run godot --path . --rendering-method gl_compatibility -s tests/model_preview.gd -- out.png [yaw]
extends SceneTree

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/models.png"
	var yaw: float = float(args[1]) if args.size() > 1 else 20.0
	var root := Node3D.new()
	get_root().add_child(root)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.06, 0.05, 0.05)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.05, 0.05, 0.06)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new(); we.environment = env; root.add_child(we)
	var floor_m := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(20, 10); floor_m.mesh = pm
	var fmat := StandardMaterial3D.new(); fmat.albedo_color = Color(0.12, 0.1, 0.09); floor_m.material_override = fmat
	root.add_child(floor_m)
	var sprites: Array = ["POSS", "SPOS", "TROO", "SARG", "BOSS", "BAR1"]
	if args.size() > 2 and args[2] != "attack": sprites = args[2].split(",")
	var x := -(sprites.size() - 1) * 1.0
	for spr in sprites:
		var m: Node3D = Models.build(spr)
		var holder := Node3D.new(); holder.position = Vector3(x, 0, 0); holder.rotation.y = deg_to_rad(yaw)
		holder.add_child(m); root.add_child(holder)
		_rest_pose(m)
		for mi in _meshes(m):
			if mi.material_override is ShaderMaterial:
				mi.material_override = mi.material_override.duplicate()
				mi.material_override.set_shader_parameter("obj_params", Vector4(0.9, 0.0, 1.0, 0.0))
		x += 2.0
	var cam := Camera3D.new(); cam.fov = 40; root.add_child(cam); cam.current = true
	cam.look_at_from_position(Vector3(0, 1.3, 1.6 + sprites.size() * 1.45), Vector3(0, 0.85, 0))
	var omni := OmniLight3D.new(); omni.position = Vector3(-2, 2.5, 3); omni.light_color = Color(1, 0.6, 0.3); omni.omni_range = 8; omni.light_energy = 1.0
	root.add_child(omni)
	for i in 8: await process_frame
	var img := get_root().get_texture().get_image()
	img.save_png(out)
	print("preview ", out)
	quit()

func _rest_pose(m: Node3D) -> void:
	if m.get_node_or_null("body/head/jaw"): m.get_node("body/head/jaw").rotation.x = -0.3
	if m.get_node_or_null("hips/torso"):
		ThingsView.rest_humanoid(m)
		if OS.get_cmdline_user_args().has("attack"): m.get_node("hips/torso/arm_r").rotation.x += 1.0; m.get_node("hips/torso/arm_r/fore_r").rotation.x += -0.9

func _meshes(n: Node) -> Array:
	var out := []
	if n is GeometryInstance3D: out.append(n)
	for c in n.get_children(): out.append_array(_meshes(c))
	return out
