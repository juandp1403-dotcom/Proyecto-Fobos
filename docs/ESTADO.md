# Estado del proyecto (v0.3.0, 2026-12-06)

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

## v0.5.1 (2026-12-07): paredes sólidas, opciones contra el mareo y salida marcada en el automapa
Fallo encontrado jugando: corriendo contra ciertas paredes de los niveles nuevos, la cámara entraba en el muro y se veían los enemigos del otro lado. Causa: `Level._build_blockmap` no metía en ningún bloque del blockmap las líneas que caen justo sobre el borde entre dos bloques (x o y múltiplo de 128 desde el origen), así que la colisión, los disparos, el *usar* y la línea de visión no las veían. Afectaba a 101 líneas en E1M2, 24 en E1M3 y 3 en el E1M1 de Freedoom.

| Arreglo | GDD | Archivo | Cómo se probó |
|---|---|---|---|
| Cada línea va en todos los bloques que toca, bordes incluidos (margen de 0,5 unidades) | movement-collision | `src/core/level.gd` (`_build_blockmap`) | `tests/test_blockmap.gd`: toda línea de FOBOS1 y Freedoom E1M1–E1M3 se encuentra con `lines_in_box` cada 8 unidades (antes fallaban 3/101/24); prueba de choque contra todas las paredes: distancia mínima 16,00 y 0 atravesadas en los tres niveles (antes E1M2 9,36 con 5 y E1M3 4,52 con 4); captura del mismo punto de E1M2 antes y después |
| Contra el mareo: opción *Balanceo al andar* (25 % por defecto; la simulación guarda el balanceo aparte en `player.viewbob` y la vista lo atenúa, el del arma también) y *Correr siempre* (NO por defecto: se anda a la velocidad de DOOM y Shift corre). Los ajustes guardados de versiones anteriores pasan a estos valores (`cfgver` 3) | movement-collision, front-end | `src/core/player.gd`, `src/main.gd` (`_update_camera`, `_build_cmd`), `src/view/weapon_view.gd`, `src/ui/main_menu.gd` | `tests/test_comfort.gd` (6 comprobaciones), `tests/test_menu.gd` (+2); captura del menú de opciones |
| Salida marcada siempre en el automapa (cuadrado verde, "SALIDA"; la secreta no) y aviso al empezar cada nivel: «Objetivo: la SALIDA. Está marcada en el automapa (Tab)» | automap | `src/ui/automap.gd` (`_draw_exits`), `src/main.gd` | capturas de E1M2 |
| Los tres niveles se pueden terminar: un explorador recorre cada mapa con la simulación real (movimiento, puertas, ascensores, teletransportes, llaves; sin monstruos y sin saltar) y llega a la salida. E1M1 no necesita llave; E1M2 azul → roja → amarilla con 5 interruptores imprescindibles; E1M3 interruptor del pedestal → azul, con 6 imprescindibles (cada uno comprobado quitándolo). Guía con la ruta en [docs/guia](guia/README.md) | e1m1 | — | explorador fuera del repo; guía con imágenes |

## v0.5.0 (2026-12-07): campaña de tres niveles (E1M1 → E1M2 → E1M3) y árboles en 3D
Freedoom Phase 1 trae los 9 niveles del episodio 1 (son originales de Freedoom, no copias de los de id): el juego usa E1M2 (*Centro de comunicaciones*, con las 3 llaves) y E1M3 (*Eliminación de residuos*) con los modelos, luces y efectos propios. Con el `doom1.wad` del jugador, la misma campaña son los E1M1–E1M3 de 1993.

| Novedad | GDD | Archivo | Cómo se probó |
|---|---|---|---|
| Campaña: al acabar E1M1 sigue E1M2 y luego E1M3, con las armas, munición, vida y armadura que se lleven (como en DOOM); al acabar E1M3, "¡EPISODIO SUPERADO!". *¿Qué nivel?* permite empezar en cualquiera de los tres | front-end | `src/main.gd` (`CAMPAIGN`, `_after_intermission`), `src/ui/main_menu.gd` (`more_maps`, `end_title`) | `--finish/--next`: E1M1 → E1M2 (con el inventario) → E1M3 → pantalla final; `tests/test_menu.gd` (19 comprobaciones) |
| E1M2 y E1M3 completos con nuestro motor: 0 especiales sin portar, 0 texturas o flats que falten (`tests/e1m1_report.gd`); análisis de alcanzabilidad por sectores con puertas, ascensores, suelos, escaleras, teletransportes y llaves: E1M2 azul → roja → amarilla → salida; E1M3 azul → salida (y la secreta) | e1m1 | — | informe + análisis; la llave roja de E1M2 se coge desde abajo del saliente (32 unidades, como en DOOM): comprobado en la simulación |
| Modelos 3D propios del árbol quemado (TRE1), el árbol grande (TRE2) y la estalagmita (SMIT), que eran los últimos sprites planos en E1M1–E1M3 | renderer | `src/view/item_models.gd` (`burnt_tree`, `big_tree`, `stalagmite`) | `tests/item_preview.gd` + captura en E1M1 |
| Rendimiento a 1080p (Iris Xe): E1M2 59 FPS de media (1 % bajo 49–53), E1M3 58 FPS (1 % bajo 34–42) con resolución 3D dinámica media del 65 % | renderer | — | `--fps 1200` con el .exe de release, andando y disparando |

## v0.4.2 (2026-12-07): ayudas para encontrar el camino (llaves en el automapa, indicador de usar)
El E1M1 de Freedoom está completo: la llave azul está (en las 5 dificultades) sobre una plataforma a la que se sube con un ascensor que hay que activar (USAR sobre el bloque oscuro); con ella se abren las 2 puertas azules y se llega a la salida. Análisis de alcanzabilidad por sectores (puertas, ascensores y suelos que bajan, sin saltar) + prueba de cada mecanismo en la simulación: ascensor 103 (baja a 8 y sube a 136 llevando al jugador), puerta 54, llave, puertas azules 421 y 520. Lo que faltaba era que se pudiera encontrar.

| Novedad | GDD | Archivo | Cómo se probó |
|---|---|---|---|
| Indicador "E · USAR" junto a la mira al mirar un interruptor, puerta o ascensor a su alcance; "Necesitas la llave azul" (en rojo) si es una puerta con cerradura | front-end, status-bar | `src/core/game.gd` (`usable_line_ahead`, solo lectura), `src/ui/hud.gd` (`set_use_prompt`), `src/main.gd` | `tests/test_jump.gd` (3 comprobaciones nuevas) + captura frente al ascensor |
| Llaves y calaveras siempre marcadas en el automapa (rombo de su color con el nombre) hasta cogerlas; el aviso de la puerta cerrada dice que están en el automapa | automap | `src/ui/automap.gd` (`_draw_keys`), `src/core/specials.gd` | captura del automapa de E1M1 |

## v0.4.1 (2026-12-06): salto, mirar arriba/abajo y autoapuntado por defecto
| Novedad | GDD | Archivo | Cómo se probó |
|---|---|---|---|
| Corregido: mirar arriba/abajo y el autoapuntado vertical venían **desactivados**, así que los disparos iban siempre en horizontal y los enemigos en cornisas no se podían matar. Ahora vienen activados (también para quien ya tenía `ajustes.json`: `cfgver` 2) | renderer | `src/main.gd` (`SETTINGS_VERSION`, `_load_settings`) | `tests/test_jump.gd` (un imp 40 unidades más alto: con autoapuntado se alcanza; con la mira hacia arriba también) |
| Salto con Espacio (A en el mando; Usar pasa a E / clic derecho / X): sube 36 unidades, suficiente para las cornisas bajas | movement-collision | `src/core/player.gd` (`JUMP_MOMZ`, `JUMP_DELAY`) | `tests/test_jump.gd` (7 comprobaciones) |
| Escopeta: en el E1M1 de Freedoom, en dificultad media o alta, solo la sueltan los sargentos (las del suelo son de las dificultades fáciles y de multijugador), como en DOOM. Al coger cartuchos sin escopeta, el mensaje lo dice; también *Cómo se juega* | weapons, front-end | `src/core/game.gd` (`_need_shotgun`), `src/ui/main_menu.gd` | comprobación en E1M1: 10 sargentos, el muerto suelta la escopeta, se coge y la tecla 3 la saca |

## v0.4.0 (2026-12-06): E1M1 jugable sin WAD (Freedoom incluido) y salida sin cuelgues
| Novedad | GDD | Archivo | Cómo se probó |
|---|---|---|---|
| El `.exe` trae `freedoom1.wad` (Freedoom Phase 1 0.13.0, BSD, SHA-256 `7323bcc1…`): sin ningún WAD del jugador se juega su E1M1 (*Prisión exterior*) con los modelos 3D, luces y efectos del juego. Si hay un `doom1.wad`/`doom.wad` junto al `.exe`, gana ese (el E1M1 de 1993) | wad-assets, front-end | `src/main.gd` (`BUNDLED_WAD`, `_auto_iwad`), `data/freedoom/`, `export_presets.cfg` | .exe arrancado desde una carpeta sin WAD → menú "E1M1: PRISIÓN EXTERIOR (Freedoom, incluido)" → partida |
| Nombres de nivel según el WAD (Freedoom: "Prisión exterior"; DOOM: "Hangar") en el menú, el título, la intermisión y el final | front-end | `src/main.gd` (`_map_title`), `src/ui/main_menu.gd` | `tests/test_menu.gd` + captura |
| Música MIDI (la de Freedoom) por el mismo sintetizador que la MUS | audio | `src/view/music_player.gd` (`parse_midi`) | `tests/test_music.gd` (9 comprobaciones); `D_E1M1` de Freedoom: 12 098 eventos, 131,6 s |
| Salida ordenada: la X de la ventana y SALIR guardan ajustes, paran el sonido, minimizan la ventana y dejan un vigilante que termina el proceso a los 4 s si el apagado del motor se atasca (antes la ventana podía quedarse congelada al cerrar) | front-end | `src/main.gd` (`_quit_game`, `_notification`) | `--quitat N` (sale en <1 s), `--quitat N --hangquit 1` (apagado atascado 30 s → el proceso termina a los ~4 s), salida con el diálogo nativo de archivos abierto |
| Créditos con la licencia de Freedoom; `LICENCIA-FREEDOOM.txt` junto al `.exe` en el zip | front-end | `src/ui/main_menu.gd` | captura |

## v0.3.0 (2026-12-06): un nivel completo, menús al estilo DOOM y .exe autosuficiente
| Novedad | GDD | Archivo | Cómo se probó |
|---|---|---|---|
| Menús con la estructura de los de DOOM: principal, ¿qué nivel?, dificultad (Pesadilla con confirmación), opciones con barras, cómo se juega, créditos con la licencia, salir con confirmación; cursor parpadeante | front-end | `src/ui/main_menu.gd` | `tests/test_menu.gd` (14 comprobaciones) + capturas |
| Intermisión y muerte con título rojo grande y tabla alineada | front-end | `src/ui/hud.gd` | capturas |
| El juego termina tras el primer nivel (Hangar de Fobos o E1M1) con la página "¡NIVEL SUPERADO!" | front-end | `src/main.gd` | recorrido completo E1M1 → intermisión → menú |
| E1M1 de `doom1.wad` verificado: 0 especiales sin portar, 0 texturas o flats que falten, música, 3 secretos; cifras reales en el GDD | e1m1 | `tests/e1m1_report.gd` | informe con doom1.wad v1.9 (SHA-1 5b2e249b…) + capturas |
| Nombre de los niveles de DOOM en el título ("E1M1 — Hangar") | e1m1 | `src/main.gd` | captura |
| Relieve en las texturas del WAD: normal map generado a 4× desde la luminancia | renderer | `src/view/texture_bank.gd` | captura antes/después |
| .exe autosuficiente: icono propio, versión en las propiedades, respaldo a D3D12/OpenGL si no hay Vulkan, busca el WAD junto al .exe | — | `project.godot`, `export_presets.cfg`, `assets/icon.*` | arrancado solo desde una carpeta vacía |
| Rendimiento en E1M1 a 1080p (Intel Iris Xe): de 30 FPS a 65–80 FPS de media. Las piezas de cada modelo se fusionan en una malla con el material en los vértices (3519 → 1681 nodos, un dibujo por pieza); los objetos quietos no se recolocan; animación y luz solo para lo que se ve; los sprites de respaldo ya no se decodifican cada fotograma; el arma se dibuja solo en su recuadro de pantalla y sin MSAA; FXAA en vez de MSAA; brillo a menor resolución; SSAO opcional (desactivado); física de Godot a 60 Hz (a 35 Hz el reloj ajustaba los fotogramas a 28,6 ms) | renderer | `things_view.gd`, `models.gd`, `shaders/model_baked.gdshader`, `weapon_view.gd`, `texture_bank.gd`, `main.gd` | `--fps N` (media, 1 % bajo, script/CPU/GPU por fotograma) en cuatro zonas de E1M1 con el .exe de release; `--gpu-profile` |
| Resolución dinámica (Opciones): mide script + render y baja la resolución 3D (FSR, 60–100 %) cuando un fotograma pasa de ~15,6 ms; solo vuelve a subir tras ~10 s holgados. HUD y menús siempre nítidos | renderer, front-end | `src/main.gd` (`_dyn_res`) | mismo banco de pruebas: 69–80 FPS de media, 1 % bajo 52–55 (41 en combate cuerpo a cuerpo) |
| Opciones de pantalla: PANTALLA (COMPLETA / VENTANA) y TAMAÑO DE VENTANA (1280×720, 1600×900, 1920×1080), además de oclusión ambiental, resolución dinámica y resolución 3D | front-end | `src/ui/main_menu.gd` (filas "choice"), `src/main.gd` (`_apply_window_size`) | `tests/test_menu.gd` (17 comprobaciones) + capturas a 1280×720 y 1600×900 |
| Modelos propios para el charco de vísceras (POL5, el único thing de E1M1 que aún usaba el sprite del WAD) y las antorchas (TRED/TGRN/TBLU y sus versiones bajas) | renderer | `src/view/item_models.gd` | `tests/item_preview.gd` + captura en E1M1 |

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
| Intermisión con contadores animados (pistol/barexp) y vuelta al menú | front-end | `src/main.gd` | test de la salida + capturas |
| Mirar arriba/abajo desactivado por defecto; Esc también estando muerto; Intro repite el último mensaje | renderer, status-bar | `src/main.gd`, `src/ui/hud.gd` | — |
| El .exe arranca solo desde una carpeta vacía, sin Godot instalado | — | `build/windows/ProyectoFobos.exe` | probado en Windows 11 + Intel Iris Xe |
| Objetos nuevos: botiquines, estimulantes, viales, fragmentos y chalecos de armadura, esferas, cargador, lata de munición, cartuchos, cajas, cohetes, células, mochila, llaves, traje antirradiación plegado, mapa, gafas, lámparas, velas, columnas; escala de legibilidad por objeto (`PICKUP_SCALE`) y contorno neutro | renderer | `src/view/item_models.gd`, `models.gd` (`rbox`, `lathe`, `ring`) | `tests/item_preview.gd` + capturas en `production/qa/evidence/2026-12-05-*` |
| Armas rehechas (ametralladora rotativa, lanzacohetes, plasma, BFG, motosierra con cadena animada; pistola y escopeta redondeadas); en el suelo, sin manos | weapons | `src/view/weapon_models.gd`, `weapon_view.gd` | capturas en primera persona (`--weapon N`) |
| Corregido: las piezas de revolución (cartuchos, cohetes, células) se veían del revés por el sentido de las caras | renderer | `src/view/models.gd` | captura antes/después |

## Pendiente
- **Punto fijo 16.16** en la simulación (`sim-core.md`): ahora usa `float`. Hace falta para reproducir demos `.lmp` sin desincronizarse.
- **Fidelidad estricta de E1M1** (`e1m1.md` §3, pruebas 2–6): comparar spawns y tiempos con Chocolate Doom y reproducir una demo `.lmp` sin desincronizarse. La estructura, los especiales y las texturas ya están verificados.
- Guardar/cargar partida, reproducción de demos `.lmp`.
- Efecto "fuzz" del Espectro (ahora parpadea) y los monstruos de DOOM II (las acciones sin portar se avisan en el registro y no rompen el juego).
- Las decoraciones de DOOM sin modelo propio usan el sprite del WAD. En el episodio 1 ya no queda ninguna; en los demás, cadáveres, árboles, etc.
- **Paredes, suelos y techos de E1M1** salen del WAD (los de Freedoom en el incluido; los de id con el `doom1.wad` del jugador, que no se pueden incluir). Para que el nivel use solo arte propio haría falta un paquete de texturas originales con los mismos nombres (unas 32 de pared y 22 planas), respetando la alineación de puertas e interruptores.
- 60 FPS a 1080p en una gráfica integrada se sostienen bajando la resolución 3D en las zonas cargadas; cada cambio de resolución da un tirón de ~40 ms (Godot rehace los búferes).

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
