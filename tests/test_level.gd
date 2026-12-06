extends SceneTree
func _init():
	var raw := Maps.compile(Maps.hangar())
	var lv := Level.new(raw)
	print("verts ", raw.vertices.size(), " lines ", raw.lines.size(), " sides ", raw.sides.size(), " sectors ", raw.sectors.size(), " polys ", lv.polys.size())
	var bad := 0
	var H: int = Maps.hangar().rows.size()
	var leg: Dictionary = Maps.hangar().legend
	for r in H:
		var row: String = Maps.hangar().rows[r]
		for c in row.length():
			var k := row[c]
			if not leg.has(k) or leg[k].get("solid", false): continue
			var s = lv.sector_at((c + 0.5) * 64, (H - r - 0.5) * 64)
			if s.floorheight != leg[k].get("floor", 0): bad += 1
	var sp := []
	for l in raw.lines:
		if l.special: sp.append("%d:%d" % [l.special, l.tag])
	print("specials ", " ".join(sp))
	print("FAIL %d" % bad if bad else "OK")
	quit()
