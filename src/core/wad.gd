## Proyecto Fobos — pila de WADs (port de w_wad.c / r_data.c). GPL-2.0-or-later.
## IWAD + PWADs: la última capa cargada gana, como W_CheckNumForName.
class_name WadStack
extends RefCounted

var lumps: Array = []          # [{name, data:PackedByteArray, ns, src}]
var iwad_name := ""
var _tex_defs = null
var _pal: PackedByteArray = PackedByteArray()

static func _rd_name(b: PackedByteArray, o: int) -> String:
	var s := ""
	for k in 8:
		var c := b[o + k]
		if c == 0: break
		s += char(c)
	return s.to_upper()

## Añade un WAD. Devuelve "IWAD", "PWAD" o "" si no es válido.
func add_wad(buf: PackedByteArray, src: String) -> String:
	if buf.size() < 12: return ""
	var id := buf.slice(0, 4).get_string_from_ascii()
	if id != "IWAD" and id != "PWAD": return ""
	var n := buf.decode_s32(4)
	var ofs := buf.decode_s32(8)
	var ns := ""
	for i in n:
		var p := ofs + i * 16
		if p + 16 > buf.size(): break
		var pos := buf.decode_s32(p)
		var size := buf.decode_s32(p + 4)
		var name := _rd_name(buf, p + 8)
		if name in ["S_START", "SS_START"]: ns = "S"; continue
		if name in ["F_START", "FF_START"]: ns = "F"; continue
		if name in ["P_START", "PP_START"]: ns = "P"; continue
		if name in ["S_END", "SS_END", "F_END", "FF_END", "P_END", "PP_END"]: ns = ""; continue
		if name.length() == 8 and (name.begins_with("F") or name.begins_with("P")) and name[2] == "_" and (name.ends_with("START") or name.ends_with("END")): continue
		if pos < 0 or size < 0 or pos + size > buf.size(): continue
		lumps.append({"name": name, "data": buf.slice(pos, pos + size), "ns": ns, "src": src})
	if id == "IWAD": iwad_name = src
	_tex_defs = null
	_pal = PackedByteArray()
	return id

func find(name: String, ns = null):
	name = name.to_upper()
	for i in range(lumps.size() - 1, -1, -1):
		var l = lumps[i]
		if l.name == name and (ns == null or l.ns == ns): return l
	return null

func has(name: String) -> bool:
	return find(name) != null

func map_names() -> Array:
	var out := []
	for i in lumps.size() - 1:
		var l = lumps[i]
		var nm: String = l.name
		var is_map := (nm.length() == 4 and nm[0] == "E" and nm[2] == "M") or (nm.length() == 5 and nm.begins_with("MAP"))
		if is_map and lumps[i + 1].name == "THINGS" and not out.has(nm): out.append(nm)
	out.sort()
	return out

func get_map(name: String):
	for i in range(lumps.size() - 2, -1, -1):
		if lumps[i].name == name and lumps[i + 1].name == "THINGS":
			var out := {}
			for k in range(1, 11):
				if i + k < lumps.size(): out[lumps[i + k].name] = lumps[i + k].data
			return out
	return null

# ---------------------------------------------------------------- gráficos
func palette() -> PackedByteArray:
	if _pal.is_empty():
		var l = find("PLAYPAL")
		if l: _pal = l.data.slice(0, 768)
	return _pal

## Decodifica un patch (columnas de posts) a Image RGBA8. Devuelve {img, leftoffset, topoffset} o null.
func decode_patch(data: PackedByteArray):
	var pal := palette()
	if data.size() < 8 or pal.is_empty(): return null
	var w := data.decode_s16(0)
	var h := data.decode_s16(2)
	if w <= 0 or h <= 0 or w > 4096 or h > 4096 or 8 + w * 4 > data.size(): return null
	var px := PackedByteArray()
	px.resize(w * h * 4)
	for x in w:
		var p := data.decode_s32(8 + x * 4)
		var guard := 0
		while p >= 0 and p < data.size() and guard < 256:
			guard += 1
			var top := data[p]
			if top == 255: break
			var length := data[p + 1]
			for j in length:
				var y := top + j
				if y >= h or p + 3 + j >= data.size(): break
				var c := data[p + 3 + j]
				var o := (y * w + x) * 4
				px[o] = pal[c * 3]; px[o + 1] = pal[c * 3 + 1]; px[o + 2] = pal[c * 3 + 2]; px[o + 3] = 255
			p += length + 4
	var img := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, px)
	return {"img": img, "leftoffset": data.decode_s16(4), "topoffset": data.decode_s16(6)}

func picture(name: String, ns = null):
	var l = find(name, ns)
	if l == null: l = find(name)
	if l == null: return null
	return decode_patch(l.data)

func flat(name: String) -> Image:
	var l = find(name, "F")
	var pal := palette()
	if l == null or pal.is_empty() or l.data.size() < 4096: return null
	var px := PackedByteArray()
	px.resize(64 * 64 * 4)
	for i in 4096:
		var c: int = l.data[i]
		px[i * 4] = pal[c * 3]; px[i * 4 + 1] = pal[c * 3 + 1]; px[i * 4 + 2] = pal[c * 3 + 2]; px[i * 4 + 3] = 255
	return Image.create_from_data(64, 64, false, Image.FORMAT_RGBA8, px)

## Tabla de texturas de pared (TEXTURE1/2 + PNAMES).
func texture_defs() -> Dictionary:
	if _tex_defs != null: return _tex_defs
	_tex_defs = {}
	var pn = find("PNAMES")
	if pn == null: return _tex_defs
	var pnames := []
	var np: int = pn.data.decode_s32(0)
	for i in np: pnames.append(_rd_name(pn.data, 4 + i * 8))
	for tl in ["TEXTURE1", "TEXTURE2"]:
		var l = find(tl)
		if l == null: continue
		var d: PackedByteArray = l.data
		var n := d.decode_s32(0)
		for i in n:
			var o := d.decode_s32(4 + i * 4)
			var nm := _rd_name(d, o)
			var w := d.decode_s16(o + 12)
			var h := d.decode_s16(o + 14)
			var pc := d.decode_s16(o + 20)
			var patches := []
			for j in pc:
				var q := o + 22 + j * 10
				var pi := d.decode_s16(q + 4)
				patches.append({"x": d.decode_s16(q), "y": d.decode_s16(q + 2), "name": pnames[pi] if pi >= 0 and pi < pnames.size() else ""})
			_tex_defs[nm] = {"w": w, "h": h, "patches": patches, "order": _tex_defs.size()}
	return _tex_defs

func wall_texture(name: String) -> Image:
	var defs := texture_defs()
	var key := name.to_upper()
	if not defs.has(key): return null
	var d = defs[key]
	var img := Image.create(d.w, d.h, false, Image.FORMAT_RGBA8)
	for p in d.patches:
		var l = find(p.name, "P")
		if l == null: l = find(p.name)
		if l == null: continue
		var pic = decode_patch(l.data)
		if pic == null: continue
		img.blend_rect(pic.img, Rect2i(0, 0, pic.img.get_width(), pic.img.get_height()), Vector2i(p.x, p.y))
	return img

## frames[f] = {rot: [ {name, flip} x8 ]}
func sprite_frames(spr: String) -> Array:
	var frames := []
	for l in lumps:
		if l.ns != "S" or not l.name.begins_with(spr): continue
		_add_rot(frames, l.name, 4, false)
		if l.name.length() >= 8: _add_rot(frames, l.name, 6, true)
	return frames

func _add_rot(frames: Array, name: String, at: int, flip: bool) -> void:
	var fi := name.unicode_at(at) - 65
	if fi < 0 or fi > 28: return
	while frames.size() <= fi: frames.append(null)
	if frames[fi] == null: frames[fi] = {"rot": [null, null, null, null, null, null, null, null]}
	var r := name.unicode_at(at + 1) - 48
	if r == 0:
		for k in 8: frames[fi].rot[k] = {"name": name, "flip": flip}
	elif r >= 1 and r <= 8:
		frames[fi].rot[r - 1] = {"name": name, "flip": flip}

# ---------------------------------------------------------------- sonido
## DMX: u16 formato(3), u16 rate, u32 muestras, PCM 8 bits sin signo.
func sound(name: String) -> AudioStreamWAV:
	var l = find(name)
	if l == null or l.data.size() < 8: return null
	var d: PackedByteArray = l.data
	if d.decode_u16(0) != 3: return null
	var rate := d.decode_u16(2)
	var n := mini(d.decode_u32(4), d.size() - 8)
	var pcm := PackedByteArray()
	var start := 8 + 16
	var count := maxi(0, n - 32)
	pcm.resize(count)
	for i in count: pcm[i] = (d[start + i] - 128) & 255   # a 8 bits con signo
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_8_BITS
	s.mix_rate = rate
	s.data = pcm
	return s
