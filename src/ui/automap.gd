## Proyecto Fobos — automapa (port de am_map.c, sistema 14 del GDD, design/gdd/automap.md).
## Mapa vectorial con norte arriba: solo dibuja las líneas que el jugador ha visto, salvo con el
## mapa de la computadora (powers.allmap) o el truco IDDT. Solo lee el estado de la simulación.
##
## Controles: Tab abrir/cerrar · +/− zoom · 0 todo el mapa · F seguir al jugador · G cuadrícula ·
## M marca · C borrar marcas · flechas desplazar (sin seguir) · IDDT (1: todo el mapa, 2: también things).
class_name Automap
extends Control

# Colores aproximados a los índices de PLAYPAL que usa am_map.c.
const COL_WALL := Color(0.99, 0.0, 0.0)            # 176: pared de un solo lado
const COL_FDIFF := Color(0.75, 0.48, 0.29)         # 64: cambio de altura del suelo
const COL_CDIFF := Color(0.99, 0.99, 0.45)         # 231: cambio de altura del techo
const COL_TELE := Color(0.72, 0.0, 0.0)            # 184: teletransporte
const COL_TSWALL := Color(0.45, 0.45, 0.45)        # 96: dos lados sin cambios (solo con IDDT)
const COL_UNSEEN := Color(0.39, 0.39, 0.39)        # 99: no vista, con el mapa de la computadora
const COL_PLAYER := Color(1.0, 1.0, 1.0)           # 209
const COL_THING := Color(0.45, 0.99, 0.45)         # 112
const COL_GRID := Color(0.3, 0.3, 0.3, 0.6)
const COL_MARK := Color(0.9, 0.9, 0.9)
const KEY_COLORS := {26: Color(0.2, 0.3, 1), 32: Color(0.2, 0.3, 1), 99: Color(0.2, 0.3, 1), 133: Color(0.2, 0.3, 1),
	27: Color(1, 0.9, 0.2), 34: Color(1, 0.9, 0.2), 136: Color(1, 0.9, 0.2), 137: Color(1, 0.9, 0.2),
	28: Color(1, 0.2, 0.2), 33: Color(1, 0.2, 0.2), 134: Color(1, 0.2, 0.2), 135: Color(1, 0.2, 0.2)}
const TELEPORTS := [39, 97, 125, 126]
const VIEW_DIST := 1800.0      # unidades de mapa: más allá no se marca nada como visto
const VIEW_HALF_FOV := 1.15    # radianes (~66°): mitad del campo de visión más margen
const ZOOM_PER_SEC := 1.02 * 35.0 / 35.0   # M_ZOOMIN: ×1,02 por tic
const PAN_SPEED := 900.0       # unidades de mapa por segundo con las flechas

## Línea del arrow del jugador de am_map.c (player_arrow), en unidades de 8 = 1/16 del radio.
const ARROW := [[-7, 0, 7, 0], [7, 0, 4, 2], [7, 0, 4, -2], [-7, 0, -9, 2], [-7, 0, -9, -2], [-4, 0, -6, 2], [-4, 0, -6, -2]]

var game: DoomGame
var level: Level
var map_title := ""
var active := false
var overlay := false
var follow := true
var grid := false
var cheat := 0                 # 0 normal · 1 todo el mapa · 2 también things
var marks: Array = []          # Vector2 en coordenadas de mapa
var mapped := PackedByteArray()
var scale_mtof := 0.8          # píxeles por unidad de mapa
var center := Vector2.ZERO     # centro de la vista en coordenadas de mapa
var _cheat_buf := ""
var _title_l: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_title_l = Label.new()
	_title_l.add_theme_font_size_override("font_size", 18)
	_title_l.add_theme_color_override("font_color", Color(0.95, 0.85, 0.55))
	_title_l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_title_l.add_theme_constant_override("outline_size", 5)
	_title_l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_title_l.offset_left = 24; _title_l.offset_top = -132; _title_l.offset_bottom = -108
	_title_l.text = map_title
	add_child(_title_l)

## Prepara el automapa para un nivel nuevo: borra lo visto y las marcas.
func setup(g: DoomGame, title: String) -> void:
	game = g
	level = g.level
	map_title = title
	mapped = PackedByteArray()
	mapped.resize(level.lines.size())
	marks.clear()
	cheat = 0
	follow = true
	var vw := get_viewport_rect().size.x if is_inside_tree() else 1280.0
	scale_mtof = maxf(vw, 640.0) / 1600.0
	if _title_l: _title_l.text = title

func toggle() -> void:
	active = not active
	visible = active
	if active and game: center = Vector2(game.player.mo.x, game.player.mo.y)

## Marca como vistas las líneas al alcance de la vista del jugador. Recorre los sectores desde el
## del jugador cruzando solo líneas de dos lados con hueco (equivalente a la marca ML_MAPPED que
## pone el renderizador de DOOM; ver el apartado "Líneas visibles" del GDD). Llamar cada pocos tics.
func update_seen() -> void:
	if game == null or game.player.mo == null or game.player.mo.sector == null: return
	var mo := game.player.mo
	var pos := Vector2(mo.x, mo.y)
	var start = mo.sector
	var visited := {start.index: true}
	var queue := [start]
	var qi := 0
	while qi < queue.size() and qi < 256:
		var sec = queue[qi]; qi += 1
		for ln in sec.lines:
			var d := Level.dist_to_seg(pos.x, pos.y, ln)
			if d > VIEW_DIST: continue
			if d > 96.0 and not _in_view(pos, mo.angle, ln): continue
			mapped[ln.index] = 1
			var other = ln.backsector if ln.frontsector == sec else ln.frontsector
			if other == null or visited.has(other.index): continue
			var top := minf(ln.frontsector.ceilingheight, ln.backsector.ceilingheight)
			var bot := maxf(ln.frontsector.floorheight, ln.backsector.floorheight)
			if top <= bot: continue      # puerta cerrada: no se ve lo de detrás
			visited[other.index] = true
			queue.append(other)

func _in_view(pos: Vector2, ang: float, ln) -> bool:
	for p in [ln.a, ln.b, (ln.a + ln.b) * 0.5]:
		var a := atan2(p.y - pos.y, p.x - pos.x)
		if absf(angle_difference(ang, a)) < VIEW_HALF_FOV: return true
	return false

## Teclas del automapa. Devuelve true si la tecla se consumió.
func handle_key(ev: InputEventKey) -> bool:
	if not ev.pressed or ev.echo: return false
	var k := ev.physical_keycode
	# truco IDDT (también funciona con el mapa cerrado, como en DOOM)
	var ch := OS.get_keycode_string(k).to_lower()
	if ch.length() == 1:
		_cheat_buf = (_cheat_buf + ch).right(4)
		if _cheat_buf == "iddt":
			cheat = (cheat + 1) % 3
			_cheat_buf = ""
	if not active: return false
	match k:
		KEY_F: follow = not follow; return true
		KEY_G: grid = not grid; return true
		KEY_M:
			marks.append(Vector2(game.player.mo.x, game.player.mo.y) if follow else center)
			if marks.size() > 10: marks.pop_front()
			return true
		KEY_C: marks.clear(); return true
		KEY_0, KEY_KP_0: _fit_all(); return true
	return false

func _fit_all() -> void:
	var b := level.bounds
	if b.size.x <= 0 or b.size.y <= 0: return
	follow = false
	center = b.get_center()
	scale_mtof = minf(size.x / b.size.x, (size.y - 120.0) / b.size.y) * 0.92

## Panning con flechas cuando no se sigue al jugador (si es así, main.gd no mueve al jugador con ellas).
func is_panning() -> bool:
	return active and not follow

func _process(dt: float) -> void:
	if not active or game == null: return
	if Input.is_physical_key_pressed(KEY_EQUAL) or Input.is_physical_key_pressed(KEY_KP_ADD):
		scale_mtof = minf(scale_mtof * pow(1.02, dt * 35.0), 12.0)
	if Input.is_physical_key_pressed(KEY_MINUS) or Input.is_physical_key_pressed(KEY_KP_SUBTRACT):
		scale_mtof = maxf(scale_mtof / pow(1.02, dt * 35.0), 0.02)
	if follow:
		center = Vector2(game.player.mo.x, game.player.mo.y)
	else:
		var pan := Vector2(float(Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_LEFT)),
			float(Input.is_physical_key_pressed(KEY_UP)) - float(Input.is_physical_key_pressed(KEY_DOWN)))
		center += pan * PAN_SPEED * dt / maxf(scale_mtof, 0.05) * 0.8
	queue_redraw()

func _to_screen(p: Vector2) -> Vector2:
	return size * 0.5 + Vector2(p.x - center.x, center.y - p.y) * scale_mtof

func _draw() -> void:
	if game == null: return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45 if overlay else 1.0))
	var w := clampf(scale_mtof * 2.0, 1.0, 2.5)
	if grid: _draw_grid()
	var allmap: bool = game.player.powers.allmap > 0
	for ln in level.lines:
		if ln.flags & Level.ML_DONTDRAW and cheat == 0: continue
		var seen := mapped[ln.index] == 1
		var col: Color
		if not seen and cheat == 0:
			if not allmap: continue
			col = COL_UNSEEN
		else:
			col = _line_color(ln)
			if col.a == 0.0: continue
		draw_line(_to_screen(ln.a), _to_screen(ln.b), col, w, true)
	if cheat == 2: _draw_things()
	_draw_exits()
	_draw_keys()
	_draw_player()
	for i in marks.size():
		var s := _to_screen(marks[i])
		draw_string(get_theme_default_font(), s + Vector2(-4, 6), str(i), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, COL_MARK)

func _line_color(ln) -> Color:
	if KEY_COLORS.has(ln.special): return KEY_COLORS[ln.special]
	if ln.special in TELEPORTS: return COL_TELE
	if ln.backsector == null or ln.flags & Level.ML_SECRET: return COL_WALL
	if ln.backsector.floorheight != ln.frontsector.floorheight: return COL_FDIFF
	if ln.backsector.ceilingheight != ln.frontsector.ceilingheight: return COL_CDIFF
	if cheat > 0: return COL_TSWALL
	return Color(0, 0, 0, 0)

func _draw_grid() -> void:
	var step := 128.0
	var half := size * 0.5 / scale_mtof
	var x0 := floorf((center.x - half.x - level.bmox) / step) * step + level.bmox
	var y0 := floorf((center.y - half.y - level.bmoy) / step) * step + level.bmoy
	var x := x0
	while x < center.x + half.x:
		draw_line(_to_screen(Vector2(x, center.y - half.y)), _to_screen(Vector2(x, center.y + half.y)), COL_GRID, 1.0)
		x += step
	var y := y0
	while y < center.y + half.y:
		draw_line(_to_screen(Vector2(center.x - half.x, y)), _to_screen(Vector2(center.x + half.x, y)), COL_GRID, 1.0)
		y += step

func _draw_arrow(pos: Vector2, ang: float, radius: float, col: Color) -> void:
	var r := radius / 8.0
	var rot := Vector2.from_angle(ang)
	for seg in ARROW:
		var a := Vector2(seg[0], seg[1]) * r
		var b := Vector2(seg[2], seg[3]) * r
		a = Vector2(a.x * rot.x - a.y * rot.y, a.x * rot.y + a.y * rot.x) + pos
		b = Vector2(b.x * rot.x - b.y * rot.y, b.x * rot.y + b.y * rot.x) + pos
		draw_line(_to_screen(a), _to_screen(b), col, 2.0, true)

func _draw_player() -> void:
	var mo := game.player.mo
	var pos := Vector2(mo.x, mo.y)
	if game.leveltime > 0 and game.exited == null and false: pass
	_draw_arrow(pos, mo.angle, 16.0 * 8.0 / 7.0, COL_PLAYER)

## Llaves y calaveras que quedan en el nivel, siempre visibles (ayuda moderna, no está en DOOM): un rombo de
## su color con el nombre, para saber adónde ir cuando una puerta pide una llave.
const KEY_SPRITES := {"BKEY": ["LLAVE AZUL", Color(0.3, 0.45, 1)], "BSKU": ["CALAVERA AZUL", Color(0.3, 0.45, 1)],
	"YKEY": ["LLAVE AMARILLA", Color(1, 0.9, 0.2)], "YSKU": ["CALAVERA AMARILLA", Color(1, 0.9, 0.2)],
	"RKEY": ["LLAVE ROJA", Color(1, 0.25, 0.2)], "RSKU": ["CALAVERA ROJA", Color(1, 0.25, 0.2)]}
func _draw_keys() -> void:
	var pulse := 0.75 + 0.25 * sin(Time.get_ticks_msec() / 180.0)
	for mo in game.mobjs:
		if mo.removed: continue
		var k = KEY_SPRITES.get(Defs.SPRITES[mo.sprite])
		if k == null: continue
		var s := _to_screen(Vector2(mo.x, mo.y))
		var r := 9.0 * pulse + 4.0
		var c: Color = k[1]
		draw_colored_polygon(PackedVector2Array([s + Vector2(0, -r), s + Vector2(r, 0), s + Vector2(0, r), s + Vector2(-r, 0)]), c)
		draw_polyline(PackedVector2Array([s + Vector2(0, -r), s + Vector2(r, 0), s + Vector2(0, r), s + Vector2(-r, 0), s + Vector2(0, -r)]), Color(1, 1, 1), 1.5, true)
		draw_string(get_theme_default_font(), s + Vector2(r + 6, 6), k[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, c)

## Salida normal del nivel (interruptor 11 o línea 52), siempre visible como las llaves (ayuda moderna, v0.5.1):
## un cuadrado verde con "SALIDA". La salida secreta (51, 124) no se marca, para no destripar los secretos.
const EXIT_SPECIALS := [11, 52]
const COL_EXIT := Color(0.25, 1.0, 0.45)
func _draw_exits() -> void:
	var pulse := 0.75 + 0.25 * sin(Time.get_ticks_msec() / 180.0)
	for ln in level.lines:
		if not ln.special in EXIT_SPECIALS: continue
		draw_line(_to_screen(ln.a), _to_screen(ln.b), COL_EXIT, 4.0, true)
		var s := _to_screen((ln.a + ln.b) * 0.5)
		var r := 8.0 * pulse + 4.0
		draw_rect(Rect2(s - Vector2(r, r), Vector2(r, r) * 2.0), COL_EXIT)
		draw_rect(Rect2(s - Vector2(r, r), Vector2(r, r) * 2.0), Color(1, 1, 1), false, 1.5)
		draw_string(get_theme_default_font(), s + Vector2(r + 6, 6), "SALIDA", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, COL_EXIT)

func _draw_things() -> void:
	for mo in game.mobjs:
		if mo == game.player.mo or mo.removed: continue
		var p := Vector2(mo.x, mo.y)
		var r: float = maxf(mo.radius, 8.0)
		var tri: Array[Vector2] = []
		for k in 3:
			var a: float = mo.angle + [0.0, 2.5, -2.5][k]
			tri.append(_to_screen(p + Vector2.from_angle(a) * r * (1.0 if k == 0 else 0.7)))
		tri.append(tri[0])
		draw_polyline(PackedVector2Array(tri), COL_THING, 1.5, true)
