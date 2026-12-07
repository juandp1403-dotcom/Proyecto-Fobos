# Audio: efectos (DMX) y música (MUS)

> **Status**: Implemented · **Last Updated**: 2026-12-05 · **Layer**: Presentation · **Priority**: MVP
> **Port de**: `s_sound.c` (`S_StartSound`, `S_AdjustSoundParams`, canales y prioridades), `sounds.c` (tablas) · **Key deps**: WAD/assets

## Overview
Los sonidos `DS*` del WAD (PCM de 8 bits) se reproducen con la misma **atenuación por distancia, separación estéreo y sistema de canales con prioridad** de DOOM, así que los combates suenan igual de caóticos que en 1993. La música `D_*` (formato MUS) se convierte a MIDI y se sintetiza con un SoundFont. Cualquier sonido o pista se puede reemplazar desde un mod con `.ogg` o `.wav`.

## Detailed Rules

### 1. Efectos
- **Origen:** cada evento de sonido de la simulación lleva `origin` (un mobj, el `soundorg` de un sector o `null` = sin posición, como los del jugador o la interfaz).
- **Atenuación (`S_AdjustSoundParams`):** distancia aproximada al oyente; más allá de `S_CLIPPING_DIST` (1200) no suena; por debajo de `S_CLOSE_DIST` (160), volumen completo; entre medias, lineal. En E1M8 (mapa 8) el recorte es menos estricto (se oye todo).
- **Estéreo:** `sep = 128 − FixedMul(S_STEREO_SWING (96), sin(ángulo relativo))`. Se traduce a paneo de Godot (`AudioStreamPlayer` 2D con `pan` calculado), **no** a `AudioStreamPlayer3D`, para respetar la curva original.
- **Canales:** `snd_channels` (por defecto 8 en Fobos; el original usaba 3 en su configuración por defecto, `# FOBOS:` configurable a 3 para la fidelidad estricta). Si no hay canal libre, se sustituye el de **menor prioridad** (tabla `S_sfx[].priority`). Un mismo origen solo reproduce un sonido a la vez (el nuevo corta al anterior), salvo los "singulares" (`sawup`, `sawidl`…).
- **Tono aleatorio** (versiones antiguas, quitado en 1.9): desactivado por defecto; opción "pitch shift" `# FOBOS:`.
- **Volumen de efectos** 0–15 (menú).

### 2. Música
- **Lector MUS propio** (`src/view/music_player.gd`, formato público: soltar/tocar nota, pitch bend ±2 semitonos, eventos de sistema, cambio de controlador, fin de compás y de partitura; 140 tics por segundo; canal 15 = percusión). No se convierte a MIDI: los eventos se tocan directamente.
- **Síntesis sin SoundFont ni addons:** una onda en bucle por familia de instrumentos General MIDI (programa / 8), más una guitarra saturada propia para los programas 29 y 30, con envolvente ataque-caída-sostenido-liberación por familia; la percusión General MIDI (bombo, caja, charles, toms, platos) está sintetizada. Cada nota es un `AudioStreamPlayer` con `pitch_scale`, así que la mezcla la hace el motor y GDScript solo lleva el secuenciador (24 voces, robo de la más antigua).
- **Tema original:** el nivel incluido y el menú suenan con *Hangar de Fobos*, un tema original del proyecto (rock industrial en Re menor, 132 bpm, 32 compases ≈ 58 s en bucle) escrito como eventos con el mismo formato que una partitura MUS.
- **Orden de búsqueda:** OGG de un mod → partitura del WAD (`D_E1M1`; en DOOM II, `D_RUNNIN`… según el número de mapa), en MUS (DOOM) o MIDI estándar (Freedoom, `MusicPlayer.parse_midi`) → tema original (nivel incluido) → ambiente sintetizado.
- **Mods:** si existe `music/D_E1M1.ogg` en una capa superior, se reproduce en lugar del MUS (lo más simple para meter música nueva).
- Volumen de música 0–1 (deslizador del menú, independiente del de efectos). Bucle continuo; cambio de pista por nivel (`S_ChangeMusic`); si el nivel siguiente usa la misma pista, no se reinicia.

### 3. Sonidos de mundo
- Puertas, ascensores y suelos suenan desde el `soundorg` del sector (centro de su bbox).
- Los sonidos del jugador (`oof`, `pldeth`, armas, pickups) no tienen posición.

## Formulas
```
dist = P_AproxDistance(oyente − origen) >> 16
si dist > 1200 → no suena
vol = dist < 160 ? snd_SfxVolume : snd_SfxVolume × (1200 − dist) / 1040
sep = 128 − (96 × sin(ángulo_origen − ángulo_oyente))    (0 = izquierda, 255 = derecha)
pan_godot = (sep − 128) / 128
```

## Edge Cases
- **Un MUS dañado o truncado:** el lector se detiene en el último evento completo y la pista se repite desde el principio; si no hay ningún evento, suena el ambiente sintetizado.
- **Lump de sonido con una frecuencia de muestreo distinta de 11 025 Hz** (mods): se respeta su `rate`.
- **Pausa:** efectos en pausa; la música sigue (como el original) salvo con la opción "pausar música".
- **Muchos efectos a la vez en la vista panorámica:** se mantiene el límite de canales para no cambiar el carácter del sonido.

## Dependencies
- **Usa:** WAD/assets (lumps `DS*` y `D_*`), defs (`sounds.json`), cola de eventos de sim-core.
- **Lo usan:** todos los sistemas que emiten sonidos.

## Tuning Knobs
`sfx_volume`, `music_volume`, `snd_channels` (3–32), `pitch_shift`; en `music_player.gd`: `MIX_GAIN`, envolventes `ENV`/`ENV_DIST` y `NVOICES`.

## Acceptance Criteria
- [ ] Un disparo a 1300 unidades no se oye; a 100, a volumen completo; a 680, a la mitad (± 1 paso).
- [ ] Un Imp a la derecha suena en el canal derecho.
- [ ] Con 3 canales, el cuarto sonido de prioridad baja no corta a uno de prioridad alta.
- [ ] "At Doom's Gate" (`D_E1M1`) suena al empezar E1M1.
- [ ] `mods/x/sounds/DSPISTOL.ogg` reemplaza el sonido de la pistola.
