## Proyecto Fobos — menús al estilo de los de DOOM (m_menu.c): pantallas apiladas con letras grandes,
## un cursor que parpadea junto a la opción elegida, Esc para volver y confirmación al salir.
## Arte propio: el logotipo es texto y el cursor es el icono del juego. GPL-2.0-or-later.
## main.gd escucha la señal `action` y hace el trabajo (empezar nivel, continuar, cargar WAD, salir).
class_name MainMenu
extends Control

signal action(name: String, arg: Variant)

const RED := Color(0.86, 0.13, 0.06)
const RED_HI := Color(1.0, 0.42, 0.18)
const RED_DIM := Color(0.42, 0.12, 0.08)
const INK := Color(0.12, 0.01, 0.0)
const TEXT := Color(0.9, 0.84, 0.78)
const SKILLS := ["Soy demasiado joven para morir", "Hey, no tan fuerte", "Hazme daño en abundancia", "Ultraviolencia", "Pesadilla"]

var settings: Dictionary = {}           # el mismo diccionario de ajustes de main.gd
var in_game := false                    # menú de pausa (hay partida en curso)
var e1m1_available := false             # hay un WAD con E1M1 cargado
var wad_name := ""
var e1m1_title := "E1M1: HANGAR"          # cambia con el WAD: "E1M1: PRISIÓN EXTERIOR" con Freedoom
var e1m1_note := ""
var more_maps: Array = []                # los siguientes niveles de la campaña: [{"map": "E1M2", "title": "E1M2: …"}]
var end_title := "¡NIVEL SUPERADO!"
var ui_sound: Callable = func(_n: String) -> void: pass
var version := ""

var page := "main"
var stack: Array[String] = []
var sel := 0
var items: Array = []                   # [{text, kind, ...}]
var chosen_map := "FOBOS1"
var end_text := ""

var heavy: SystemFont
var body: SystemFont
var logo: VBoxContainer
var page_title: Label
var list: VBoxContainer
var info: Label
var info_grid: GridContainer
var footer: Label
var status_l: Label
var cursor_tex: Texture2D
var blink := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	heavy = SystemFont.new()
	heavy.font_names = PackedStringArray(["Impact", "Haettenschweiler", "Arial Black", "Franklin Gothic Heavy", "Sans-Serif"])
	body = SystemFont.new()
	body.font_names = PackedStringArray(["Segoe UI", "Arial", "Sans-Serif"])
	cursor_tex = load("res://assets/icon.png")
	# velo: oscuro arriba y abajo, algo más claro en el centro para que se vea el hangar
	var veil := TextureRect.new()
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.stretch_mode = TextureRect.STRETCH_SCALE
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(0.02, 0.0, 0.0, 0.88), Color(0.03, 0.01, 0.01, 0.55), Color(0.02, 0.0, 0.0, 0.92)])
	var gt := GradientTexture2D.new(); gt.gradient = g; gt.fill_from = Vector2(0, 0); gt.fill_to = Vector2(0, 1)
	veil.texture = gt
	add_child(veil)
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 6)
	add_child(col)
	logo = VBoxContainer.new()
	logo.add_theme_constant_override("separation", -18)
	col.add_child(logo)
	logo.add_child(_text("PROYECTO", heavy, 40, RED, 8, true))
	logo.add_child(_text("FOBOS", heavy, 120, RED, 14, true))
	page_title = _text("", heavy, 44, TEXT, 8, true)
	col.add_child(page_title)
	var sp := Control.new(); sp.custom_minimum_size = Vector2(0, 8); col.add_child(sp)
	info = _text("", body, 20, TEXT, 4, true)
	info.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(info)
	info_grid = GridContainer.new()
	info_grid.columns = 2
	info_grid.add_theme_constant_override("h_separation", 36)
	info_grid.add_theme_constant_override("v_separation", 4)
	info_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(info_grid)
	var sp2 := Control.new(); sp2.custom_minimum_size = Vector2(0, 10); col.add_child(sp2)
	list = VBoxContainer.new()
	list.add_theme_constant_override("separation", 2)
	list.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(list)
	status_l = _text("", body, 18, Color(1, 0.82, 0.4), 4, true)
	status_l.autowrap_mode = TextServer.AUTOWRAP_WORD
	status_l.custom_minimum_size = Vector2(720, 0)
	status_l.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(status_l)
	footer = _text("", body, 15, Color(0.75, 0.68, 0.62), 3, true)
	footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	footer.offset_top = -38; footer.offset_bottom = -12
	add_child(footer)
	open("main")

func _text(t: String, f: Font, sz: int, c: Color, outline: int, centered: bool) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", outline)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("shadow_offset_x", 3)
	l.add_theme_constant_override("shadow_offset_y", 4)
	if centered: l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func set_status(t: String) -> void:
	if status_l: status_l.text = t

# ------------------------------------------------------------------ páginas
## Abre una página. `push` la apila para que Esc vuelva a la anterior.
func open(p: String, push := false) -> void:
	if push: stack.append(page)
	elif p == "main": stack.clear()
	page = p
	sel = 0
	if p != "level": set_status("")   # el aviso del WAD solo importa al elegir nivel
	_build_page()

func back() -> void:
	ui_sound.call("swtchx")
	if stack.is_empty():
		if in_game: action.emit("resume", null)
		elif page != "main": open("main")
		return
	var prev: String = stack.pop_back()
	page = prev; sel = 0
	_build_page()

func _build_page() -> void:
	items.clear()
	info.text = ""
	var rows: Array = []
	logo.visible = page in ["main", "quit"]
	match page:
		"main":
			page_title.text = ""
			if in_game: items.append({"text": "CONTINUAR", "do": func(): action.emit("resume", null)})
			items.append({"text": "NUEVA PARTIDA", "do": func(): open("level", true)})
			items.append({"text": "OPCIONES", "do": func(): open("options", true)})
			items.append({"text": "CÓMO SE JUEGA", "do": func(): open("help", true)})
			items.append({"text": "CRÉDITOS", "do": func(): open("credits", true)})
			if in_game: items.append({"text": "ABANDONAR PARTIDA", "do": func(): open("abandon", true)})
			items.append({"text": "SALIR", "do": func(): open("quit", true)})
		"level":
			page_title.text = "¿QUÉ NIVEL?"
			items.append({"text": "HANGAR DE FOBOS", "note": "nivel incluido", "do": func(): chosen_map = "FOBOS1"; open("skill", true)})
			if e1m1_available:
				items.append({"text": e1m1_title, "note": e1m1_note if e1m1_note != "" else "de " + wad_name, "do": func(): chosen_map = "E1M1"; open("skill", true)})
			else:
				items.append({"text": e1m1_title, "note": "pon doom1.wad junto al .exe", "disabled": true})
			for mm in more_maps:
				var mname: String = mm.map
				items.append({"text": mm.title, "do": func(): chosen_map = mname; open("skill", true)})
			# otro WAD (p. ej. tu doom1.wad para el E1M1 original de 1993)
			items.append({"text": "BUSCAR WAD…", "do": func(): action.emit("load_wad", null)})
		"skill":
			page_title.text = "ELIGE LA DIFICULTAD"
			for i in SKILLS.size():
				var k := i
				items.append({"text": SKILLS[i].to_upper(), "do": func():
					if k == 4: open("nightmare", true)
					else: _start(k)})
			sel = 2
		"nightmare":
			page_title.text = "PESADILLA"
			info.text = "Los monstruos son más rápidos, atacan sin parar\ny vuelven a levantarse. No es justo en absoluto.\n\n¿Seguro que quieres jugar así?"
			items.append({"text": "SÍ, ADELANTE", "do": func(): _start(4)})
			items.append({"text": "NO", "do": func(): back()})
			sel = 1
		"options":
			page_title.text = "OPCIONES"
			items.append({"text": "SENSIBILIDAD", "kind": "slider", "key": "sens", "min": 0.2, "max": 3.0, "step": 0.1})
			items.append({"text": "CAMPO DE VISIÓN", "kind": "slider", "key": "fov", "min": 70.0, "max": 110.0, "step": 2.0})
			items.append({"text": "VOLUMEN DE EFECTOS", "kind": "slider", "key": "volume", "min": 0.0, "max": 1.0, "step": 0.05})
			items.append({"text": "VOLUMEN DE MÚSICA", "kind": "slider", "key": "music", "min": 0.0, "max": 1.0, "step": 0.05})
			items.append({"text": "BALANCEO AL ANDAR", "kind": "slider", "key": "bob", "min": 0.0, "max": 1.0, "step": 0.05})
			items.append({"text": "CORRER SIEMPRE", "kind": "toggle", "key": "always_run"})
			items.append({"text": "MIRAR ARRIBA/ABAJO", "kind": "toggle", "key": "freelook"})
			items.append({"text": "INVERTIR EJE Y", "kind": "toggle", "key": "invert"})
			items.append({"text": "AUTOAPUNTADO VERTICAL", "kind": "toggle", "key": "autoaim"})
			items.append({"text": "BRILLO (BLOOM)", "kind": "toggle", "key": "glow"})
			items.append({"text": "PANTALLA", "kind": "choice", "key": "fullscreen", "options": [[true, "COMPLETA"], [false, "VENTANA"]]})
			items.append({"text": "TAMAÑO DE VENTANA", "kind": "choice", "key": "winsize",
				"options": [["1280x720", "1280 × 720"], ["1600x900", "1600 × 900"], ["1920x1080", "1920 × 1080"]]})
			items.append({"text": "AUTOMAPA SUPERPUESTO", "kind": "toggle", "key": "map_overlay"})
			items.append({"text": "OCLUSIÓN AMBIENTAL", "kind": "toggle", "key": "ssao"})
			items.append({"text": "RESOLUCIÓN DINÁMICA", "kind": "toggle", "key": "dynres"})
			items.append({"text": "RESOLUCIÓN 3D", "kind": "slider", "key": "res3d", "min": 0.5, "max": 1.0, "step": 0.05})
			items.append({"text": "VOLVER", "do": func(): back()})
		"help":
			page_title.text = "CÓMO SE JUEGA"
			rows = [["MOVERSE", "W A S D  ·  flechas"], ["MIRAR", "ratón  (← → para girar)"], ["DISPARAR", "clic izquierdo  ·  Ctrl"],
				["SALTAR", "Espacio"], ["USAR", "E  ·  clic derecho  (puertas e interruptores)"],
				["ARMAS", "1 – 7  ·  rueda del ratón  (la escopeta la sueltan los sargentos)"],
				["CORRER", "Shift  (o «Correr siempre» en Opciones; entonces Shift anda)"], ["AUTOMAPA", "Tab   (+ − zoom · F seguir · G rejilla)"],
				["REPETIR MENSAJE", "Intro"], ["PANTALLA COMPLETA", "F11  ·  Alt + Intro"], ["MENÚ", "Esc"],
				["MANDO", "sticks moverse y mirar · RB disparar · A saltar · X usar · Start menú"]]
			items.append({"text": "VOLVER", "do": func(): back()})
		"credits":
			page_title.text = "CRÉDITOS"
			info.text = "\n".join([
				"Proyecto Fobos " + version + "  ·  código bajo licencia GPL-2.0-or-later",
				"",
				"Lógica del juego portada del código de DOOM que id Software publicó",
				"con licencia GPL (linuxdoom-1.10). DOOM es una marca de id Software;",
				"este es un proyecto de fans sin relación con id Software, ZeniMax ni Microsoft.",
				"",
				"Nivel, texturas, modelos 3D, sonidos y música del Hangar de Fobos: originales.",
				"E1M1, E1M2 y E1M3 incluidos: Freedoom Phase 1 (© colaboradores de Freedoom, licencia BSD).",
				"Los WAD de id Software no van incluidos: el juego lee el tuyo si lo pones.",
				"Motor: Godot Engine (licencia MIT).",
				"",
				"Código fuente: github.com/juandp1403-dotcom/Proyecto-Fobos"])
			items.append({"text": "VOLVER", "do": func(): back()})
		"abandon":
			page_title.text = "¿ABANDONAR LA PARTIDA?"
			info.text = "Se pierde el progreso del nivel."
			items.append({"text": "SÍ", "do": func(): action.emit("abandon", null)})
			items.append({"text": "NO", "do": func(): back()})
			sel = 1
		"quit":
			page_title.text = "¿SALIR DE PROYECTO FOBOS?"
			items.append({"text": "SÍ, SALIR", "do": func(): action.emit("quit", null)})
			items.append({"text": "NO, SEGUIR", "do": func(): back()})
			sel = 1
		"end":
			page_title.text = end_title
			info.text = end_text
			items.append({"text": "VOLVER AL MENÚ", "do": func(): open("main")})
	info.visible = info.text != ""
	page_title.visible = page_title.text != ""
	for c in info_grid.get_children():
		info_grid.remove_child(c); c.queue_free()
	for r in rows:
		var a := _text(r[0], heavy, 24, RED, 6, false)
		a.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		info_grid.add_child(a)
		info_grid.add_child(_text(r[1], body, 21, TEXT, 4, false))
	info_grid.visible = rows.size() > 0
	_render()
	footer.text = "↑ ↓  elegir    ·    Intro  aceptar    ·    ← →  ajustar    ·    Esc  volver" if page == "options" else "↑ ↓  elegir    ·    Intro  aceptar    ·    Esc  volver"
	if version != "" and page == "main": footer.text += "        v" + version

func _start(k: int) -> void:
	ui_sound.call("pistol")
	action.emit("new_game", {"map": chosen_map, "skill": k})

# ------------------------------------------------------------------ dibujo de la lista
func _render() -> void:
	for c in list.get_children():
		list.remove_child(c); c.queue_free()
	var sz := (30 if items.size() <= 13 else 26) if page == "options" else (40 if items.size() <= 7 else 34)
	for i in items.size():
		var it: Dictionary = items[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		var cur := TextureRect.new()
		cur.texture = cursor_tex
		cur.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cur.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cur.custom_minimum_size = Vector2(sz + 6, sz + 6)
		cur.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cur.name = "cursor"
		row.add_child(cur)
		var l := _text(it.text, heavy, sz, RED, 7, false)
		l.name = "label"
		if it.get("kind", "") in ["slider", "toggle", "choice"]: l.custom_minimum_size = Vector2(380, 0)
		row.add_child(l)
		match it.get("kind", ""):
			"slider":
				var th := Thermo.new()
				th.name = "value"
				th.custom_minimum_size = Vector2(260, sz * 0.6)
				th.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				th.value = inverse_lerp(it.min, it.max, float(settings.get(it.key, it.min)))
				th.mouse_filter = Control.MOUSE_FILTER_IGNORE
				row.add_child(th)
			"toggle", "choice":
				var v := _text("", heavy, sz, TEXT, 7, false)
				v.name = "value"
				v.custom_minimum_size = Vector2(260, 0)
				row.add_child(v)
		if it.has("note"):
			var n := _text("(" + it.note + ")", body, 17, Color(0.72, 0.64, 0.58), 3, false)
			row.add_child(n)
		var idx := i
		row.mouse_entered.connect(func(): if sel != idx and not it.get("disabled", false): sel = idx; ui_sound.call("pstop"); _refresh())
		row.gui_input.connect(func(ev: InputEvent): _row_click(idx, row, ev))
		list.add_child(row)
	if items[sel].get("disabled", false): _move(1, false)
	_refresh()

func _refresh() -> void:
	for i in list.get_child_count():
		var row := list.get_child(i)
		var it: Dictionary = items[i]
		var on := i == sel
		var l: Label = row.get_node("label")
		var c := RED_DIM if it.get("disabled", false) else (RED_HI if on else RED)
		l.add_theme_color_override("font_color", c)
		(row.get_node("cursor") as TextureRect).modulate.a = 1.0 if on else 0.0
		var v := row.get_node_or_null("value")
		if v is Thermo:
			v.value = inverse_lerp(it.min, it.max, float(settings.get(it.key, it.min)))
			v.active = on
			v.queue_redraw()
		elif v is Label and it.get("kind", "") == "choice":
			v.text = _choice_label(it)
			v.add_theme_color_override("font_color", RED_HI if on else TEXT)
		elif v is Label:
			v.text = "SÍ" if settings.get(it.key, false) else "NO"
			v.add_theme_color_override("font_color", RED_HI if on else TEXT)

func _process(dt: float) -> void:
	if not visible or list.get_child_count() == 0: return
	blink += dt
	var row := list.get_child(clampi(sel, 0, list.get_child_count() - 1))
	var cur: TextureRect = row.get_node("cursor")
	cur.modulate.a = 1.0 if fmod(blink, 0.46) < 0.32 else 0.35     # parpadeo, como la calavera de DOOM

# ------------------------------------------------------------------ entrada
func _row_click(i: int, row: Control, ev: InputEvent) -> void:
	if not (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT): return
	var it: Dictionary = items[i]
	if it.get("disabled", false): return
	sel = i
	if it.get("kind", "") == "slider":
		var th: Control = row.get_node("value")
		var x: float = (row.get_global_mouse_position().x - th.global_position.x) / th.size.x
		if x >= 0.0 and x <= 1.0:
			_set_value(it, lerpf(it.min, it.max, x)); return
		_adjust(1)
		return
	_activate()

func _input(ev: InputEvent) -> void:
	if not visible: return
	if ev is InputEventKey and ev.pressed:
		var k: int = ev.physical_keycode
		var handled := true
		match k:
			KEY_UP, KEY_W: _move(-1)
			KEY_DOWN, KEY_S: _move(1)
			KEY_LEFT, KEY_A: _adjust(-1)
			KEY_RIGHT, KEY_D: _adjust(1)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if ev.alt_pressed: handled = false
				elif not ev.echo: _activate()
			KEY_ESCAPE, KEY_BACKSPACE:
				if not ev.echo: back()
			KEY_Y:
				if page in ["quit", "abandon", "nightmare"] and not ev.echo: sel = 0; _activate()
			KEY_N:
				if page in ["quit", "abandon", "nightmare"] and not ev.echo: back()
			_: handled = false
		if handled: get_viewport().set_input_as_handled()
	elif ev is InputEventJoypadButton and ev.pressed:
		match ev.button_index:
			JOY_BUTTON_DPAD_UP: _move(-1)
			JOY_BUTTON_DPAD_DOWN: _move(1)
			JOY_BUTTON_DPAD_LEFT: _adjust(-1)
			JOY_BUTTON_DPAD_RIGHT: _adjust(1)
			JOY_BUTTON_A: _activate()
			JOY_BUTTON_B, JOY_BUTTON_START: back()
		get_viewport().set_input_as_handled()

func _move(d: int, sound := true) -> void:
	for _i in items.size():
		sel = (sel + d + items.size()) % items.size()
		if not items[sel].get("disabled", false): break
	if sound: ui_sound.call("pstop")
	_refresh()

func _adjust(d: int) -> void:
	var it: Dictionary = items[sel]
	match it.get("kind", ""):
		"slider": _set_value(it, float(settings.get(it.key, it.min)) + d * float(it.step))
		"toggle": _activate()
		"choice": _cycle(it, d)

## Opción de lista ("choice"): ← → o Intro pasan a la siguiente; la vuelta es circular.
func _cycle(it: Dictionary, d: int) -> void:
	var opts: Array = it.options
	var i := 0
	for k in opts.size():
		if opts[k][0] == settings.get(it.key): i = k
	settings[it.key] = opts[posmod(i + d, opts.size())][0]
	ui_sound.call("pistol")
	action.emit("settings", null)
	_refresh()

func _choice_label(it: Dictionary) -> String:
	for o in it.options:
		if o[0] == settings.get(it.key): return o[1]
	return it.options[0][1]

func _set_value(it: Dictionary, v: float) -> void:
	v = clampf(snappedf(v, it.step), it.min, it.max)
	if is_equal_approx(v, float(settings.get(it.key, 0.0))): return
	settings[it.key] = v
	ui_sound.call("pstop")
	action.emit("settings", null)
	_refresh()

func _activate() -> void:
	var it: Dictionary = items[sel]
	if it.get("disabled", false): return
	match it.get("kind", ""):
		"toggle":
			settings[it.key] = not settings.get(it.key, false)
			ui_sound.call("pistol")
			action.emit("settings", null)
			_refresh()
		"slider": pass
		"choice": _cycle(it, 1)
		_:
			if it.has("do"):
				if not page in ["skill", "nightmare"]: ui_sound.call("pistol")
				(it.do as Callable).call()

## Barra de ajuste "termómetro" (la de m_menu.c: casillas con una marca deslizante).
class Thermo extends Control:
	var value := 0.5
	var active := false
	func _draw() -> void:
		var n := 16
		var w := size.x / n
		for i in n:
			var lit := (i + 0.5) / n <= value
			var c := Color(0.86, 0.13, 0.06) if lit else Color(0.18, 0.06, 0.05)
			if lit and active: c = Color(1.0, 0.42, 0.18)
			draw_rect(Rect2(i * w + 1, 0, w - 3, size.y), c)
		draw_rect(Rect2(0, 0, size.x - 2, size.y), Color(0.05, 0.0, 0.0), false, 2.0)
		var mx := clampf(value, 0.0, 1.0) * (size.x - 6)
		draw_rect(Rect2(mx, -4, 6, size.y + 8), Color(0.95, 0.9, 0.85))
