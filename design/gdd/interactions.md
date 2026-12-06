# Interacciones: daño, muerte y pickups

> **Status**: In Design · **Last Updated**: 2026-12-04 · **Layer**: Core · **Priority**: MVP
> **Port de**: `p_inter.c` (`P_DamageMobj`, `P_KillMobj`, `P_TouchSpecialThing`, `P_GiveAmmo`, `P_GiveWeapon`, `P_GiveBody`, `P_GiveArmor`, `P_GiveCard`, `P_GivePower`), la parte de contadores de `p_user.c` (`P_PlayerThink`) · **Key deps**: defs, movement-collision

## Overview
Todo lo que pasa cuando algo toca o hiere a otra cosa. Es un port literal: el orden de las operaciones y cada llamada a `P_Random()` importan, porque cambian la secuencia de aleatorios del resto de la partida.

## Detailed Rules

### 1. Daño (`P_DamageMobj(target, inflictor, source, damage)`)
En este orden (ya analizado en `docs/doom-source-analysis.md` §2–4):
1. Sale si el objetivo no es `SHOOTABLE` o ya está muerto. Si es un Lost Soul en carga, para.
2. Dificultad ITYTD: el daño al jugador se reduce a la mitad.
3. **Empuje:** `thrust = damage × (FRACUNIT >> 3) × 100 / mass` en la dirección inflictor → objetivo (salvo con la motosierra). Con daño < 40, mayor que la vida restante y el objetivo más de 64 unidades por encima del inflictor, la mitad de las veces lo empuja hacia atrás ×4 (la caída "hacia delante" de los cadáveres).
4. **Jugador:** modo dios o invulnerabilidad → sin daño (si < 1000). **Armadura**: clase 1 absorbe `damage/3`, clase 2 `damage/2`, con tope en los puntos que queden. `health −= damage` (mínimo 0), `attacker = source`, `damagecount += damage` (tope 100).
5. `health −= damage`; si ≤ 0 → `P_KillMobj`.
6. Si sigue vivo: `P_Random() < painchance` (y no es un Lost Soul en carga) → `MF_JUSTHIT` + `painstate`.
7. `reactiontime = 0`. Si no tiene `threshold` (o es un Arch-Vile), `source` existe, no es él mismo y no es un Arch-Vile → `target = source`, `threshold = BASETHRESHOLD (100)` y, si estaba en `spawnstate`, pasa a `seestate` (**infighting**).

### 2. Muerte (`P_KillMobj`)
- Quita `SHOOTABLE`, `FLOAT` y `SKULLFLY`; añade `CORPSE` y `DROPOFF`; reduce la altura a ¼ (salvo los Lost Souls, que no dejan cadáver). Los que tienen `MF_COUNTKILL` suman a `killcount` del jugador.
- **Despiece:** si `health < −spawnhealth` y existe `xdeathstate` → muerte "gib"; si no → `deathstate`.
- `tics −= P_Random() & 3` (mínimo 1): las muertes no van sincronizadas.
- **Objetos soltados** (con `MF_DROPPED`): Zombi (y WolfSS) → cargador; Sargento → escopeta; Chaingunner → chaingun.
- Jugador muerto: pierde su arma y pasa a `P_DeathThink` (ver movement-collision).

### 3. Pickups (`P_TouchSpecialThing`, al solaparse con un thing `MF_SPECIAL`)
- Solo si la diferencia de altura es pequeña (`delta > toucher.height` o `delta < −8` → no se recoge).
- Se identifican **por sprite** (como el original: `SPR_ARM1`, `SPR_MEDI`…). Un mod que cambia el **dibujo** del sprite mantiene el comportamiento; un mod que añade un pickup nuevo debe declararlo en `defs` (fase 2: campo `pickup` en `things.json`).
- Si el pickup no aporta nada (vida llena, munición llena) **no se consume**.
- Al recogerlo: `MF_COUNTITEM` → `itemcount++`, el objeto se elimina, `bonuscount += 6` (destello amarillo), sonido `itemup` (`wpnup` para armas, `getpow` para poderes) y mensaje en el HUD (textos de `d_englsh.h`: `GOTARMOR`, `GOTMEDIKIT`…).

| Pickup (sprite) | Efecto | Tope |
|---|---|---|
| ARM1 armadura verde | armadura 100, clase 1 | solo si `armorpoints < 100` |
| ARM2 megaarmadura | armadura 200, clase 2 | solo si `< 200` |
| BON1 poción | vida +1 | 200 |
| BON2 casco | armadura +1 (clase 1 si no tenía) | 200 |
| SOUL Soulsphere | vida +100 | 200 |
| STIM estimulante | vida +10 | 100 |
| MEDI botiquín | vida +25 (mensaje especial "que REALMENTE necesitabas" si la vida era < 25) | 100 |
| CLIP / AMMO | balas 1 cargador (10; 5 si soltado) / 5 cargadores (50) | max |
| SHEL / SBOX | cartuchos 4 / 20 | max |
| ROCK / BROK | cohetes 1 / 5 | max |
| CELL / CELP | celdas 20 / 100 | max |
| BPAK mochila | duplica los máximos (solo la primera vez) + 1 cargador de cada tipo | — |
| Armas (SHOT, MGUN, LAUN, PLAS, BFUG, CSAW) | el arma + 2 cargadores (1 si soltada) de su munición | ver weapons |
| Llaves (BKEY, YKEY, RKEY, BSKU…) | tarjeta o calavera | — |
| Poderes (PINV, PSTR, PINS, SUIT, PMAP, PVIS) | invulnerabilidad 30 s, Berserk (+vida a 100), invisibilidad 60 s, traje 60 s, mapa completo, amplificador de luz 120 s | — |

### 4. Munición (`P_GiveAmmo(ammo, num)`)
`num = 0` → medio cargador; si no, `num × clipammo`. **En ITYTD y Nightmare la munición se duplica.** Si no tenías munición de ese tipo, puede cambiarse de arma automáticamente (reglas del original: p. ej. al recibir balas con el puño en la mano → pistola).

### 5. Contadores del jugador (`P_PlayerThink`)
`damagecount` y `bonuscount` bajan 1 por tic. Los poderes cuentan hacia atrás. El jugador muerto ignora los pickups.

## Formulas
- **Armadura:** `saved = damage / (armortype == 1 ? 3 : 2)`; `saved = min(saved, armorpoints)`.
- **Empuje:** `thrust = damage × 8192 × 100 / mass` (punto fijo).
- **Munición recibida:** `n = (num == 0 ? clipammo/2 : num × clipammo) × (skill ∈ {ITYTD, NM} ? 2 : 1)`.

## Edge Cases
- **Daño a un thing que muere en ese mismo tic por otra fuente:** la comprobación 1 lo ignora.
- **Dos jugadores** (multijugador): fuera de alcance; el código se porta pensando en `players[0]`, pero sin suponer un único jugador en las firmas.
- **Pickup y jugador en distintos niveles de altura** (repisa): no se recoge (regla de `delta`).
- **Mods que cambian el sprite de un pickup por otro de nombre distinto:** debe declararse la equivalencia en `defs` o el objeto deja de recogerse; se avisa en `report()`.

## Dependencies
- **Usa:** defs, sim-core, movement-collision (detección de contacto), weapons (dar armas).
- **Lo usan:** monster-ai, map-specials (daño de sector y aplastamiento), status-bar (vida, armadura, munición, llaves, cara) y audio.

## Tuning Knobs
Ninguno en clásico. Los parches de `defs` pueden cambiar `spawnhealth`, `painchance` y `mass`.

## Acceptance Criteria
- [ ] Test: secuencia de daño con armadura verde (100) y 3 golpes de 10, 20 y 30 → vida y armadura idénticas al C.
- [ ] Test: matar a un Sargento suelta una escopeta con `MF_DROPPED` que da 4 cartuchos.
- [ ] Test: con 100 de vida, un botiquín no se consume.
- [ ] Test: un Imp que recibe un proyectil de otro Imp no responde (mismo tipo, sin daño); uno que recibe un disparo de un Zombi se gira contra él.
- [ ] En ITYTD, un cargador da 20 balas.
- [ ] Al terminar E1M1, los porcentajes de kills e items coinciden con los de Chocolate Doom jugando igual (verificación manual).
