# Automapa

> **Status**: Implemented · **Last Updated**: 2026-12-05 · **Layer**: Presentation · **Priority**: Vertical Slice
> **Port de**: `am_map.c` · **Key deps**: map-loader

## Overview
El mapa vectorial de DOOM (Tab): líneas de colores sobre negro, la flecha del jugador, zoom, seguir al jugador, marcas y la cuadrícula. **Estilo 3D moderno** (decisión del 2026-12-04, ver renderer): se dibuja con `_draw` de Godot a resolución nativa, con líneas suavizadas y los colores del original convertidos a color real. Se puede ver a pantalla completa sobre negro o superpuesto y semitransparente sobre la vista 3D.

## Detailed Rules
- **Líneas visibles:** solo las que el jugador ha visto (`ML_MAPPED`, que pone el renderizador). En Fobos, cada 4 tics se recorren los sectores desde el del jugador cruzando solo líneas de dos lados con hueco (una puerta cerrada corta la vista) y se marcan las líneas a menos de 1800 unidades que caen dentro del campo de visión (±66°) o a menos de 96 unidades (`# FOBOS:` equivalencia). Con el mapa de la computadora (`PMAP`), las no vistas salen en gris.
- **Colores (los índices de PLAYPAL de `am_map.c`, en color real):** paredes de un lado rojo (176), cambio de altura del suelo marrón (64), del techo amarillo (231), líneas secretas `ML_SECRET` dibujadas como paredes normales, teletransportes, llaves de color en las puertas (en E1M1 no hay llaves) y el jugador blanco (209).
- **Controles:** Tab abrir/cerrar, `+`/`−` zoom, `0` todo el mapa, `F` seguir al jugador, `G` cuadrícula, `M` marca y `C` borrar marcas.
- **Trucos:** `IDDT` (1: todo el mapa; 2: también things).
- **HUD:** el nombre del nivel abajo a la izquierda (`HUSTR_E1M1` = "E1M1: Hangar").
- **Superpuesto:** opción del menú "Automapa superpuesto"; el mapa se dibuja sobre la vista con un velo del 45 % (`# FOBOS:`).
- **Desplazar:** con "seguir" desactivado, las flechas mueven el mapa y no al jugador.

## Formulas
- Transformación: `pantalla = (mundo − m_center) × scale_mtof`; zoom ×1,02 por tic al mantener la tecla (`M_ZOOMIN`).

- **Llaves en el mapa** (`# FOBOS:` ayuda moderna, 2026-12-07): las llaves y calaveras que quedan en el nivel se dibujan siempre, aunque su zona no se haya visto, como un rombo de su color con el nombre (LLAVE AZUL…). Desaparecen al cogerlas.
- **Salida en el mapa** (`# FOBOS:` ayuda moderna, v0.5.1): la línea de salida normal (especiales 11 y 52) se dibuja siempre en verde con un cuadrado que late y el rótulo SALIDA. La salida secreta (51, 124) no se marca. Al empezar cada nivel, el mensaje del título añade «Objetivo: la SALIDA. Está marcada en el automapa (Tab)».

## Edge Cases
- **Abrir el automapa mientras se está muriendo:** se permite, como en el original.
- **Líneas `ML_DONTDRAW`:** nunca se dibujan.

## Dependencies
- **Usa:** map-loader (líneas, vértices) y la visibilidad del renderer.

## Tuning Knobs
`overlay_mode`, `follow_default` true.

## Acceptance Criteria
- [ ] Recorrer la primera sala de E1M1 y abrir el mapa muestra solo las líneas vistas.
- [ ] `IDDT` dos veces muestra los things como triángulos.
- [ ] Paredes rojas, cambios de suelo marrones, cambios de techo amarillos y puertas con llave del color de su llave.
