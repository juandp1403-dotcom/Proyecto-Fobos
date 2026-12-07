## Proyecto Fobos — HUD moderno con la información de la barra de estado de DOOM (st_stuff.c):
## vida, armadura, munición, armas, llaves, mensajes de 4 s y destellos de pantalla rojo/amarillo
## calculados como las paletas de DOOM (damagecount / bonuscount), y el retrato del marine con la
## lógica de expresiones de ST_updateFaceWidget (design/gdd/status-bar.md).
class_name Hud
extends Control

var player: DoomPlayer
var tint: ColorRect
var msg_label: Label
var msg_time := 0.0
var center_label: RichTextLabel
var center_bg: ColorRect
var health_l: Label
var armor_l: Label
var ammo_l: Label
var weapon_l: Label
var table_l: Label
var arms_l: Label
var keys_l: Label
var arcs := []      # {ang, life}
var hit := 0.0
var font_big := 46
var accent := Color(1.0, 0.62, 0.2)
var mod_files := {}            # "hud/STFST01" -> PNG que sustituye ese retrato
var last_msg := ""
var portrait: Portrait

# --- retrato (port de st_stuff.c). Constantes de DOOM.
const FACESTRIDE := 8
const TURNOFFSET := 3
const OUCHOFFSET := 5
const EVILGRINOFFSET := 6
const RAMPAGEOFFSET := 7
const GODFACE := 40
const DEADFACE := 41
const EVILGRINCOUNT := 70
const STRAIGHTFACECOUNT := 17
const TURNCOUNT := 35
const RAMPAGEDELAY := 70
const MUCHPAIN := 20
var face_index := 0
var face_count := 0
var face_priority := 0
var old_weapons: Array = []
var st_oldhealth := -1
var last_attack_down := -1
var pain_old_health := -1
var pain_offset := 0
var random_number := 0
var face_rng := RandomNumberGenerator.new()     # aleatorio de la presentación: no toca la simulación

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	tint = ColorRect.new()
	tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tint.color = Color(0, 0, 0, 0)
	add_child(tint)
	# franja inferior: degradado oscuro + línea de acento, para que las cifras se lean sobre cualquier fondo
	var grad := Gradient.new()
	grad.set_color(0, Color(0, 0, 0, 0)); grad.set_color(1, Color(0.02, 0.015, 0.015, 0.82))
	grad.add_point(0.55, Color(0.02, 0.015, 0.015, 0.5))
	var gt := GradientTexture2D.new(); gt.gradient = grad
	gt.fill_from = Vector2(0, 0); gt.fill_to = Vector2(0, 1); gt.width = 4; gt.height = 64
	var shade := TextureRect.new()
	shade.texture = gt; shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	shade.offset_top = -150
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var line_g := Gradient.new()
	line_g.set_color(0, Color(accent, 0.0)); line_g.set_color(1, Color(accent, 0.0))
	line_g.add_point(0.5, Color(accent, 0.55))
	var lt := GradientTexture2D.new(); lt.gradient = line_g; lt.width = 64; lt.height = 1
	var line := TextureRect.new()
	line.texture = lt; line.stretch_mode = TextureRect.STRETCH_SCALE
	line.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	line.offset_top = -104; line.offset_bottom = -102
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)
	var bar := PanelContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -96
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.03, 0.035, 0.0)
	bar.add_theme_stylebox_override("panel", sb)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 36)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	bar.add_child(row)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 28)
	row.add_child(m)
	health_l = _stat(m, "VIDA", Color(1, 0.35, 0.3))
	armor_l = _stat(row, "ARMADURA", Color(0.35, 0.8, 0.45))
	portrait = Portrait.new()
	portrait.hud = self
	portrait.custom_minimum_size = Vector2(78, 84)
	row.add_child(portrait)
	keys_l = _small(row)
	var spacer := Control.new(); spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(spacer)
	arms_l = _small(row)
	table_l = _small(row)
	var m2 := MarginContainer.new()
	m2.add_theme_constant_override("margin_right", 28)
	row.add_child(m2)
	var v := VBoxContainer.new(); m2.add_child(v)
	ammo_l = _label(v, font_big, accent)
	ammo_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	weapon_l = _label(v, 16, Color(0.85, 0.85, 0.85))
	weapon_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	msg_label = _label(self, 20, Color(1, 0.9, 0.6))
	msg_label.position = Vector2(24, 18)
	center_bg = ColorRect.new()                 # velo detrás de los textos centrales (muerte, intermisión)
	center_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center_bg.color = Color(0.02, 0.01, 0.01, 0.62)
	center_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_bg.visible = false
	add_child(center_bg)
	# pantallas centrales (muerte, intermisión) con la letra gruesa de los menús
	var heavy := SystemFont.new()
	heavy.font_names = PackedStringArray(["Impact", "Haettenschweiler", "Arial Black", "Sans-Serif"])
	center_label = RichTextLabel.new()
	center_label.bbcode_enabled = true
	center_label.fit_content = true
	center_label.scroll_active = false
	center_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	center_label.custom_minimum_size = Vector2(960, 0)
	center_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_label.add_theme_font_override("normal_font", heavy)
	center_label.add_theme_font_size_override("normal_font_size", 36)
	center_label.add_theme_color_override("default_color", Color(0.92, 0.86, 0.8))
	center_label.add_theme_color_override("font_outline_color", Color(0.1, 0.0, 0.0))
	center_label.add_theme_constant_override("outline_size", 8)
	center_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	center_label.add_theme_constant_override("shadow_offset_x", 3); center_label.add_theme_constant_override("shadow_offset_y", 4)
	center_label.add_theme_constant_override("table_h_separation", 60)
	center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	center_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	center_label.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(center_label)

func _label(parent: Node, size: int, c: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("shadow_offset_x", 2); l.add_theme_constant_override("shadow_offset_y", 3)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _stat(parent: Node, title: String, c: Color) -> Label:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -6)
	parent.add_child(v)
	var n := _label(v, font_big, c)
	var t := _label(v, 13, Color(0.75, 0.75, 0.75))
	t.text = title
	return n

func _small(parent: Node) -> Label:
	var l := _label(parent, 15, Color(0.82, 0.82, 0.82))
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l

## Indicador junto a la mira de lo que se puede usar ("E · usar", o la llave que falta). "" lo oculta.
func set_use_prompt(t: String, locked := false) -> void:
	if use_label == null:
		use_label = _label(self, 20, Color(0.95, 0.95, 0.85))
		use_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		use_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		use_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
		use_label.position.y += 44
	use_label.text = t
	use_label.visible = t != ""
	use_label.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45) if locked else Color(0.95, 0.95, 0.85))

var use_label: Label

func show_message(t: String) -> void:
	msg_label.text = t
	msg_time = 4.0
	if t != "": last_msg = t

## Intro: vuelve a mostrar el último mensaje (como hu_stuff.c).
func repeat_message() -> void:
	if last_msg != "": show_message(last_msg)

## Reinicia el estado del retrato al empezar un nivel.
func reset_face() -> void:
	face_index = 0; face_count = 0; face_priority = 0
	st_oldhealth = -1; last_attack_down = -1; pain_old_health = -1
	old_weapons = player.weaponowned.duplicate() if player else []

## Un tic de ST_Ticker: aleatorio, expresión del retrato y vida anterior.
func tick() -> void:
	if player == null or player.mo == null: return
	if old_weapons.size() != player.weaponowned.size(): old_weapons = player.weaponowned.duplicate()
	if st_oldhealth < 0: st_oldhealth = player.health
	random_number = face_rng.randi() & 255
	_update_face()
	st_oldhealth = player.health

func _calc_pain_offset() -> int:
	var health := mini(player.health, 100)
	if health != pain_old_health:
		pain_offset = FACESTRIDE * (((100 - health) * 5) / 101)
		pain_old_health = health
	return pain_offset

## Port de ST_updateFaceWidget: la expresión de mayor prioridad gana.
func _update_face() -> void:
	var p := player
	if face_priority < 10 and p.health <= 0:
		face_priority = 9; face_index = DEADFACE; face_count = 1
	if face_priority < 9 and p.bonuscount:
		var grin := false
		for i in p.weaponowned.size():
			if old_weapons[i] != p.weaponowned[i]:
				grin = true
				old_weapons[i] = p.weaponowned[i]
		if grin:
			face_priority = 8; face_count = EVILGRINCOUNT
			face_index = _calc_pain_offset() + EVILGRINOFFSET
	if face_priority < 8 and p.damagecount and p.attacker != null and p.attacker != p.mo and is_instance_valid(p.attacker):
		face_priority = 7
		if p.health - st_oldhealth > MUCHPAIN:      # el bug del original: resta al revés
			face_count = TURNCOUNT
			face_index = _calc_pain_offset() + OUCHOFFSET
		else:
			var bad := atan2(p.attacker.y - p.mo.y, p.attacker.x - p.mo.x)
			var diff := angle_difference(p.mo.angle, bad)     # > 0: el atacante está a la izquierda
			face_count = TURNCOUNT
			face_index = _calc_pain_offset()
			if absf(diff) < PI / 4: face_index += RAMPAGEOFFSET
			elif diff < 0: face_index += TURNOFFSET            # mirar a la derecha
			else: face_index += TURNOFFSET + 1                 # mirar a la izquierda
	if face_priority < 7 and p.damagecount:
		if p.health - st_oldhealth > MUCHPAIN:
			face_priority = 7; face_count = TURNCOUNT
			face_index = _calc_pain_offset() + OUCHOFFSET
		else:
			face_priority = 6; face_count = TURNCOUNT
			face_index = _calc_pain_offset() + RAMPAGEOFFSET
	if face_priority < 6:
		if p.attackdown:
			if last_attack_down == -1: last_attack_down = RAMPAGEDELAY
			else:
				last_attack_down -= 1
				if last_attack_down == 0:
					face_priority = 5
					face_index = _calc_pain_offset() + RAMPAGEOFFSET
					face_count = 1
					last_attack_down = 1
		else:
			last_attack_down = -1
	if face_priority < 5 and (p.god or p.powers.invul):
		face_priority = 4; face_index = GODFACE; face_count = 1
	if face_count == 0:
		face_index = _calc_pain_offset() + (random_number % 3)
		face_count = STRAIGHTFACECOUNT
		face_priority = 0
	face_count -= 1

## Nombre de DOOM del retrato actual (STFST01…), para que un mod lo sustituya con un PNG.
func face_lump() -> String:
	if face_index == GODFACE: return "STFGOD0"
	if face_index == DEADFACE: return "STFDEAD0"
	var pain := face_index / FACESTRIDE
	var e := face_index % FACESTRIDE
	match e:
		0, 1, 2: return "STFST%d%d" % [pain, e]
		3: return "STFTR%d0" % pain
		4: return "STFTL%d0" % pain
		5: return "STFOUCH%d" % pain
		6: return "STFEVL%d" % pain
	return "STFKILL%d" % pain

## Texto central sencillo (vacío = ocultar).
func show_center(t: String) -> void:
	center_label.text = "[center]%s[/center]" % t if t != "" else ""
	center_bg.visible = t != ""

## Pantalla central con título grande en rojo, filas «etiqueta  valor» alineadas y una pista abajo.
func show_screen(title: String, sub: String, rows: Array, hint: String) -> void:
	var b := "[center][font_size=84][color=#dd2410]%s[/color][/font_size]" % title
	if sub != "": b += "\n[font_size=34][color=#f0d8c8]%s[/color][/font_size]" % sub
	b += "\n"
	if rows.size() > 0:
		b += "\n[table=2]"
		for r in rows:
			b += "[cell][color=#dd2410]%s[/color][/cell][cell][right]%s[/right][/cell]" % [r[0], r[1]]
		b += "[/table]"
	if hint != "": b += "\n\n[font_size=22][color=#c8b8a8]%s[/color][/font_size]" % hint
	b += "[/center]"
	center_label.text = b
	center_bg.visible = true

func on_hurt(from, cam_yaw: float, px: float, py: float) -> void:
	if from == null: return
	var ang: float = atan2(from.y - py, from.x - px) - cam_yaw
	arcs.append({"a": ang, "life": 0.8})

func on_hit() -> void:
	hit = 0.12

func update_hud(dt: float) -> void:
	var p := player
	if p == null: return
	health_l.text = "%d%%" % p.health
	armor_l.text = "%d%%" % p.armorpoints
	armor_l.add_theme_color_override("font_color", Color(0.35, 0.8, 0.45) if p.armortype <= 1 else Color(0.35, 0.55, 1.0))
	var am: int = DoomPlayer.AMMO[Defs.WEAPONINFO[p.readyweapon].ammo]
	ammo_l.text = "—" if am == 5 else str(p.ammo[am])
	weapon_l.text = DoomPlayer.WEAPON_NAMES[p.readyweapon].to_upper()
	var arms := "ARMAS  "
	for i in range(1, 8):
		var w := i if i < 7 else 7
		var owned: bool = p.weaponowned[w] or (i == 3 and p.weaponowned[8])
		arms += ("[%d] " if owned else " %d  ") % i
	arms_l.text = arms
	table_l.text = "BALAS %3d/%d\nCARTUCHOS %3d/%d\nCOHETES %3d/%d\nCELDAS %3d/%d" % [p.ammo[0], p.maxammo[0], p.ammo[1], p.maxammo[1], p.ammo[3], p.maxammo[3], p.ammo[2], p.maxammo[2]]
	var keys := ""
	for k in [["b", "AZUL"], ["y", "AMARILLA"], ["r", "ROJA"]]:
		if p.cards.get(k[0], false) or p.cards.get(k[0].to_upper(), false): keys += "● LLAVE %s\n" % k[1]
	keys_l.text = keys
	# destellos de pantalla como las paletas de DOOM (ST_doPaletteStuff)
	var c := Color(0, 0, 0, 0)
	var cnt := p.damagecount
	if p.powers.strength:
		cnt = maxi(cnt, 12 - (p.powers.strength >> 6))
	if cnt:
		var pal: int = mini((cnt + 7) >> 3, 7) + 1
		c = Color(1.0, 0.0, 0.0, pal / 8.0 * 0.55)
	elif p.bonuscount:
		var bp: int = mini((p.bonuscount + 7) >> 3, 3) + 1
		c = Color(1.0, 0.85, 0.3, bp / 4.0 * 0.28)
	elif p.powers.ironfeet > 4 * 32 or (p.powers.ironfeet & 8):
		c = Color(0.1, 0.8, 0.1, 0.2)
	if p.powers.invul > 4 * 32 or (p.powers.invul & 8):
		c = Color(1, 1, 1, 0.25)
	tint.color = c
	if msg_time > 0:
		msg_time -= dt
		if msg_time <= 0: msg_label.text = ""
	for a in arcs: a.life -= dt
	arcs = arcs.filter(func(a): return a.life > 0)
	hit = maxf(0.0, hit - dt)
	portrait.queue_redraw()
	queue_redraw()

func _draw() -> void:
	var c := size / 2
	var col := Color(1, 1, 1, 0.85)
	for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		draw_line(c + d * 5, c + d * 13, col, 2.0)
	if hit > 0:
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw_line(c + d * 7, c + d * 14, Color(1, 0.3, 0.2, hit / 0.12), 2.5)
	for a in arcs:
		var ang: float = -a.a - PI / 2     # 0 = delante (arriba de la pantalla)
		var r := minf(size.x, size.y) * 0.32
		draw_arc(c, r, ang - 0.35, ang + 0.35, 16, Color(1, 0.15, 0.1, a.life / 0.8), 7.0)


## Retrato moderno del marine (original de Fobos): un casco con visor dibujado por código.
## El visor mira hacia donde indica la expresión y cambia de color; el casco se agrieta con el dolor.
class Portrait extends Control:
	var hud: Hud
	var _cache := {}

	func _mod_tex(lump: String) -> Texture2D:
		if _cache.has(lump): return _cache[lump]
		var t: Texture2D = null
		var path: String = hud.mod_files.get("hud/" + lump, "")
		if path != "":
			var img := Image.load_from_file(path)
			if img: t = ImageTexture.create_from_image(img)
		_cache[lump] = t
		return t

	func _draw() -> void:
		if hud == null or hud.player == null: return
		var idx := hud.face_index
		var tex := _mod_tex(hud.face_lump())
		var c := size * 0.5
		if tex:
			var sc := minf(size.x / tex.get_width(), size.y / tex.get_height())
			var ts := Vector2(tex.get_width(), tex.get_height()) * sc
			draw_texture_rect(tex, Rect2(c - ts * 0.5, ts), false)
			return
		var dead := idx == Hud.DEADFACE
		var god := idx == Hud.GODFACE
		var pain := 0 if (dead or god) else idx / Hud.FACESTRIDE
		var e := -1 if (dead or god) else idx % Hud.FACESTRIDE
		var look := 0.0
		match e:
			0: look = -0.35
			2: look = 0.35
			3: look = 1.0
			4: look = -1.0
		var visor := Color(0.35, 0.85, 1.0)
		if e == Hud.OUCHOFFSET: visor = Color(1.0, 0.25, 0.15)
		elif e == Hud.EVILGRINOFFSET: visor = Color(0.4, 1.0, 0.35)
		elif e == Hud.RAMPAGEOFFSET: visor = Color(1.0, 0.45, 0.1)
		elif god: visor = Color(1.0, 0.9, 0.5)
		elif dead: visor = Color(0.12, 0.05, 0.05)
		visor = visor.lerp(Color(1.0, 0.3, 0.2), pain * 0.12)
		var shell := Color(0.30, 0.34, 0.30).lerp(Color(0.24, 0.2, 0.17), pain * 0.2)
		if god: shell = Color(0.75, 0.6, 0.25)
		var r := minf(size.x, size.y) * 0.42
		var tilt := 0.35 if dead else 0.0
		draw_set_transform(c, tilt, Vector2.ONE)
		# sombra, cuello y carcasa del casco
		draw_circle(Vector2(2, 4), r * 1.02, Color(0, 0, 0, 0.45))
		draw_rect(Rect2(Vector2(-r * 0.55, r * 0.55), Vector2(r * 1.1, r * 0.45)), shell.darkened(0.35))
		draw_circle(Vector2.ZERO, r, shell)
		draw_circle(Vector2(-r * 0.25, -r * 0.3), r * 0.55, shell.lightened(0.12))
		draw_circle(Vector2.ZERO, r * 0.98, Color(0, 0, 0, 0.0))
		# carrilleras
		for sx in [-1.0, 1.0]:
			var pts := PackedVector2Array([Vector2(sx * r * 0.95, -r * 0.05), Vector2(sx * r * 0.75, r * 0.75), Vector2(sx * r * 0.35, r * 0.85), Vector2(sx * r * 0.55, r * 0.1)])
			draw_colored_polygon(pts, shell.darkened(0.2))
		# visor: banda oscura con el brillo desplazado hacia donde mira
		var vr := Rect2(Vector2(-r * 0.78, -r * 0.22), Vector2(r * 1.56, r * 0.44))
		draw_rect(vr, Color(0.03, 0.04, 0.05))
		var glow_x := clampf(look, -1.0, 1.0) * r * 0.42
		var pulse := 0.85 + 0.15 * sin(Time.get_ticks_msec() / 160.0) if e == Hud.RAMPAGEOFFSET else 1.0
		for k in 3:
			var w := r * (0.5 - k * 0.13)
			draw_rect(Rect2(Vector2(glow_x - w * 0.5, -r * 0.13 + k * r * 0.02), Vector2(w, r * (0.26 - k * 0.04))), Color(visor, (0.35 + k * 0.3) * pulse))
		if e == Hud.EVILGRINOFFSET:
			draw_line(Vector2(-r * 0.3, r * 0.42), Vector2(r * 0.3, r * 0.42), visor, 2.0)
		# grietas y suciedad según el nivel de dolor
		var cracks := [[Vector2(0.3, -0.8), Vector2(0.15, -0.45), Vector2(0.28, -0.3)], [Vector2(-0.7, -0.4), Vector2(-0.45, -0.3)],
			[Vector2(0.75, 0.3), Vector2(0.5, 0.38), Vector2(0.55, 0.55)], [Vector2(-0.2, -0.95), Vector2(-0.1, -0.6), Vector2(-0.3, -0.45)]]
		var n := 4 if dead else pain
		for i in mini(n, cracks.size()):
			var pts := PackedVector2Array()
			for v in cracks[i]: pts.append(v * r)
			draw_polyline(pts, Color(0.05, 0.03, 0.02, 0.9), 1.6)
		if pain >= 2 or dead:
			draw_circle(Vector2(r * 0.4, r * 0.55), r * 0.12, Color(0.45, 0.05, 0.03, 0.8))
		if dead:
			draw_line(Vector2(-r * 0.6, -r * 0.18), Vector2(r * 0.6, r * 0.18), Color(0.6, 0.08, 0.05), 2.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
