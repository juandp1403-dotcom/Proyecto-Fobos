# Proyecto Fobos

**DOOM en 3D moderno sobre Godot 4.** La lógica del juego (física, IA de monstruos, armas, puertas, ascensores, daño, objetos) está portada del código fuente que id Software publicó (`linuxdoom-1.10`, GPL-2.0). La presentación es 3D real: modelos animados, luces dinámicas, relieve en las texturas y brillo (bloom).

- **Cuatro niveles incluidos, sin instalar nada:** *Hangar de Fobos*, un nivel original, y una **campaña de tres niveles de Freedoom** (E1M1 *Prisión exterior* → E1M2 *Centro de comunicaciones* → E1M3 *Eliminación de residuos*), que va dentro del `.exe` con los gráficos 3D del juego. Se pasa de uno a otro con las armas y la munición, como en DOOM.
- **Los niveles originales de DOOM (1993):** pon tu `doom1.wad` o `doom.wad` junto al `.exe` y la campaña pasa a ser E1M1–E1M3 de id en vez de los de Freedoom.
- **Escalable:** cambia texturas, sprites, sonidos, música, modelos 3D y estadísticas de monstruos poniendo archivos en `mods/`, sin tocar el código.

> Este proyecto **no incluye ningún WAD de id Software**: los mapas, gráficos y sonidos de DOOM tienen copyright y no se pueden redistribuir. Por eso el `.exe` trae [Freedoom](https://freedoom.github.io/) (licencia BSD), un juego libre compatible con DOOM: su E1M1 es **otro mapa**, no el de id. Para el E1M1 de 1993, el juego lee el WAD que tú pongas.

| Menú, con el hangar en 3D de fondo | Combate en la superficie de Fobos | Zona de residuos tóxicos |
|---|---|---|
| ![Menú principal sobre el Hangar de Fobos](docs/capturas/menu.jpg) | ![Ametralladora contra zombis e imps bajo el cielo de Fobos](docs/capturas/combate.jpg) | ![Sala con suelo de residuos, barril y escopeta](docs/capturas/residuos.jpg) |
| **Lanzacohetes en el hangar** | **Objetos en 3D** | **Automapa** |
| ![Lanzacohetes en primera persona y armadura flotando](docs/capturas/lanzacohetes.jpg) | ![Mochila, armadura, cristal, megaesfera, botiquín, plasma, traje y lanzacohetes](docs/capturas/objetos.jpg) | ![Automapa del Hangar de Fobos](docs/capturas/automapa.jpg) |
| **Opciones** | **Has muerto** | |
| ![Menú de opciones con barras de ajuste](docs/capturas/opciones.jpg) | ![Pantalla de muerte](docs/capturas/muerte.jpg) | |

## El juego

- **Hangar de Fobos:** un nivel original con hangar, superficie rocosa bajo las estrellas, residuos tóxicos, puertas, ascensor, secretos e interruptor de salida.
- **9 armas** de DOOM (puño, motosierra, pistola, escopeta, superescopeta, ametralladora, lanzacohetes, plasma y BFG) y **los monstruos de DOOM** con su IA original, todos como modelos 3D animados.
- **Todos los objetos en 3D:** botiquines, armaduras, esferas, munición, llaves, traje antirradiación, mapa, gafas y decoración.
- **Música:** tema original *Hangar de Fobos* y, en E1M1, la música del WAD (MUS de DOOM o MIDI de Freedoom) tocada por el sintetizador del juego.
- **Ayudas modernas:** salto, mirar arriba/abajo, "E · USAR" junto a la mira al mirar un interruptor, puerta o ascensor, y las llaves y la salida marcadas en el automapa (Tab).
- **HUD moderno** con el retrato del marine que reacciona como en DOOM, automapa, fundido en columnas al entrar en un nivel e intermisión con estadísticas.
- **5 dificultades** de DOOM y mando compatible.
- **Un nivel completo por partida:** el Hangar de Fobos o el E1M1 (de Freedoom, o el original con tu `doom1.wad`). Al terminarlo, estadísticas y "¡NIVEL SUPERADO!".
- **Menús al estilo del DOOM original:** Nueva partida → ¿qué nivel? → dificultad, Opciones con barras, Cómo se juega, Créditos y Salir con confirmación.

---

## Jugar (Windows)

1. Descarga `ProyectoFobos-windows.zip` de la página de [Releases](https://github.com/juandp1403-dotcom/Proyecto-Fobos/releases) y descomprímelo. (El `.exe` pesa más de 100 MB, el límite de GitHub para un archivo del repositorio, por eso va en Releases y no en el código.)
2. Doble clic en **`ProyectoFobos.exe`** → *Nueva partida* → *Hangar de Fobos* o *E1M1: Prisión exterior* → dificultad. El `.exe` funciona solo: no necesita ningún otro archivo.
   Si Windows muestra *"Windows protegió su PC"* es porque el `.exe` no está firmado digitalmente: pulsa **Más información → Ejecutar de todas formas**.
3. Para jugar el **E1M1 original de DOOM (1993)**: pon tu `doom1.wad` o `doom.wad` **junto al `.exe`** (o en una carpeta `wads/` a su lado, o elígelo con *Nueva partida → Buscar WAD…*). En *Nueva partida* aparecerá *E1M1: Hangar* en lugar del de Freedoom.

| Acción | Teclado y ratón | Mando |
|---|---|---|
| Moverse | WASD / flechas | stick izquierdo |
| Mirar | ratón (flechas izq./der. para girar) | stick derecho |
| Disparar | clic izquierdo / Ctrl | gatillo derecho / RB |
| Saltar | Espacio | A |
| Usar (puertas, interruptores) | E / clic derecho | X |
| Armas (la escopeta la sueltan los sargentos al morir) | 1–7, rueda del ratón | — |
| Correr (o andar, si activas *Correr siempre*) | Shift | — |
| Pausa / menú | Esc | Start |
| Automapa (zoom +/−, F seguir, G cuadrícula, M marca) | Tab | — |
| Repetir el último mensaje | Intro | — |
| Pantalla completa | F11 o Alt+Intro | — |

En *Opciones*: sensibilidad, campo de visión, volumen de efectos y de música, **balanceo al andar** (25 % por defecto) y **correr siempre** (desactivado por defecto: se anda y Shift corre; las dos cosas evitan el mareo en 3D), mirar arriba/abajo y autoapuntado vertical clásico (los dos activados por defecto), invertir Y, bloom, pantalla (completa o ventana) y tamaño de ventana, automapa superpuesto, oclusión ambiental, resolución dinámica (mantiene los 60 FPS bajando la resolución 3D en las zonas más cargadas) y resolución 3D.

El `.exe` lleva el juego y el motor dentro: no hace falta instalar Godot ni nada más.

## Documentación

| Documento | Qué contiene |
|---|---|
| [Brief del juego](design/game-brief.md) | La visión: qué es Fobos, para quién, el estilo 3D moderno y las decisiones tomadas. |
| [GDD por sistemas](design/gdd/systems-index.md) | Índice de los 15 documentos de diseño: simulación, movimiento, IA, armas, mapas, renderizador, HUD, menús, audio, automapa… |
| [Guía de los niveles](docs/guia/README.md) | Cómo terminar E1M1, E1M2 y E1M3 de Freedoom: mapa con la ruta, llaves e interruptores (spoilers). |
| [Estado del proyecto](docs/ESTADO.md) | Qué está hecho y cómo se probó, novedades de cada versión y lo pendiente. |
| [Análisis del código de DOOM](docs/doom-source-analysis.md) | Cómo funciona `linuxdoom-1.10` y qué parte se portó a cada archivo. |
| [Ejemplo de mod](docs/mod-ejemplo/README.md) | Un mod completo (desactivado) para cambiar estadísticas, texturas y modelos. |
| [Referencia de Godot](docs/engine-reference/godot/VERSION.md) | Cambios de Godot 4.5–4.7 usados en el proyecto. |

## Abrir el proyecto en Godot

1. Instala [**Godot 4.7.2**](https://godotengine.org/download/archive/) (estándar, no .NET; también abre con 4.6).
2. *Importar* → elige `project.godot` → *Editar*. Pulsa **F5** para jugar.
3. Para generar el `.exe`: *Proyecto → Exportar… → Windows Desktop → Exportar proyecto*. Godot te pedirá descargar las plantillas de exportación la primera vez. Desde la línea de comandos:
   ```
   godot --headless --path . --export-release "Windows Desktop" build/windows/ProyectoFobos.exe
   ```
4. Opciones de prueba (después de `--`): `--autostart FOBOS1`, `--wad ruta.wad --autostart E1M1`, `--skill 0..4`. Para capturas: `--shot salida.png --frames N`, `--pos x,y`, `--yaw grados`, `--weapon 0..8`, `--automap N --iddt 2`.
5. Vista previa de los modelos de objetos sin jugar: `godot --path . -s tests/item_preview.gd -- salida.png MEDI,SHEL,PLAS 4`.

Si tu tarjeta gráfica da problemas con Vulkan, arranca con `--rendering-method gl_compatibility`.

## Mods: cambiar cosas sin tocar código

Cada mod es una carpeta dentro de `mods/`, junto al `.exe` (o en la raíz del proyecto mientras desarrollas). Todo se busca **por el nombre de lump de DOOM**:

```
mods/mi_mod/
├── textures/STARTAN3.png     ← reemplaza una textura de pared (y STARTAN3_N.png = normal map, _E = brillo)
├── flats/NUKAGE1.png         ← reemplaza un suelo/techo
├── sky/SKY1.png              ← reemplaza el cielo
├── sprites/TROOA1.png        ← reemplaza un sprite (para objetos sin modelo 3D)
├── models/TROO.glb           ← reemplaza el modelo 3D del Imp (animaciones: idle, walk, attack, pain, death)
├── models/PISG.glb           ← reemplaza el arma (pistola) en primera persona
├── sounds/DSPISTOL.ogg       ← reemplaza un sonido (.ogg o .wav)
├── music/D_E1M1.ogg          ← música para ese mapa (si no, suena el MUS del WAD con el sintetizador del juego)
├── hud/STFST01.png           ← retrato del HUD (nombres de DOOM: STFST00…STFDEAD0)
├── defs.json                 ← cambia estadísticas y estados (ver abajo)
└── *.wad                     ← PWADs: mapas, texturas o sprites nuevos
```

**Nombres útiles de modelos** (el sprite de 4 letras de DOOM): `POSS` Zombi, `SPOS` Sargento, `CPOS` Ametrallador, `TROO` Imp, `SARG` Demonio, `SKUL` Alma perdida, `HEAD` Cacodemonio, `BOSS` Barón, `BAR1` Barril, `MEDI` Botiquín, `SHOT` Escopeta (pickup). Armas en primera persona: `PUNG` puño, `PISG` pistola, `SHTG` escopeta, `CHGG` ametralladora, `MISG` lanzacohetes, `PLSG` plasma, `BFGG` BFG, `SAWG` motosierra.

**`defs.json`** (equivalente a DEHACKED):
```json
{
  "things": { "MT_POSSESSED": { "spawnhealth": 40, "speed": 10 } },
  "states": { "S_TROO_ATK3": { "tics": 4 } },
  "new_things": { "MT_ALIEN": { "copy_from": "MT_TROOP", "doomednum": 30001, "spawnhealth": 120 } }
}
```
Hay un ejemplo completo y desactivado en `docs/mod-ejemplo/`.

## Crear tu propio nivel

- **Con un editor de DOOM** (Ultimate Doom Builder, SLADE): guarda un PWAD en `mods/<tu_mod>/mapa.wad`. Funcionan los especiales vanilla.
- **Con texto:** copia `Maps.hangar()` en `src/core/maps.gd`. El nivel es una rejilla de caracteres, cada uno es un tipo de sector en la leyenda, y el compilador lo convierte al formato de mapa de DOOM.

## Estructura

```
src/core/     simulación (port de DOOM): defs, wad, level, maps, game, player, specials, mobj
src/view/     presentación 3D: world_view, things_view, models, item_models, weapon_models, weapon_view, fx_view, sound_bank, music_player, texture_bank
src/ui/       HUD con retrato y automapa
src/main.gd   menú, bucle de 35 tics/s, entrada, mods
shaders/      paredes y suelos (luz de DOOM + luces dinámicas), cielo, modelos, postproceso y fundido
data/defs.json   tablas de info.c generadas con tools/gen_defs.py
assets/textures/ texturas originales del nivel incluido (tools/gen_textures.py)
design/       GDD (brief + un documento por sistema)
docs/         análisis del código de DOOM, estado del proyecto, referencia de Godot 4.5-4.7
tests/        pruebas sin ventana: godot --headless --path . -s tests/test_sim.gd (también test_level.gd y test_presentation.gd)
```

## Licencias

- **Código:** GPL-2.0-or-later (ver `LICENSE`). Deriva de DOOM (© id Software, publicado con GPL-2.0). Si distribuyes el juego, distribuye también su código.
- **Texturas, modelos, sonidos y música del nivel incluido:** originales de este proyecto, generados por `tools/` y por código (el tema *Hangar de Fobos* está en `src/view/music_player.gd`).
- **Godot Engine:** licencia MIT (© Juan Linietsky, Ariel Manzur y colaboradores de Godot).
- **Freedoom Phase 1 0.13.0** (`data/freedoom/`, dentro del `.exe`): © colaboradores de Freedoom, licencia BSD de 3 cláusulas (`data/freedoom/COPYING.txt`, también como `LICENCIA-FREEDOOM.txt` junto al `.exe`).
- **WADs de id Software:** no incluidos.

DOOM es una marca de id Software. Este es un proyecto de fans sin relación con id Software, ZeniMax ni Microsoft.
