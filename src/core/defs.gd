## Proyecto Fobos — tablas de DOOM (info.c, d_items.c, sounds.c, m_random.c) cargadas de data/defs.json.
## Los mods pueden parchearlas con mods/<mod>/defs.json (ver README). GPL-2.0-or-later.
class_name Defs
extends RefCounted

static var loaded := false
static var SPRITES: Array = []
static var STATE_NAMES: Array = []
static var STATES: Array = []        # [sprite, frame, tics, action, next, fullbright]
static var MOBJINFO: Array = []
static var WEAPONINFO: Array = []
static var SFX_NAMES: Array = []
static var SFX_PRIO: Array = []
static var MUSIC_NAMES: Array = []
static var RNDTABLE: Array = []
static var MF: Dictionary = {}
static var MT: Dictionary = {}       # "TROOP" -> índice
static var SFX: Dictionary = {}      # "pistol" -> índice
static var BYDOOMED: Dictionary = {} # doomednum -> índice
static var SIDX: Dictionary = {}     # "S_PLAY" -> índice
static var patches_applied: Array = []

static func load_defs() -> void:
	if loaded: return
	var f := FileAccess.open("res://data/defs.json", FileAccess.READ)
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	SPRITES = d.sprites; STATE_NAMES = d.state_names; STATES = d.states; MOBJINFO = d.mobjinfo
	WEAPONINFO = d.weaponinfo; SFX_NAMES = d.sfx_names; SFX_PRIO = d.sfx_prio; MUSIC_NAMES = d.music_names
	RNDTABLE = d.rndtable; MF = d.mf
	for s in STATES:
		s[0] = int(s[0]); s[1] = int(s[1]); s[2] = int(s[2]); s[4] = int(s[4]); s[5] = int(s[5])
	for m in MOBJINFO:
		for k in m:
			if typeof(m[k]) == TYPE_FLOAT: m[k] = int(m[k])
	for k in MF: MF[k] = int(MF[k])
	for i in RNDTABLE.size(): RNDTABLE[i] = int(RNDTABLE[i])
	_reindex()
	loaded = true

static func _reindex() -> void:
	MT.clear(); SFX.clear(); BYDOOMED.clear(); SIDX.clear()
	for i in MOBJINFO.size():
		MT[str(MOBJINFO[i].name).substr(3)] = i
		if MOBJINFO[i].doomednum > 0: BYDOOMED[MOBJINFO[i].doomednum] = i
	for i in SFX_NAMES.size(): SFX[SFX_NAMES[i]] = i
	for i in STATE_NAMES.size(): SIDX[STATE_NAMES[i]] = i

static func S(state_name: String) -> int:
	return SIDX.get(state_name, 0)

## Aplica un parche de mod:
## {"things": {"MT_TROOP": {"spawnhealth": 80}}, "states": {"S_TROO_ATK3": {"tics": 4}},
##  "new_things": {"MT_ALIEN": {"copy_from": "MT_TROOP", "doomednum": 30001}}}
static func apply_patch(p: Dictionary, src: String) -> void:
	for nm in p.get("things", {}):
		var i: int = MT.get(str(nm).trim_prefix("MT_"), -1)
		if i < 0: push_warning("[Fobos] %s: thing desconocido %s" % [src, nm]); continue
		for k in p.things[nm]: MOBJINFO[i][k] = _resolve(k, p.things[nm][k])
	for nm in p.get("states", {}):
		var si: int = SIDX.get(nm, -1)
		if si < 0: continue
		var st: Dictionary = p.states[nm]
		if st.has("tics"): STATES[si][2] = int(st.tics)
		if st.has("action"): STATES[si][3] = st.action
		if st.has("next"): STATES[si][4] = SIDX.get(st.next, 0)
		if st.has("frame"): STATES[si][1] = int(st.frame)
	for nm in p.get("new_things", {}):
		var spec: Dictionary = p.new_things[nm]
		var base: int = MT.get(str(spec.get("copy_from", "MT_TROOP")).trim_prefix("MT_"), 0)
		var m: Dictionary = MOBJINFO[base].duplicate(true)
		m.name = nm
		for k in spec:
			if k != "copy_from": m[k] = _resolve(k, spec[k])
		MOBJINFO.append(m)
	_reindex()
	patches_applied.append(src)

static func _resolve(k: String, v):
	if typeof(v) == TYPE_STRING and str(v).begins_with("S_"): return SIDX.get(v, 0)
	if typeof(v) == TYPE_STRING and k.ends_with("sound"): return SFX.get(v, 0)
	if typeof(v) == TYPE_FLOAT: return int(v)
	return v
