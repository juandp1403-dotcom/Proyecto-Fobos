## Prueba del blockmap (src/core/level.gd, _build_blockmap): cada línea tiene que aparecer en la consulta
## lines_in_box de cualquier caja que la toque, también cuando cae justo en el borde entre dos bloques
## (antes esas líneas no estaban en ningún bloque y el jugador, las balas y los monstruos las atravesaban:
## E1M2 línea 453, E1M3 línea 1812 de Freedoom). Usa el Hangar y los E1M1–E1M3 del Freedoom incluido.
## godot --headless --path . -s tests/test_blockmap.gd
extends SceneTree

const STEP := 8.0    # cada cuánto se comprueba un punto a lo largo de la línea
const BOX := 2.0     # semilado de la caja de consulta alrededor de cada punto
var fails := 0

func _init() -> void:
	Defs.load_defs()
	_check_level("FOBOS1", Level.new(Maps.compile(Maps.hangar())))
	var path := "res://data/freedoom/freedoom1.wad"
	if FileAccess.file_exists(path):
		var w := WadStack.new()
		w.add_wad(FileAccess.get_file_as_bytes(path), "freedoom1.wad")
		for map in ["E1M1", "E1M2", "E1M3"]:
			var raw := Level.parse_wad_map(map, w.get_map(map)); raw.sky = "SKY1"
			_check_level(map, Level.new(raw))
	print("RESULTADO: ", "todo bien" if fails == 0 else "%d fallos" % fails)
	quit(fails)

func _check_level(name: String, lv: Level) -> void:
	var missing := 0
	var on_edge := 0
	for ld in lv.lines:
		var a: Vector2 = ld.a; var b: Vector2 = ld.b
		if fmod(a.x - lv.bmox, 128.0) == 0.0 or fmod(a.y - lv.bmoy, 128.0) == 0.0: on_edge += 1
		var n := maxi(1, int(ceil(a.distance_to(b) / STEP)))
		for k in n + 1:
			var p := a.lerp(b, float(k) / n)
			var found := [false]   # array: las lambdas de GDScript copian las variables locales
			lv.lines_in_box([p.x - BOX, p.y - BOX, p.x + BOX, p.y + BOX], func(l):
				if l == ld:
					found[0] = true
					return false
				return true)
			if not found[0]: missing += 1; break
	_check(missing == 0, "%s: las %d líneas están en todos los bloques que tocan (%d empiezan en un borde de bloque; faltan %d)" % [name, lv.lines.size(), on_edge, missing])

func _check(ok: bool, what: String) -> void:
	print(("  ok  " if ok else "FALLO ") + what)
	if not ok: fails += 1
