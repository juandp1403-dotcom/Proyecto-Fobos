# Defs: tablas de things, estados, armas y sonidos

> **Status**: In Design · **Last Updated**: 2026-12-04 · **Layer**: Foundation · **Priority**: MVP
> **Port de**: `info.c`/`info.h` (`states[]`, `mobjinfo[]`, `sprnames[]`), `d_items.c` (`weaponinfo[]`), `sounds.c` (`S_sfx[]`, `S_music[]`) · **Key deps**: WAD/assets

## Overview
En DOOM todo el comportamiento de cada objeto está en **tablas de datos**: `mobjinfo` (vida, velocidad, radio, sonidos, flags…) y `states` (sprite, frame, duración en tics, función de acción y siguiente estado). Se portan **tal cual** a archivos de datos (`assets/data/defs/*.json`), que se pueden parchear desde los mods, igual que hacían DEHACKED y DECORATE. Las funciones de acción (`A_Chase`, `A_FirePistol`…) se resuelven **por nombre** desde un registro.

## Detailed Rules

### Archivos base (generados del código C, versionados en el repo)
| Archivo | Contenido | Origen |
|---|---|---|
| `states.json` | 967 estados: `{id:"S_TROO_RUN1", sprite:"TROO", frame:0, fullbright:false, tics:3, action:"A_Chase", next:"S_TROO_RUN2", misc1, misc2}` | `states[]` |
| `things.json` | 137 tipos: `{id:"MT_TROOP", doomednum:3001, spawnhealth:60, speed:8, radius:20, height:56, mass:100, damage:0, painchance:200, reactiontime:8, spawnstate, seestate, painstate, meleestate, missilestate, deathstate, xdeathstate, raisestate, seesound, attacksound, painsound, deathsound, activesound, flags:["SOLID","SHOOTABLE","COUNTKILL"]}` | `mobjinfo[]` |
| `weapons.json` | 9 armas: `{ammo:"clip", upstate, downstate, readystate, atkstate, flashstate}` | `weaponinfo[]` |
| `sounds.json` | `{name:"pistol", lump:"DSPISTOL", singularity, priority, link}` | `S_sfx[]` |
| `music.json` | `{name:"e1m1", lump:"D_E1M1"}` | `S_music[]` |
| `ammo.json` | `maxammo {200,50,300,50}`, `clipammo {10,4,20,1}` | `p_inter.c` |

- **Unidades originales:** velocidades, radios y alturas en unidades de mapa (no en punto fijo, salvo `speed` de proyectiles, que en `info.c` ya es `N*FRACUNIT` y se guarda como unidades enteras), duración en tics y probabilidades sobre 256. La conversión a punto fijo la hace el cargador.
- **Generador:** `tools/gen_defs.py` parsea `info.c`, `d_items.c` y `sounds.c` y escribe los JSON. Se ejecuta una vez y su salida se versiona. Así el port de las tablas es **mecánico**, sin errores de copia a mano.

### Registro de acciones
- `ActionRegistry` mapea `"A_Chase" → Callable` (en `src/sim/actions/*.gd`). El original referencia 74 funciones de acción distintas en `states[]`.
- Las acciones que todavía no estén portadas se registran como `stub` que avisa una vez por nombre (`push_warning`) y no hace nada. Así un thing con una acción pendiente no rompe el juego.
- Un mod puede **añadir** acciones nuevas con un script en `mods/<m>/actions/*.gd` (solo en modo desarrollador, porque ejecuta código).

### Parches desde mods (`mods/<m>/defs/*.json`)
```json
{ "things": { "MT_TROOP": { "spawnhealth": 80, "seesound": "bgsit1" } },
  "states": { "S_TROO_ATK3": { "tics": 4 } },
  "new_things": { "MT_ALIEN": { "copy_from": "MT_TROOP", "doomednum": 30001, "spawnstate": "S_ALIEN_STND" } } }
```
- Los parches se aplican en orden de capas. Solo se cambian los campos indicados.
- `copy_from` crea un tipo nuevo heredando todos los campos.
- **Validación al cargar:** estados a los que se apunta y no existen, sprites sin lumps o acciones desconocidas generan un aviso en `report()` y se sustituyen por valores seguros (`S_NULL`).

## Formulas
- **Fullbright:** en `info.c`, `frame | 0x8000` (`FF_FULLBRIGHT`) → `fullbright: true`, `frame & 0x7FFF`.
- **painchance** sobre 256: `P_Random() < painchance`. Se conserva el entero, no se convierte a 0–1.

## Edge Cases
- **Estados con `tics = -1`:** duran para siempre (cadáveres). Se conservan.
- **Estados encadenados con 0 tics:** se resuelven en el mismo tic (como `P_SetMobjState` con su bucle `do…while`). Un ciclo infinito de 0 tics se corta tras 1000 iteraciones y se informa.
- **Un mod cambia un campo que la reproducción de demos necesita intacto** (fase 2): al reproducir una demo se ignoran los parches de `defs/` y se avisa.
- **doomednum duplicado** entre un mod y la base: gana la capa superior y se avisa.

## Dependencies
- **Usa:** WAD/assets (validar sprites y sonidos).
- **Lo usan:** sim-core (thinkers), monster-ai, weapons, interactions, map-loader (spawn por doomednum) y audio.

## Tuning Knobs
Los propios JSON. Es el "DEHACKED" del proyecto.

## Acceptance Criteria
- [ ] `gen_defs.py` produce exactamente 967 estados (`NUMSTATES`), 137 tipos (`NUMMOBJTYPES`), 138 sprites y 109 entradas de sonido (incluida `sfx_None`) del `info.h` y `sounds.h` originales.
- [ ] Test: `MT_TROOP` tiene vida 60, velocidad 8, painchance 200, `seestate = S_TROO_RUN1`, y `S_TROO_RUN1` dura 3 tics con `A_Chase`.
- [ ] Un parche que pone `MT_TROOP.spawnhealth = 80` hace que el Imp aguante 80 sin tocar código.
- [ ] Una acción sin portar no rompe el juego y aparece una sola vez en el log.
- [ ] `copy_from` crea un monstruo nuevo colocable en un mapa con su doomednum.
