# Render 3D moderno

> **Status**: Implemented · **Last Updated**: 2026-12-05 · **Layer**: Core · **Priority**: MVP
> **Referencia visual**: `r_main.c` (tablas de luz), `r_segs.c` (contraste falso), `r_sky.c` (cielo), `st_stuff.c` (paletas de daño/bonus) · **Key deps**: WAD/assets, map-loader
> **Decisión de estilo (2026-12-04, confirmada el 2026-12-05):** todo el juego usa el **estilo 3D moderno**. No hay modo "Clásico" de 320×200 ni conversión por paleta: se descarta, no se aplaza. La fidelidad al original está en la **simulación** (ver sim-core); la presentación es moderna en todas las pantallas.

## Overview
No se porta el renderizador por software de DOOM. El nivel se dibuja en **3D real con Godot** (Forward+) a partir de la geometría del cargador, con texturas en color real a alta resolución, relieve (normal maps), rugosidad, emisión, luces dinámicas, sombras de contacto, SSAO opcional, niebla de profundidad, bloom y un postproceso con viñeta, grano y gradación de color. Los monstruos, objetos y armas son **modelos 3D animados** según los estados de DOOM. Del original se conserva el **carácter de la luz**: el nivel de luz de cada sector, sus bandas, el oscurecimiento con la distancia y el contraste falso de las paredes, que el shader usa como base antes de sumar la iluminación moderna.

## Detailed Rules

### 1. Parámetros de la imagen
| Aspecto | Valor |
|---|---|
| Renderizador | Forward+ (Vulkan). Respaldo: `--rendering-method gl_compatibility` en GPU antiguas |
| Resolución | nativa de la ventana; pantalla completa con F11 o Alt+Intro. El 3D puede ir por debajo (FSR) con **resolución dinámica** (activada por defecto): si el coste del fotograma (script + render en CPU + GPU, mediana de 30 fotogramas) pasa de 15,6 ms baja un 10 % (mínimo 60 %); vuelve a subir tras 20 ventanas seguidas por debajo de 12 ms. Tope: "Resolución 3D" de Opciones. HUD y menús siempre a resolución nativa |
| Color | color real; tonemap *Filmic*; bloom con umbral HDR 1,0 en los niveles 3–5 del brillo (0,8 / 0,4 / 0,1: el mismo halo que los 2–4 por defecto, a la mitad de coste) |
| Texturas | 4 px por unidad de mapa (512 px por pared de 128), anisotrópico, mipmaps; cada una con `_n` (normal), `_r` (rugosidad) y `_e` (emisión) opcionales |
| Campo de visión | horizontal configurable de 70° a 110° (90° por defecto), *Hor+* en panorámico |
| Interpolación | siempre activa: la vista interpola entre el tic anterior y el actual |
| Mirar arriba/abajo | opción del menú, **activada por defecto** desde la v0.4.1, junto con el autoapuntado vertical de DOOM: con los dos desactivados los disparos iban siempre en horizontal y los enemigos en alto eran imposibles de alcanzar |
| Antialiasing | FXAA (el MSAA 2× costaba ~4 ms en una gráfica integrada); el arma, FXAA en su propia vista. SSAO opcional, desactivado por defecto (~3 ms) |

### 2. Shader de mundo (paredes, suelos y techos, `shaders/world.gdshader`)
Las alturas y la luz de cada sector viven en una textura de datos (`sector_data`: R suelo, G techo, B luz) que se actualiza cada frame, así que puertas y ascensores se mueven sin reconstruir mallas.
1. Banda de luz del sector: `L = (lightlevel >> 4) + extralight` (destello del arma: +1 o +2).
2. **Contraste falso** (solo paredes): pared paralela al eje X → `L − 1`; paralela al eje Y → `L + 1`. `L = clamp(L, 0, 15)`.
3. Oscurecimiento por distancia (F1) convertido a un factor de luz 0–1.
4. Curva de contraste (`contrast`), oclusión barata en los bordes suelo/techo, variación de tono a gran escala (`MACRO.png`) y rugosidad.
5. Luces dinámicas de Godot (fogonazos, proyectiles, pantallas emisivas) sumadas encima.
- Los líquidos (`NUKAGE*`, etc.) llevan ondulación y espuma animadas.

### 3. Destellos de pantalla (port de `ST_doPaletteStuff`)
Se calculan cada frame desde el jugador y se muestran como un tinte de pantalla completa:
- `damagecount > 0` → rojo con intensidad `1 + min((damagecount + 7) >> 3, 7)` sobre 8.
- si no, `bonuscount > 0` → amarillo con intensidad `1 + min((bonuscount + 7) >> 3, 3)` sobre 4.
- si no, traje antirradiación activo (parpadeando al final) → verde.
- Invulnerabilidad → velo blanco.

### 4. Things (monstruos, objetos y decoración)
- Cada sprite de DOOM con modelo propio (`POSS`, `SPOS`, `TROO`, `SARG`, `BAR1`, armas, botiquines…) se dibuja como un **modelo 3D procedural** animado según el estado actual de la simulación (andar, atacar, dolor, muerte), con pose de reposo, luz de contorno y sombra de contacto.
- **Objetos** (`src/view/item_models.gd`): piezas de bordes redondeados y de revolución con materiales PBR, contorno neutro (el cálido de los monstruos teñía de naranja las piezas pequeñas) y sombra de contacto a su medida. Los objetos de DOOM son sprites mayores que su tamaño real, así que los pequeños se agrandan con una **escala de legibilidad** por sprite (cargador ×1,4, cartuchos ×1,45…). Los importantes giran y flotan (llaves, esferas, armas); las armas del suelo son el mismo modelo de la primera persona, sin manos.
- Un mod puede sustituir cualquiera con `mods/<mod>/models/<SPRITE>.glb` (animaciones `idle`, `walk`, `attack`, `pain`, `death`).
- **Coste:** `Models.merge_parts` junta las piezas fijas de cada articulación en una malla con el material escrito en los vértices (`shaders/model_baked.gdshader`): un dibujo por pieza en vez de uno por material, compartida entre todos los modelos del mismo sprite. Los things quietos no se recolocan; los que quedan fuera de cámara no se animan; los objetos no se dibujan a más de 1600 unidades y los monstruos a más de 1200 se animan a medio ritmo.
- Los things sin modelo usan su sprite del WAD como billboard cilíndrico con 8 rotaciones (port de `R_ProjectSprite`), iluminado igual que los modelos. Es solo un respaldo.
- **Luz:** la del sector del thing (sin contraste falso) más las luces dinámicas cercanas.

### 5. Arma en primera persona
- Modelo 3D en su propio `SubViewport` para que no atraviese paredes. Solo se dibuja el recuadro donde caben las armas (`WeaponView.AREA`, 28–100 % en horizontal y 40–100 % en vertical) con una cámara de encuadre descentrado equivalente a la de pantalla completa. La pose sale del psprite de DOOM: altura `sy` al subir/bajar, balanceo `sx` y el fotograma (retroceso, corredera, cañones girando).
- Fogonazo en estrella con luz dinámica; el arma "respira" levemente en reposo.
- Un mod puede sustituirla con `mods/<mod>/models/<SPRITE>.glb` (`PISG`, `SHTG`…).

### 6. Cielo
- Las superficies con flat `F_SKY1` usan `shaders/sky.gdshader`: textura `SKY1`/`SKY2`/`SKY3` según el episodio, proyectada como un cilindro que no se deforma al girar (4 repeticiones por vuelta, como el original).

### 7. Composición de la pantalla
Vista 3D a pantalla completa → arma (SubViewport) → postproceso → HUD moderno (ver status-bar) → automapa → menús → fundido de transición (ver front-end). Todo a resolución nativa.

## Formulas
**F1, oscurecimiento por distancia (de `R_InitLightTables`):**
```
paredes y sprites:  j = min(2560 / d, 47)          ; level = startmap − j / 2
planos:             j = min(floor(d / 16), 127)    ; level = startmap − (160 / (j + 1)) / 2
startmap = (15 − L) × 4 ; level = clamp(level, 0, 31) ; luz = 1 − level / 32
```

## Edge Cases
- **Z-fighting entre decoración y pared:** sesgo de profundidad de 0,5 unidades hacia la cámara.
- **Mid-textures enmascaradas de dos lados:** sin repetición vertical, como en el original.
- **GPU sin Vulkan o con problemas:** arrancar con `--rendering-method gl_compatibility` (sin SSAO; el resto igual).
- **Cambio de tamaño de ventana:** todo se adapta a la resolución nueva; el HUD está anclado a los bordes.

## Dependencies
- **Usa:** WAD/assets (texturas), map-loader (mallas, `sector_data`), sim-core (estado interpolado).
- **Lo usan:** status-bar, front-end (fundido) y automap.

## Tuning Knobs
`contrast` y `macro_amount` (`shaders/world.gdshader`), `fog_density` (`src/main.gd`), `vignette`/`grain` (`shaders/post.gdshader`), `rim_strength` (`shaders/model.gdshader`), `PICKUP_SCALE` (`src/view/item_models.gd`, 1,0–1,6: más alto = objeto más visible a distancia, pero menos realista); en el menú: campo de visión, mirar arriba/abajo, bloom, pantalla completa, SSAO, resolución dinámica y resolución 3D. Resolución dinámica: `DYN_HIGH_MS`, `DYN_LOW_MS`, `DYN_MIN`, `DYN_STEP`, `DYN_WINDOW`, `DYN_CALM_WINDOWS` (`src/main.gd`); distancias de detalle `ITEM_DRAW_DIST` y `HALF_RATE_DIST` (`src/view/things_view.gd`).

## Acceptance Criteria
- [x] El nivel incluido se ve con texturas, relieve, luces dinámicas y bloom en Forward+ sobre una GPU integrada (Intel Iris Xe, 2026-12-05).
- [ ] El contraste falso se ve: una pared N–S y otra E–O del mismo sector muestran luz distinta.
- [x] Recibir daño tiñe de rojo con la intensidad de `damagecount` y desaparece al bajar (1 por tic).
- [ ] El cielo no se deforma al girar y se repite 4 veces por vuelta.
- [x] 60 FPS en E1M1 a 1080p en una GPU integrada reciente (Intel Iris Xe, 2026-12-06, .exe de release): 69–80 FPS de media en cuatro zonas con resolución dinámica; 1 % bajo 52–55 (41 en combate cuerpo a cuerpo). Sin resolución dinámica: 58–66 de media.
