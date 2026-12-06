# HUD moderno, retrato del marine y mensajes

> **Status**: Implemented · **Last Updated**: 2026-12-05 · **Layer**: Presentation · **Priority**: MVP
> **Port de**: `st_stuff.c` (`ST_Ticker`, `ST_updateFaceWidget`, `ST_doPaletteStuff`), `hu_stuff.c` (mensajes y título del mapa) · **Key deps**: WAD/assets, interactions
> **Estilo:** 3D moderno en todo el juego (decisión del 2026-12-04, ver renderer). No se dibuja la barra `STBAR` de 320×32 ni sus patches: la **información** y la **lógica** son las de DOOM, la **presentación** es un HUD moderno a resolución nativa.

## Overview
Un HUD a pantalla completa, sin barra opaca, con la misma información que la barra de estado de DOOM: munición, vida, armas, retrato, armadura, llaves y la tabla de munición, más los mensajes de arriba. La **lógica** del retrato (qué expresión poner) se porta exacta y corre una vez por tic, pero con un generador aleatorio propio de la presentación, así que no altera la partida.

## Detailed Rules

### 1. Elementos (anclados a la franja inferior, sobre un degradado oscuro con una línea de acento)
| Elemento | Posición | Fuente del dato |
|---|---|---|
| Vida % | abajo a la izquierda, cifra grande roja | `health` |
| Armadura % | junto a la vida, verde (tipo 1) o azul (tipo 2) | `armorpoints`, `armortype` |
| Retrato del marine | entre la armadura y las llaves | `faceindex` (ver §2) |
| Llaves | junto al retrato, una línea por llave | `cards[]` |
| Armas 1–7 | centro derecha: `[n]` si se tiene | `weaponowned` |
| Tabla de munición | balas, cartuchos, cohetes y celdas con su máximo | `ammo[]`, `maxammo[]` |
| Munición del arma actual y su nombre | abajo a la derecha, cifra grande naranja | `ammo[weaponinfo[ready].ammo]`; "—" con el puño o la motosierra |
| Mira | centro de la pantalla; marca roja al acertar | — |
| Indicador de daño | arco rojo en la dirección del atacante | evento `hurt` |

### 2. Retrato del marine (`ST_updateFaceWidget`, prioridades en orden)
1. **Muerto** → expresión de muerte.
2. **Sonrisa malvada** durante 2 s al recoger un arma nueva.
3. **Daño recibido con atacante:** si `health − st_oldhealth > ST_MUCHPAIN (20)` → "ouch" (se conserva el bug del original: solo pasa al **curarse** más de 20 mientras te hieren). Si no, mira hacia el atacante (izquierda, derecha o de frente con gesto de rabia) durante 1 s.
4. **Daño sin atacante** (nukage) → gesto de dolor.
5. **Disparando más de 2 s seguidos** → gesto de rabia.
6. **Modo dios / invulnerabilidad** → retrato dorado.
7. **Neutro:** mira al frente, a la izquierda o a la derecha al azar cada ½ s.
- 5 niveles de dolor según la vida: `pain = (100 − min(health, 100)) × 5 / 101`. El índice final es `pain × 8 + expresión`, como en el original.
- **Dibujo moderno (original de Fobos):** un casco con visor dibujado por código. El visor se desplaza hacia donde mira, cambia de color con la expresión (rojo al recibir daño, verde con la sonrisa, dorado con invulnerabilidad), y el casco acumula grietas y suciedad con cada nivel de dolor.
- **Mods:** un PNG en `mods/<mod>/hud/<NOMBRE>.png` (nombres de DOOM: `STFST00`…`STFDEAD0`) sustituye ese retrato concreto.

### 3. Mensajes (`hu_stuff.c`)
- Una línea arriba a la izquierda, duración `HU_MSGTIMEOUT = 4 s`. Un mensaje nuevo sustituye al anterior.
- Textos en español.
- **Intro** repite el último mensaje (el original lo tiene).
- En el automapa: nombre del nivel abajo a la izquierda.

## Formulas
- **Nivel de dolor:** `pain = (100 − min(health, 100)) × 5 / 101` → 0 (sano) a 4 (casi muerto). Ejemplo: 45 de vida → `55 × 5 / 101 = 2`.
- **Mirar al atacante:** `diff = ángulo(jugador → atacante) − ángulo_jugador` normalizado a (−π, π]; `|diff| < π/4` → de frente; si no, izquierda o derecha según el signo.
- **Tiempos:** sonrisa 70 tics, mirar al atacante 35 tics, neutro 17 tics, rabia tras 70 tics disparando.

## Edge Cases
- **Vida > 100** (pociones): el número muestra el valor real (hasta 200) y el retrato usa el nivel de dolor de 100.
- **Munición infinita** (puño, motosierra): se muestra "—".
- **Ventana muy estrecha:** los grupos de la izquierda y la derecha se mantienen anclados; la tabla central puede solaparse por debajo de 960 px de ancho.

## Dependencies
- **Usa:** interactions (estado del jugador), sim-core (eventos `msg` y `hurt`).
- **Lo usan:** renderer (composición) y front-end.

## Tuning Knobs
`font_big` (46 px), color `accent`, duración de mensajes (4 s).

## Acceptance Criteria
- [x] Al empezar el nivel se ve 100 % de vida, 0 % de armadura, 50 balas y la pistola.
- [ ] Recibir un disparo desde la izquierda hace mirar el retrato a la izquierda durante 35 tics.
- [ ] Recoger la escopeta muestra la sonrisa y el mensaje del arma durante 4 s.
- [ ] Un PNG `mods/x/hud/STFST01.png` sustituye el retrato neutro.
- [ ] Intro repite el último mensaje.
