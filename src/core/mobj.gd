## Proyecto Fobos — objeto de mapa (mobj_t de p_mobj.h). GPL-2.0-or-later.
class_name Mobj
extends RefCounted

static var next_id := 1

# flags de p_mobj.h
const SPECIAL := 1
const SOLID := 2
const SHOOTABLE := 4
const NOSECTOR := 8
const NOBLOCKMAP := 16
const AMBUSH := 32
const JUSTHIT := 64
const JUSTATTACKED := 128
const SPAWNCEILING := 256
const NOGRAVITY := 512
const DROPOFF := 0x400
const PICKUP := 0x800
const NOCLIP := 0x1000
const SLIDE := 0x2000
const FLOAT := 0x4000
const TELEPORT := 0x8000
const MISSILE := 0x10000
const DROPPED := 0x20000
const SHADOW := 0x40000
const NOBLOOD := 0x80000
const CORPSE := 0x100000
const INFLOAT := 0x200000
const COUNTKILL := 0x400000
const COUNTITEM := 0x800000
const SKULLFLY := 0x1000000
const NOTDMATCH := 0x2000000

var id := 0
var type := 0
var info: Dictionary
var x := 0.0
var y := 0.0
var z := 0.0
var px := 0.0          # posición del tic anterior (interpolación de la vista)
var py := 0.0
var pz := 0.0
var pangle := 0.0
var momx := 0.0
var momy := 0.0
var momz := 0.0
var angle := 0.0       # radianes, 0 = este, antihorario
var radius := 0.0
var height := 0.0
var flags := 0
var health := 0
var target: Mobj = null
var tracer: Mobj = null
var movedir := 8
var movecount := 0
var reactiontime := 0
var threshold := 0
var lastlook := 0
var player = null      # DoomPlayer
var removed := false
var sprite := 0
var frame := 0
var tics := 0
var state := 0
var fullbright := 0
var spawnpoint = null
var sector = null
var floorz := 0.0
var ceilingz := 0.0
var view = null        # nodo de la vista (lo gestiona ThingsView)

func _init(game, nx: float, ny: float, nz, ntype: int) -> void:
	id = next_id; next_id += 1
	type = ntype
	info = Defs.MOBJINFO[ntype]
	x = nx; y = ny
	radius = info.radius; height = info.height
	flags = info.flags; health = info.spawnhealth
	reactiontime = info.reactiontime if game.skill != 4 else 0
	lastlook = game.P() % 4
	sector = game.level.sector_at(x, y)
	floorz = sector.floorheight; ceilingz = sector.ceilingheight
	if typeof(nz) == TYPE_STRING:
		z = floorz if nz == "floor" else ceilingz - height
	else:
		z = float(nz)
	px = x; py = y; pz = z
	var st: Array = Defs.STATES[info.spawnstate]
	state = info.spawnstate; tics = st[2]; sprite = st[0]; frame = st[1]; fullbright = st[5]

func has_flag(name: String) -> bool:
	return (flags & Defs.MF[name]) != 0
