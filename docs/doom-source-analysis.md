# Análisis del código fuente de DOOM (1993) para Brecha Infernal

> Fuente: `github.com/id-Software/DOOM`, carpeta `linuxdoom-1.10` (licencia GPL).
> Aquí solo **estudiamos** cómo funciona. No copiamos su código (GPL) ni sus assets (el WAD es propietario): reimplementamos las ideas en GDScript.
>
> **Conversión a Godot.** DOOM corre a **35 tics/s**, y su jugador mide 56 unidades. Tomamos **32 unidades ≈ 1 m** (el jugador mide 1,75 m), así que `unidades/tic × 1,094 = m/s`.

---

## 1. Movimiento del jugador (`g_game.c`, `p_user.c`, `p_mobj.c`)
| Dato | DOOM | En Godot |
|---|---|---|
| Velocidad punta andando | 7,6 u/tic | **8,3 m/s** |
| Velocidad punta corriendo | 15,1 u/tic | **16,5 m/s** |
| Fricción | ×0,906 por tic | inercia: τ ≈ **0,29 s** |
| Altura de ojos | 41 u | **1,28 m** |
| Balanceo de cámara/arma | proporcional a la velocidad al cuadrado, con tope | igual |

**Cómo funciona:** cada tic se suma un empuje a la inercia y luego se aplica fricción. Por eso el jugador acelera y frena con un "deslizamiento" muy corto, de unos 0,3 s, en lugar de pararse en seco. Esa inercia breve es buena parte de cómo se siente DOOM.

**Para nosotros:** 16,5 m/s es mucho en un 3D con cámara libre. Propuesta: correr a **11 m/s** (Tuning Knob), acelerar con la misma τ de 0,29 s y tener un balanceo proporcional a la velocidad.

---

## 2. IA de los enemigos (`p_enemy.c`)
Cada enemigo es una **máquina de estados con duración en tics** (`info.c`). Lo que importa:

1. **`A_Look`, dormido.** Despierta si **te ve** o si **oye un disparo**. `P_NoiseAlert` propaga el ruido por todas las salas conectadas con la puerta abierta; una línea "bloqueadora de sonido" corta la propagación tras 2 cruces. Los enemigos marcados **AMBUSH** solo despiertan si te ven.
2. **`A_Chase`, persecución.** Hace esto en orden:
   - **No ataca dos veces seguidas** (`MF_JUSTATTACKED`): después de cada ataque obligatoriamente se mueve.
   - Si estás a rango de mordisco (**64 u ≈ 2 m**), ataca cuerpo a cuerpo.
   - Si no, **tira un dado para disparar**: `prob = 1 − min(dist − 64, 200)/256`, y quien no tiene ataque cuerpo a cuerpo resta otros 128 a la distancia. De cerca dispara casi seguro; de lejos, un ~22 % por chequeo.
   - Persigue en **8 direcciones** y mantiene una dirección durante un número aleatorio de pasos (0–15) antes de recalcularla. Ese **zigzag imperfecto** es lo que deja esquivarlos.
   - Los enemigos **abren puertas**.
3. **Aviso antes de atacar (`A_FaceTarget`).** Todo ataque empieza con 1–2 frames girándose hacia ti antes del golpe: Imp 16 tics (**0,46 s**), Zombi 10 tics (0,29 s), Cyberdemon 6 tics y luego 3 cohetes cada 24 tics (0,69 s). **Este es el secreto de que el combate sea justo.**
4. **Tiempo de reacción.** Al despertar espera ~8 chequeos (~0,8 s) antes del primer disparo.
5. **Dolor (`painchance`).** Cada impacto tiene una probabilidad de **interrumpir** al enemigo (stagger). Si lo interrumpes, responde atacando enseguida (`MF_JUSTHIT`).
6. **Peleas entre monstruos (infighting).** Si un monstruo hiere a otro, el herido cambia de objetivo durante ~100 tics. El jugador puede provocarlo a propósito.
7. **Retroceso al recibir daño:** `empuje = daño × 12,5 / masa`. Los pequeños salen volando y los grandes casi ni se mueven.
8. **Despiece:** si la vida queda por debajo de −vida_inicial, muerte "gib" (explota).

### Tabla de monstruos (`info.c`)
| Monstruo | Vida | Velocidad | % dolor | Ataque | Daño |
|---|---|---|---|---|---|
| Zombi | 20 | 2,2 m/s | 78 % | hitscan | 3–15 |
| Sargento escopeta | 30 | 2,9 m/s | 66 % | 3 perdigones hitscan | 3–15 c/u |
| **Imp** | **60** | 2,9 m/s | 78 % | garra / bola de fuego a 10,9 m/s | 3–24 |
| **Demonio (Pinky)** | **150** | **5,5 m/s** | 70 % | mordisco | 4–40 |
| Cacodemon | 400 | 2,9 m/s | 50 % | bola | 5–40 |
| **Barón del Infierno** | **1000** | 2,9 m/s | 20 % | garra / bola a 16,4 m/s | 8–64 |
| **Cyberdemon** | **4000** | 5,8 m/s | 8 % | 3 cohetes seguidos a 21,9 m/s | 20–160 + explosión |

**Patrón clave:** los jefes no tienen IA más lista. Tienen **más vida, menos dolor** (casi nunca se interrumpen) y **ataques en ráfaga anunciados**. Además, sus pasos (`A_Hoof`, `A_Metal`) suenan para que sepas dónde están.

---

## 3. Armas (`p_pspr.c`, `d_items.c`)
| Arma | Daño por impacto | Cadencia | DPS teórico | Munición |
|---|---|---|---|---|
| Puño | 2–20 | — | — | ninguna |
| Pistola | 5–15 | ~1,75/s | ~17 | balas |
| Escopeta | 7 perdigones × 5–15 (media 70) | 1 cada 1,26 s | ~56 | cartuchos |
| Chaingun | 5–15 | 8,75/s | ~87 | balas |
| Rifle de plasma | proyectil 5–40 | 11,7/s | ~262 | celdas |
| Cohete | 20–160 + explosión | ~1,7/s | — | cohetes |

- **El primer disparo es preciso** y la ráfaga sostenida se dispersa (`P_GunShot(accurate = !refire)`).
- **No hay recarga.** La munición sale de una reserva por tipo con estos topes: balas 200, cartuchos 50, celdas 300 y cohetes 50.
- **Cambiar de arma** baja la actual y sube la nueva a 6 px/tic, unos 0,4 s en total.
- **Disparar hace ruido** y despierta a toda la zona conectada.
- **Fórmula de daño de los proyectiles:** `(rand(1..8)) × daño_base`, con mucha varianza a propósito.

---

## 4. Vida, armadura y pickups (`p_inter.c`)
- Jugador: **100** de vida. Las bonificaciones la suben hasta **200**.
- **Armadura verde:** 100 puntos y absorbe **1/3** del daño. **Azul:** 200 puntos y absorbe **1/2**.
- Botiquín pequeño **+10**, grande **+25** (hasta 100), bonus **+1** (hasta 200), Soulsphere **+100** (hasta 200).
- Munición: cargador 10, cartuchos 4, celdas 20, cohete 1. Las cajas dan ×5.
- El daño recibido pinta la pantalla de rojo (proporcional y con tope) y recoger algo la destella en amarillo.

---

## 5. Puertas y nivel (`p_doors.c`, `p_spec.c`)
- Puerta normal: sube a **2 u/tic (~2,2 m/s)**, espera **150 tics (4,3 s)** y se cierra sola.
- Llaves de color, interruptores, secretos marcados por sector y emboscadas con "armarios de monstruos" (paredes que se abren o teletransportes).
- Fin de nivel: E1M8 cierra el episodio al morir los jefes (`A_BossDeath` abre el muro final).

---

## 6. Qué adoptamos en Brecha Infernal

| Idea de DOOM | Cómo la aplicamos |
|---|---|
| Escala numérica (jugador 100, daños con rango aleatorio) | Se adopta tal cual: está probada y equilibrada |
| Aviso antes de cada ataque | Obligatorio en todo enemigo: animación + sonido de 0,3–0,6 s |
| No atacar dos veces seguidas | Se adopta y da ventanas para contraatacar |
| Probabilidad de disparo según distancia | Se adopta en todos los enemigos a distancia |
| Persecución en zigzag | Se adopta: `NavigationAgent3D` + desvío lateral aleatorio |
| `painchance` (interrupción) | Se adopta y da al jugador la sensación de controlar la pelea |
| Peleas entre monstruos | Se adopta: es barato y genera momentos memorables |
| Ruido de disparo que despierta salas | Se adapta: dentro de la sala sellada despiertan todos; fuera, por radio |
| Proyectiles lentos y visibles | Se adopta. **Evitamos el hitscan enemigo**: en 3D con alta definición se siente injusto |
| Retroceso por masa | Se adopta |
| Muerte "gib" por exceso de daño | Se adopta (escopeta de cerca) |
| Armadura que absorbe 1/3 o 1/2 | Se adopta |
| Primer disparo preciso, ráfaga dispersa | Se adopta |
| Sin recarga | Se adopta |
| Autoapuntado vertical | No se adopta: tenemos ratón libre. Hitboxes generosas en su lugar |
| Velocidad de 16,5 m/s | Se ajusta a 11 m/s (mareo y escala de las salas en 3D) |

### Plantilla de enemigos propuesta (basada en DOOM)
| Nuestro enemigo | Inspirado en | Vida | Velocidad | % dolor | Ataque |
|---|---|---|---|---|---|
| Diablillo | Imp | 60 | 3,5 m/s | 78 % | garra 3–24 / bola 3–24 a 11 m/s |
| Soldado poseído | Sargento escopeta | 30 | 2,9 m/s | 66 % | ráfaga de 3 proyectiles rápidos, 3–15 c/u |
| Bruto | Demonio | 150 | 5,5 m/s | 70 % | mordisco 4–40 + embestida |
| **Guardián (jefe)** | Barón + Cyberdemon | **ver abajo** | 3–4,5 m/s | 10 % | 3 ataques en ráfaga anunciados |

### ⚠️ La vida del jefe: lo que dicen los números
Con la escala de DOOM, "el triple de un enemigo normal" da un jefe muy corto. Estimación con un DPS real (fallos + tiempo esquivando) de ~40:

| Vida del jefe | Equivale a | Duración aproximada del combate |
|---|---|---|
| 450 | 3× Bruto | ~11 s |
| 600 | 10× Diablillo | ~15 s |
| 1000 | Barón (jefe de E1M8) | ~25 s |
| 1500 | — | ~38 s |

En DOOM el jefe de E1M8 tiene **16×** la vida de un Imp. El Cyberdemon tiene 4000 (y se pelea con cohetes).
