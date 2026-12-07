# Front-end: menú, transición, intermisión y muerte

> **Status**: Implemented · **Last Updated**: 2026-12-06 · **Layer**: Presentation · **Priority**: MVP
> **Port de**: `g_game.c` (`G_InitNew`, `G_DoCompleted`, `G_WorldDone`, `G_DoReborn`, `pars[][]`), `f_wipe.c` (la idea del fundido) · **Key deps**: WAD/assets, status-bar, audio
> **Estilo:** 3D moderno en todo el juego (decisión del 2026-12-04, ver renderer). No se usan las pantallas de patches del WAD (`TITLEPIC`, `M_*`, `WI*`): los menús son interfaz moderna a resolución nativa sobre el propio mundo 3D.

## Overview
Todo lo que rodea a la partida: un menú moderno con el Hangar de Fobos en 3D de fondo (la cámara recorre el nivel despacio), la elección de nivel y dificultad, un fundido en columnas al entrar en un nivel (homenaje al "melt" de DOOM, a resolución nativa), una pantalla de estadísticas con contadores animados al terminarlo y el reinicio al morir.

## Detailed Rules

### 1. Menús (estructura de `m_menu.c`, arte propio)
- **Fondo:** el nivel incluido renderizado en 3D, con la simulación parada y una cámara que gira lentamente en el centro del hangar; encima, un velo en degradado (más oscuro arriba y abajo).
- **Aspecto:** logotipo "PROYECTO / FOBOS" en letra gruesa roja con contorno y sombra; opciones grandes en mayúsculas, rojas, y la elegida más clara con el **icono del juego parpadeando** a su izquierda (el papel de la calavera de DOOM). Abajo, una sola línea de ayuda (↑↓ elegir · Intro aceptar · Esc volver) y la versión. Nada más en pantalla: los ajustes y los controles viven en sus páginas.
- **Páginas** (Esc vuelve a la anterior; en el menú de pausa, Esc continúa):
  - **Principal:** (CONTINUAR) · NUEVA PARTIDA · OPCIONES · CÓMO SE JUEGA · CRÉDITOS · (ABANDONAR PARTIDA) · SALIR. Las opciones entre paréntesis solo aparecen en pausa.
  - **¿Qué nivel?** (la "elección de episodio"): HANGAR DE FOBOS (incluido), E1M1, E1M2 y E1M3 del WAD cargado y BUSCAR WAD…. Los tres de E1 forman una **campaña** (2026-12-07): al acabar uno se pasa al siguiente con el inventario, como en DOOM, y tras E1M3 sale "¡EPISODIO SUPERADO!"; se puede empezar en cualquiera. El nombre sale del WAD: "E1M1: PRISIÓN EXTERIOR" (nota "Freedoom, incluido") con el Freedoom que va en el `.exe`, o "E1M1: HANGAR" (nota "DOOM, de doom1.wad") si el jugador tiene su WAD de id. Si no hubiera ningún WAD con E1M1, sale desactivado con la nota "pon doom1.wad junto al .exe".
  - **Elige la dificultad:** las 5 de DOOM en español, marcada "Hazme daño en abundancia". **Pesadilla** pide confirmación, como en DOOM.
  - **Opciones:** sensibilidad, campo de visión, volumen de efectos y de música, **balanceo al andar** (0–100 %, 25 % por defecto) (barras de 16 casillas, como el "termómetro" de DOOM; ← → o clic) y SÍ/NO para **correr siempre** (NO por defecto: se anda y Shift corre), mirar arriba/abajo, invertir Y, autoapuntado vertical, bloom, automapa superpuesto, oclusión ambiental (SSAO, desactivada por defecto) y resolución dinámica (activada), más la barra de resolución 3D (50–100 %, tope de la dinámica) y dos selectores (← → o Intro): **Pantalla** COMPLETA / VENTANA y **Tamaño de ventana** 1280×720 / 1600×900 / 1920×1080 (limitado al área útil del monitor y centrado; solo se impone al elegirlo, así que estirar la ventana a mano se respeta). Se guardan al momento en `user://ajustes.json`.
  - **Cómo se juega:** tabla de controles de teclado, ratón y mando.
  - **Créditos:** licencia GPL, origen del código de DOOM, aviso de marca, que los datos de E1M1 no van incluidos y la dirección del código fuente (el .exe lleva así su aviso de licencia).
  - **Salir / Abandonar:** confirmación con NO marcado; S/N también responden.
- **Entrada:** teclado (flechas o WASD, Intro, Esc), ratón (pasar por encima elige, clic acepta, clic en la barra la ajusta) y mando (cruceta, A, B/Start).
- **Sonidos:** `pstop` al moverse o ajustar, `pistol` al aceptar, `swtchx` al volver.

### 2. Entrar en un nivel
`G_InitNew(skill, mapa)` → carga del nivel → **fundido en columnas** → juego.
- **Fundido (`f_wipe.c`, versión moderna):** se captura la última imagen y se divide en 160 columnas que caen con retrasos aleatorios iniciales (`−(rand % 16)` para la primera columna y `(rand % 3) − 1` de diferencia con la vecina, limitado a [−15, 0]), acelerando: mientras `y < 0`, `y += 1`; después `y += (y < 16) ? y + 1 : 8`, en unidades de 1/200 de la altura de pantalla y a 35 pasos por segundo. Termina cuando todas las columnas han salido (≈ 0,5–1 s). El borde de cada columna lleva una sombra suave.
- Se usa también al reiniciar tras morir y al pasar de nivel.
- El aleatorio es de la presentación: no toca la simulación.

### 3. Intermisión (`G_DoCompleted`)
- Pantalla moderna sobre el último fotograma oscurecido (sin el arma): "<MAPA> COMPLETADO" y los contadores **Enemigos %, Objetos %, Secretos %, Tiempo y Par**, que suben uno tras otro con el sonido `pistol` en cada paso y terminan con `barexp`.
- **Par de E1M1 = 30 s** (`pars[1][1]`); el nivel incluido no tiene par.
- Usar o disparar completa los contadores; una segunda pulsación continúa.
- **Aspecto:** título del nivel en rojo grande ("E1M1: HANGAR"), "COMPLETADO" debajo y una tabla con las etiquetas en rojo y los valores alineados a la derecha.
- **Fin del juego:** el juego abarca **un nivel completo**. Tras la intermisión del Hangar de Fobos o de E1M1 no se carga el siguiente: fundido al menú y página **"¡NIVEL SUPERADO!"** con el nivel, el tiempo, los enemigos abatidos y los secretos encontrados.

### 4. Muerte
Pantalla con "HAS MUERTO" en rojo grande y la pista "Pulsa USAR para reintentar · Esc para el menú"; pulsar Usar → `G_DoReborn` → el nivel se reinicia desde cero con las armas y la munición iniciales (en un jugador DOOM no guarda nada del intento anterior).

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
Velocidad de giro de la cámara del menú (0,05 rad/s), degradado del velo (0,88 / 0,55 / 0,92), parpadeo del cursor (0,46 s, 70 % encendido), casillas de las barras (16), columnas del fundido (160).

## Acceptance Criteria
- [ ] El flujo Menú → Dificultad → Jugar → fundido → nivel funciona solo con el teclado y solo con el ratón.
- [ ] La intermisión de E1M1 muestra Par 0:30.
- [ ] Morir y pulsar Usar reinicia el nivel con 100 de vida, 50 balas y solo la pistola y el puño.
- [ ] Esc abre la pausa también estando muerto.
- [x] Tras el nivel incluido o E1M1 aparece "¡NIVEL SUPERADO!" y se vuelve al menú (captura en `production/qa/evidence/`).
- [x] Recorridos del menú con teclado: `tests/test_menu.gd`.
