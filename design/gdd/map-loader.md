# Cargador de mapas y geometría

> **Status**: In Design · **Last Updated**: 2026-12-04 · **Layer**: Core · **Priority**: MVP
> **Port de**: `p_setup.c` (`P_SetupLevel`, `P_Load*`, `P_GroupLines`), `p_mobj.c` (`P_SpawnMapThing`), `r_segs.c` (solo para las reglas de alineado de texturas) · **Key deps**: WAD/assets, sim-core

## Overview
Lee un mapa en formato DOOM (`E1M1` + sus 10 lumps) y produce dos cosas: (1) las **estructuras de la simulación**, idénticas a las del original (vértices, líneas, lados, sectores, segs, subsectores, nodos BSP, blockmap, reject y things), y (2) la **geometría 3D** para Godot: paredes, suelos y techos como mallas. Es genérico: sirve para E1M1 y para cualquier mapa en formato vanilla de un PWAD.

## Detailed Rules

### 1. Lumps del mapa (orden fijo tras el marcador `ExMy`)
`THINGS (10 B)`, `LINEDEFS (14 B)`, `SIDEDEFS (30 B)`, `VERTEXES (4 B)`, `SEGS (12 B)`, `SSECTORS (4 B)`, `NODES (28 B)`, `SECTORS (26 B)`, `REJECT`, `BLOCKMAP`. Todos en little-endian int16 (salvo los nombres de 8 bytes). Formatos en `doomdata.h`.

### 2. Estructuras de simulación (port directo de `P_Load*`)
- Las coordenadas se convierten a punto fijo (`<< 16`). Las líneas precalculan `dx, dy, slopetype, bbox` y `frontsector/backsector`.
- `P_GroupLines`: lista de líneas por sector, `blockbox` y `soundorg` (el centro del bbox, desde donde suenan las puertas).
- **BSP, blockmap y reject se usan tal cual vienen en el WAD** (no se reconstruyen): `R_PointInSubsector` (qué sector pisa algo), colisiones (`p_map.c`, por blockmap) y línea de visión (`p_sight.c`, por reject + BSP) dependen de ellos para comportarse igual que el original.

### 3. Spawn de things (port de `P_SpawnMapThing`)
- Tipo 1 → inicio del jugador 1. Tipos 2–4 → coop (se ignoran en un jugador). Tipo 11 → deathmatch (se guarda y se ignora).
- **Filtro de dificultad** por `options`: bit 1 = fácil (ITYTD y HNTR), bit 2 = normal (HMP), bit 4 = difícil (UV y Nightmare). Bit 16 = solo multijugador (se ignora en un jugador). Bit 8 = **ambush** (`MF_AMBUSH`).
- Tipo → `doomednum` en `things.json` (incluidos los tipos añadidos por mods). Un doomednum desconocido se informa y se ignora (DOOM cerraría el juego).
- Z inicial: `ONFLOORZ`, o `ONCEILINGZ` si tiene `MF_SPAWNCEILING`. Ángulo: `ANG45 × (angle / 45)`.
- Con `MF_COUNTKILL` suma a `totalkills` y con `MF_COUNTITEM` a `totalitems`. Los sectores con especial 9 suman a `totalsecret`.

### 4. Geometría para Godot (vista)
**Suelos y techos: polígonos convexos por subsector.**
- Para cada subsector se calcula su polígono convexo **recortando** un rectángulo enorme por las líneas de partición de los nodos en el camino de la raíz hasta él, y luego por sus segs (la técnica de los "GL nodes"). Da polígonos convexos sin agujeros, robustos incluso en mapas con errores, y que se triangulan con un abanico.
- Una malla de suelo y otra de techo **por sector** (uniendo sus subsectores) con UV en coordenadas de mundo / 64 (los flats son de 64×64 y están alineados a la rejilla del mundo, como en el original).
- Si el techo o el suelo es `F_SKY1`, esa superficie usa el material de cielo (ver renderer).

**Paredes: un quad por cada tramo visible de cada sidedef.**
| Caso | Quad | Textura |
|---|---|---|
| Línea de un lado | suelo → techo del sector | `midtexture` |
| Dos lados, techo de atrás más bajo | techo de atrás → techo de delante | `toptexture` (si los dos techos son cielo: **no se dibuja**, como el truco del cielo del original) |
| Dos lados, suelo de atrás más alto | suelo de delante → suelo de atrás | `bottomtexture` |
| Dos lados con `midtexture` | parte común de ambos sectores | `midtexture` **enmascarada**, sin repetición vertical (rejas, tela, etc.) |

**Alineado vertical (pegging, port de `R_StoreWallRange`):**
- Media en una línea de un lado: la parte superior de la textura se alinea al techo; con `ML_DONTPEGBOTTOM`, la inferior se alinea al suelo.
- Superior: la parte inferior de la textura se alinea al techo de atrás; con `ML_DONTPEGTOP`, la superior se alinea al techo de delante.
- Inferior: la parte superior de la textura se alinea al suelo de atrás; con `ML_DONTPEGBOTTOM`, se alinea como si empezara en el techo de delante.
- Después se suman `rowoffset` (V) y `textureoffset` + la distancia a lo largo de la línea (U).

**Sectores que se mueven** (puertas, ascensores, suelos que bajan) **sin reconstruir mallas:**
- Se mantiene una textura de datos `SectorState` (`RGBA32F`, ancho = número de sectores): `R = floorheight`, `G = ceilingheight`, `B = lightlevel`, `A = flags`. Se actualiza cada frame desde la simulación (interpolada).
- Cada vértice de pared y de plano guarda en `CUSTOM0` **qué sector y qué altura** lo define (suelo o techo, delante o detrás) y sus reglas de pegging. El **vertex shader** lee su altura de `SectorState` y recalcula Y y la coordenada V. Así una puerta que sube es solo un dato que cambia, igual que en el original, y el coste es cero en CPU.
- Los cambios de textura (interruptores) y de flat (pocos) sí reconstruyen el material de ese quad.

### 5. Escala de la vista
`WORLD_SCALE = 1/32` (1 m ≈ 32 unidades); X/Z de Godot = X/−Y de DOOM. No se aplica corrección de aspecto: la presentación es 3D moderna a resolución nativa con píxeles cuadrados (ver renderer).

## Formulas
- **Ángulo del thing:** `angle_bam = ANG45 × (mapthing.angle / 45)` (división entera, como el original).
- **UV de pared:** `u = (textureoffset + seg_offset + t × seg_length) / tex_width`; `v = (v_top_ref − y + rowoffset) / tex_height`, con `v_top_ref` según el pegging.
- **Bit de dificultad:** `bit = 1` (skill 1–2), `2` (skill 3), `4` (skill 4–5) → spawn si `options & bit`.

## Edge Cases
- **Lump BLOCKMAP vacío o ausente** (algunos PWADs): se genera uno con el algoritmo estándar y se avisa (en E1M1 existe).
- **Segs "minisegs" o subsectores degenerados** (área < 1 unidad²): se ignoran para la vista; la simulación los conserva.
- **Sidedef con textura `"-"`** donde haría falta una: no se dibuja nada (DOOM pinta "basura" ahí: el famoso efecto de "hall of mirrors"). Se informa en `report()`.
- **Textura que no existe:** cuadros rojo y negro + aviso.
- **Thing fuera del mapa** (no cae en ningún subsector válido): se informa y no se crea.
- **Mapa sin inicio de jugador 1:** error amable con el nombre del mapa.
- **Más de 32 767 vértices o formato extendido** (ZDoom/UDMF): fuera de alcance; se detecta y se informa.

## Dependencies
- **Usa:** WAD/assets, Defs (doomednum → tipo), sim-core (punto fijo, thinkers).
- **Lo usan:** renderer, movement, monster-ai, map-specials, automap y e1m1.

## Tuning Knobs
`WORLD_SCALE` 1/32, `aspect_correction` true, `build_blockmap_if_missing` true.

## Acceptance Criteria
- [ ] E1M1 carga 470 vértices (391 + los de los segs), 486 linedefs, 666 sidedefs, 88 sectores y 143 things (cifras de DoomWiki).
- [ ] En UV, el número de monstruos y objetos creados coincide con el que muestra Chocolate Doom en el automapa con el truco IDDT (verificación manual del usuario).
- [ ] Recorriendo E1M1 en noclip no hay huecos en suelos ni techos (inspección visual + test que comprueba que la suma de áreas de los subsectores de un sector = área de su polígono).
- [ ] Abrir una puerta cambia solo `SectorState`; ninguna malla se reconstruye (contador de rebuilds = 0).
- [ ] Las texturas de la sala inicial (ventana, escalones, columnas) quedan alineadas como en una captura de referencia de Chocolate Doom en la misma posición.
- [ ] Cargar E1M1 (estructuras + mallas) tarda < 1 s.
