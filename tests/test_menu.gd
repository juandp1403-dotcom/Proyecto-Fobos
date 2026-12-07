## Pruebas del menú al estilo DOOM (src/ui/main_menu.gd): recorridos con el teclado y las peticiones que emite.
## godot --headless --path . -s tests/test_menu.gd
extends SceneTree

var got: Array = []
var fails := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	# sin WAD: E1M1 aparece pero no se puede elegir
	var m := _menu(false, false)
	_key(m, KEY_ENTER)                       # NUEVA PARTIDA
	_check(m.page == "level", "Intro en NUEVA PARTIDA abre «¿Qué nivel?»")
	_check(m.items[1].get("disabled", false), "sin WAD, E1M1 está desactivado")
	_key(m, KEY_DOWN)
	_check(m.sel == 2, "las flechas se saltan la opción desactivada (va a BUSCAR WAD)")
	_key(m, KEY_UP); _key(m, KEY_ENTER)      # HANGAR DE FOBOS
	_check(m.page == "skill" and m.sel == 2, "la dificultad empieza en «Hazme daño en abundancia»")
	_key(m, KEY_ENTER)
	_check(got.size() == 1 and got[0][0] == "new_game" and got[0][1].map == "FOBOS1" and got[0][1].skill == 2, "elige nivel y dificultad → new_game(FOBOS1, 2)")
	m.queue_free()
	# con WAD y en pausa
	got.clear()
	m = _menu(true, true)
	_check(m.items[0].text == "CONTINUAR", "en pausa la primera opción es CONTINUAR")
	_key(m, KEY_DOWN); _key(m, KEY_ENTER); _key(m, KEY_DOWN); _key(m, KEY_ENTER)
	_check(m.page == "skill" and m.chosen_map == "E1M1", "con WAD se puede elegir E1M1")
	_key(m, KEY_ESCAPE); _key(m, KEY_DOWN); _key(m, KEY_DOWN); _key(m, KEY_ENTER)   # Esc vuelve a la primera opción
	_check(m.page == "skill" and m.chosen_map == "E1M2", "y también empezar en E1M2 (campaña de tres niveles)")
	_key(m, KEY_ESCAPE); for _i in 3: _key(m, KEY_DOWN)
	_key(m, KEY_ENTER)
	_check(m.page == "skill" and m.chosen_map == "E1M3", "o en E1M3")
	_key(m, KEY_ESCAPE); _key(m, KEY_DOWN); _key(m, KEY_ENTER)
	_key(m, KEY_DOWN); _key(m, KEY_DOWN); _key(m, KEY_ENTER)
	_check(m.page == "nightmare" and got.is_empty(), "Pesadilla pide confirmación")
	_key(m, KEY_ESCAPE); _key(m, KEY_ESCAPE); _key(m, KEY_ESCAPE)
	_check(m.page == "main", "Esc vuelve página a página hasta el menú principal")
	_key(m, KEY_ESCAPE)
	_check(got.size() == 1 and got[0][0] == "resume", "Esc en el menú de pausa continúa la partida")
	# opciones: deslizador y casilla
	got.clear()
	m.open("options")
	var before: float = m.settings.sens
	_key(m, KEY_RIGHT)
	_check(m.settings.sens > before and got[0][0] == "settings", "→ sube la sensibilidad y avisa del cambio")
	for _i in 5: _key(m, KEY_DOWN)   # CORRER SIEMPRE es la 6.ª fila (v0.5.1, comodidad)
	_check(m.items[m.sel].text == "CORRER SIEMPRE" and m.list.get_child(m.sel).get_node("value").text == "NO", "CORRER SIEMPRE viene en NO (Shift corre)")
	_key(m, KEY_ENTER)
	_check(m.settings.always_run == true, "Intro activa CORRER SIEMPRE")
	for _i in 5: _key(m, KEY_DOWN)   # PANTALLA es la 11.ª fila
	var fs: bool = m.settings.fullscreen
	_key(m, KEY_ENTER)
	_check(m.settings.fullscreen != fs, "Intro cambia PANTALLA entre COMPLETA y VENTANA")
	_check(m.list.get_child(m.sel).get_node("value").text == ("COMPLETA" if m.settings.fullscreen else "VENTANA"), "PANTALLA muestra el modo elegido")
	_key(m, KEY_DOWN)                # TAMAÑO DE VENTANA
	_key(m, KEY_RIGHT)
	_check(m.settings.winsize == "1600x900", "→ pasa al siguiente tamaño de ventana")
	_key(m, KEY_LEFT); _key(m, KEY_LEFT)
	_check(m.settings.winsize == "1920x1080", "← desde el primero da la vuelta al último")
	# salir con confirmación
	got.clear()
	m.open("quit")
	_check(m.items[m.sel].text.begins_with("NO"), "al salir, la opción marcada es NO")
	_key(m, KEY_Y)
	_check(got.size() == 1 and got[0][0] == "quit", "S confirma la salida")
	print("RESULTADO: ", "todo bien" if fails == 0 else "%d fallos" % fails)
	quit(fails)

func _menu(wad: bool, pause: bool) -> MainMenu:
	var m := MainMenu.new()
	m.settings = {"sens": 1.0, "fov": 90.0, "volume": 0.8, "music": 0.7, "freelook": true, "invert": false,
		"autoaim": true, "glow": true, "fullscreen": false, "map_overlay": false, "winsize": "1280x720", "bob": 0.25, "always_run": false}
	m.e1m1_available = wad
	if wad: m.more_maps = [{"map": "E1M2", "title": "E1M2: CENTRO DE COMUNICACIONES"}, {"map": "E1M3", "title": "E1M3: ELIMINACIÓN DE RESIDUOS"}]
	m.wad_name = "doom1.wad"
	m.in_game = pause
	m.action.connect(func(n: String, a: Variant): got.append([n, a]))
	get_root().add_child(m)
	m.open("main")
	return m

func _key(m: MainMenu, k: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k; e.pressed = true
	m._input(e)

func _check(ok: bool, what: String) -> void:
	print("OK    " if ok else "FALLO ", what)
	if not ok: fails += 1
