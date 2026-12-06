# Armas del jugador

> **Status**: In Design · **Last Updated**: 2026-12-04 · **Layer**: Core · **Priority**: MVP
> **Port de**: `p_pspr.c` (todo), `d_items.c` (`weaponinfo`), estados `S_PUNCH…S_BFG` de `info.c`, la parte de armas de `g_game.c` (`BT_CHANGE`) · **Key deps**: defs, movement-collision (hitscan)

## Overview
Las armas de DOOM son **dos sprites de pantalla (psprites)**, el arma y el fogonazo, que recorren estados de `info.c` con sus funciones de acción (`A_WeaponReady`, `A_FirePistol`, `A_ReFire`, `A_Lower`, `A_Raise`…). Se porta el sistema entero. En E1M1 se usan puño, pistola y escopeta (y la motosierra/chaingun si los da un truco o un mod), pero las 9 armas quedan preparadas porque solo dependen de datos y acciones.

## Detailed Rules

### 1. Psprites (`pspdef_t`)
- `ps_weapon` y `ps_flash`, cada uno con `{state, tics, sx, sy}` en coordenadas de pantalla de 320×200 en punto fijo.
- `P_MovePsprites` cada tic: decrementa `tics`, cambia de estado y ejecuta la acción. El fogonazo sigue la posición del arma.
- Posición vertical: `WEAPONTOP = 32` (lista) y `WEAPONBOTTOM = 128` (guardada). **Bajar y subir: 6 unidades por tic** (`LOWERSPEED`/`RAISESPEED`) → 16 tics (0,46 s) cada movimiento.

### 2. Disparo
- `A_WeaponReady`: si hay arma pendiente o el jugador ha muerto → bajar. Si se pulsa disparo (el lanzacohetes y la BFG no repiten automáticamente) → `P_FireWeapon` (comprueba munición → estado de ataque `atkstate`). Si no, **balanceo**: `sx = 1 + FixedMul(bob, cos(128·leveltime))`, `sy = 32 + FixedMul(bob, finesine[(128·leveltime) & (FINEANGLES/2 − 1)])` (el índice se limita a media vuelta, así que el arma solo baja, nunca sube por encima de su posición).
- `A_ReFire`: si el disparo sigue pulsado → `refire++` y dispara otra vez; si no → `refire = 0` y comprueba munición.
- **Primer disparo preciso:** `P_GunShot(mo, accurate = !refire)`. Los disparos sostenidos de pistola y chaingun se dispersan ±(`(P_Random() − P_Random()) << 18`).
- **Autoapuntado vertical:** `P_BulletSlope` prueba el ángulo de la mira y, si no encuentra objetivo, ±(1 << 26) (≈ 5,6°).
- **Ruido:** todo disparo (salvo el puño) llama a `P_NoiseAlert(player, player)`, que despierta a los monstruos de los sectores conectados.
- **Destello de luz** del arma: `A_Light1`/`A_Light2` → `extralight = 1/2` durante el fogonazo (ver renderer).

### 3. Tabla de armas (datos de `info.c`, sin cambiar)
| Tecla | Arma | Munición (gasto) | Daño | Notas |
|---|---|---|---|---|
| 1 | Puño | — | `(P_Random() % 10 + 1) << 1` (2–20; ×10 con Berserk) | alcance `MELEERANGE` 64; gira al jugador hacia el objetivo |
| 1 (2ª vez) | Motosierra | — | `2 × (P_Random() % 10 + 1)` | alcance 65; atrae al jugador hacia el objetivo |
| 2 | Pistola | balas (1) | `5 × (P_Random() % 3 + 1)` | |
| 3 | Escopeta | cartuchos (1) | 7 × `5 × (1–3)` | cada perdigón con dispersión |
| 4 | Chaingun | balas (1 por disparo, 2 por ciclo) | `5 × (1–3)` | |
| 5 | Lanzacohetes | cohetes (1) | `20 × (1–8)` + explosión de 128 | no repite automáticamente |
| 6 | Plasma | celdas (1) | `5 × (1–8)` | **no existe en el shareware** |
| 7 | BFG 9000 | celdas (40) | 100 × (1–8) + 40 rayos | **no existe en el shareware** |

### 4. Cambio y selección
- Teclas 1–7 → `BT_CHANGE` + número en el ticcmd. La tecla 1 alterna puño y motosierra si tienes la motosierra (salvo con Berserk activo, que prioriza el puño).
- **Sin munición (`P_CheckAmmo`):** cambia automáticamente en este orden: plasma → superescopeta (solo DOOM II) → chaingun → escopeta → pistola → motosierra → lanzacohetes → BFG → puño. En shareware se saltan el plasma y la BFG.
- **Recoger un arma nueva** cambia a ella automáticamente (en `P_GiveWeapon`).
- Morir → el arma baja y desaparece.

### 5. Presentación (vista)
- **Estilo 3D moderno:** cada arma es un modelo 3D en primera persona (en su propio `SubViewport`, para que no atraviese paredes). `(sx, sy)` del psprite mueven el modelo (subir/bajar y balanceo) y el fotograma actual elige la pose (retroceso, corredera, cañones). Fogonazo con luz dinámica.
- Mods: `models/PISG.glb` (o `SHTG`, `CHGG`…) sustituye el modelo del arma.

## Formulas
- **Tiempo de ciclo** (de los tics de `info.c`): pistola 4+6+4+5 = 19 tics (≈ 0,54 s, más 1 tic de `A_WeaponReady` en repetición); escopeta 3+7+5+5+4+5+5+3+7 = 44 tics; chaingun 4+4 = 8 tics por 2 balas.
- **Dispersión:** `angle += (P_Random() − P_Random()) << 18` (distribución triangular, máximo ±5,6°).
- **Daño medio:** pistola 10, escopeta 70, chaingun 10 por bala.

## Edge Cases
- **Disparar sin munición en el instante en que se acaba:** `P_CheckAmmo` dentro de `A_ReFire` cambia de arma; no hay "clic" en DOOM (no se añade).
- **Pulsar dos teclas de arma en el mismo tic:** se queda la última leída (como `G_BuildTiccmd`).
- **Cambiar de arma a mitad de un disparo:** el cambio espera a `A_WeaponReady` (no se interrumpe la animación de disparo).
- **El arma en el modo de pantalla sin barra (tamaño 11):** misma posición; en DOOM el arma queda más baja respecto al borde, y se conserva.
- **Mirar arriba/abajo activado:** el autoapuntado sigue funcionando como el original; con la opción "apuntar con la mira" se usa la inclinación de la cámara como pendiente y se desactiva el autoapuntado (`# FOBOS:` extensión).

## Dependencies
- **Usa:** defs (estados, `weaponinfo`), movement-collision (`P_LineAttack`, `P_AimLineAttack`), sim-core (`P_Random`), monster-ai (`P_NoiseAlert`).
- **Lo usan:** interactions (munición, armas recogidas), status-bar (munición, armas en propiedad), renderer (psprites, `extralight`) y audio.

## Tuning Knobs
Ninguno en clásico (los datos están en `states.json`/`weapons.json` y los mods pueden parchearlos).

## Acceptance Criteria
- [ ] Test: con la pistola y el disparo mantenido, los disparos ocurren en los tics exactos que marca `info.c` (comparado con una traza de Chocolate Doom o con el C compilado).
- [ ] Test: el primer disparo tras soltar el botón tiene dispersión 0; el segundo, no.
- [ ] Bajar y subir el arma tarda 16 + 16 tics.
- [ ] Recoger la escopeta en E1M1 cambia a ella automáticamente.
- [ ] Disparar en la sala inicial despierta a los zombis de la sala siguiente si hay un camino de sonido abierto.
- [ ] Un mod que reemplaza `PISGA0` cambia el dibujo de la pistola sin cambiar su ritmo de disparo.
