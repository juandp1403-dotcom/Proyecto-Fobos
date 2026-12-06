## Proyecto Fobos — banco de texturas por NOMBRE de lump. GPL-2.0-or-later.
## Prioridad (la última capa gana): texturas propias de Fobos → WAD (IWAD + PWADs) → PNG de mods.
## Para cambiar una textura basta con poner mods/<mod>/textures/STARTAN3.png (o flats/, sky/).
class_name TextureBank
extends RefCounted

# animaciones de p_spec.c (animdefs): [es_pared, último, primero, tics]
const ANIMDEFS := [
	[false, "NUKAGE3", "NUKAGE1"], [false, "FWATER4", "FWATER1"], [false, "SWATER4", "SWATER1"], [false, "LAVA4", "LAVA1"],
	[false, "BLOOD3", "BLOOD1"], [false, "RROCK08", "RROCK05"], [false, "SLIME04", "SLIME01"], [false, "SLIME08", "SLIME05"],
	[false, "SLIME12", "SLIME09"], [true, "BLODGR4", "BLODGR1"], [true, "SLADRIP3", "SLADRIP1"], [true, "BLODRIP4", "BLODRIP1"],
	[true, "FIREWALL", "FIREWALA"], [true, "GSTFONT3", "GSTFONT1"], [true, "FIRELAVA", "FIRELAV3"], [true, "FIREMAG3", "FIREMAG1"],
	[true, "FIREBLU2", "FIREBLU1"], [true, "ROCKRED3", "ROCKRED1"], [true, "BFALL4", "BFALL1"], [true, "SFALL4", "SFALL1"],
	[true, "WFALL4", "WFALL1"], [true, "DBRAIN4", "DBRAIN1"]]
const LIQUIDS := ["NUKAGE", "FWATER", "SWATER", "LAVA", "BLOOD", "SLIME"]

var wad: WadStack = null
var mod_files := {}          # "textures/STARTAN3" -> ruta absoluta del PNG
var builtin_meta := {}
var cache := {}
var filtering_linear := false

func _init(w: WadStack, mods: Dictionary) -> void:
	wad = w
	mod_files = mods
	var f := FileAccess.open("res://assets/textures/textures.json", FileAccess.READ)
	if f: builtin_meta = JSON.parse_string(f.get_as_text())

func _img_tex(img: Image) -> ImageTexture:
	if img.get_format() != Image.FORMAT_RGBA8: img.convert(Image.FORMAT_RGBA8)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _load_mod_png(path: String) -> Image:
	var img := Image.new()
	if img.load(path) != OK: return null
	return img

## Devuelve {albedo, normal, emission, w, h, masked, liquid, frames:[albedo...]} para paredes ("wall"), suelos ("flat") o cielo ("sky").
func get_tex(name: String, kind: String) -> Dictionary:
	name = name.to_upper()
	var key := kind + ":" + name
	if cache.has(key): return cache[key]
	var r := {"albedo": null, "normal": null, "emission": null, "rough": null, "w": 64.0, "h": 64.0, "masked": false, "liquid": false, "frames": []}
	# 1) propias de Fobos
	if builtin_meta.has(name):
		var m: Dictionary = builtin_meta[name]
		r.albedo = load("res://assets/textures/%s.png" % name)
		if ResourceLoader.exists("res://assets/textures/%s_n.png" % name): r.normal = load("res://assets/textures/%s_n.png" % name)
		if m.emission: r.emission = load("res://assets/textures/%s_e.png" % name)
		if ResourceLoader.exists("res://assets/textures/%s_r.png" % name): r.rough = load("res://assets/textures/%s_r.png" % name)
		r.w = m.w; r.h = m.h
		r.liquid = name == "NUKAGE1"
	# 2) WAD
	if wad != null:
		var img: Image = null
		if kind == "flat":
			img = wad.flat(name)
		else:
			img = wad.wall_texture(name)
		if img != null:
			r.albedo = _img_tex(img); r.normal = null; r.emission = null; r.rough = null
			r.w = img.get_width(); r.h = img.get_height()
			r.masked = kind != "flat" and _has_alpha(img)
			for lq in LIQUIDS:
				if name.begins_with(lq): r.liquid = true; r.emission = r.albedo
			r.frames = _anim_frames(name, kind)
			if not r.liquid: r.normal = _relief_normal(img)
	# 3) mods (PNG con el mismo nombre)
	var folder: String = {"flat": "flats", "sky": "sky"}.get(kind, "textures")
	var mp: String = mod_files.get(folder + "/" + name, mod_files.get("textures/" + name, ""))
	if mp != "":
		var mimg := _load_mod_png(mp)
		if mimg != null:
			r.albedo = _img_tex(mimg); r.normal = null
			var nm: String = mod_files.get(folder + "/" + name + "_N", "")
			if nm != "": r.normal = _img_tex(_load_mod_png(nm))
			var em: String = mod_files.get(folder + "/" + name + "_E", "")
			if em != "": r.emission = _img_tex(_load_mod_png(em))
			if r.albedo == null or (not builtin_meta.has(name) and (wad == null or not (wad.texture_defs().has(name) or wad.find(name, "F")))):
				r.w = mimg.get_width(); r.h = mimg.get_height()
			r.masked = _has_alpha(mimg)
	if r.albedo == null:
		r.albedo = _checker()
	cache[key] = r
	return r

## Relieve para las texturas del WAD (que no traen normal map): alturas = luminancia, ampliadas ×4 con
## interpolación suave para que el relieve no salga en escalones de píxel, y convertidas a normal map.
const RELIEF_SCALE := 4
const RELIEF_STRENGTH := 6.0
func _relief_normal(src: Image) -> ImageTexture:
	var h: Image = src.duplicate()
	if h.is_compressed(): return null
	h.convert(Image.FORMAT_RGBA8)
	h.resize(h.get_width() * RELIEF_SCALE, h.get_height() * RELIEF_SCALE, Image.INTERPOLATE_CUBIC)
	h.convert(Image.FORMAT_L8)
	h.convert(Image.FORMAT_RGBA8)
	h.bump_map_to_normal_map(RELIEF_STRENGTH)
	h.generate_mipmaps()
	return ImageTexture.create_from_image(h)

func _has_alpha(img: Image) -> bool:
	return img.detect_alpha() != Image.ALPHA_NONE

func _checker() -> Texture2D:
	if cache.has("__checker"): return cache["__checker"]
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			img.set_pixel(x, y, Color(0.8, 0.1, 0.1) if ((x / 4 + y / 4) % 2) else Color(0.05, 0.05, 0.05))
	var t := _img_tex(img)
	cache["__checker"] = t
	return t

## Fotogramas de una textura animada del WAD (orden de lumps / de TEXTURE1), 8 tics por fotograma.
func _anim_frames(name: String, kind: String) -> Array:
	for a in ANIMDEFS:
		if a[0] != (kind != "flat"): continue
		var names := []
		if kind == "flat":
			var i0 := -1; var i1 := -1
			for i in wad.lumps.size():
				if wad.lumps[i].ns != "F": continue
				if wad.lumps[i].name == a[2] and i0 < 0: i0 = i
				if wad.lumps[i].name == a[1]: i1 = i
			if i0 < 0 or i1 < i0: continue
			for i in range(i0, i1 + 1):
				if wad.lumps[i].ns == "F": names.append(wad.lumps[i].name)
		else:
			var defs := wad.texture_defs()
			if not defs.has(a[2]) or not defs.has(a[1]): continue
			var o0: int = defs[a[2]].order; var o1: int = defs[a[1]].order
			for k in defs:
				if defs[k].order >= o0 and defs[k].order <= o1: names.append(k)
		if not names.has(name): continue
		var frames := []
		for n in names:
			var img: Image = wad.flat(n) if kind == "flat" else wad.wall_texture(n)
			if img: frames.append(_img_tex(img))
		return frames
	return []

## Imagen de un sprite del WAD o de un mod (para objetos sin modelo 3D). Se decodifica una sola vez:
## la vista la pide cada fotograma.
func sprite_image(lump: String):
	var key := "sprite:" + lump
	if cache.has(key): return cache[key]
	var r = _sprite_image(lump)
	cache[key] = r
	return r

func _sprite_image(lump: String):
	var mp: String = mod_files.get("sprites/" + lump, "")
	if mp != "":
		var img := _load_mod_png(mp)
		if img: return {"tex": _img_tex(img), "w": img.get_width(), "h": img.get_height(), "left": img.get_width() / 2, "top": img.get_height()}
	if wad == null: return null
	var pic = wad.picture(lump, "S")
	if pic == null: return null
	return {"tex": _img_tex(pic.img), "w": pic.img.get_width(), "h": pic.img.get_height(), "left": pic.leftoffset, "top": pic.topoffset}
