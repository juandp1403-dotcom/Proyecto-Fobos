#!/usr/bin/env python3
"""Genera data/defs.json a partir de info.c, info.h, sounds.c, d_items.c, m_random.c y p_mobj.h
de linuxdoom-1.10 (GPL-2.0). Uso: python3 -I tools/gen_defs.py <ruta linuxdoom-1.10> <salida.json>"""
import re, sys, json

src, out = sys.argv[1], sys.argv[2]
rd = lambda f: open(f"{src}/{f}", encoding="latin-1").read()
info_c, info_h, sounds_c, items_c, rnd_c, mobj_h = map(rd, ["info.c", "info.h", "sounds.c", "d_items.c", "m_random.c", "p_mobj.h"])

# sprites
sprites = re.findall(r'"([A-Z0-9]{4})"', info_c[info_c.index("sprnames"):info_c.index("};", info_c.index("sprnames"))])

# state enum order
seg = info_h[info_h.index("typedef enum", info_h.index("NUMSPRITES")):info_h.index("NUMSTATES")]
state_names = re.findall(r"^\s*(S_[A-Z0-9_]+)", seg, re.M)
sidx = {n: i for i, n in enumerate(state_names)}

# states
st_block = info_c[info_c.index("state_t\tstates"):info_c.index("mobjinfo_t mobjinfo")]
states = []
for m in re.finditer(r"\{SPR_(\w+),(\d+),(-?\d+),\{(\w+)\},(S_\w+),(-?\d+),(-?\d+)\}", st_block):
    spr, frame, tics, act, nxt, m1, m2 = m.groups()
    frame = int(frame)
    states.append([sprites.index(spr), frame & 0x7FFF, int(tics), None if act == "NULL" else act,
                   sidx[nxt], 1 if frame & 0x8000 else 0])
assert len(states) == len(state_names), (len(states), len(state_names))

# flags
flagvals = {k: int(v, 0) for k, v in re.findall(r"(MF_[A-Z]+)\s*=\s*(0x[0-9a-fA-F]+|\d+)", mobj_h)}

# sounds
sfx = re.findall(r'\{\s*"(\w+)",\s*(true|false),\s*(-?\d+)', sounds_c[sounds_c.index("S_sfx[]"):])
sfx_names = [s[0] for s in sfx]
sfx_prio = [int(s[2]) for s in sfx]
music = re.findall(r'\{\s*"(\w+)",\s*0\s*\}', sounds_c[sounds_c.index("S_music[]"):sounds_c.index("S_sfx[]")])

def val(v):
    v = v.strip()
    if v.startswith("S_"): return sidx[v]
    if v.startswith("sfx_"): return 0 if v == "sfx_None" else sfx_names.index(v[4:])
    if "MF_" in v or v == "0" and False: pass
    m = re.match(r"^(-?\d+)\*FRACUNIT$", v)
    if m: return int(m.group(1))
    if re.match(r"^-?\d+$", v): return int(v)
    if "MF_" in v:
        f = 0
        for p in v.split("|"):
            p = p.strip()
            f |= flagvals.get(p, 0) if p.startswith("MF_") else int(p, 0)
        return f
    return v

mob_block = info_c[info_c.index("mobjinfo_t mobjinfo"):]
fields = ["doomednum", "spawnstate", "spawnhealth", "seestate", "seesound", "reactiontime", "attacksound",
          "painstate", "painchance", "painsound", "meleestate", "missilestate", "deathstate", "xdeathstate",
          "deathsound", "speed", "radius", "height", "mass", "damage", "activesound", "flags", "raisestate"]
mobj = []
for name, body in re.findall(r"\{\s*// (MT_\w+)(.*?)\n    \}", mob_block, re.S):
    vals = [l.split("//")[0].strip().rstrip(",") for l in body.strip().split("\n") if "//" in l]
    assert len(vals) == len(fields), (name, len(vals))
    d = {"name": name}
    for f, v in zip(fields, vals):
        d[f] = val(v) if v != "0" else 0
    mobj.append(d)

# weapons
wb = items_c[items_c.index("weaponinfo"):]
weapons = []
for am, up, dn, rdy, atk, fl in re.findall(r"\{\s*//[^\n]*\n\s*(am_\w+),\s*(S_\w+),\s*(S_\w+),\s*(S_\w+),\s*(S_\w+),\s*(S_\w+)", wb):
    weapons.append({"ammo": am[3:], "up": sidx[up], "down": sidx[dn], "ready": sidx[rdy], "atk": sidx[atk], "flash": sidx[fl]})

rndtable = [int(x) for x in re.findall(r"\d+", rnd_c[rnd_c.index("rndtable"):rnd_c.index("};", rnd_c.index("rndtable"))])[1:]]
assert len(rndtable) == 256, len(rndtable)

data = {"_comment": "GENERADO por tools/gen_defs.py desde linuxdoom-1.10 (id Software, GPL-2.0). Los mods pueden parchearlo con mods/<mod>/defs.json",
        "sprites": sprites, "state_names": state_names, "states": states, "mf": flagvals, "mobjinfo": mobj,
        "weaponinfo": weapons, "sfx_names": sfx_names, "sfx_prio": sfx_prio, "music_names": music, "rndtable": rndtable}
open(out, "w").write(json.dumps(data, separators=(",", ":")))
print("states", len(states), "mobj", len(mobj), "weapons", len(weapons), "sfx", len(sfx_names), "music", len(music), "sprites", len(sprites))
