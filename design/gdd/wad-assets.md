# WAD, Assets y capas de mods

> **Status**: In Design · **Last Updated**: 2026-12-04 · **Layer**: Foundation · **Priority**: MVP
> **Port de**: `w_wad.c`, `r_data.c` (texturas, flats, sprites, colormaps) · **Key deps**: —

## Overview
`AssetDB` (autoload) es la **única** puerta a los recursos del juego. Lee el IWAD del jugador, los PWADs y las **carpetas de mods**, y responde a peticiones **por nombre de lump** (`"TROOA1"`, `"STARTAN3"`, `"DSPISTOL"`, `"D_E1M1"`). Sigue la regla de DOOM: **la última capa cargada gana**. Esto es lo que hace el juego escalable: para cambiar un sprite, pones un PNG con el mismo nombre en un mod. No se toca código, y el comportamiento del juego no cambia.

## Player Fantasy (del modder)
"Quiero que el Imp sea un alien verde": creo `mods/alien/sprites/TROOA1.png`… y al arrancar el Imp es un alien, con la misma IA y la misma vida.

## Detailed Rules

### 1. Orden de capas (de menor a mayor prioridad)
1. **IWAD**: `doom.wad`, `doom1.wad`, `freedoom1.wad`, `doom2.wad` o `freedoom2.wad`, buscado junto al ejecutable o en su carpeta `wads/`, o elegido con *Buscar WAD…*. Si no hay ninguno, se usa el **Freedoom Phase 1 incluido** (`res://data/freedoom/freedoom1.wad`, BSD). Identificación por la cabecera `"IWAD"`.
2. **PWADs** (`"PWAD"`), en el orden de la lista `load_order` de `user://fobos.cfg` o por la línea de comandos (`-file`).
3. **Carpetas de mod** en `mods/<nombre>/` (y `user://mods/`), en el orden de `mods/load_order.txt`.

Cada capa puede **reemplazar** un lump existente (mismo nombre y misma categoría) o **añadir** uno nuevo.

### 2. Formato WAD (port de `w_wad.c`)
- Cabecera de 12 bytes: `id[4]` ("IWAD"/"PWAD"), `numlumps:int32`, `infotableofs:int32`, en little-endian.
- Directorio: `numlumps × {filepos:int32, size:int32, name[8]}`. El nombre se rellena con NUL y se compara en mayúsculas.
- **Espacios de nombres por marcadores:** `S_START..S_END` (sprites), `F_START..F_END` (flats), `P_START..P_END` (patches). También se aceptan `SS_/FF_/PP_` de PWADs antiguos. Un mismo nombre puede existir en dos espacios (p. ej. un flat y un sprite).
- Búsqueda: `W_CheckNumForName` recorre **de atrás hacia delante**, así que gana el último.

### 3. Recursos que se decodifican (categoría → lumps → resultado en Godot)
| Categoría | Lumps (formato DOOM) | Decodificado a |
|---|---|---|
| Paleta | `PLAYPAL`: 14 paletas × 256 × RGB | `Image` 256×14 (textura de consulta) |
| Colormap | `COLORMAP`: 34 tablas × 256 índices (0–31 luz, 32 invulnerabilidad, 33 negro) | `Image` 256×34 en R8 |
| Patch / sprite | formato *patch*: `width,height,leftoffset,topoffset:int16` + `columnofs[width]:int32` + columnas de *posts* `{topdelta:u8, length:u8, pad, data[length], pad}`, terminadas en `0xFF` | `IndexedPicture { size, offset, R8 de índices + máscara de transparencia }` |
| Textura de pared | `PNAMES` + `TEXTURE1`/`TEXTURE2`: `{name[8], masked:int32, width,height:int16, columndir:int32, patchcount:int16, patches[]{originx,originy,patch,stepdir,colormap:int16}}` | textura compuesta (patches pintados en orden) en R8 |
| Flat | 4096 bytes crudos = 64×64 índices | R8 64×64 |
| Sonido | DMX: `format:u16=3, rate:u16, samples:u32` + PCM de 8 bits sin signo (con 16 bytes de relleno al principio y al final) | `AudioStreamWAV` 8 bits |
| Música | `MUS\x1A` (D_*) | ver `audio.md` |
| Pantallas | `TITLEPIC`, `STBAR`, `STF*`, `WI*`, `M_*`, `STCFN*` (fuente) | se pueden leer (mismo decodificador), pero la presentación moderna no las usa (ver status-bar y front-end) |
| Mapas | `ExMy` + lumps siguientes | ver `map-loader.md` |

- **Todo se convierte a color real al cargar** con PLAYPAL (paleta 0). La presentación es 3D moderna (ver renderer): la luz de DOOM se aplica en el shader como un factor de brillo y los destellos de daño, pickup y traje son tintes de pantalla. COLORMAP no se usa.
- Las texturas compuestas se construyen **una vez** al cargar y se cachean por nombre.

### 4. Carpetas de mod (la capa escalable)
```
mods/mi_mod/
├── mod.json                 # nombre, versión, autor, "requires_iwad": ["doom1","doom"]
├── sprites/TROOA1.png       # reemplaza el sprite TROOA1
├── sprites/TROOA1.json      # opcional: {"offset":[x,y], "scale":2.0, "fullbright":false}
├── textures/STARTAN3.png    # reemplaza la textura de pared
├── flats/NUKAGE1.png
├── hud/STFST01.png          # retratos del HUD (nombres de DOOM)
├── sounds/DSPISTOL.ogg      # .ogg o .wav
├── music/D_E1M1.ogg         # sustituye la música MUS
├── defs/things.json         # parches a las tablas (ver defs-tables.md)
├── models/TROO.json         # opcional, fase 2: un modelo 3D en lugar de un sprite
└── maps/E1M1.wad            # un PWAD con mapas, si los trae
```
- **PNG en color real:** se aceptan tal cual, sin cuantizar, y la luz se aplica multiplicando.
- **Alta resolución:** `scale` en el `.json` indica cuántos píxeles de la imagen equivalen a 1 unidad de DOOM (un PNG 2× con `scale: 2` ocupa en el mundo lo mismo que el original). Sin `.json`, `scale = width_png / width_original` si existe el original, o 1.
- **Offsets:** si el PNG trae el chunk `grAb` (convención de SLADE), se usa. Si no, el `.json`. Si no, el del lump original con el mismo nombre. Si tampoco hay, el centro inferior.
- **Sprites nuevos:** un mod puede añadir sprites con nombres nuevos (`ALENA1`) y usarlos desde `defs/` (sprites de 4 letras + frame + rotación, como DOOM).
- **Recarga en caliente** (solo en el editor de desarrollo): `F5` vuelve a leer las carpetas de mods sin reiniciar el nivel.

### 5. API pública de `AssetDB`
`get_picture(name, ns) -> IndexedPicture`, `get_wall_texture(name) -> WallTexture`, `get_flat(name)`, `get_sprite_frames(sprite4) -> SpriteDef` (frames × 8 rotaciones + flip), `get_sound(name) -> AudioStream`, `get_music(name)`, `get_lump_bytes(name) -> PackedByteArray`, `get_map(name) -> MapLumps`, `palette_texture`, `colormap_texture`, `report() -> Dictionary` (capas, conflictos y lumps que faltan).

## Formulas
- **Sprite y rotación (port de `R_InstallSpriteLump`):** el nombre `NNNNFR[FR]` = sprite (4) + frame (`'A' + n`) + rotación (`'0'` = todas, `'1'–'8'`). Un segundo par `FR` indica el mismo lump **espejado** para esa otra rotación.
- **Cuantización:** `índice = argmin_i dist_OKLab(color_png, PLAYPAL[0][i])`. Píxeles con alfa < 128 → transparentes.

## Edge Cases
- **Sin IWAD del jugador:** se carga el Freedoom incluido; el E1M1 se puede jugar igual (es el de Freedoom). El menú ofrece *Buscar WAD…* para el de id.
- **IWAD shareware + un mod que pide `doom`:** aviso, y el mod se carga igualmente.
- **Un PNG con un tamaño distinto del original:** permitido; `scale` y offsets lo encajan.
- **Una textura que referencia un patch inexistente:** se dibuja el patch como el patrón a cuadros rojo y negro y queda en `report()` (DOOM cerraría con `I_Error`).
- **Un nombre de textura `"-"`** en un sidedef significa "sin textura" y no es un error.
- **Lumps con nombres en minúsculas** en mods: se normalizan a mayúsculas.
- **Un mod que reemplaza solo algunas rotaciones de un sprite:** las demás se toman de capas inferiores.
- **Archivos corruptos o truncados:** se valida que `filepos + size <= file_size`; si no, el lump se ignora y se informa.

## Dependencies
- **Usa:** nada (lee archivos).
- **Lo usan:** todos los sistemas de presentación, Defs (para validar nombres de sprite) y el cargador de mapas.

## Tuning Knobs
`iwad_search_paths`, `load_order`, `mods_enabled`, `quantize_mode` (`oklab`/`rgb`), `hot_reload` (dev).

## Acceptance Criteria
- [ ] Con `doom1.wad`, `report()` encuentra PLAYPAL, COLORMAP, TEXTURE1, PNAMES, E1M1 y todos los sprites de `info.c` usados en el episodio 1, sin faltantes.
- [ ] La textura `STARTAN3` compuesta coincide píxel a píxel con una referencia exportada con SLADE (fixture de test, generado por el usuario con su WAD).
- [ ] Un mod con `sprites/TROOA1.png` cambia la imagen del Imp de frente sin cambiar su comportamiento (misma vida, mismos tiempos).
- [ ] Un PNG 2× con `scale: 2` ocupa en el mundo exactamente lo mismo que el sprite original.
- [ ] Quitar el mod devuelve el sprite original.
- [ ] Cargar `doom1.wad` + decodificar todo tarda < 3 s en el equipo de desarrollo.
- [x] El proyecto no contiene ningún WAD de id Software: `git ls-files | grep -i '\.wad'` solo da `data/freedoom/freedoom1.wad` (Freedoom, BSD, con su `COPYING.txt`).
