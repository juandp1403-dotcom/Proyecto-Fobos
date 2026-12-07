# Movimiento y colisión

> **Status**: In Design · **Last Updated**: 2026-12-04 · **Layer**: Core · **Priority**: MVP
> **Port de**: `p_user.c` (`P_MovePlayer`, `P_CalcHeight`, `P_PlayerThink`, `P_DeathThink`), `p_mobj.c` (`P_XYMovement`, `P_ZMovement`, `P_MobjThinker`), `p_map.c` (`P_CheckPosition`, `P_TryMove`, `P_SlideMove`, `P_UseLines`, `P_LineAttack`, `P_RadiusAttack`, `P_ChangeSector`), `p_maputl.c` (blockmap, intercepts) · **Key deps**: sim-core, map-loader

## Overview
Port **literal** de la física de DOOM, que es 2D más alturas: los objetos son cilindros (radio + altura) que se mueven sobre el plano XY y chocan con las líneas del mapa y con otros objetos usando el **blockmap** (rejilla de 128×128 unidades). Godot no interviene: ni `CharacterBody3D` ni Jolt. Así se conservan la sensación (la inercia, el "deslizamiento" contra las paredes, el *strafe running*) e incluso los fallos famosos del original.

## Detailed Rules

### 1. Jugador (`P_MovePlayer`, cada tic)
1. `angle += angleturn << 16`.
2. `onground = z <= floorz`. **Solo en el suelo** se aplica el empuje: `P_Thrust(angle, forwardmove × 2048)` y `P_Thrust(angle − ANG90, sidemove × 2048)`. **No hay control en el aire** (como el original).
   - **Salto** (`# FOBOS:` extensión, 2026-12-06; no existe en DOOM): con `cmd.jump`, en el suelo, sin salto en los últimos `JUMP_DELAY` tics y con al menos `JUMP_HEADROOM` de hueco sobre la cabeza, `momz = JUMP_MOMZ`. Con la gravedad de DOOM (1 por tic) sube `8+7+…+1 = 36` unidades y vuelve al suelo en ~15 tics; el empuje que llevaba se conserva en el aire. Sin el campo `jump` en la orden (demos, pruebas) no cambia nada.
3. Si se mueve y está en `S_PLAY`, pasa a `S_PLAY_RUN1` (animación del cuerpo, visible en el modo espejo y en multijugador).

### 2. Movimiento horizontal (`P_XYMovement`, para todo mobj con momento)
- `momx` y `momy` se limitan a ±`MAXMOVE` (30 unidades/tic).
- Si el momento es mayor que `MAXMOVE / 2`, se mueve en dos mitades (evita atravesar paredes finas).
- `P_TryMove` falla → jugador: `P_SlideMove` (deslizar a lo largo de la pared); proyectil: explota (o desaparece sin ruido si es contra el cielo); otros: momento a 0.
- **Fricción:** solo si está en el suelo (y no es un proyectil ni un Lost Soul en carga). Si `|mom| < STOPSPEED (0x1000)` y no hay input, se para en seco; si no, `mom = FixedMul(mom, FRICTION)` con `FRICTION = 0xE800`. Los cadáveres que caen por un borde siguen deslizándose.

### 3. Movimiento vertical (`P_ZMovement`)
- **Gravedad:** `momz −= GRAVITY` (1 unidad/tic²). El primer tic en el aire desde reposo se aplica 2× (`−GRAVITY × 2`), como el original.
- **Aterrizaje del jugador:** si `momz < −GRAVITY × 8`: `deltaviewheight = momz >> 3` (la cámara se agacha) + sonido `oof`.
- Los monstruos voladores (`MF_FLOAT`) suben y bajan hacia la altura del objetivo (no salen en E1M1, pero se portan).

### 4. Colisión (`P_CheckPosition` / `P_TryMove`)
- Se recorren los bloques del blockmap que toca el bbox del objeto: (a) **things** (`PIT_CheckThing`): cilindros sólidos, recogida de pickups y daño de proyectiles; (b) **líneas** (`PIT_CheckLine`): bloqueantes (`ML_BLOCKING`, de un lado, `ML_BLOCKMONSTERS` para monstruos) y cálculo de `tmfloorz`, `tmceilingz` y `tmdropoffz` por las aberturas.
- **Reglas de paso:** cabe si `tmceilingz − tmfloorz >= height`, el escalón es `tmfloorz − z <= 24` y el techo no aplasta (`tmceilingz − z >= height`). Los monstruos además no bajan escalones de más de 24 (`dropoff`), salvo con `MF_DROPOFF`.
- **Líneas especiales cruzadas** (`spechit`): al moverse con éxito, cada línea con especial "de cruzar" (W1/WR) cuyo lado cambia dispara `P_CrossSpecialLine` (ver map-specials).
- **Altura de los objetos:** "infinita" para bloquear (dos objetos no pueden ocupar el mismo XY aunque uno esté muy por encima): el famoso comportamiento de DOOM que se conserva.

### 5. Usar (`P_UseLines`)
Al pulsar Usar (flanco, no repetido mientras se mantiene), se traza un rayo de `USERANGE` (64 unidades) hacia delante. La **primera línea** con especial de uso activa `P_UseSpecialLine`. Si la primera línea es una pared sólida sin especial, suena `noway` ("grunt"). Las líneas de dos lados sin abertura bloquean el uso, como en el original.

### 6. Disparos y explosiones (`P_LineAttack`, `P_AimLineAttack`, `P_RadiusAttack`)
- **Hitscan:** trazado por intercepts (líneas y things ordenados por distancia) hasta `MISSILERANGE` (2048). El autoapuntado vertical (`P_AimLineAttack`) busca la pendiente hacia el primer thing disparable dentro de ±`(100/160)` de pendiente. Si impacta en una pared: puff (`MT_PUFF`). Si impacta en un thing: sangre (`MT_BLOOD`) + `P_DamageMobj`. Si impacta en el cielo: nada.
- **Explosiones** (barriles, cohetes): `P_RadiusAttack` con daño `128 − distancia` (ver Formulas), solo con línea de visión (`P_CheckSight`).

### 7. Vista del jugador (`P_CalcHeight`)
- `VIEWHEIGHT = 41`. Balanceo: `bob = min((momx² + momy²) >> 2, MAXBOB)` con `MAXBOB = 16` unidades; `viewz = z + viewheight + FixedMul(bob / 2, finesine[(FINEANGLES / 20 × leveltime) & FINEMASK])`.
- `deltaviewheight` devuelve la cámara a 41 tras un aterrizaje (+¼ por tic).
- `# FOBOS:` **comodidad (v0.5.1).** La simulación guarda aparte la parte de balanceo (`player.viewbob`, la `b` de la fórmula; 0 en el aire) y la vista la multiplica por la opción *Balanceo al andar* (25 % por defecto; 100 % = DOOM). El balanceo del arma (`sx`, `sy`) se escala por `0,4 + 0,6 × opción`. Además se anda por defecto y Shift corre (opción *Correr siempre* para el modo clásico). Motivo: jugando en 3D, el balanceo de ±8 unidades y correr siempre a 16,5 m/s mareaban. La simulación no cambia (demos y tests idénticos).
- Techo: `viewz <= ceilingz − 4`.
- **Muerte (`P_DeathThink`):** `viewheight` baja 1 por tic hasta 6, la cámara gira hacia el atacante (5°/tic) y Usar reinicia el nivel.

### 8. Sectores que se mueven (`P_ChangeSector`)
Cuando una puerta, un ascensor o un techo se mueve, se revisan los things del sector: se recolocan en el nuevo suelo o techo. Si no caben: los cadáveres se convierten en "gibs", los objetos sueltos se destruyen y los vivos reciben 10 de daño cada 4 tics (aplastamiento), y las puertas rebotan hacia arriba.

## Formulas
- **Empuje:** `mom += FixedMul(move, finecosine/finesine[angle >> 19])`, con `move = forwardmove × 2048`.
- **Velocidad punta** (correr): `v = F·a / (1 − F)` = 15,1 unidades/tic (16,5 m/s); andando: 7,6 (8,3 m/s). *Strafe running* (adelante + lado): la diagonal no se normaliza, ~1,4× más rápido. **Se conserva**: es parte de DOOM.
- **Explosión (`PIT_RadiusAttack`):** `dist = max(0, (max(|dx|, |dy|) − radio_objetivo) >> 16)` (en unidades enteras); `daño = bombdamage − dist` si `dist < bombdamage`. Barril: `bombdamage = 128`. Los Cyberdemon y Spider Mastermind son inmunes.

## Edge Cases
- **Bugs del original que se conservan** (en clásico; un modo "corregido" queda para después): el *wallrunning* (correr pegado a ciertas paredes da más velocidad), la altura infinita de los things, el deslizamiento que se atasca en esquinas y el "elastic collisions" del Lost Soul.
- **Ticcmd con movimiento cuando el jugador está muerto:** se ignora (`P_DeathThink`).
- **Noclip** (truco `idclip`, para desarrollo): ignora las líneas y los things al moverse.
- **Thing atascado dentro de otro al aparecer:** se permite (como el original). Puede salir de él pero no entrar.
- **Blockmap: objetos con radio cerca del borde de un bloque:** `MAXRADIUS = 32` se suma al recorrido de bloques, igual que en C.

## Dependencies
- **Usa:** sim-core (punto fijo, tablas), map-loader (blockmap, líneas, sectores, BSP).
- **Lo usan:** weapons (hitscan), interactions (pickups y daño), monster-ai (`P_Move`), map-specials (cruzar y usar líneas) y el renderer (`viewz`).

## Tuning Knobs
Las constantes de la simulación son las de DOOM. Solo el salto (extensión) tiene ajustes, en `src/core/player.gd`: `JUMP_MOMZ = 8` (altura ≈ JUMP_MOMZ·(JUMP_MOMZ+1)/2 = 36), `JUMP_DELAY = 18` tics, `JUMP_HEADROOM = 8`. `noclip` y `godmode` solo en desarrollo.

## Acceptance Criteria
- [ ] Test: desde parado, manteniendo correr hacia delante, la velocidad tras N tics coincide **exactamente** (en punto fijo) con una tabla calculada con `p_user.c` y `p_mobj.c` compilados.
- [ ] Test: un escalón de 24 se sube y uno de 25 no.
- [ ] Test: la fricción para en seco por debajo de `STOPSPEED`.
- [ ] El jugador no tiene control en el aire (caer por un borde conserva la dirección).
- [x] El salto sube ~36 unidades, aterriza en <25 tics y mantener Espacio no salta en cada tic (`tests/test_jump.gd`).
- [ ] Usar a 63 unidades de una puerta la abre; a 65, no.
- [ ] El *strafe running* es ~1,4× más rápido que correr de frente (como el original).
- [ ] Un barril que explota a 64 unidades (en el eje mayor) del jugador (radio 16) le hace `128 − (64 − 16) = 80` de daño antes de la armadura.
