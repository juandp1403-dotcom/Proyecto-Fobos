## Proyecto Fobos — estructuras de nivel (port de p_setup.c y p_maputl.c). GPL-2.0-or-later.
## Formato común para mapas de WAD y para los niveles incluidos.
class_name Level
extends RefCounted

const ML_BLOCKING := 1
const ML_BLOCKMONSTERS := 2
const ML_TWOSIDED := 4
const ML_DONTPEGTOP := 8
const ML_DONTPEGBOTTOM := 16
const ML_SECRET := 32
const ML_SOUNDBLOCK := 64
const ML_DONTDRAW := 128

static var validcount := 1

var name := ""
var title := ""
var sky := "SKY1"
var music := ""
var vertices: Array = []      # Vector2
var lines: Array = []         # Dictionary por línea
var sides: Array = []
var sectors: Array = []
var things: Array = []
var polys: Array = []         # [{sector, pts:PackedVector2Array}] convexos, para suelos/techos y localizar sectores
var nodes: Array = []
var raw_ssectors: Array = []
var raw_segs: Array = []
var reject: PackedByteArray = PackedByteArray()
var bmox := 0.0
var bmoy := 0.0
var bmw := 0
var bmh := 0
var blocks: Array = []
var pgrid: Array = []
var bounds := Rect2()

# ------------------------------------------------------------------ parseo de un mapa de WAD
static func parse_wad_map(map_name: String, L: Dictionary) -> Dictionary:
	var raw := {"name": map_name, "vertices": [], "lines": [], "sides": [], "sectors": [], "things": []}
	var V: PackedByteArray = L.get("VERTEXES", PackedByteArray())
	for o in range(0, V.size() - 3, 4): raw.vertices.append(Vector2(V.decode_s16(o), V.decode_s16(o + 2)))
	var LD: PackedByteArray = L.get("LINEDEFS", PackedByteArray())
	for o in range(0, LD.size() - 13, 14):
		var back := LD.decode_u16(o + 12)
		raw.lines.append({"v1": LD.decode_u16(o), "v2": LD.decode_u16(o + 2), "flags": LD.decode_u16(o + 4), "special": LD.decode_u16(o + 6), "tag": LD.decode_s16(o + 8), "front": LD.decode_u16(o + 10), "back": -1 if back == 0xFFFF else back})
	var SD: PackedByteArray = L.get("SIDEDEFS", PackedByteArray())
	for o in range(0, SD.size() - 29, 30):
		raw.sides.append({"xoff": SD.decode_s16(o), "yoff": SD.decode_s16(o + 2), "top": WadStack._rd_name(SD, o + 4), "bottom": WadStack._rd_name(SD, o + 12), "mid": WadStack._rd_name(SD, o + 20), "sector": SD.decode_u16(o + 28)})
	var SE: PackedByteArray = L.get("SECTORS", PackedByteArray())
	for o in range(0, SE.size() - 25, 26):
		raw.sectors.append({"floor": SE.decode_s16(o), "ceil": SE.decode_s16(o + 2), "floorpic": WadStack._rd_name(SE, o + 4), "ceilpic": WadStack._rd_name(SE, o + 12), "light": SE.decode_s16(o + 20), "special": SE.decode_s16(o + 22), "tag": SE.decode_s16(o + 24)})
	var TH: PackedByteArray = L.get("THINGS", PackedByteArray())
	for o in range(0, TH.size() - 9, 10):
		raw.things.append({"x": TH.decode_s16(o), "y": TH.decode_s16(o + 2), "angle": TH.decode_s16(o + 4), "type": TH.decode_s16(o + 6), "options": TH.decode_s16(o + 8)})
	if L.has("NODES") and L.has("SSECTORS") and L.has("SEGS"):
		raw.nodes = []; raw.ssectors = []; raw.segs = []
		var N: PackedByteArray = L.NODES
		for o in range(0, N.size() - 27, 28):
			raw.nodes.append({"x": N.decode_s16(o), "y": N.decode_s16(o + 2), "dx": N.decode_s16(o + 4), "dy": N.decode_s16(o + 6), "c0": N.decode_u16(o + 24), "c1": N.decode_u16(o + 26)})
		var SS: PackedByteArray = L.SSECTORS
		for o in range(0, SS.size() - 3, 4): raw.ssectors.append({"n": SS.decode_u16(o), "first": SS.decode_u16(o + 2)})
		var SG: PackedByteArray = L.SEGS
		for o in range(0, SG.size() - 11, 12): raw.segs.append({"v1": SG.decode_u16(o), "v2": SG.decode_u16(o + 2), "line": SG.decode_u16(o + 6), "side": SG.decode_s16(o + 8)})
	if L.has("REJECT"): raw.reject = L.REJECT
	return raw

# ------------------------------------------------------------------ construcción
func _init(raw: Dictionary) -> void:
	name = raw.name
	title = raw.get("title", raw.name)
	sky = raw.get("sky", "SKY1")
	music = raw.get("music", "")
	vertices = raw.vertices
	for i in raw.sides.size():
		var s: Dictionary = raw.sides[i].duplicate()
		s.index = i
		sides.append(s)
	for i in raw.sectors.size():
		var r: Dictionary = raw.sectors[i]
		sectors.append({"index": i, "floorheight": float(r.floor), "ceilingheight": float(r.ceil), "lightlevel": int(r.light),
			"floorpic": r.floorpic, "ceilingpic": r.ceilpic, "special": int(r.special), "tag": int(r.tag),
			"lines": [], "thinker": null, "soundtarget": null, "validcount": 0, "soundtraversed": 0,
			"bbox": [INF, INF, -INF, -INF], "soundorg": null})
	for i in raw.lines.size():
		var l: Dictionary = raw.lines[i]
		var a: Vector2 = vertices[l.v1]
		var b: Vector2 = vertices[l.v2]
		var front = sides[l.front] if l.front >= 0 and l.front < sides.size() else null
		var back = sides[l.back] if l.back >= 0 and l.back < sides.size() else null
		var ln := {"index": i, "v1": l.v1, "v2": l.v2, "a": a, "b": b, "dx": b.x - a.x, "dy": b.y - a.y, "len": a.distance_to(b),
			"flags": int(l.flags), "special": int(l.special), "tag": int(l.tag), "frontside": front, "backside": back,
			"frontsector": sectors[front.sector] if front else null, "backsector": sectors[back.sector] if back else null,
			"bbox": [minf(a.x, b.x), minf(a.y, b.y), maxf(a.x, b.x), maxf(a.y, b.y)], "validcount": 0}
		if ln.backsector != null: ln.flags |= ML_TWOSIDED
		lines.append(ln)
	for ln in lines:
		for s in [ln.frontsector, ln.backsector]:
			if s == null: continue
			if not s.lines.has(ln): s.lines.append(ln)
			s.bbox[0] = minf(s.bbox[0], ln.bbox[0]); s.bbox[1] = minf(s.bbox[1], ln.bbox[1])
			s.bbox[2] = maxf(s.bbox[2], ln.bbox[2]); s.bbox[3] = maxf(s.bbox[3], ln.bbox[3])
	for s in sectors:
		if s.bbox[0] == INF: s.bbox = [0.0, 0.0, 0.0, 0.0]
		s.soundorg = {"x": (s.bbox[0] + s.bbox[2]) * 0.5, "y": (s.bbox[1] + s.bbox[3]) * 0.5, "is_soundorg": true}
	things = raw.things
	reject = raw.get("reject", PackedByteArray())
	_build_blockmap()
	if raw.has("polys"):
		for p in raw.polys: polys.append({"sector": sectors[p.sector], "pts": p.pts})
	elif raw.has("nodes") and raw.nodes.size() > 0:
		nodes = raw.nodes; raw_ssectors = raw.ssectors; raw_segs = raw.segs
		_carve_subsectors()
	_build_pgrid()

func _build_blockmap() -> void:
	var minx := INF; var miny := INF; var maxx := -INF; var maxy := -INF
	for v in vertices:
		minx = minf(minx, v.x); miny = minf(miny, v.y); maxx = maxf(maxx, v.x); maxy = maxf(maxy, v.y)
	bounds = Rect2(minx, miny, maxx - minx, maxy - miny)
	bmox = minx - 8; bmoy = miny - 8
	bmw = int(ceil((maxx - bmox) / 128.0)) + 1
	bmh = int(ceil((maxy - bmoy) / 128.0)) + 1
	blocks.resize(bmw * bmh)
	for i in blocks.size(): blocks[i] = []
	# Cada línea va en todos los bloques que toca, bordes incluidos: una línea justo sobre el borde
	# entre dos bloques (x o y múltiplo de 128 desde el origen) debe estar en los dos. Antes no entraba
	# en ninguno y se podía atravesar (pasaba en E1M2 y E1M3 de Freedoom).
	const M := 0.5
	for ln in lines:
		var x0 := maxi(0, int(floor((ln.bbox[0] - M - bmox) / 128.0))); var x1 := mini(bmw - 1, int(floor((ln.bbox[2] + M - bmox) / 128.0)))
		var y0 := maxi(0, int(floor((ln.bbox[1] - M - bmoy) / 128.0))); var y1 := mini(bmh - 1, int(floor((ln.bbox[3] + M - bmoy) / 128.0)))
		for by in range(y0, y1 + 1):
			for bx in range(x0, x1 + 1):
				var cx := bmox + bx * 128.0; var cy := bmoy + by * 128.0
				if box_on_line_side([cx - M, cy - M, cx + 128.0 + M, cy + 128.0 + M], ln) == -1: blocks[by * bmw + bx].append(ln)

## Recorre las líneas candidatas de una caja [x0,y0,x1,y1]. Si cb devuelve false, se detiene.
func lines_in_box(box: Array, cb: Callable) -> bool:
	validcount += 1
	var vc := validcount
	var x0 := maxi(0, int(floor((box[0] - bmox) / 128.0))); var x1 := mini(bmw - 1, int(floor((box[2] - bmox) / 128.0)))
	var y0 := maxi(0, int(floor((box[1] - bmoy) / 128.0))); var y1 := mini(bmh - 1, int(floor((box[3] - bmoy) / 128.0)))
	for by in range(y0, y1 + 1):
		for bx in range(x0, x1 + 1):
			for ln in blocks[by * bmw + bx]:
				if ln.validcount == vc: continue
				ln.validcount = vc
				if cb.call(ln) == false: return false
	return true

# ------------------------------------------------------------------ polígonos de subsector (técnica "GL nodes")
func _carve_subsectors() -> void:
	var big := PackedVector2Array([Vector2(bounds.position.x - 64, bounds.position.y - 64), Vector2(bounds.end.x + 64, bounds.position.y - 64), Vector2(bounds.end.x + 64, bounds.end.y + 64), Vector2(bounds.position.x - 64, bounds.end.y + 64)])
	_carve(nodes.size() - 1, big, 0)

func _carve(n: int, poly: PackedVector2Array, depth: int) -> void:
	if poly.size() < 3 or depth > 128: return
	if n & 0x8000:
		var ss = raw_ssectors[n & 0x7FFF]
		var p := poly
		var sector = null
		for k in ss.n:
			var sg = raw_segs[ss.first + k]
			var a: Vector2 = vertices[sg.v1]
			var b: Vector2 = vertices[sg.v2]
			# el subsector queda a la derecha del seg
			p = _clip(p, a, b - a, true)
			if sector == null:
				var ln = lines[sg.line]
				var sd = ln.backside if sg.side else ln.frontside
				if sd: sector = sectors[sd.sector]
		if sector != null and p.size() >= 3 and absf(_area(p)) > 0.5:
			polys.append({"sector": sector, "pts": p})
		return
	var nd = nodes[n]
	var o := Vector2(nd.x, nd.y)
	var d := Vector2(nd.dx, nd.dy)
	_carve(nd.c0, _clip(poly, o, d, true), depth + 1)
	_carve(nd.c1, _clip(poly, o, d, false), depth + 1)

## Recorta un polígono convexo por una recta. right=true conserva el lado "delantero" de DOOM.
static func _clip(poly: PackedVector2Array, o: Vector2, d: Vector2, right: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := poly.size()
	if n == 0: return out
	var sgn := -1.0 if right else 1.0
	for i in n:
		var p: Vector2 = poly[i]
		var q: Vector2 = poly[(i + 1) % n]
		var fp := ((p.y - o.y) * d.x - (p.x - o.x) * d.y) * sgn
		var fq := ((q.y - o.y) * d.x - (q.x - o.x) * d.y) * sgn
		if fp >= -0.001: out.append(p)
		if (fp > 0.001 and fq < -0.001) or (fp < -0.001 and fq > 0.001):
			out.append(p + (q - p) * (fp / (fp - fq)))
	return out

static func _area(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size():
		var a: Vector2 = p[i]
		var b: Vector2 = p[(i + 1) % p.size()]
		s += a.x * b.y - b.x * a.y
	return s * 0.5

func _build_pgrid() -> void:
	pgrid.resize(bmw * bmh)
	for i in pgrid.size(): pgrid[i] = []
	for pi in polys.size():
		var pts: PackedVector2Array = polys[pi].pts
		var r := Rect2(pts[0], Vector2.ZERO)
		for v in pts: r = r.expand(v)
		for by in range(maxi(0, int(floor((r.position.y - bmoy) / 128.0))), mini(bmh - 1, int(floor((r.end.y - bmoy) / 128.0))) + 1):
			for bx in range(maxi(0, int(floor((r.position.x - bmox) / 128.0))), mini(bmw - 1, int(floor((r.end.x - bmox) / 128.0))) + 1):
				pgrid[by * bmw + bx].append(pi)

## R_PointInSubsector → sector. Con BSP del WAD es exacto; sin él usa los polígonos.
func sector_at(x: float, y: float):
	if nodes.size() > 0:
		var n := nodes.size() - 1
		var guard := 0
		while not (n & 0x8000) and guard < 256:
			guard += 1
			var nd = nodes[n]
			var left: float = nd.dy * (x - nd.x)
			var right: float = (y - nd.y) * nd.dx
			n = nd.c0 if right < left else nd.c1
		var ss = raw_ssectors[n & 0x7FFF]
		var sg = raw_segs[ss.first]
		var ln = lines[sg.line]
		var sd = ln.backside if sg.side else ln.frontside
		if sd: return sectors[sd.sector]
	var bx := int(floor((x - bmox) / 128.0)); var by := int(floor((y - bmoy) / 128.0))
	if bx >= 0 and by >= 0 and bx < bmw and by < bmh:
		for pi in pgrid[by * bmw + bx]:
			if _in_convex(polys[pi].pts, x, y): return polys[pi].sector
	# fuera: sector de la línea más cercana
	# (las lambdas de GDScript capturan por valor: el estado va en un diccionario)
	var st := {"best": sectors[0], "bd": INF}
	lines_in_box([x - 128, y - 128, x + 128, y + 128], func(ln):
		var d := dist_to_seg(x, y, ln)
		if d < st.bd:
			st.bd = d
			st.best = ln.frontsector if point_on_line_side(x, y, ln) == 0 or ln.backsector == null else ln.backsector
		return true)
	return st.best

static func _in_convex(pts: PackedVector2Array, x: float, y: float) -> bool:
	var pos := false; var neg := false
	for i in pts.size():
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % pts.size()]
		var c := (b.x - a.x) * (y - a.y) - (b.y - a.y) * (x - a.x)
		if c > 0.001: pos = true
		elif c < -0.001: neg = true
		if pos and neg: return false
	return true

func check_reject(s1, s2) -> bool:
	if reject.is_empty(): return true
	var n: int = s1.index * sectors.size() + s2.index
	if (n >> 3) >= reject.size(): return true
	return not (reject[n >> 3] & (1 << (n & 7)))

func neighbors(sec) -> Array:
	var r := []
	for ln in sec.lines:
		var o = ln.backsector if ln.frontsector == sec else ln.frontsector
		if o != null and not r.has(o): r.append(o)
	return r

# ------------------------------------------------------------------ geometría (p_maputl.c)
## P_PointOnLineSide: 0 = delante (derecha), 1 = detrás.
static func point_on_line_side(x: float, y: float, l) -> int:
	if l.dx == 0: return (1 if l.dy > 0 else 0) if x <= l.a.x else (1 if l.dy < 0 else 0)
	if l.dy == 0: return (1 if l.dx < 0 else 0) if y <= l.a.y else (1 if l.dx > 0 else 0)
	var left: float = l.dy * (x - l.a.x)
	var right: float = (y - l.a.y) * l.dx
	return 0 if right < left else 1

## P_BoxOnLineSide: 0/1 si la caja está a un lado; -1 si la cruza. box=[x0,y0,x1,y1]
static func box_on_line_side(box: Array, l) -> int:
	var p1: int; var p2: int
	if l.dy == 0:
		p1 = 1 if box[3] > l.a.y else 0; p2 = 1 if box[1] > l.a.y else 0
		if l.dx < 0: p1 ^= 1; p2 ^= 1
	elif l.dx == 0:
		p1 = 1 if box[2] < l.a.x else 0; p2 = 1 if box[0] < l.a.x else 0
		if l.dy < 0: p1 ^= 1; p2 ^= 1
	elif l.dy * l.dx > 0:
		p1 = point_on_line_side(box[0], box[3], l); p2 = point_on_line_side(box[2], box[1], l)
	else:
		p1 = point_on_line_side(box[2], box[3], l); p2 = point_on_line_side(box[0], box[1], l)
	return p1 if p1 == p2 else -1

static func dist_to_seg(x: float, y: float, l) -> float:
	var t := clampf(((x - l.a.x) * l.dx + (y - l.a.y) * l.dy) / maxf(l.len * l.len, 1.0), 0.0, 1.0)
	return Vector2(x, y).distance_to(Vector2(l.a.x + t * l.dx, l.a.y + t * l.dy))
