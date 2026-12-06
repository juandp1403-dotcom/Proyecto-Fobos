# Especiales de mapa (puertas, ascensores, suelos, interruptores, luces, daño, secretos, salida)

> **Status**: In Design · **Last Updated**: 2026-12-04 · **Layer**: Feature · **Priority**: MVP
> **Port de**: `p_spec.c` (`P_CrossSpecialLine`, `P_ShootSpecialLine`, `P_PlayerInSpecialSector`, `P_SpawnSpecials`, `P_UpdateSpecials`, texturas animadas), `p_doors.c`, `p_plats.c`, `p_floor.c` (incluidas las escaleras), `p_ceilng.c`, `p_switch.c`, `p_lights.c`, `p_telept.c` · **Key deps**: map-loader, movement-collision

## Overview
Los mapas de DOOM no tienen scripts: cada **linedef** tiene un número de especial (qué hace), una forma de activarse (cruzar, usar o disparar) y un **tag** (a qué sectores afecta). Cada **sector** tiene un número de especial (luz, daño, secreto). Se porta el **catálogo completo de vanilla**: así funcionan E1M1 y, sin trabajo extra, el resto de mapas. Cada efecto en marcha es un **thinker** (puerta, ascensor, luz…) que mueve alturas o luces de sector; la vista solo lee `SectorState`.

## Detailed Rules

### 1. Activación de líneas
| Tipo | Cuándo | Quién | Port |
|---|---|---|---|
| **W** (walk) | al cruzar la línea (el lado cambia en `P_TryMove`) | jugador; monstruos solo en 39, 97, 125, 126, 4, 10, 88; ciertos proyectiles no | `P_CrossSpecialLine` |
| **S** (switch) / **D** (door, manual) | al usar (`P_UseLines`) | jugador; monstruos: `P_UseSpecialLine` deja pasar 1 y 32–34, pero `EV_VerticalDoor` rechaza las de llave sin jugador, así que en la práctica **solo la puerta manual 1**, y nunca con `ML_SECRET` | `P_UseSpecialLine` |
| **G** (gun) | al recibir un disparo hitscan | jugador | `P_ShootSpecialLine` (24, 46, 47) |
- **1** = una vez (la línea pierde su especial). **R** = repetible.
- Interruptores: al activarse, la textura `SW1xxxx ↔ SW2xxxx` cambia (en cualquiera de las tres partes de la pared), suena `swtchn` (`swtchx` en la salida) y, si es repetible, vuelve a su estado tras `BUTTONTIME = 35` tics.

### 2. Familias de especiales (todas las de vanilla)
| Familia | Thinker | Ejemplos (nº) | Velocidad y espera |
|---|---|---|---|
| **Puertas** | `vldoor_t` | 1 DR normal · 26–28 DR con llave · 31 D1 abrir y quedarse · 32–34 D1 con llave · 2/3/4 W1 · 16 W1 cerrar 30 s · 29/50/63/61/42/103 S y SR · 46 GR · 75/76/86/90/105–118 turbo | 2 u/tic (`VDOORSPEED`), turbo ×4; espera 150 tics (`VDOORWAIT`); techo hasta "techo más bajo vecino − 4" |
| **Ascensores (plats)** | `plat_t` | 10 W1 · 21 S1 · 62 SR · 88 WR (bajar-esperar-subir) · 120–123 turbo · 14/15/20/22/66–68/95 "subir y cambiar textura" · 53/87 perpetuos | 4 u/tic (`PLATSPEED × 4`), turbo 8; espera 3 s (`PLATWAIT × 35`) |
| **Suelos** | `floormove_t` | 38 W1 bajar al más bajo · 23 S1 · 19/102 al más alto · 36/70/71 turbo +8 · 5/18/101/119/128 subir · 37/9 cambio de textura · 59/58 subir 24 | 1 u/tic (`FLOORSPEED`), turbo 4 |
| **Escaleras** | `floormove_t` encadenados | 7/8 (8 u por escalón) · 100/127 turbo (16) | 0,25 / 4 u/tic |
| **Techos / aplastadores** | `ceiling_t` | 6/25/73/77/141 aplastadores · 40/41/43/44 bajar/subir techo · 57/74 parar | 1 u/tic, rápidos 2 |
| **Luces (de línea)** | instantáneo | 12/13/35/104/79/80/81/139/138 cambiar luz · 17 parpadeo | — |
| **Teletransporte** | — | 39/97 (también monstruos), 125/126 solo monstruos | destino = `MT_TELEPORTMAN` en el sector con el tag; telefrag; 18 tics de congelación del jugador |
| **Salida** | — | 11 S1 salida · 52 W1 · 51 S1 salida secreta · 124 W1 secreta | — |
| **Scroll** | — | 48 la textura se desplaza 1 u/tic | — |

### 3. Especiales de sector (`P_SpawnSpecials` y `P_PlayerInSpecialSector`)
| Nº | Efecto |
|---|---|
| 1 | parpadeo aleatorio (`P_SpawnLightFlash`) |
| 2 / 3 | estrobo rápido / lento (`FASTDARK` 15, `SLOWDARK` 35 tics) |
| 4 | estrobo rápido + **20 de daño** cada 32 tics (con traje, solo si `P_Random() < 5`) |
| 5 | **10 de daño** cada 32 tics (salvo con traje) |
| 7 | **5 de daño** cada 32 tics (salvo con traje): **nukage** |
| 8 | brillo oscilante (`GLOWSPEED` 8) |
| 9 | **secreto**: al pisarlo, `secretcount++` y el especial se borra |
| 10 | puerta que se cierra a los 30 s |
| 11 | 20 de daño + salida al morir (final de E1M8) |
| 12 / 13 | estrobos sincronizados |
| 14 | puerta que se abre a los 5 min |
| 16 | 20 de daño cada 32 tics (con traje, solo si `P_Random() < 5`, igual que el 4) |
| 17 | parpadeo de fuego (`P_SpawnFireFlicker`) |
- El daño solo se aplica al **jugador** y solo si toca el suelo (`z == floorz`), cada 32 tics (`leveltime & 0x1F == 0`).

### 4. Texturas y flats animados
Lista `animdefs` de `p_spec.c`: `NUKAGE1–3`, `FWATER1–4`, `LAVA1–4`, `BLOOD1–3`, `SLIME*`… y paredes (`BLODGR`, `SLADRIP`, `FIREWALL`…), a **8 tics por frame**. Se resuelve en la vista por nombre: los mods pueden **reemplazar** frames o **añadir** animaciones nuevas con `defs/animations.json`.

### 5. Thinkers e integración
- Cada thinker mueve `floorheight` o `ceilingheight` con `T_MovePlane` (que llama a `P_ChangeSector` y puede **fallar por aplastamiento**: las puertas rebotan y los aplastadores insisten).
- Sonidos: `doropn`/`dorcls` (y `bdopn`/`bdcls` turbo), `pstart`/`pstop` (ascensores), `stnmov` (suelos, cada 8 tics) y `swtchn`. Salen del `soundorg` del sector (ver audio).
- **Los especiales son datos:** la tabla `specials.json` mapea número → `{familia, trigger (W/S/G/D), repetible, monstruos_pueden, parámetros}`. El código implementa las **familias**; un mod puede añadir números nuevos que reutilicen una familia (p. ej. una puerta más rápida) sin escribir código.

## Formulas
- **Daño de sector:** `si (leveltime & 31) == 0 y z == floorz → P_DamageMobj(jugador, null, null, N)`.
- **Destino de una puerta:** `P_FindLowestCeilingSurrounding(sector) − 4`.
- **Ascensor:** baja a `P_FindLowestFloorSurrounding` (o a la del propio sector si es mayor), espera 105 tics y vuelve.
- **Luz que parpadea (tipo 1, `T_LightFlash`):** `minlight = P_FindMinSurroundingLight`; al pasar a `maxlight` se queda `(P_Random() & 64) + 1` tics (1 o 65) y al pasar a `minlight` se queda `(P_Random() & 7) + 1` tics (1–8).

## Edge Cases
- **Activar un especial cuyo sector ya tiene un thinker activo** (una puerta ya moviéndose): para las puertas DR, se invierte el sentido (como el original). Otros se ignoran.
- **Línea W1 cruzada por un monstruo** que no puede activarla: no la gasta.
- **Tag 0 en un especial que necesita tag:** no hace nada. En las puertas manuales (D) se usa el sector de detrás.
- **Interruptor en una pared de dos lados** (la textura `SW1` en la parte superior o inferior): se cambia en la parte donde esté.
- **Teletransporte sobre un monstruo:** telefrag (lo mata). Monstruo contra monstruo: no se teletransporta si el destino está ocupado.
- **Número de especial desconocido** (de un PWAD de otro port): se ignora y se informa una vez.

## Dependencies
- **Usa:** map-loader (tags, sectores vecinos), movement-collision (`P_ChangeSector`, cruzar y usar), interactions (daño), sim-core (thinkers, `P_Random`).
- **Lo usan:** renderer (`SectorState`, cambios de textura), audio, front-end (salida → intermisión) y e1m1.

## Tuning Knobs
`specials.json` y `animations.json` (datos, parcheables por mods).

## Acceptance Criteria
- [ ] Test: una puerta tipo 1 tarda en abrirse `(destino − suelo) / 2` tics, espera 150 y se cierra.
- [ ] Test: el ascensor tipo 88 baja a 4 u/tic, espera 105 tics y sube.
- [ ] Test: el nukage tipo 7 quita 5 de vida en cada tic múltiplo de 32 de `leveltime`, y nada con el traje.
- [ ] Pisar un sector 9 suma 1 a `secretcount` una sola vez.
- [ ] El interruptor de salida de E1M1 cambia de textura, suena y lleva a la intermisión.
- [ ] `report()` del cargador lista los especiales de línea y sector de E1M1 y todos tienen implementación (0 "desconocidos").
- [ ] Un mod que añade el especial 300 como "puerta DR a 8 u/tic" funciona sin código nuevo.
