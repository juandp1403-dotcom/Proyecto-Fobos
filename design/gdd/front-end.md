# Front-end: menú, transición, intermisión y muerte

> **Status**: Implemented · **Last Updated**: 2026-12-05 · **Layer**: Presentation · **Priority**: MVP
> **Port de**: `g_game.c` (`G_InitNew`, `G_DoCompleted`, `G_WorldDone`, `G_DoReborn`, `pars[][]`), `f_wipe.c` (la idea del fundido) · **Key deps**: WAD/assets, status-bar, audio
> **Estilo:** 3D moderno en todo el juego (decisión del 2026-12-04, ver renderer). No se usan las pantallas de patches del WAD (`TITLEPIC`, `M_*`, `WI*`): los menús son interfaz moderna a resolución nativa sobre el propio mundo 3D.

## Overview
Todo lo que rodea a la partida: un menú moderno con el Hangar de Fobos en 3D de fondo (la cámara recorre el nivel despacio), la elección de nivel y dificultad, un fundido en columnas al entrar en un nivel (homenaje al "melt" de DOOM, a resolución nativa), una pantalla de estadísticas con contadores animados al terminarlo y el reinicio al morir.

## Detailed Rules

### 1. Menú principal
- **Fondo:** el nivel incluido renderizado en 3D, con la simulación parada y una cámara que gira lentamente en el centro del hangar; encima, un velo oscuro para que el texto se lea.
- **Opciones:** Continuar (solo en pausa) · Jugar: Hangar de Fobos · Jugar mapa del WAD (lista con los mapas del WAD cargado) · Cargar WAD… · Dificultad (las 5 de DOOM, en español) · ajustes · Salir.
- **Ajustes:** sensibilidad, campo de visión, volumen de efectos, volumen de música, mirar arriba/abajo (desactivado por defecto), invertir Y, autoapuntado vertical de DOOM, bloom, pantalla completa y automapa superpuesto. Se guardan en `user://ajustes.json`.
- Navegable con ratón, teclado (Tab/flechas + Intro) y mando.
- **Esc** abre y cierra el menú de pausa, también estando muerto.

### 2. Entrar en un nivel
`G_InitNew(skill, mapa)` → carga del nivel → **fundido en columnas** → juego.
- **Fundido (`f_wipe.c`, versión moderna):** se captura la última imagen y se divide en 160 columnas que caen con retrasos aleatorios iniciales (`−(rand % 16)` para la primera columna y `(rand % 3) − 1` de diferencia con la vecina, limitado a [−15, 0]), acelerando: mientras `y < 0`, `y += 1`; después `y += (y < 16) ? y + 1 : 8`, en unidades de 1/200 de la altura de pantalla y a 35 pasos por segundo. Termina cuando todas las columnas han salido (≈ 0,5–1 s). El borde de cada columna lleva una sombra suave.
- Se usa también al reiniciar tras morir y al pasar de nivel.
- El aleatorio es de la presentación: no toca la simulación.

### 3. Intermisión (`G_DoCompleted`)
- Pantalla moderna sobre el último fotograma oscurecido (sin el arma): "<MAPA> COMPLETADO" y los contadores **Enemigos %, Objetos %, Secretos %, Tiempo y Par**, que suben uno tras otro con el sonido `pistol` en cada paso y terminan con `barexp`.
- **Par de E1M1 = 30 s** (`pars[1][1]`); el nivel incluido no tiene par.
- Usar o disparar completa los contadores; una segunda pulsación continúa.
- **Siguiente nivel:** tras un mapa del WAD se carga el siguiente si existe (o el secreto `ExM9` si se salió por la salida secreta). Si no existe, o tras el nivel incluido, se muestra "Fin de la demo de Fobos" y se vuelve al menú.

### 4. Muerte
Pantalla con "HAS MUERTO"; pulsar Usar → `G_DoReborn` → el nivel se reinicia desde cero con las armas y la munición iniciales (en un jugador DOOM no guarda nada del intento anterior).

## Formulas
- **Porcentajes:** `kills% = killcount × 100 / totalkills` (100 si `totalkills = 0`); igual para objetos y secretos. Ejemplo: 7 de 10 enemigos → 70 %.
- **Tiempo:** `leveltime / 35` en segundos, en formato `m:ss`.
- **Contadores:** suben 2 puntos por tic (porcentajes) y 3 s por tic (tiempo), como `wi_stuff.c`.

## Edge Cases
- **Mapa elegido que no existe en el WAD:** se avisa en la línea de estado del menú y no se sale del menú.
- **Alt-F4 o cerrar la ventana durante el fundido:** se cierra sin más.
- **El jugador sale del nivel en el mismo tic en que muere:** gana la salida (orden de `G_Ticker`).
- **Sin WAD:** "Jugar mapa del WAD" muestra cómo cargar uno.

## Dependencies
- **Usa:** WAD/assets, audio, renderer (fondo 3D y captura para el fundido), sim-core (`G_InitNew`), status-bar (contadores).
- **Lo usan:** —

## Tuning Knobs
Velocidad de giro de la cámara del menú (0,05 rad/s), opacidad del velo (0,6), columnas del fundido (160).

## Acceptance Criteria
- [ ] El flujo Menú → Dificultad → Jugar → fundido → nivel funciona solo con el teclado y solo con el ratón.
- [ ] La intermisión de E1M1 muestra Par 0:30.
- [ ] Morir y pulsar Usar reinicia el nivel con 100 de vida, 50 balas y solo la pistola y el puño.
- [ ] Esc abre la pausa también estando muerto.
- [ ] Tras el nivel incluido aparece "Fin de la demo de Fobos" y se vuelve al menú.
