# Game Brief: Proyecto Fobos *(título provisional)*

## In your words
> "Créame el GDD, para que el juego sea una copia del doom original, del repo que liberaron, pero que sea escalable, es decir que si quiero alterar sprites o así se pueda. Vamos primero con la copia del primer nivel de doom"
>
> Contexto previo: Godot 4.6/4.7, GDD con rigor estándar, en 3D.

**Pitch:** DOOM (1993) reconstruido en Godot a partir del código que liberó id Software: se juega igual que el original, con una presentación 3D moderna, y todo (sprites, texturas, sonidos, monstruos, mapas) se puede reemplazar sin tocar el código.

**Genre:** FPS clásico (port fiel de DOOM v1.10 para Linux, `linuxdoom-1.10`).

**Controls:** los de DOOM: flechas o WASD para moverse, ratón para girar, Ctrl o clic para disparar, E o clic derecho para usar, **Espacio para saltar** (extensión), Shift para andar, 1–7 armas, Tab mapa y Esc menú. Mirar arriba y abajo con el ratón y el autoapuntado vertical de DOOM **activados** por defecto (decisión del 2026-12-06: sin ellos había enemigos imposibles de alcanzar); se pueden desactivar en Opciones.

**Question:** ¿Puede un port en GDScript reproducir E1M1 con la misma lógica de juego que el original, sobre una arquitectura que permita cambiar cualquier asset o definición sin tocar el código?

**Hooks:** fidelidad (la simulación va a 35 tics por segundo con aritmética de punto fijo y la misma tabla de aleatorios de DOOM) + escalabilidad (capas de mods que sustituyen o amplían cualquier recurso).

**Intent:** copia fiel primero, ampliaciones después *(you said)*.

## Licencias (decisión de base)
- **Código:** el código de DOOM se publicó con licencia **GPL-2.0** (`LICENSE.TXT` del repo). Portarlo a GDScript es legal, pero **el proyecto completo pasa a ser GPL-2.0-or-later**: si se distribuye, se publica también su código fuente.
- **Assets (WAD):** los sprites, texturas, sonidos, música y **los mapas, incluido E1M1**, viven en el archivo WAD, que **no** es GPL. El proyecto **no incluye ningún WAD**. Carga en tiempo de ejecución el que tenga el jugador:
  - `doom1.wad` (shareware, episodio 1, incluye E1M1) o `doom.wad` (versión comprada).
  - **Freedoom** (`freedoom1.wad`, licencia BSD) como alternativa libre para probar y distribuir. Sus mapas son originales, no copias.
- Así funcionan Chocolate Doom, GZDoom y otros ports, y esta misma separación (motor por un lado, datos por otro) es la que hace el juego escalable.

## Decisions
- 2026-12-04 *(you said)*: el juego es **3D moderno** (modelos 3D, luces dinámicas) y se entrega como **ejecutable de Windows (.exe) junto al repositorio de Godot**. El modo "Clásico" de 320×200 queda como opción futura.
- 2026-12-05 *(you said)*: **todo el juego queda en estilo 3D moderno**: mundo, monstruos, armas, HUD, menús, automapa y transiciones. Se descarta el modo "Clásico" de 320×200 con paleta (ya no es una opción futura). La fidelidad al original se mantiene en la simulación (lógica, física, IA, armas, especiales); la presentación es moderna en todas las pantallas.
- 2026-12-04: como E1M1 no se puede incluir, el juego trae un nivel original (*Hangar de Fobos*) y carga E1M1 del WAD del jugador.
- 2026-12-06: el `.exe` trae dentro `freedoom1.wad` (Freedoom Phase 1 0.13.0, BSD) para que haya un E1M1 jugable sin nada más (*Prisión exterior*, otro mapa que el de id). Si el jugador pone su `doom1.wad`/`doom.wad`, se usa ese y se juega el E1M1 de 1993. Sigue sin incluirse ningún WAD de id.
- 2026-12-07: campaña de tres niveles con los E1M1–E1M3 del WAD cargado (de Freedoom por defecto: niveles originales suyos; con `doom1.wad`, los de 1993). No se diseñan niveles nuevos: Freedoom ya los tiene.

## Look and references
- Look: **3D moderno en todo el juego**: resolución nativa, texturas en color real a alta resolución con relieve, modelos 3D animados para monstruos, objetos y armas, luces dinámicas, SSAO, niebla, bloom y gradación de color. Del original se conserva el carácter de la luz (nivel de luz por sector, bandas, oscurecimiento con la distancia, contraste falso) y el cielo cilíndrico. HUD, menús y automapa son interfaz moderna, no patches de 320×200. Ver `gdd/renderer.md`.
- References: DOOM v1.9 (comportamiento), Chocolate Doom (fidelidad), GZDoom (sistema de mods y reemplazo de assets).
- View: 3D real construido desde los datos del mapa · Camera: primera persona a 41 unidades de altura, FOV horizontal de 90°.

## First minute
Menú moderno con el Hangar de Fobos en 3D de fondo → dificultad → Jugar → fundido en columnas → el nivel (el incluido, o E1M1 del WAD del jugador con su música), el HUD moderno con el retrato del marine, 50 balas y la pistola. Se juega como en 1993; se ve como un juego actual.

## Challenge
La de E1M1 en cada una de las 5 dificultades: zombis, sargentos de escopeta e imps según la dificultad, nukage que hace daño y 3 secretos.

## Core loop
- Explorar el mapa abriendo puertas, activando interruptores y encontrando secretos.
- Matar monstruos y recoger armas, munición, vida y armadura.
- Llegar al interruptor de salida → pantalla de estadísticas (kills, items, secretos, tiempo y par).

## Goal & fail state
- Gana: pulsar el interruptor de salida de E1M1 → intermisión con las estadísticas.
- Pierde: vida a 0 → pulsar "usar" para reiniciar el nivel desde el principio (como el original, sin checkpoints).

## Features (slice E1M1)
- [ ] Cargador de WAD (IWAD + PWADs) + sistema de capas de mods con reemplazo de assets
- [ ] Tablas de DOOM (`info.c`: things, estados, sprites, sonidos) como datos editables
- [ ] Núcleo de simulación a 35 tics/s en punto fijo 16.16, con `P_Random`
- [ ] Cargador de mapas que genera la geometría 3D de E1M1 desde sus lumps
- [x] Render 3D moderno (luz de DOOM por sector y distancia como base, texturas HD, modelos 3D, luces dinámicas, cielo)
- [ ] Movimiento y colisión del jugador portados de `p_map.c` y `p_user.c`
- [ ] Armas del episodio 1 (`p_pspr.c`): puño, pistola y escopeta, con el resto preparadas
- [ ] Daño, pickups y muerte (`p_inter.c`)
- [ ] IA de los monstruos de E1M1 (`p_enemy.c`): Zombi, Sargento e Imp, más los barriles
- [ ] Especiales de mapa que usa E1M1: puertas, ascensores, suelos que bajan, interruptores, luces, nukage, secretos y salida
- [x] HUD moderno + mensajes + retrato del marine
- [ ] Sonido (DMX) + música (MUS → MIDI)
- [x] Menú moderno con fondo 3D, dificultad, fundido en columnas e intermisión
- [x] Automapa

## Your systems
- Copia fiel del DOOM original desde el código liberado · in the slice
- Escalable: alterar sprites y otros assets sin tocar código · in the slice
- Primer nivel (E1M1) · in the slice
- Resto de niveles y episodios · later

## Keep
-

## Avoid
- Cambiar el comportamiento (la simulación) del original *(inferred (strong))*.
- Volver a una presentación de 320×200 con paleta *(you said, 2026-12-05)*.
- Incluir el WAD de id dentro del proyecto *(licencia)*.

## Out of scope (de momento)
- E1M2 en adelante → funcionará "gratis" en cuanto existan los especiales que use cada mapa (el cargador es genérico).
- Multijugador y deathmatch → más adelante (los things de multijugador se ignoran).
- Guardar y cargar partida → después del slice.
- Reproducción de demos (`.lmp`) → objetivo de verificación de la fase 2 (ver `sim-core.md`).

## Build order
1. WAD + capas de mods + tablas de defs (se puede ver cualquier sprite o textura en un visor).
2. Cargador de mapas + render 3D (pasear por E1M1 en modo noclip).
3. Núcleo de simulación + movimiento y colisión del jugador.
4. Especiales de mapa (puertas, ascensores, luces, nukage, salida).
5. Armas + daño + pickups.
6. IA de los monstruos + barriles.
7. Barra de estado, sonido y música.
8. Título, menú, intermisión y automapa.

## Design references
- Código fuente: `github.com/id-Software/DOOM` (`linuxdoom-1.10`). Tabla de archivo C → módulo GDScript en `design/gdd/systems-index.md`.
- `docs/doom-source-analysis.md`: números y comportamiento ya extraídos.
- Datos de E1M1: DoomWiki (143 things, 486 linedefs, 88 sectores, 3 secretos, par de 30 s).
