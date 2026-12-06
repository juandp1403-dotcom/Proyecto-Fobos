# Systems Index: Proyecto Fobos (port fiel de DOOM)

> **Status**: Draft · **Created**: 2026-12-04 · **Updated**: 2026-12-05 · **Source Concept**: design/game-brief.md
> **Rigor**: standard · **Engine**: Godot 4.6/4.7, GDScript · **License**: GPL-2.0-or-later

## Overview
Port fiel de `linuxdoom-1.10` dividido en dos mitades que **no se tocan**:

1. **Simulación** (el "juego"): tics de 35 Hz, punto fijo, mapas, thinkers, IA, armas, especiales. Es un port directo de los `p_*.c`, `g_game.c` y `m_random.c`, y **no usa la física de Godot**.
2. **Presentación** (el "motor"): Godot dibuja, suena y lee el input a partir del estado de la simulación. Aquí está toda la escalabilidad: cualquier recurso pasa por el sistema de assets y sus capas de mods.

**Estilo:** todo el juego se presenta en **3D moderno** (decisión del 2026-12-04, confirmada el 2026-12-05; ver `renderer.md`). Cuando un documento de simulación dice "como el original" o habla de bugs que "se conservan", se refiere a la **jugabilidad**, nunca al aspecto.

Regla de oro: **la simulación nunca lee un recurso de presentación** (textura, sonido, nodo de escena). Solo usa nombres de lump y datos numéricos. Así se puede cambiar cualquier sprite sin alterar el juego.

## Systems Enumeration
| # | System | Layer | Priority | Status | Design Doc | Port de (C) | Depends On |
|---|---|---|---|---|---|---|---|
| 1 | WAD, assets y capas de mods | Foundation | MVP | Implemented | wad-assets.md | `w_wad.c`, `r_data.c` | — |
| 2 | Defs (tablas de things, estados, armas, sonidos) | Foundation | MVP | Implemented | defs-tables.md | `info.c`, `d_items.c`, `sounds.c` | 1 |
| 3 | Núcleo de simulación (tic, punto fijo, random, thinkers) | Foundation | MVP | Partial (floats, sin punto fijo 16.16) | sim-core.md | `m_fixed.c`, `tables.c`, `m_random.c`, `p_tick.c`, `d_main.c` | — |
| 4 | Cargador de mapas y geometría | Core | MVP | Implemented | map-loader.md | `p_setup.c` | 1, 3 |
| 5 | Render 3D moderno | Core | MVP | Implemented | renderer.md | `r_*.c` (solo como referencia visual) | 1, 4 |
| 6 | Movimiento y colisión | Core | MVP | Implemented | movement-collision.md | `p_map.c`, `p_maputl.c`, `p_mobj.c`, `p_user.c` | 3, 4 |
| 7 | Armas del jugador | Core | MVP | Implemented | weapons.md | `p_pspr.c` | 2, 6 |
| 8 | Interacciones (daño, pickups, muerte) | Core | MVP | Implemented | interactions.md | `p_inter.c` | 2, 6 |
| 9 | IA de monstruos | Feature | MVP | Implemented | monster-ai.md | `p_enemy.c`, `p_sight.c` | 6, 8 |
| 10 | Especiales de mapa | Feature | MVP | Implemented | map-specials.md | `p_spec.c`, `p_doors.c`, `p_plats.c`, `p_floor.c`, `p_ceilng.c`, `p_switch.c`, `p_lights.c`, `p_telept.c` | 4, 6 |
| 11 | HUD moderno, retrato y mensajes | Presentation | MVP | Implemented | status-bar.md | `st_stuff.c`, `st_lib.c`, `hu_stuff.c` | 1, 8 |
| 12 | Audio (SFX y música) | Presentation | MVP | Implemented | audio.md | `s_sound.c`, `sounds.c` | 1 |
| 13 | Front-end (menú, intermisión, fundido) | Presentation | MVP | Implemented | front-end.md | `m_menu.c`, `wi_stuff.c`, `f_wipe.c`, `d_main.c`, `g_game.c` | 1, 11 |
| 14 | Automapa | Presentation | Vertical Slice | Implemented | automap.md | `am_map.c` | 4 |
| 15 | Nivel E1M1 (especificación y verificación) | Feature | MVP | Pending verification (falta doom1.wad) | e1m1.md | datos del WAD | todos |
| — | Guardar/cargar, demos, multijugador | — | Later | Not Started | — | `p_saveg.c`, `g_game.c`, `d_net.c` | — |

## Arquitectura en Godot
```
Main (Node)
├── AssetDB (autoload)            ← sistema 1: WAD + mods. Solo lectura tras cargar
├── Defs (autoload)               ← sistema 2: tablas. Solo lectura
├── GameSession (Node)            ← sistema 3: dueño de la simulación (Level + thinkers + jugador)
│     └── corre P_Ticker 35 veces/s con acumulador de tiempo (independiente de los FPS)
├── WorldView (Node3D)            ← sistema 5: geometría + sprites; lee el estado de GameSession e interpola
├── HUDView (CanvasLayer)         ← sistemas 11, 14
├── AudioView (Node)              ← sistema 12
└── FrontEnd (CanvasLayer)        ← sistema 13
```
- **Simulación → presentación:** la presentación lee el estado (posiciones, frames, alturas de sectores) cada frame e **interpola** entre el tic anterior y el actual (siempre).
- **Eventos puntuales** (sonidos, mensajes, flashes): la simulación los encola en `GameSession.events` y la presentación los vacía cada frame.

## Design Order
1. WAD/assets → Defs → Sim core → Map loader → Renderer
2. Movement → Map specials → Weapons → Interactions → Monster AI
3. Status bar → Audio → Front-end → Automap → E1M1 (verificación final)
