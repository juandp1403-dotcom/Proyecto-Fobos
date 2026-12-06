# Estado del proyecto (v0.2.0, 2026-12-05)

## Hecho y probado
| Sistema | GDD | Archivo | Cómo se probó |
|---|---|---|---|
| Tablas de DOOM (967 estados, 137 things, 109 sonidos) | defs-tables | `data/defs.json`, `src/core/defs.gd` | generador + conteos |
| Lector de WAD (IWAD + PWAD, texturas compuestas, flats, sprites, sonidos DMX) | wad-assets | `src/core/wad.gd` | Freedoom E1M1 (36 mapas) |
| Mapas: parseo, blockmap, polígonos de subsector desde el BSP, REJECT | map-loader | `src/core/level.gd` | Hangar + Freedoom E1M1 |
| Nivel incluido por rejilla | e1m1 (alternativa) | `src/core/maps.gd` | test de áreas por sector |
| Simulación a 35 tics/s con la tabla P_Random | sim-core | `src/core/game.gd` | `tests/test_sim.gd` (0,4 ms/tic) |
| Física y colisión (P_TryMove, deslizamiento, escalones de 24, fricción) | movement-collision | `game.gd` | velocidad punta 15 u/tic |
| Armas con psprites (puño, pistola, escopeta, ametralladora, cohetes, plasma, BFG, motosierra, superescopeta) | weapons | `src/core/player.gd` | partida de prueba |
| Daño, armadura, muerte, despiece, objetos | interactions | `game.gd` | partida de prueba |
| IA (A_Look, A_Chase, P_NewChaseDir, ruido, línea de visión, peleas entre monstruos) | monster-ai | `game.gd` | los monstruos despiertan, disparan y matan |
| Especiales: puertas, ascensores, suelos, techos, escaleras, luces, teletransporte, salidas, daño de sector, secretos | map-specials | `src/core/specials.gd` | puerta del Hangar |
| Render 3D: alturas por sector en GPU, luz de DOOM, relieve, cielo cilíndrico, texturas animadas | renderer | `src/view/world_view.gd`, `shaders/` | capturas (compatibilidad) |
| Modelos 3D procedurales y animados según los estados de DOOM | — | `src/view/models.gd`, `things_view.gd` | capturas |
| Arma en primera persona | weapons | `src/view/weapon_view.gd` | capturas |
| Partículas y luces dinámicas | — | `src/view/fx_view.gd` | — |
| Sonido (WAD o sintetizado) | audio | `src/view/sound_bank.gd` | sin errores (no hay tarjeta de sonido en el servidor de pruebas) |
| HUD, mensajes, destellos de daño/objeto como las paletas de DOOM, intermisión con par | status-bar, front-end | `src/ui/hud.gd`, `main.gd` | capturas |
| Mods (PNG, GLB, OGG/WAV, defs.json, PWAD) | wad-assets | `main.gd` | sin prueba con un mod real |
| Exportación a Windows (.exe con todo dentro) y Linux | — | `export_presets.cfg` | la versión Linux arranca y juega |

## v0.2.0 (2026-12-05): estilo 3D moderno en todo el juego
Decisión: toda la presentación es 3D moderna (ver `design/gdd/renderer.md`); se descarta el modo "Clásico" de 320×200.
El GDD (brief, renderer, status-bar, front-end, automap, wad-assets, weapons, audio, e1m1) se actualizó a esta decisión.

| Novedad | GDD | Archivo | Cómo se probó |
|---|---|---|---|
| Automapa (Tab): solo líneas vistas, colores de `am_map.c`, zoom, seguir, cuadrícula, marcas, IDDT, modo superpuesto | automap | `src/ui/automap.gd` | `tests/test_presentation.gd` + captura |
| Retrato del marine con la lógica de `ST_updateFaceWidget` (casco con visor dibujado por código; PNG de mods en `hud/`) | status-bar | `src/ui/hud.gd` | `tests/test_presentation.gd` + captura |
| Música: lector MUS + sintetizador por familias GM + percusión; tema original "Hangar de Fobos" | audio | `src/view/music_player.gd` | test del lector y del tema + grabación con Movie Maker (nivel sin saturar) |
| Menú con el Hangar en 3D de fondo, volumen de música, pantalla completa (F11 / Alt+Intro), automapa superpuesto | front-end | `src/main.gd` | captura |
| Fundido en columnas (algoritmo de `f_wipe.c`) al entrar, reiniciar y salir de un nivel | front-end | `src/main.gd`, `shaders/melt.gdshader` | captura a mitad del fundido |
| Intermisión con contadores animados (pistol/barexp) y "Fin de la demo de Fobos" | front-end | `src/main.gd` | test de la salida + capturas |
| Mirar arriba/abajo desactivado por defecto; Esc también estando muerto; Intro repite el último mensaje | renderer, status-bar | `src/main.gd`, `src/ui/hud.gd` | — |
| El .exe arranca solo desde una carpeta vacía, sin Godot instalado | — | `build/windows/ProyectoFobos.exe` | probado en Windows 11 + Intel Iris Xe |
| Objetos nuevos: botiquines, estimulantes, viales, fragmentos y chalecos de armadura, esferas, cargador, lata de munición, cartuchos, cajas, cohetes, células, mochila, llaves, traje antirradiación plegado, mapa, gafas, lámparas, velas, columnas; escala de legibilidad por objeto (`PICKUP_SCALE`) y contorno neutro | renderer | `src/view/item_models.gd`, `models.gd` (`rbox`, `lathe`, `ring`) | `tests/item_preview.gd` + capturas en `production/qa/evidence/2026-12-05-*` |
| Armas rehechas (ametralladora rotativa, lanzacohetes, plasma, BFG, motosierra con cadena animada; pistola y escopeta redondeadas); en el suelo, sin manos | weapons | `src/view/weapon_models.gd`, `weapon_view.gd` | capturas en primera persona (`--weapon N`) |
| Corregido: las piezas de revolución (cartuchos, cohetes, células) se veían del revés por el sentido de las caras | renderer | `src/view/models.gd` | captura antes/después |

## Pendiente
- **Punto fijo 16.16** en la simulación (`sim-core.md`): ahora usa `float`. Hace falta para reproducir demos `.lmp` sin desincronizarse.
- **Verificar E1M1 original** con `doom1.wad` (solo se ha probado con Freedoom y con el nivel incluido).
- Guardar/cargar partida, reproducción de demos `.lmp`.
- Efecto "fuzz" del Espectro (ahora parpadea) y los monstruos de DOOM II (las acciones sin portar se avisan en el registro y no rompen el juego).
- Las decoraciones de DOOM sin modelo propio (cadáveres, árboles, antorchas…) usan el sprite del WAD.
- Icono propio del .exe (necesita `rcedit` configurado en Godot).

## Pase visual (atmósfera, texturas, enemigos, arma y HUD)

Solo se ha tocado la presentación (`shaders/`, `src/view/`, `src/ui/hud.gd`, `tools/gen_textures.py`, entorno en `src/main.gd`).
La simulación (`src/core/`) no cambia: `tests/test_sim.gd` da el mismo resultado.

1. **Atmósfera:** el shader de mundo aplica una curva de contraste a la luz de DOOM, oclusión barata en los bordes suelo/techo,
   variación de tono a gran escala (`MACRO.png`) y mapas de rugosidad. El entorno añade niebla, SSAO y bloom suave.
   Encima va un postproceso (`shaders/post.gdshader`) con viñeta, grano y gradación cálida/fría.
2. **Texturas:** se generan a 4 px por unidad de mapa (512 px por pared). Incluyen arañazos, chorretones de óxido, remaches,
   paneles biselados, roca marciana con grietas y estratos, pantallas de control, rejillas y nukage con espuma.
   Cada textura lleva su `_n` (normal), `_r` (rugosidad) y, si brilla, `_e` (emisión).
3. **Enemigos:** los zombis llevan casco con visor, hombreras, placas, cinturón con cargadores y ojos rojos.
   El Imp es encorvado, con espinas y garras; el Demonio tiene placas en el lomo y colmillos; los barriles, aros y nukage que rebosa.
   Además hay luz de contorno en el shader de modelos y una sombra de contacto bajo cada criatura.
   Las mallas se comparten entre instancias.
4. **Arma y HUD:** la pistola tiene corredera con estrías, miras, guardamonte, cachas y mano enguantada; la escopeta y la ametralladora
   reciben el mismo nivel de detalle. El fogonazo es en estrella y el arma respira levemente en reposo.
   El HUD gana un degradado inferior, una línea de acento y sombra en las cifras, sin cambiar su distribución.

Ajustes rápidos: `contrast` y `macro_amount` en `shaders/world.gdshader`, `fog_density` en `src/main.gd`, `vignette`/`grain` en `shaders/post.gdshader`,
`rim_strength` en `shaders/model.gdshader`.

### Segundo pase de enemigos

- **Modelos:** los enemigos dejan de ser cápsulas y esferas redondeadas.
  - Ahora tienen extremidades facetadas y troncos en V.
  - Los zombis tienen cara podrida, cuencas hundidas y pupilas rojas.
  - El Imp es delgado y nervudo, con garras y la boca abierta.
  - El Demonio tiene una cabeza que es casi toda boca, con doble fila de colmillos.
  - El Barón tiene cuernos grandes y patas de cabra.
- **Poses:** cada modelo tiene una pose de reposo (meta `pose`: encorvado, rodillas flexionadas, arma a la cadera).
  La animación suma sus giros encima de esa pose.
- **Corrección:** los zombis apuntaban hacia atrás al disparar; ahora apuntan al frente.
- **Sombreado:** se añade una luz cenital, que deja piernas en penumbra y hombros y cabeza iluminados, y un brillo húmedo en la piel.
- **Herramienta:** `tests/model_preview.gd` renderiza los enemigos en fila para iterar el arte sin jugar:
  `godot --path . --rendering-method gl_compatibility -s tests/model_preview.gd -- salida.png 160 POSS,TROO,SARG`
