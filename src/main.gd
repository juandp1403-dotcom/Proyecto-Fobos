## Proyecto Fobos — punto de entrada: menú, carga de WAD y mods, bucle de 35 tics por segundo,
## entrada (teclado, ratón, mando) y unión de la simulación con la vista. GPL-2.0-or-later.
extends Node

const S := 1.0 / 32.0
const VERSION := "0.5.1"
const SKILLS := ["Soy demasiado joven para morir", "Hey, no tan fuerte", "Hazme daño en abundancia", "Ultraviolencia", "Pesadilla"]
const PARS := {"E1M1": 30, "E1M2": 75, "E1M3": 120, "E1M4": 90, "E1M5": 165, "E1M6": 180, "E1M7": 180, "E1M8": 30, "E1M9": 165,
	"E2M1": 90, "E2M2": 90, "E2M3": 90, "E2M4": 120, "E2M5": 90, "E2M6": 360, "E2M7": 240, "E2M8": 30, "E2M9": 170,
	"E3M1": 90, "E3M2": 45, "E3M3": 90, "E3M4": 150, "E3M5": 90, "E3M6": 90, "E3M7": 165, "E3M8": 30, "E3M9": 135}

## Nombres de los niveles (hu_stuff.c, mapnames[]), en español.
const MAP_NAMES := {
	"E1M1": "Hangar", "E1M2": "Planta nuclear", "E1M3": "Refinería de toxinas", "E1M4": "Centro de mando",
	"E1M5": "Laboratorio de Fobos", "E1M6": "Procesamiento central", "E1M7": "Estación de cómputo",
	"E1M8": "Anomalía de Fobos", "E1M9": "Base militar"}
## Los de Freedoom Phase 1 (su lump DEHACKED, HUSTR_E1M1…), en español: son otros mapas, no los de id.
const FREEDOOM_NAMES := {
	"E1M1": "Prisión exterior", "E1M2": "Centro de comunicaciones", "E1M3": "Eliminación de residuos",
	"E1M4": "Depósito de suministros", "E1M5": "Arsenal", "E1M6": "Centro de entrenamiento",
	"E1M7": "Laboratorio xenobiológico", "E1M8": "Cantera del puesto avanzado", "E1M9": "Reciclaje de nutrientes"}
## Campaña: tras E1M1 se sigue con E1M2 y E1M3 (con las armas, munición, vida y armadura que se lleven,
## como en DOOM); al acabar CAMPAIGN_LAST termina la partida. Las salidas secretas también llevan al siguiente.
const CAMPAIGN := ["E1M1", "E1M2", "E1M3"]
const CAMPAIGN_LAST := "E1M3"
## WAD que va dentro del .exe: Freedoom Phase 1 0.13.0 (licencia BSD, ver data/freedoom/COPYING.txt).
## Se usa cuando el jugador no tiene un WAD de DOOM propio junto al juego.
const BUNDLED_WAD := "res://data/freedoom/freedoom1.wad"

var wad: WadStack = null
var wad_file := ""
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
var settings := {"sens": 1.0, "invert": false, "autoaim": true, "fov": 90.0, "glow": true, "volume": 0.8, "music": 0.7,
	"freelook": true, "fullscreen": false, "map_overlay": false, "ssao": false, "res3d": 1.0, "dynres": true, "winsize": "1280x720",
	"bob": 0.25, "always_run": false,
	"cfgver": SETTINGS_VERSION}   # comodidad (v0.5.1): balanceo de cámara al 25 % y andar por defecto (Shift corre)   # mirar arriba/abajo y autoapuntado vertical activados por defecto (renderer.md, v0.4.1)
## Versión de los ajustes guardados: al subirla, _load_settings() reaplica los valores por defecto que cambiaron.
const SETTINGS_VERSION := 3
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
var menu: MainMenu
var ui: CanvasLayer
var file_dialog: FileDialog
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
	get_tree().auto_accept_quit = false   # la X de la ventana pasa por _quit_game()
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
	if test.has("dynres"): settings.dynres = test.dynres == "1"; _apply_settings()   # solo esta ejecución
	if test.has("fs"):   # pantalla completa solo para esta ejecución (no se guarda)
		settings.fullscreen = true; _apply_settings()
	if test.has("off"):  # medir el coste de cada efecto: --off ssao,glow,msaa,fog,post,aniso
		var off: PackedStringArray = test.off.split(",")
		var e := world_env.environment
		if "ssao" in off: e.ssao_enabled = false
		if "glow" in off: e.glow_enabled = false
		if "fog" in off: e.fog_enabled = false
		if "post" in off: post.visible = false; post.set_meta("off", true)
		if "msaa" in off: get_viewport().msaa_3d = Viewport.MSAA_DISABLED
		if "aniso" in off: get_viewport().anisotropic_filtering_level = Viewport.ANISOTROPY_DISABLED
		if "smaa" in off: get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		if "weapon" in off: weapon.vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if test.has("aa"): get_viewport().screen_space_aa = {"fxaa": Viewport.SCREEN_SPACE_AA_FXAA, "smaa": Viewport.SCREEN_SPACE_AA_SMAA}.get(test.aa, Viewport.SCREEN_SPACE_AA_DISABLED)
	if test.has("glowlv"):
		var lv: PackedStringArray = test.glowlv.split(",")
		for i in lv.size(): world_env.environment.set_glow_level(i, float(lv[i]))
	if test.has("on"):   # y al revés: --on ssao,msaa (calidad alta)
		var on: PackedStringArray = test.on.split(",")
		if "ssao" in on: world_env.environment.ssao_enabled = true
		if "msaa" in on: get_viewport().msaa_3d = Viewport.MSAA_2X
	if test.has("scale"):  # resolución 3D reducida con FSR
		get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
		get_viewport().scaling_3d_scale = float(test.scale)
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
		"turn_left": [KEY_LEFT], "turn_right": [KEY_RIGHT], "fire": [KEY_CTRL], "use": [KEY_E], "jump": [KEY_SPACE],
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
	for pair in [["fire", JOY_BUTTON_RIGHT_SHOULDER], ["jump", JOY_BUTTON_A], ["use", JOY_BUTTON_X], ["pause", JOY_BUTTON_START]]:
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
	if state == "play" and ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP: _cycle_weapon(1)
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN: _cycle_weapon(-1)
	if state == "inter" and (ev.is_action_pressed("use") or ev.is_action_pressed("jump") or ev.is_action_pressed("fire")): _inter_press()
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
	# Shift invierte el modo: corre si se anda por defecto, anda si se corre siempre
	var run: bool = bool(settings.always_run) != Input.is_action_pressed("walk")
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
		"use": Input.is_action_pressed("use"), "jump": Input.is_action_pressed("jump"), "weapon": weapon_sel}

# ------------------------------------------------------------------ WAD y mods
func _base_dirs() -> Array:
	var dirs := ["res://"]
	if not OS.has_feature("editor"): dirs.append(OS.get_executable_path().get_base_dir() + "/")
	dirs.append("user://")
	return dirs

func _auto_iwad() -> void:
	for d in _base_dirs():
		for name in ["doom.wad", "doom1.wad", "DOOM.WAD", "DOOM1.WAD", "freedoom1.wad", "doom2.wad", "freedoom2.wad"]:
			for path in [d + name, d + "wads/" + name]:   # junto al .exe o en su carpeta wads/
				if FileAccess.file_exists(path):
					_load_wad_file(path)
					return
	if FileAccess.file_exists(BUNDLED_WAD): _load_wad_file(BUNDLED_WAD)

## true si el WAD cargado es Freedoom (sus mapas tienen otros nombres que los de DOOM).
func _is_freedoom() -> bool:
	return wad_file.to_lower().begins_with("freedoom")

## Nombre del nivel según el WAD cargado: "Hangar" (DOOM) o "Prisión exterior" (Freedoom).
func _map_title(name: String) -> String:
	return (FREEDOOM_NAMES if _is_freedoom() else MAP_NAMES).get(name, name)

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
		wad_file = path.get_file()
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
	# niveles del brillo desplazados uno hacia resoluciones menores (mismo halo, la mitad de coste)
	for i in 7: env.set_glow_level(i, [0.0, 0.0, 0.8, 0.4, 0.1, 0.0, 0.0][i])
	env.ssao_enabled = settings.ssao     # solo Forward+; caro en gráficas integradas (desactivado por defecto)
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
	dyn_hold = 120; _dyn_costs.clear()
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
	var title := "%s — %s" % [name, level.title if name == "FOBOS1" else _map_title(name)]
	hud.show_message(title + "
Objetivo: la SALIDA. Está marcada en el automapa (Tab).")
	hud.msg_time = 7.0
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
var fps_times := PackedFloat32Array()
var fps_gpu := 0.0; var fps_cpu := 0.0; var fps_script := 0.0
var _script_t0 := 0
## Medición de rendimiento: --fps N toma N fotogramas tras 60 de calentamiento e imprime media, 1 % bajo y peor.
func _fps_sample(dt: float) -> void:
	var vp := get_viewport().get_viewport_rid()
	if test_frame < 60:
		RenderingServer.viewport_set_measure_render_time(vp, true); return
	fps_times.append(dt)
	fps_gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	fps_cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
	if fps_times.size() >= int(test.fps):
		var sorted := fps_times.duplicate(); sorted.sort()
		var total := 0.0
		for v in fps_times: total += v
		var p99: float = sorted[int(sorted.size() * 0.99) - 1]
		print("[Fobos] FPS media %.1f · 1%% bajo %.1f · peor fotograma %.1f ms · %d fotogramas · %s · %s" % [
			fps_times.size() / total, 1.0 / p99, sorted[-1] * 1000.0, fps_times.size(), get_viewport().get_visible_rect().size, map_name])
		print("[Fobos] proceso %.2f ms · draw calls %d · objetos %d · primitivas %d · nodos %d" % [
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
		var nf := fps_times.size()
		print("[Fobos] por fotograma: script %.2f ms · render CPU %.2f ms · render GPU %.2f ms · resolución 3D media %d %%" % [fps_script / 1000.0 / nf, fps_cpu / nf, fps_gpu / nf, roundi(_dyn_sum / nf * 100.0)])
		get_tree().quit()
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
	if test.has("menu") and test_frame == 2:   # captura de una página del menú
		if test.get("pause", "") != "": _pause(true)
		menu.open(test.menu)
		if test.menu == "end": menu.end_text = "Has limpiado E1M1: Hangar en 2:41,\ncon 6 de 6 enemigos abatidos y 2 de 3 secretos.\n\nEl resto de la base de Fobos sigue a oscuras.\nGracias por jugar."; menu.open("end")
	if test.has("die") and test_frame == int(test.die): game.damage_mobj(game.player.mo, null, null, 1000)
	if test.has("finish") and test_frame == int(test.finish): game.exit_level(false)
	if test.has("next") and test_frame == int(test.next) and state == "inter":   # Usar dos veces: completar y continuar
		_inter_press(); _inter_press()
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

## Resolución dinámica: mide lo que cuesta cada fotograma (script + render en CPU + GPU) y baja o
## sube la resolución 3D (reescalada con FSR; HUD y menús siguen nítidos) para no pasar de los
## 16,7 ms de 60 FPS. Nunca pasa de la "RESOLUCIÓN 3D" elegida en Opciones.
## Cada cambio de resolución rehace los búferes de render (un tirón de unos 40 ms): se decide por la
## mediana de cada ventana, en pasos del 10 %; baja en cuanto hace falta y solo sube tras varias
## ventanas holgadas seguidas, para que no oscile.
const DYN_HIGH_MS := 15.6     # coste medio por encima del cual baja (el fotograma real ≈ coste)
const DYN_LOW_MS := 12.0      # y por debajo del cual puede volver a subir
const DYN_MIN := 0.6
const DYN_STEP := 0.1
const DYN_WINDOW := 30        # fotogramas por decisión
const DYN_CALM_WINDOWS := 20  # ventanas holgadas seguidas para subir un paso (~10 s)
var dyn_scale := 1.0
var _dyn_costs := PackedFloat32Array()
var _dyn_calm := 0
var dyn_hold := 120           # fotogramas sin decidir (al empezar un nivel se compilan sombreadores)
var _dyn_sum := 0.0           # para el informe de --fps

func _apply_scale() -> void:
	var vp := get_viewport()
	vp.scaling_3d_scale = minf(clampf(float(settings.res3d), 0.5, 1.0), dyn_scale)
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if vp.scaling_3d_scale < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR

func _dyn_res(script_ms: float) -> void:
	if not settings.dynres: return
	if dyn_hold > 0:
		dyn_hold -= 1; return
	var vp := get_viewport().get_viewport_rid()
	_dyn_costs.append(script_ms + RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.viewport_get_measured_render_time_gpu(vp))
	if _dyn_costs.size() < DYN_WINDOW: return
	_dyn_costs.sort()
	var cost := _dyn_costs[_dyn_costs.size() / 2]     # mediana: un tirón suelto no cambia la resolución
	_dyn_costs.clear()
	var before := dyn_scale
	if cost > DYN_HIGH_MS:
		dyn_scale = maxf(DYN_MIN, dyn_scale - DYN_STEP); _dyn_calm = 0
	elif cost < DYN_LOW_MS:
		_dyn_calm += 1
		if _dyn_calm >= DYN_CALM_WINDOWS: dyn_scale = minf(1.0, dyn_scale + DYN_STEP); _dyn_calm = 0
	else:
		_dyn_calm = 0
	if dyn_scale != before:
		_apply_scale()
		dyn_hold = 10       # el fotograma del cambio y los siguientes no son representativos

func _process(dt: float) -> void:
	var t_frame := Time.get_ticks_usec()
	if test.has("quitat") and Engine.get_process_frames() == int(test.quitat):   # prueba de la salida
		if test.has("dialog"): _open_wad_dialog()
		else: _quit_game()
	if test.has("dialog") and Engine.get_process_frames() == int(test.quitat) + 120: _quit_game()
	if melt.visible: _update_melt(dt)
	if game == null:
		if test.has("shot") and not test.has("autostart"):
			test_frame += 1
			if test_frame == int(test.get("frames", "10")):
				get_viewport().get_texture().get_image().save_png(test.shot); get_tree().quit()
		return
	if test.has("shot"): _test_step()
	if test.has("fps"):
		_fps_sample(dt)
		_script_t0 = Time.get_ticks_usec()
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
	if Engine.get_process_frames() % 3 == 0: _update_use_prompt()
	world.update_frame(game.leveltime, Time.get_ticks_msec() / 1000.0)
	things.update_views(alpha, Time.get_ticks_msec() / 1000.0, dt)
	var p := game.player
	var light := ThingsView.doom_light(p.mo.sector.lightlevel, 1.0, p.extralight) * 1.1
	weapon.update_view(light, dt, Time.get_ticks_msec() / 1000.0)
	hud.update_hud(dt)
	post.material.set_shader_parameter("time", fmod(Time.get_ticks_msec() / 1000.0, 100.0))
	if _script_t0 > 0 and fps_times.size() > 0:
		fps_script += Time.get_ticks_usec() - _script_t0
		_dyn_sum += get_viewport().scaling_3d_scale
	_dyn_res((Time.get_ticks_usec() - t_frame) / 1000.0)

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
	# balanceo al andar atenuado según la opción de comodidad (1 = el de DOOM)
	vz -= (1.0 - float(settings.bob)) * lerpf(game.player.pviewbob, game.player.viewbob, alpha)
	cam.position = Vector3(x * S, vz * S, -y * S)
	cam.rotation = Vector3(game.player.pitch, mo.angle - PI / 2, 0)
	cam.fov = settings.fov * 0.82
	sounds.position = Vector3.ZERO

const KEY_NAMES := {"b": "azul", "y": "amarilla", "r": "roja"}
## "E · USAR" junto a la mira cuando hay un interruptor, puerta o ascensor al alcance (o la llave que falta).
func _update_use_prompt() -> void:
	var t := ""
	var locked := false
	if state == "play" and game.player.playerstate == "live" and not (automap.active and not automap.overlay):
		var u := game.usable_line_ahead(game.player)
		if not u.is_empty():
			if u.key != "": t = "Necesitas la llave %s" % KEY_NAMES[u.key]; locked = true
			else: t = "E · USAR"
	hud.set_use_prompt(t, locked)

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
					hud.show_screen("HAS MUERTO", "", [], "Pulsa USAR para reintentar  ·  Esc para el menú")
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
	var t: int = inter.t
	var nm: String = level.title if map_name == "FOBOS1" else "%s: %s" % [map_name, _map_title(map_name)]
	var rows := [["ENEMIGOS", "%d %%" % inter.k], ["OBJETOS", "%d %%" % inter.i], ["SECRETOS", "%d %%" % inter.s], ["TIEMPO", "%d:%02d" % [t / 60, t % 60]]]
	if PARS.has(map_name): rows.append(["PAR", "%d:%02d" % [PARS[map_name] / 60, PARS[map_name] % 60]])
	hud.show_screen(nm.to_upper(), "COMPLETADO", rows, "Pulsa USAR para continuar" if inter.stage >= 4 else "")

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

## Tras la intermisión: siguiente nivel de la campaña (E1M1 → E1M2 → E1M3) o, al acabarla (o el Hangar
## de Fobos, que va suelto), pantalla final y menú.
func _after_intermission() -> void:
	hud.show_center("")
	var i := CAMPAIGN.find(map_name)
	if i >= 0 and map_name != CAMPAIGN_LAST and wad != null and wad.get_map(CAMPAIGN[i + 1]) != null:
		_start_level(CAMPAIGN[i + 1], true)
		return
	menu.end_title = "¡EPISODIO SUPERADO!" if map_name == CAMPAIGN_LAST else "¡NIVEL SUPERADO!"
	var p := game.player
	var t: int = game.leveltime / 35
	var where: String = level.title if map_name == "FOBOS1" else "%s: %s" % [map_name, _map_title(map_name)]
	var outro := "Has cruzado los tres primeros niveles de la base." if map_name == CAMPAIGN_LAST else "El resto de la base de Fobos sigue a oscuras."
	var txt := "Has limpiado %s en %d:%02d,\ncon %d de %d enemigos abatidos y %d de %d secretos.\n\n%s\nGracias por jugar." % [
		where, t / 60, t % 60, p.killcount, game.totalkills, p.secretcount, game.totalsecret, outro]
	_start_attract()
	menu.end_text = txt
	menu.open("end")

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

func _show_menu(on: bool, page := "main") -> void:
	menu.visible = on
	hud.visible = game != null and state != "menu"
	weapon.visible = hud.visible
	if post: post.visible = game != null
	if on:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		menu.in_game = state == "pause"
		_refresh_menu_wad()
		menu.open(page)

func _status(t: String) -> void:
	if menu: menu.set_status(t)
	print("[Fobos] ", t)

## Menú al estilo de DOOM (src/ui/main_menu.gd); aquí solo se atienden sus peticiones.
func _build_menu() -> void:
	menu = MainMenu.new()
	menu.settings = settings
	menu.version = VERSION
	menu.ui_sound = func(n: String) -> void: _ui_sound(n)
	ui.add_child(menu)
	menu.action.connect(_on_menu_action)
	file_dialog = FileDialog.new()
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.filters = PackedStringArray(["*.wad, *.WAD ; WAD de DOOM"])
	file_dialog.use_native_dialog = true
	file_dialog.file_selected.connect(func(p): _load_wad_file(p); menu.open("level"))
	menu.add_child(file_dialog)

func _on_menu_action(what: String, arg: Variant) -> void:
	match what:
		"resume": _pause(false)
		"new_game":
			skill = int(arg.skill)
			carry = null
			_start_level(String(arg.map), false)
		"load_wad": _open_wad_dialog()
		"abandon":
			hud.show_center("")
			_start_attract()
		"settings":
			_save_settings(); _apply_settings()
		"quit": _quit_game()

# ------------------------------------------------------------------ salida
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST: _quit_game()

var _quitting := false
var _watchdog: Thread
## Salida del juego (menú SALIR o la X de la ventana). Guarda los ajustes, para el sonido, cierra el
## diálogo de archivos si estaba abierto y deja un vigilante: si el apagado del motor se atasca
## (controlador de audio o de gráficos que no responde), el proceso termina igual a los
## QUIT_TIMEOUT_MS en vez de quedarse colgado con la ventana congelada.
func _quit_game() -> void:
	if _quitting: return
	_quitting = true
	_save_settings()
	if sounds: sounds.stop_all()
	if file_dialog and file_dialog.visible: file_dialog.hide()
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)   # desaparece ya de la pantalla
	_watchdog = Thread.new()
	_watchdog.start(_quit_watchdog.bind(OS.get_process_id()), Thread.PRIORITY_HIGH)
	get_tree().quit()

const QUIT_TIMEOUT_MS := 4000

func _exit_tree() -> void:
	if test.has("hangquit"): OS.delay_msec(30000)   # prueba: simula un apagado atascado (el vigilante debe cortarlo)

static func _quit_watchdog(pid: int) -> void:
	OS.delay_msec(QUIT_TIMEOUT_MS)
	OS.kill(pid)   # solo llega aquí si el motor no terminó de cerrarse

func _refresh_menu_wad() -> void:
	menu.e1m1_available = wad != null and wad.get_map("E1M1") != null
	menu.wad_name = wad_file
	menu.e1m1_title = "E1M1: " + _map_title("E1M1").to_upper()
	menu.more_maps = []
	if wad != null:
		for m in CAMPAIGN.slice(1):
			if wad.get_map(m) != null: menu.more_maps.append({"map": m, "title": "%s: %s" % [m, _map_title(m).to_upper()]})
	if _is_freedoom():
		menu.e1m1_note = "Freedoom, incluido" if wad_file == BUNDLED_WAD.get_file() else "Freedoom, de " + wad_file
	else:
		menu.e1m1_note = "DOOM, de " + wad_file

func _apply_settings() -> void:
	world_env.environment.glow_enabled = settings.glow
	world_env.environment.ssao_enabled = settings.ssao
	# resolución 3D por debajo de la nativa, reescalada con FSR (el HUD y los menús siguen nítidos)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), settings.dynres or test.has("fps"))
	if not settings.dynres: dyn_scale = 1.0
	_apply_scale()
	if game: game.player.autoaim = settings.autoaim
	weapon.bob_scale = 0.4 + 0.6 * float(settings.bob)
	sounds.volume_db = linear_to_db(maxf(settings.volume, 0.001))
	sounds.set_music_volume(settings.music)
	automap.overlay = settings.map_overlay
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if settings.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.get_name() != "headless":
		if DisplayServer.window_get_mode() != want: DisplayServer.window_set_mode(want)
		# el tamaño solo se impone al elegirlo (o al volver a ventana): si el jugador estira la ventana, se respeta
		var win_key := "%s|%s" % [settings.fullscreen, settings.winsize]
		if not settings.fullscreen and win_key != _applied_win: _apply_window_size()
		_applied_win = win_key

var _applied_win := ""
## Tamaño de la ventana en modo ventana ("1600x900"), sin pasar del área útil de la pantalla y centrada.
func _apply_window_size() -> void:
	var wh: PackedStringArray = str(settings.winsize).split("x")
	if wh.size() != 2: return
	var scr := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	var sz := Vector2i(mini(int(wh[0]), scr.size.x), mini(int(wh[1]), scr.size.y - 40))
	DisplayServer.window_set_size(sz)
	DisplayServer.window_set_position(scr.position + (scr.size - sz) / 2)

func _open_wad_dialog() -> void:
	file_dialog.popup_centered_ratio(0.7)

func _fill_maps() -> void:
	if menu: _refresh_menu_wad()

func _save_settings() -> void:
	var f := FileAccess.open("user://ajustes.json", FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(settings))

func _load_settings() -> void:
	if FileAccess.file_exists("user://ajustes.json"):
		var j = JSON.parse_string(FileAccess.get_file_as_string("user://ajustes.json"))
		if j is Dictionary:
			for k in j:
				if settings.has(k): settings[k] = j[k]
			if int(j.get("cfgver", 1)) < 2:   # antes de la v0.4.1 venían desactivados y había enemigos imposibles de alcanzar
				settings.freelook = true; settings.autoaim = true
			if int(j.get("cfgver", 1)) < 3:   # v0.5.1: correr siempre y el balanceo completo de DOOM mareaban en 3D
				settings.bob = 0.25; settings.always_run = false
			settings.cfgver = SETTINGS_VERSION
