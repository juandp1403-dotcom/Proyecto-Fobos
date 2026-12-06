## Proyecto Fobos — punto de entrada: menú, carga de WAD y mods, bucle de 35 tics por segundo,
## entrada (teclado, ratón, mando) y unión de la simulación con la vista. GPL-2.0-or-later.
extends Node

const S := 1.0 / 32.0
const VERSION := "0.2.0"
const SKILLS := ["Soy demasiado joven para morir", "Hey, no tan fuerte", "Hazme daño en abundancia", "Ultraviolencia", "Pesadilla"]
const PARS := {"E1M1": 30, "E1M2": 75, "E1M3": 120, "E1M4": 90, "E1M5": 165, "E1M6": 180, "E1M7": 180, "E1M8": 30, "E1M9": 165,
	"E2M1": 90, "E2M2": 90, "E2M3": 90, "E2M4": 120, "E2M5": 90, "E2M6": 360, "E2M7": 240, "E2M8": 30, "E2M9": 170,
	"E3M1": 90, "E3M2": 45, "E3M3": 90, "E3M4": 150, "E3M5": 90, "E3M6": 90, "E3M7": 165, "E3M8": 30, "E3M9": 135}

var wad: WadStack = null
var mod_files := {}
var glb_models := {}
var mod_log := []
var bank: TextureBank
var level: Level
var game: DoomGame
var map_name := "FOBOS1"
var skill := 2
var state := "menu"           # menu | play | pause | dead | inter
var acc := 0.0
var mouse_dx := 0.0
var mouse_dy := 0.0
var settings := {"sens": 1.0, "invert": false, "autoaim": false, "fov": 90.0, "glow": true, "volume": 0.8, "music": 0.7,
	"freelook": false, "fullscreen": false, "map_overlay": false}   # freelook desactivado por defecto (renderer.md)
var carry = null

var world_env: WorldEnvironment
var cam: Camera3D
var world: WorldView
var things: ThingsView
var fxv: FxView
var sounds: SoundBank
var weapon: WeaponView
var hud: Hud
var post: ColorRect
var menu: Control
var ui: CanvasLayer
var map_select: OptionButton
var status_l: Label
var file_dialog: FileDialog
var resume_btn: Button
var automap: Automap
var melt_layer: CanvasLayer
var melt: TextureRect
var melt_y := PackedFloat32Array()      # desplazamiento de cada columna, en 1/200 de la altura
var melt_acc := 0.0
var attract := false                    # menú con el nivel incluido de fondo
var paused_from := "play"
var inter := {}                         # contadores animados de la intermisión
var inter_acc := 0.0
var test := {}     # opciones de prueba por línea de comandos: -- --autostart FOBOS1 --shot ruta.png --frames 120

func _ready() -> void:
	Defs.load_defs()
	_setup_input()
	_load_settings()
	_load_mods()
	_build_scene()
	_build_menu()
	_apply_settings()
	_auto_iwad()
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i].begins_with("--") and i + 1 < args.size(): test[args[i].substr(2)] = args[i + 1]
	if test.has("wad"): _load_wad_file(test.wad)
	if test.has("autostart"):
		skill = int(test.get("skill", "3"))
		_start_level(test.autostart, false, false)
	else:
		_start_attract(false)

# ------------------------------------------------------------------ entrada
func _setup_input() -> void:
	var keys := {
		"forward": [KEY_W, KEY_UP], "back": [KEY_S, KEY_DOWN], "left": [KEY_A], "right": [KEY_D],
		"turn_left": [KEY_LEFT], "turn_right": [KEY_RIGHT], "fire": [KEY_CTRL], "use": [KEY_E, KEY_SPACE],
		"walk": [KEY_SHIFT], "pause": [KEY_ESCAPE], "w1": [KEY_1], "w2": [KEY_2], "w3": [KEY_3], "w4": [KEY_4],
		"w5": [KEY_5], "w6": [KEY_6], "w7": [KEY_7], "automap": [KEY_TAB]}
	for a in keys:
		if not InputMap.has_action(a): InputMap.add_action(a)
		for k in keys[a]:
			var e := InputEventKey.new(); e.physical_keycode = k
			InputMap.action_add_event(a, e)
	var mb := InputEventMouseButton.new(); mb.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("fire", mb)
	var mr := InputEventMouseButton.new(); mr.button_index = MOUSE_BUTTON_RIGHT
	InputMap.action_add_event("use", mr)
	# mando
	for pair in [["fire", JOY_BUTTON_RIGHT_SHOULDER], ["use", JOY_BUTTON_A], ["pause", JOY_BUTTON_START]]:
		var jb := InputEventJoypadButton.new(); jb.button_index = pair[1]
		InputMap.action_add_event(pair[0], jb)
	var jt := InputEventJoypadMotion.new(); jt.axis = JOY_AXIS_TRIGGER_RIGHT; jt.axis_value = 1.0
	InputMap.action_add_event("fire", jt)

func _input(ev: InputEvent) -> void:
	if state == "play" and ev is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		mouse_dx += ev.relative.x
		mouse_dy += ev.relative.y
	if ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.physical_keycode == KEY_F11 or (ev.physical_keycode in [KEY_ENTER, KEY_KP_ENTER] and ev.alt_pressed):
			settings.fullscreen = not settings.fullscreen
			_save_settings(); _apply_settings()
			return
		if state in ["play", "dead"]:
			if ev.physical_keycode in [KEY_ENTER, KEY_KP_ENTER]: hud.repeat_message()
			if automap.handle_key(ev): return
	if ev.is_action_pressed("automap") and state in ["play", "dead"]:
		automap.toggle()
	if ev.is_action_pressed("pause"):
		if state in ["play", "dead"]: _pause(true)
		elif state == "pause": _pause(false)
	if state == "play" and ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP: _cycle_weapon(1)
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN: _cycle_weapon(-1)
	if state == "inter" and (ev.is_action_pressed("use") or ev.is_action_pressed("fire")): _inter_press()
	if state == "play" and ev is InputEventKey and ev.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

var pending_weapon := -1
func _cycle_weapon(d: int) -> void:
	var p := game.player
	var w := p.readyweapon
	for i in 9:
		w = (w + d + 9) % 9
		if p.weaponowned[w] and w != 7 and w != 8:
			pending_weapon = w; return

func _build_cmd() -> Dictionary:
	var p := game.player
	var run := not Input.is_action_pressed("walk")
	var fm := 0; var sm := 0
	var fwd := Input.get_action_strength("forward") - Input.get_action_strength("back")
	var panning := automap.is_panning()     # con el automapa sin seguir, las flechas mueven el mapa
	if panning: fwd = float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
	var side := Input.get_action_strength("right") - Input.get_action_strength("left")
	var joy := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), -Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	if joy.length() > 0.2:
		side += joy.x; fwd += joy.y
	fm = int(clampf(fwd, -1, 1) * (0x32 if run else 0x19))
	sm = int(clampf(side, -1, 1) * (0x28 if run else 0x18))
	var turn := 0.0
	var kt := Input.get_action_strength("turn_right") - Input.get_action_strength("turn_left")
	if kt != 0 and not panning: turn -= kt * (1280.0 if run else 640.0) * 65536.0 / 4294967296.0 * TAU
	var weapon_sel := -1
	for i in 7:
		if Input.is_action_just_pressed("w%d" % (i + 1)): weapon_sel = i
	if pending_weapon >= 0:
		weapon_sel = pending_weapon if pending_weapon != 7 else 0
		if pending_weapon == 8: weapon_sel = 2
		pending_weapon = -1
	return {"forwardmove": fm, "sidemove": sm, "angleturn": turn, "attack": Input.is_action_pressed("fire"),
		"use": Input.is_action_pressed("use"), "weapon": weapon_sel}

# ------------------------------------------------------------------ WAD y mods
func _base_dirs() -> Array:
	var dirs := ["res://"]
	if not OS.has_feature("editor"): dirs.append(OS.get_executable_path().get_base_dir() + "/")
	dirs.append("user://")
	return dirs

func _auto_iwad() -> void:
	for d in _base_dirs():
		for name in ["doom.wad", "doom1.wad", "DOOM.WAD", "DOOM1.WAD", "freedoom1.wad", "doom2.wad", "freedoom2.wad"]:
			var path: String = d + "wads/" + name
			if FileAccess.file_exists(path):
				_load_wad_file(path)
				return

func _load_wad_file(path: String) -> void:
	var buf := FileAccess.get_file_as_bytes(path)
	if buf.is_empty():
		_status("No se pudo leer " + path); return
	var w := WadStack.new()
	var id := w.add_wad(buf, path.get_file())
	if id == "":
		_status("%s no es un archivo WAD válido." % path.get_file()); return
	if id == "PWAD" and wad != null:
		wad.add_wad(buf, path.get_file()); _status("PWAD añadido: " + path.get_file())
	else:
		wad = w
		for p in mod_files.get("__pwads", []):
			wad.add_wad(FileAccess.get_file_as_bytes(p), p.get_file())
		_status("WAD cargado: %s (%d mapas)" % [path.get_file(), wad.map_names().size()])
	_fill_maps()

func _load_mods() -> void:
	for base in _base_dirs():
		var root: String = base + "mods"
		var d := DirAccess.open(root)
		if d == null: continue
		for mod in d.get_directories():
			_scan_mod(root + "/" + mod)
			mod_log.append(mod)

func _scan_mod(dir: String) -> void:
	var d := DirAccess.open(dir)
	if d == null: return
	for f in d.get_files():
		var full := dir + "/" + f
		var low := f.to_lower()
		if low.ends_with(".wad"):
			if not mod_files.has("__pwads"): mod_files["__pwads"] = []
			mod_files["__pwads"].append(full)
		elif low == "defs.json":
			var j = JSON.parse_string(FileAccess.get_file_as_string(full))
			if j is Dictionary: Defs.apply_patch(j, full)
	for sub in d.get_directories():
		var sd := DirAccess.open(dir + "/" + sub)
		for f in sd.get_files():
			var full := dir + "/" + sub + "/" + f
			var base := f.get_basename().to_upper()
			var ext := f.get_extension().to_lower()
			match sub.to_lower():
				"textures", "flats", "sprites", "sky":
					if ext == "png": mod_files[sub.to_lower() + "/" + base] = full
				"sounds":
					if ext in ["ogg", "wav"]: mod_files["sounds/" + base] = full
				"music":
					if ext == "ogg": mod_files["music/" + base] = full
				"hud":
					if ext == "png": mod_files["hud/" + base] = full
				"models":
					if ext in ["glb", "gltf"]:
						var doc := GLTFDocument.new(); var st := GLTFState.new()
						if doc.append_from_file(full, st) == OK:
							var node = doc.generate_scene(st)
							if node: glb_models[base] = node

# ------------------------------------------------------------------ escena
func _build_scene() -> void:
	world_env = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.0, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.glow_enabled = settings.glow
	env.glow_intensity = 1.0
	env.glow_strength = 1.1
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.ssao_enabled = true              # solo Forward+; el de compatibilidad lo ignora
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	env.fog_enabled = true               # penumbra de profundidad
	env.fog_light_color = Color(0.035, 0.03, 0.03)
	env.fog_density = 0.014
	env.fog_sky_affect = 0.0
	world_env.environment = env
	add_child(world_env)
	cam = Camera3D.new()
	cam.near = 0.05
	cam.far = 500.0
	cam.fov = 74.0
	add_child(cam)
	fxv = FxView.new(); fxv.cam = cam
	add_child(fxv)
	sounds = SoundBank.new()
	add_child(sounds)
	sounds.setup(null, mod_files)
	ui = CanvasLayer.new()
	add_child(ui)
	weapon = WeaponView.new()
	weapon.glb_models = glb_models
	ui.add_child(weapon)
	post = ColorRect.new()
	var pm := ShaderMaterial.new(); pm.shader = preload("res://shaders/post.gdshader")
	post.material = pm
	post.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(post)
	automap = Automap.new()
	ui.add_child(automap)
	hud = Hud.new()
	hud.mod_files = mod_files
	ui.add_child(hud)
	melt_layer = CanvasLayer.new()
	melt_layer.layer = 50
	add_child(melt_layer)
	melt = TextureRect.new()
	melt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	melt.stretch_mode = TextureRect.STRETCH_SCALE
	melt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mm := ShaderMaterial.new(); mm.shader = preload("res://shaders/melt.gdshader")
	melt.material = mm
	melt.visible = false
	melt_layer.add_child(melt)

## Empieza a jugar un nivel, con el fundido en columnas (front-end.md §2).
func _start_level(name: String, keep: bool, with_melt := true) -> void:
	if name != "FOBOS1" and wad != null and wad.get_map(name) == null:
		_status("El mapa %s no está en el WAD." % name); return
	if with_melt: _start_melt()
	attract = false
	_load_level(name, keep)
	state = "play"
	_show_menu(false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

## Menú principal con el nivel incluido en 3D de fondo y la simulación parada.
func _start_attract(with_melt := true) -> void:
	if with_melt: _start_melt()
	carry = null
	_load_level("FOBOS1", false)
	attract = true
	state = "menu"
	_show_menu(true)

func _load_level(name: String, keep: bool) -> void:
	if world: world.queue_free()
	if things: things.queue_free()
	var raw: Dictionary
	if name == "FOBOS1" or wad == null:
		raw = Maps.compile(Maps.hangar())
		name = "FOBOS1"
	else:
		var lumps = wad.get_map(name)
		raw = Level.parse_wad_map(name, lumps)
		raw.sky = "SKY1" if name[1] == "1" or name.begins_with("MAP") else ("SKY2" if name[1] == "2" else "SKY3")
	map_name = name
	level = Level.new(raw)
	bank = TextureBank.new(wad if name != "FOBOS1" else null, mod_files)
	game = DoomGame.new(level, {"skill": skill, "carry": carry if keep else null, "autoaim": settings.autoaim})
	carry = null
	world = WorldView.new()
	world.glow = 1.0
	add_child(world)
	world.setup(level, bank)
	things = ThingsView.new()
	things.cam = cam
	add_child(things)
	things.setup(game, bank, fxv, glb_models)
	sounds.wad = wad if name != "FOBOS1" else null
	sounds.cache.clear()
	sounds.volume_db = linear_to_db(settings.volume)
	sounds.play_music(name)
	weapon.player = game.player
	hud.player = game.player
	hud.reset_face()
	hud.show_center("")
	var title := "%s — %s" % [name, level.title if name == "FOBOS1" else name]
	hud.show_message(title)
	automap.setup(game, title)
	automap.active = false; automap.visible = false
	acc = 0.0

# ------------------------------------------------------------------ fundido en columnas
## Captura la imagen actual y la deja caer en 160 columnas (algoritmo de f_wipe.c).
func _start_melt() -> void:
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty(): return
	melt.texture = ImageTexture.create_from_image(img)
	var rng := RandomNumberGenerator.new()     # aleatorio de la presentación
	melt_y.resize(160)
	melt_y[0] = -float(rng.randi() % 16)
	for i in range(1, 160):
		melt_y[i] = clampf(melt_y[i - 1] + float(rng.randi() % 3) - 1.0, -15.0, 0.0)
	melt_acc = 0.0
	_push_melt()
	melt.visible = true

func _push_melt() -> void:
	var o := PackedFloat32Array(); o.resize(160)
	for i in 160: o[i] = melt_y[i] / 200.0
	melt.material.set_shader_parameter("offs", o)

func _update_melt(dt: float) -> void:
	melt_acc += minf(dt, 0.1)
	var step := 1.0 / 35.0
	while melt_acc >= step:
		melt_acc -= step
		var done := true
		for i in 160:
			var y := melt_y[i]
			if y < 0.0:
				melt_y[i] = y + 1.0; done = false
			elif y < 200.0:
				melt_y[i] = minf(y + (y + 1.0 if y < 16.0 else 8.0), 200.0); done = false
		if done:
			melt.visible = false
			melt.texture = null
			return
	_push_melt()

var test_frame := 0
func _test_step() -> void:
	test_frame += 1
	var walk: String = test.get("walk", "")
	if walk != "" and test_frame < int(test.get("frames", "60")):
		Input.action_press("forward") if walk.contains("f") else Input.action_release("forward")
		if walk.contains("r"): game.player.mo.angle -= 0.01
		if walk.contains("u") and test_frame % 30 == 0: Input.action_press("use")
		else: Input.action_release("use")
		if walk.contains("x"): Input.action_press("fire")
	if test.has("yaw") and test_frame == 2: game.player.mo.angle = deg_to_rad(float(test.yaw))
	if test.has("weapon") and test_frame == 2:   # captura de un arma concreta en primera persona
		game.player.weaponowned[int(test.weapon)] = true
		game.player.ammo = game.player.maxammo.duplicate()
		game.player.pendingweapon = int(test.weapon)
	if test.has("automap") and test_frame == int(test.automap):
		automap.toggle()
		automap.cheat = int(test.get("iddt", "0"))   # 1 = mapa entero, 2 = también los things
		if test.has("amzoom"):   # vista fija del mapa entero para capturas
			automap.follow = false
			automap.scale_mtof = float(test.amzoom)
			var pc: PackedStringArray = test.get("amcenter", "960,960").split(",")
			automap.center = Vector2(float(pc[0]), float(pc[1]))
	if test.has("melt") and test_frame == int(test.melt): _start_melt()
	if test.has("pos") and test_frame == 2:
		var pp: PackedStringArray = test.pos.split(",")
		game.try_move(game.player.mo, float(pp[0]), float(pp[1])) if false else null
		game.player.mo.x = float(pp[0]); game.player.mo.y = float(pp[1]); game.player.mo.px = game.player.mo.x; game.player.mo.py = game.player.mo.y
		game.player.mo.sector = game.level.sector_at(game.player.mo.x, game.player.mo.y)
		game.player.mo.z = game.player.mo.sector.floorheight; game.player.mo.floorz = game.player.mo.z; game.player.mo.ceilingz = game.player.mo.sector.ceilingheight
	if test_frame == int(test.get("frames", "60")):
		var img := get_viewport().get_texture().get_image()
		img.save_png(test.shot)
		print("[Fobos] captura guardada en ", test.shot, " tics=", game.leveltime, " salud=", game.player.health, " kills=", game.player.killcount)
		get_tree().quit()

func _process(dt: float) -> void:
	if melt.visible: _update_melt(dt)
	if game == null:
		if test.has("shot") and not test.has("autostart"):
			test_frame += 1
			if test_frame == int(test.get("frames", "10")):
				get_viewport().get_texture().get_image().save_png(test.shot); get_tree().quit()
		return
	if test.has("shot"): _test_step()
	if state == "play" or state == "dead":
		_apply_look(dt)
		acc += dt
		var n := 0
		while acc >= 1.0 / DoomGame.TICRATE and n < 4:
			game.tick(_build_cmd())
			acc -= 1.0 / DoomGame.TICRATE
			n += 1
			hud.tick()
			if game.leveltime % 4 == 0: automap.update_seen()
			_handle_events()
		if n == 4: acc = 0.0
	if state == "menu" and attract:
		game.player.mo.angle = fposmod(game.player.mo.angle + dt * 0.05, TAU)
		game.player.pitch = 0.0
	if state == "inter": _inter_update(dt)
	weapon.visible = hud.visible and state != "inter" and not (automap.active and not automap.overlay)
	var alpha := clampf(acc * DoomGame.TICRATE, 0.0, 1.0) if state in ["play", "dead"] else 1.0
	_update_camera(alpha)
	world.update_frame(game.leveltime, Time.get_ticks_msec() / 1000.0)
	things.update_views(alpha, Time.get_ticks_msec() / 1000.0, dt)
	var p := game.player
	var light := ThingsView.doom_light(p.mo.sector.lightlevel, 1.0, p.extralight) * 1.1
	weapon.update_view(light, dt, Time.get_ticks_msec() / 1000.0)
	hud.update_hud(dt)
	post.material.set_shader_parameter("time", fmod(Time.get_ticks_msec() / 1000.0, 100.0))

func _apply_look(_dt: float) -> void:
	var p := game.player
	if p.playerstate == "dead": mouse_dx = 0; mouse_dy = 0; return
	var sens: float = settings.sens * 0.0022
	var rjoy := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if rjoy.length() > 0.15:
		mouse_dx += rjoy.x * 14.0; mouse_dy += rjoy.y * 9.0
	p.mo.angle = fposmod(p.mo.angle - mouse_dx * sens, TAU)
	p.mo.pangle = p.mo.angle
	if settings.freelook:
		p.pitch = clampf(p.pitch - mouse_dy * sens * (-1.0 if settings.invert else 1.0), -1.25, 1.25)
	mouse_dx = 0; mouse_dy = 0

func _update_camera(alpha: float) -> void:
	var mo := game.player.mo
	var x := lerpf(mo.px, mo.x, alpha); var y := lerpf(mo.py, mo.y, alpha)
	var vz := lerpf(game.player.pviewz, game.player.viewz, alpha)
	cam.position = Vector3(x * S, vz * S, -y * S)
	cam.rotation = Vector3(game.player.pitch, mo.angle - PI / 2, 0)
	cam.fov = settings.fov * 0.82
	sounds.position = Vector3.ZERO

func _handle_events() -> void:
	var p := game.player
	for e in game.events:
		match e.t:
			"sound": sounds.play_event(e, cam.position.y)
			"msg": hud.show_message(e.text)
			"fx": fxv.on_event(e)
			"hurt": hud.on_hurt(e.get("from"), p.mo.angle, p.mo.x, p.mo.y)
			"shot":
				weapon.kick(e.w)
				fxv.flash(cam.position + cam.global_transform.basis.z * -0.6, Color(1, 0.75, 0.4) if e.w != 5 else Color(0.3, 0.6, 1), 2.5, 9.0, 0.07)
			"death":
				if e.mo == p.mo:
					state = "dead"
					hud.show_center("HAS MUERTO\n\nPulsa USAR para reintentar")
			"reborn": _start_level(map_name, false)
			"tex", "flat": world.rebuild()
			"exit": _intermission()
	game.events.clear()

# ------------------------------------------------------------------ intermisión
## Pantalla de estadísticas con contadores que suben (wi_stuff.c, front-end.md §3).
func _intermission() -> void:
	state = "inter"
	automap.active = false; automap.visible = false
	var p := game.player
	inter = {"k": 0, "i": 0, "s": 0, "t": 0, "stage": 0, "pause": 0, "cnt": 0,
		"tk": 100 if game.totalkills == 0 else p.killcount * 100 / game.totalkills,
		"ti": 100 if game.totalitems == 0 else p.itemcount * 100 / game.totalitems,
		"ts": 100 if game.totalsecret == 0 else p.secretcount * 100 / game.totalsecret,
		"tt": game.leveltime / 35}
	inter_acc = 0.0
	carry = p.carry_state()
	_inter_show()

func _inter_show() -> void:
	var par := ""
	if PARS.has(map_name): par = "    PAR %d:%02d" % [PARS[map_name] / 60, PARS[map_name] % 60]
	var t: int = inter.t
	var hint := "Pulsa USAR para continuar" if inter.stage >= 4 else ""
	hud.show_center("%s  COMPLETADO\n\nENEMIGOS  %d%%\nOBJETOS  %d%%\nSECRETOS  %d%%\nTIEMPO  %d:%02d%s\n\n%s" % [map_name, inter.k, inter.i, inter.s, t / 60, t % 60, par, hint])

func _ui_sound(sfx: String) -> void:
	sounds.play_event({"sfx": sfx, "origin": null}, 0.0)

func _inter_update(dt: float) -> void:
	if inter.is_empty() or inter.stage >= 4: return
	inter_acc += dt
	while inter_acc >= 1.0 / 35.0 and inter.stage < 4:
		inter_acc -= 1.0 / 35.0
		if inter.pause > 0:
			inter.pause -= 1; continue
		var keys := [["k", "tk", 2], ["i", "ti", 2], ["s", "ts", 2], ["t", "tt", 3]]
		var cur: Array = keys[inter.stage]
		inter[cur[0]] = mini(inter[cur[0]] + cur[2], inter[cur[1]])
		inter.cnt += 1
		if inter.cnt % 4 == 0: _ui_sound("pistol")
		if inter[cur[0]] >= inter[cur[1]]:
			_ui_sound("barexp")
			inter.stage += 1
			inter.pause = 12
	_inter_show()

func _inter_press() -> void:
	if inter.stage < 4:
		for k in [["k", "tk"], ["i", "ti"], ["s", "ts"], ["t", "tt"]]: inter[k[0]] = inter[k[1]]
		inter.stage = 4
		_ui_sound("barexp")
		_inter_show()
		return
	_after_intermission()

func _after_intermission() -> void:
	if wad != null and map_name != "FOBOS1":
		var names := wad.map_names()
		var next := _next_map(map_name, game.exited.get("secret", false) if game.exited else false)
		if names.has(next):
			_start_level(next, true); return
	hud.show_center("")
	_start_attract()
	_status("Fin de la demo de Fobos. ¡Gracias por jugar!")

static func _next_map(n: String, secret: bool) -> String:
	if n.begins_with("MAP"):
		var k := int(n.substr(3)) + 1
		return "MAP%02d" % k
	var e := int(n[1]); var m := int(n[3])
	if secret: return "E%dM9" % e
	if m == 9: return "E%dM%d" % [e, [4, 4, 6, 3][e - 1]]
	if m == 8: return ""
	return "E%dM%d" % [e, m + 1]

# ------------------------------------------------------------------ menús
func _pause(on: bool) -> void:
	if on:
		paused_from = state
		state = "pause"
	else:
		state = paused_from
	_show_menu(on)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED

func _show_menu(on: bool) -> void:
	menu.visible = on
	hud.visible = game != null and state != "menu"
	weapon.visible = hud.visible
	if post: post.visible = game != null
	if on: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	resume_btn.visible = state == "pause"

func _status(t: String) -> void:
	if status_l: status_l.text = t
	print("[Fobos] ", t)

func _btn(parent: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(360, 44)
	b.add_theme_font_size_override("font_size", 18)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _build_menu() -> void:
	menu = Control.new()
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(menu)
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.03, 0.01, 0.01, 0.6)     # velo sobre el Hangar en 3D
	menu.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	center.add_child(v)
	var title := Label.new()
	title.text = "PROYECTO FOBOS"
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color(0.95, 0.25, 0.1))
	title.add_theme_color_override("font_outline_color", Color(0.2, 0.02, 0.0))
	title.add_theme_constant_override("outline_size", 12)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var sub := Label.new()
	sub.text = "DOOM en 3D sobre Godot · motor GPL basado en el código de id Software · v" + VERSION
	sub.add_theme_color_override("font_color", Color(0.85, 0.75, 0.7))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	var gap := Control.new(); gap.custom_minimum_size = Vector2(0, 16); v.add_child(gap)
	resume_btn = _btn(v, "Continuar", func(): _pause(false))
	_btn(v, "Jugar: Hangar de Fobos (nivel incluido)", func(): carry = null; _start_level("FOBOS1", false))
	var hb := HBoxContainer.new(); v.add_child(hb)
	map_select = OptionButton.new(); map_select.custom_minimum_size = Vector2(170, 44); hb.add_child(map_select)
	var play_wad := Button.new(); play_wad.text = "Jugar mapa del WAD"; play_wad.custom_minimum_size = Vector2(186, 44)
	play_wad.pressed.connect(func():
		if wad == null or map_select.item_count == 0: _status("Primero carga un WAD (doom1.wad, doom.wad o freedoom1.wad)."); return
		carry = null; _start_level(map_select.get_item_text(map_select.selected), false))
	hb.add_child(play_wad)
	_btn(v, "Cargar WAD…", _open_wad_dialog)
	var sk := OptionButton.new(); sk.custom_minimum_size = Vector2(360, 40)
	for i in SKILLS.size(): sk.add_item("Dificultad: " + SKILLS[i], i)
	sk.selected = skill
	sk.item_selected.connect(func(i): skill = i)
	v.add_child(sk)
	_option_row(v)
	_btn(v, "Salir", func(): get_tree().quit())
	status_l = Label.new()
	status_l.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	status_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_l.autowrap_mode = TextServer.AUTOWRAP_WORD
	status_l.custom_minimum_size = Vector2(520, 0)
	v.add_child(status_l)
	var help := Label.new()
	help.text = "WASD moverse · ratón mirar · clic/Ctrl disparar · E/Espacio/clic derecho usar · 1-7 armas · rueda cambiar · Shift andar\nTab automapa · Intro repetir mensaje · F11 pantalla completa · Esc pausa\nMods cargados: %s" % (", ".join(mod_log) if mod_log.size() else "ninguno (ver carpeta mods/)")
	help.add_theme_font_size_override("font_size", 13)
	help.add_theme_color_override("font_color", Color(0.7, 0.65, 0.6))
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(help)
	file_dialog = FileDialog.new()
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.filters = PackedStringArray(["*.wad, *.WAD ; WAD de DOOM"])
	file_dialog.use_native_dialog = true
	file_dialog.file_selected.connect(func(p): _load_wad_file(p))
	menu.add_child(file_dialog)

func _option_row(v: VBoxContainer) -> void:
	var g := GridContainer.new(); g.columns = 2
	g.add_theme_constant_override("h_separation", 12)
	v.add_child(g)
	var add_slider := func(label: String, key: String, mn: float, mx: float, step: float):
		var l := Label.new(); l.text = label; g.add_child(l)
		var s := HSlider.new(); s.min_value = mn; s.max_value = mx; s.step = step; s.value = settings[key]
		s.custom_minimum_size = Vector2(220, 24)
		s.value_changed.connect(func(val): settings[key] = val; _save_settings(); _apply_settings())
		g.add_child(s)
	var add_check := func(label: String, key: String):
		var c := CheckBox.new(); c.text = label; c.button_pressed = settings[key]
		c.toggled.connect(func(on): settings[key] = on; _save_settings(); _apply_settings())
		g.add_child(c)
	add_slider.call("Sensibilidad", "sens", 0.2, 3.0, 0.05)
	add_slider.call("Campo de visión", "fov", 70, 110, 1)
	add_slider.call("Volumen de efectos", "volume", 0.0, 1.0, 0.05)
	add_slider.call("Volumen de música", "music", 0.0, 1.0, 0.05)
	add_check.call("Mirar arriba/abajo", "freelook")
	add_check.call("Invertir eje Y", "invert")
	add_check.call("Autoapuntado vertical (DOOM)", "autoaim")
	add_check.call("Brillo (bloom)", "glow")
	add_check.call("Pantalla completa", "fullscreen")
	add_check.call("Automapa superpuesto", "map_overlay")

func _apply_settings() -> void:
	world_env.environment.glow_enabled = settings.glow
	if game: game.player.autoaim = settings.autoaim
	sounds.volume_db = linear_to_db(maxf(settings.volume, 0.001))
	sounds.set_music_volume(settings.music)
	automap.overlay = settings.map_overlay
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if settings.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != want and DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(want)

func _open_wad_dialog() -> void:
	file_dialog.popup_centered_ratio(0.7)

func _fill_maps() -> void:
	if map_select == null or wad == null: return
	map_select.clear()
	for n in wad.map_names(): map_select.add_item(n)

func _save_settings() -> void:
	var f := FileAccess.open("user://ajustes.json", FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(settings))

func _load_settings() -> void:
	if FileAccess.file_exists("user://ajustes.json"):
		var j = JSON.parse_string(FileAccess.get_file_as_string("user://ajustes.json"))
		if j is Dictionary:
			for k in j:
				if settings.has(k): settings[k] = j[k]
