# Núcleo de simulación (tic, punto fijo, aleatorios, thinkers)

> **Status**: In Design · **Last Updated**: 2026-12-04 · **Layer**: Foundation · **Priority**: MVP
> **Port de**: `m_fixed.c`, `tables.c`, `m_random.c`, `p_tick.c`, `d_main.c` (`D_DoomLoop`), `g_game.c` (`G_BuildTiccmd`, `G_Ticker`), `d_ticcmd.h` · **Key deps**: —

## Overview
El corazón de la fidelidad. La simulación avanza en **tics fijos de 1/35 s** con **aritmética de punto fijo 16.16** y la **misma tabla de 256 números aleatorios** de DOOM. Si estas tres cosas son idénticas y el resto se porta fielmente, el juego se comporta como el original: las mismas tiradas, la misma física y, a la larga, la misma reproducción de demos. Es puro GDScript (`RefCounted`), sin nodos ni física de Godot.

## Detailed Rules

### 1. Bucle de tics
- `GameSession._process(delta)` acumula tiempo real. Mientras `acc >= 1/35` ejecuta **un tic**: `G_BuildTiccmd` (input → ticcmd) → `G_Ticker` → `P_Ticker` (thinkers, especiales, `leveltime++`). Con un máximo de 4 tics por frame para no entrar en espiral si el PC se atasca (DOOM usa `I_GetTime` con el mismo efecto).
- Cuando el juego está en pausa o en un menú, no se ejecutan tics del nivel.
- **Interpolación de la presentación:** `alpha = acc × 35` (0–1). La vista dibuja `lerp(prev, curr, alpha)` de posiciones, ángulos y alturas de sectores. La interpolación está siempre activa (presentación moderna, ver renderer).

### 2. Punto fijo (`Fixed.gd`, port de `m_fixed.c`)
- `FRACBITS = 16`, `FRACUNIT = 65536`. Los valores son `int` de GDScript (64 bits) que **se recortan a 32 bits con signo** donde C desbordaría (`wrap32`).
- `mul(a, b) = wrap32((a * b) >> 16)`: el producto cabe en 64 bits y `>>` es aritmético, igual que en C.
- `div(a, b)`: si `(abs(a) >> 14) >= abs(b)` → `MININT/MAXINT` según el signo; si no, `int(float(a) / float(b) * 65536.0)`, replicando exactamente `FixedDiv2` (que en el original usa `double`).

### 3. Ángulos y tablas (`Tables.gd`, port de `tables.c`)
- Ángulos BAM de 32 bits sin signo: `ANG45 = 0x20000000`, `ANG90 = 0x40000000`… Toda suma de ángulos se enmascara con `& 0xFFFFFFFF`.
- `finesine[10240]` (5/4 de vuelta, `finecosine = finesine[i + 2048]`), `finetangent[4096]` y `tantoangle[2049]`, copiadas **literalmente** de `tables.c` a `tables_data.gd` (generado por script, no a mano).
- `FINEANGLES = 8192`, `ANGLETOFINESHIFT = 19`.
- `R_PointToAngle2` y `P_AproxDistance` se portan exactamente (la distancia de DOOM es una aproximación: `dx + dy − min(dx, dy)/2`, y hay que respetarla).

### 4. Aleatorios (`DoomRandom.gd`, port de `m_random.c`)
- La `rndtable[256]` original, copiada literalmente.
- **Dos índices separados:** `prndindex` para `P_Random()` (simulación: afecta al juego) y `rndindex` para `M_Random()` (cosas visuales y de sonido que no afectan al juego). **Mezclarlos rompe la fidelidad.**
- `M_ClearRandom()` pone ambos a 0 al empezar cada nivel.
- La presentación **nunca** llama a `P_Random()`. Para efectos cosméticos (partículas, retrato del HUD, fundido) usa un `RandomNumberGenerator` propio de Godot.

### 5. Thinkers (`p_tick.c`)
- Una lista doblemente enlazada de thinkers (`mobj`, puertas, ascensores, luces…) que se ejecutan **en orden de inserción** cada tic. El orden importa para la fidelidad.
- Borrado diferido: `P_RemoveThinker` marca la función como `-1` y el borrado real ocurre en el siguiente recorrido (igual que el original).
- Implementación: clase base `Thinker` con `think()` virtual y `removed: bool`. La lista es un `Array` + compactación al final del tic. El orden se conserva.

### 6. Ticcmd (`G_BuildTiccmd`)
- Cada tic el input se convierte en `{forwardmove:int8, sidemove:int8, angleturn:int16, buttons:u8}`. El resto del juego **solo** ve el ticcmd, nunca el input directo (eso hace posible grabar y reproducir demos).
- Valores originales: `forwardmove = {0x19, 0x32}` (andar/correr), `sidemove = {0x18, 0x28}`, `angleturn = {640, 1280, 320}` (normal, rápido, giro lento las primeras 6 tics de teclado).
- **Ratón:** `angleturn -= mousex × 8` (DOOM: `mousex = ev->data2 × (mouseSensitivity + 5) / 10`). La sensibilidad se ajusta en el menú (0–9, por defecto 5).
- **Mirar arriba/abajo** (opción, activada por defecto desde la v0.4.1): se guarda **fuera** del ticcmd original, en `player.pitch`; si el autoapuntado no encuentra objetivo (o está desactivado), los disparos siguen la mira (`tan(pitch)`) (`# FOBOS:` extensión).

### 7. Interfaz simulación → presentación
- Estado legible: `level.sectors[i].floorheight/ceilingheight/lightlevel/floorpic/ceilingpic`, `level.sides[i].textures/offsets`, `mobjs` (x, y, z, angle, sprite, frame, flags) y `player` (viewz, psprites, damagecount, bonuscount, powers).
- Cola de eventos (`events: Array`): `{type:"sound", sfx, origin_mobj_id}`, `{type:"message", text}`, `{type:"palette", ...}`, `{type:"level_exit"}`. La presentación la vacía cada frame.

## Formulas
- `wrap32(x) = ((x + 0x80000000) & 0xFFFFFFFF) − 0x80000000`
- `FixedMul(a, b) = wrap32((a × b) >> 16)`
- `ticks_to_run = min(floor(acc × 35), 4)`; `acc −= ticks_to_run / 35`
- Conversión para la vista: `godot_units = doom_units × WORLD_SCALE`, con `WORLD_SCALE = 1/32` (1 m ≈ 32 unidades) (sin corrección de aspecto).

## Edge Cases
- **Desbordamientos que el original tiene "a propósito"** (ángulos, alguna multiplicación): `wrap32` y `& 0xFFFFFFFF` los reproducen. Los tests comparan contra C.
- **División entera de negativos:** GDScript trunca hacia cero como C; `>>` con negativos es aritmético como en las plataformas originales. No se usa `posmod` en la simulación.
- **Pausa con Alt-Tab:** el acumulador se reinicia para no ejecutar 4 tics de golpe al volver.
- **Rendimiento:** 143 things × 35 tics en GDScript es poco. Objetivo de < 2 ms por tic en E1M1; si un mapa grande lo supera, se perfila antes de optimizar.

## Dependencies
- **Usa:** nada.
- **Lo usan:** todos los sistemas de simulación (movimiento, IA, armas, especiales, interacciones) y, en solo lectura, la presentación.

## Tuning Knobs
`max_tics_per_frame` 4, `interpolate` (siempre true), `mouse_sensitivity` 0–9, `always_run`.

## Acceptance Criteria
- [ ] Test: `FixedMul` y `FixedDiv` dan resultados **idénticos** a una tabla de 10 000 pares calculada con el `m_fixed.c` original (fixture generada compilando el C).
- [ ] Test: las primeras 256 llamadas a `P_Random()` tras `M_ClearRandom()` devuelven exactamente `rndtable[1..255], rndtable[0]`.
- [ ] Test: `R_PointToAngle2` y `P_AproxDistance` coinciden con C en 10 000 puntos aleatorios.
- [ ] La simulación corre a 35 tics/s exactos con la ventana a 30, 60 y 144 FPS (± 1 tic en 10 s).
- [ ] `grep -r "float" src/sim/` solo aparece en `FixedDiv2` y en conversiones para la vista.
- [ ] **Fase 2 (objetivo de fidelidad):** una demo de E1M1 grabada con Chocolate Doom (`-record`) se reproduce en Fobos sin desincronizarse.
