# IA de monstruos

> **Status**: In Design · **Last Updated**: 2026-12-04 · **Layer**: Feature · **Priority**: MVP
> **Port de**: `p_enemy.c` (todo), `p_sight.c` (`P_CheckSight`), `p_mobj.c` (`P_SpawnMissile`, `P_ExplodeMissile`, `P_NightmareRespawn`) · **Key deps**: movement-collision, interactions, defs

## Overview
La IA de DOOM **no tiene pathfinding**. Los monstruos caminan en 8 direcciones hacia el objetivo con una heurística (`P_NewChaseDir`), deciden atacar con dados y se comunican con el mundo por el sonido (`P_NoiseAlert`) y la línea de visión (`P_CheckSight`). Se porta tal cual, **sin `NavigationAgent3D`**: precisamente esa "torpeza" (atascarse, rodear columnas a trompicones) es parte de cómo se juega DOOM. Los comportamientos concretos de cada monstruo salen de `states.json` y `things.json`. Este documento cubre el motor común y las acciones de los monstruos del episodio 1.

## Detailed Rules

### 1. Despertar (`A_Look`)
- `threshold = 0`. Si el sector tiene `soundtarget` (alguien hizo ruido y se propagó hasta aquí) → objetivo. Con `MF_AMBUSH` además necesita **verlo**.
- Si no, `P_LookForPlayers(allaround = false)`: busca jugadores vivos **con línea de visión** y dentro de los 180° frontales (o a menos de `MELEERANGE` aunque estén detrás).
- Al despertar: `seesound` (variantes aleatorias para zombis `posit1–3` y para imps `bgsit1–2`; el Cyberdemon y la Spider suenan a volumen completo) → `seestate`.

### 2. Persecución (`A_Chase`, en cada frame de carrera: cada 2–4 tics según el monstruo)
1. `reactiontime−−` si > 0. `threshold−−` si > 0 (o a 0 si el objetivo murió).
2. **Gira hacia `movedir`** de 45° en 45°.
3. Sin objetivo válido → buscar jugador o volver a `spawnstate`.
4. **`MF_JUSTATTACKED`:** lo quita y solo elige nueva dirección (sin atacar). En Nightmare o con `-fast`, no.
5. **Melee:** si tiene `meleestate` y `P_CheckMeleeRange` (`dist < MELEERANGE − 20 + radio_objetivo` y línea de visión) → `attacksound` + `meleestate`.
6. **Distancia:** si tiene `missilestate`, `movecount == 0` (o Nightmare) y `P_CheckMissileRange` → `missilestate` + `MF_JUSTATTACKED`.
7. Multijugador: posible cambio de objetivo (fuera de alcance).
8. **Moverse:** `−−movecount < 0` o `P_Move` falla → `P_NewChaseDir`.
9. `activesound` con `P_Random() < 3`.

### 3. Moverse (`P_Move`, `P_TryWalk`, `P_NewChaseDir`)
- `P_Move`: avanza `speed` unidades en `movedir` (8 direcciones con `xspeed/yspeed` de 47 000/65 536 en las diagonales) usando `P_TryMove`. Si falla y hay líneas especiales tocadas, intenta **usarlas** (así los monstruos abren puertas) y vuelve a `DI_NODIR`.
- `P_TryWalk`: si se mueve, `movecount = P_Random() & 15`.
- `P_NewChaseDir`: (a) diagonal directa hacia el objetivo si `|Δx|` y `|Δy|` > 10; (b) los dos ejes, en orden aleatorio (`P_Random() > 200`) o empezando por el mayor; (c) la dirección anterior; (d) barrido de las 8 direcciones en un sentido aleatorio; (e) como último recurso, darse la vuelta. **Nunca elige la dirección opuesta** salvo en (e).

### 4. Decidir disparar (`P_CheckMissileRange`)
Necesita línea de visión. Con `MF_JUSTHIT` (le acaban de dar) → dispara seguro. Con `reactiontime > 0` → no. Si no: `dist = AproxDistance − 64` (`−128` más si no tiene melee), `>> 16`; ajustes por tipo (Arch-Vile máx. 896; Revenant no dispara de cerca; Cyberdemon, Spider y Lost Soul `dist/2`); `dist = min(dist, 200)` (160 para el Cyberdemon); **dispara si `P_Random() >= dist`**.

### 5. Línea de visión (`P_CheckSight`)
1. **REJECT** (tabla sector × sector del WAD): si dice "no visible" → no.
2. Si no, trazado por el **BSP** entre los ojos del que mira (`z + height − height/4`) y el cuerpo del objetivo, comprobando aberturas y pendientes en cada línea de dos lados.

### 6. Ruido (`P_NoiseAlert` → `P_RecursiveSound`)
Recorre los sectores conectados por **líneas de dos lados con abertura** (las puertas cerradas bloquean). Cruzar una línea `ML_SOUNDBLOCK` cuenta 1; el ruido **se detiene al cruzar la segunda**. Cada sector alcanzado guarda `soundtarget = jugador`.

### 7. Proyectiles (`P_SpawnMissile`, `P_ExplodeMissile`)
- Salen desde `z + 32`, apuntando al objetivo (con dispersión `(P_Random() − P_Random()) << 20` si el objetivo es "sombra", `MF_SHADOW`). Velocidad = `info.speed`. `momz` = altura relativa / tiempo de vuelo.
- `P_CheckMissileSpawn`: avanzan medio paso al nacer (`tics −= P_Random() & 3`); si ya chocan, explotan en el sitio.
- Impacto: `damage = ((P_Random() % 8) + 1) × info.damage`. Los proyectiles **no dañan a monstruos de su misma especie** (explotan sin daño), salvo a jugadores. El Barón y el Caballero cuentan como la misma especie.

### 8. Monstruos del episodio 1 (acciones a portar)
| Monstruo (doomednum) | Vida | Ataque (acción) | Daño |
|---|---|---|---|
| Zombi (3004) | 20 | `A_PosAttack`: hitscan, 1 bala con dispersión `<<20` | `((P_Random() % 5) + 1) × 3` |
| Sargento (9) | 30 | `A_SPosAttack`: 3 perdigones hitscan | 3 × `((P_Random() % 5) + 1) × 3` |
| Imp (3001) | 60 | `A_TroopAttack`: garra si está en melee; si no, `MT_TROOPSHOT` | garra `(P_Random() % 8 + 1) × 3`; bola `(1–8) × 3` |
| Demonio (3002) / Espectro (58) | 150 | `A_SargAttack`: mordisco | `(P_Random() % 10 + 1) × 4` |
| Lost Soul (3006) | 100 | `A_SkullAttack`: carga a 20 u/tic | `(1–8) × 3` al chocar |
| Barón (3003) | 1000 | `A_BruisAttack`: garra o `MT_BRUISERSHOT` | garra `(P_Random() % 8 + 1) × 10`; bola `(1–8) × 8` |
| Barril (2035) | 20 | `A_Explode` al morir | radio 128 |
- Además las comunes: `A_FaceTarget`, `A_Pain`, `A_Scream` (sonidos de muerte aleatorios), `A_XScream`, `A_Fall` (quitar `SOLID`), `A_BossDeath` (en E1M8: los dos Barones abren la salida con el tag 666), `A_Explode`, `A_Look` y `A_Chase`.
- **Espectro:** el Demonio con `MF_SHADOW` (efecto *fuzz* en el render; ver renderer, fase 2).

### 9. Dificultad
- ITYTD y HNTR: menos monstruos (por el filtro de spawn). Nightmare: `-fast` (los estados de algunos monstruos más cortos, proyectiles más rápidos) + `P_NightmareRespawn` (reaparición tras 12 s con `P_Random() > 4` cada 32 tics). `-fast` y `-respawn` se pueden activar por separado desde el menú de opciones (`# FOBOS:`, en el original solo por línea de comandos).

## Formulas
- **Probabilidad de disparar:** `p = (256 − min(max(dist, 0), 200)) / 256`, con `dist` según la regla 4 (en unidades).
- **Daño de proyectil:** `(P_Random() % 8 + 1) × damage`.
- **Velocidades** en el mundo: Zombi 8 u por paso de 4 tics, Imp 8 por cada 3 tics, Demonio 10 por cada 2 tics (ver la tabla de `docs/doom-source-analysis.md`).

## Edge Cases
- **Un monstruo atrapado entre otros:** `P_NewChaseDir` acaba eligiendo `DI_NODIR` y se queda quieto, pero sigue atacando si ve al jugador (como el original).
- **El objetivo de infighting muere:** `threshold = 0` y busca al jugador.
- **Monstruos que caen a un sector de nukage:** no les afecta (el daño de sector es solo para jugadores).
- **Monstruos y puertas con llave:** no las abren (solo los especiales que permiten monstruos: puertas manuales tipo 1, teletransportes y algunos ascensores).
- **Un mod añade un monstruo con una acción desconocida:** se registra como `stub` (ver defs) y el monstruo se queda quieto en ese estado; no se cuelga.

## Dependencies
- **Usa:** movement-collision, interactions, defs, sim-core, map-loader (REJECT, BSP).
- **Lo usan:** map-specials (monstruos que usan líneas), audio (sonidos) y e1m1.

## Tuning Knobs
Ninguno en clásico (todo en `things.json`/`states.json`). Opciones: `fast_monsters`, `respawn_monsters`.

## Acceptance Criteria
- [ ] Test: `P_NewChaseDir` con un objetivo en (+100, +100) y sin obstáculos elige `DI_NORTHEAST`.
- [ ] Test: `P_CheckMissileRange` con `dist = 1000` y la tabla de aleatorios en el índice 0 da el mismo resultado que el C.
- [ ] Un Zombi detrás de una puerta cerrada no oye el disparo; con la puerta abierta, sí.
- [ ] Un Imp con `MF_AMBUSH` no despierta con ruido, solo al verte.
- [ ] Un Imp herido por la bola de otro Imp no le ataca; herido por el disparo de un Zombi, sí.
- [ ] Un Zombi abre una puerta normal (tipo 1) al perseguir al jugador.
- [ ] Matar a un Zombi le hace soltar un cargador.
