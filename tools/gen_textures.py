#!/usr/bin/env python3
"""Genera las texturas originales del nivel incluido (arte propio, CC0) en assets/textures/:
NOMBRE.png (color), NOMBRE_n.png (normal map), NOMBRE_r.png (rugosidad), NOMBRE_e.png (emisión, si
brilla) y textures.json. Escala: 4 píxeles por unidad de mapa de DOOM (paredes de 128 unidades = 512 px).
Uso: python3 tools/gen_textures.py"""
import json, os
import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'textures')
os.makedirs(OUT, exist_ok=True)
PX = 4                     # píxeles por unidad de mapa
rng = np.random.default_rng(1993)
META = {}

# ------------------------------------------------------------------ ruido
def noise(h, w, scale, octaves=4, seed=0):
    r = np.random.default_rng(seed)
    out = np.zeros((h, w)); amp, tot = 1.0, 0.0
    for o in range(octaves):
        s = max(1, int(scale * (2 ** o)))
        g = r.random((s + 1, s + 1)); g[-1, :] = g[0, :]; g[:, -1] = g[:, 0]
        ys = np.linspace(0, s, h, endpoint=False); xs = np.linspace(0, s, w, endpoint=False)
        y0 = ys.astype(int); x0 = xs.astype(int); fy = ys - y0; fx = xs - x0
        fy = fy * fy * (3 - 2 * fy); fx = fx * fx * (3 - 2 * fx)
        a = g[y0][:, x0]; b = g[y0][:, x0 + 1]; c = g[y0 + 1][:, x0]; d = g[y0 + 1][:, x0 + 1]
        out += ((a * (1 - fx) + b * fx) * (1 - fy)[:, None] + (c * (1 - fx) + d * fx) * fy[:, None]) * amp
        tot += amp; amp *= 0.5
    return out / tot

def worley(h, w, cells, seed):
    """Distancias F1 y F2 a puntos aleatorios (repetible en bordes). Para grietas y piedras."""
    r = np.random.default_rng(seed)
    pts = r.random((cells, cells, 2))
    yy, xx = np.mgrid[0:h, 0:w]
    gy = yy / h * cells; gx = xx / w * cells
    f1 = np.full((h, w), 9.0); f2 = np.full((h, w), 9.0)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            cy = (np.floor(gy).astype(int) + dy); cx = (np.floor(gx).astype(int) + dx)
            p = pts[cy % cells, cx % cells]
            d = np.sqrt((gy - (cy + p[..., 0])) ** 2 + (gx - (cx + p[..., 1])) ** 2)
            f2 = np.where(d < f1, f1, np.minimum(f2, d)); f1 = np.minimum(f1, d)
    return f1, f2

def normal_from_height(hgt, strength=2.0):
    dx = (np.roll(hgt, -1, 1) - np.roll(hgt, 1, 1)) * strength
    dy = (np.roll(hgt, -1, 0) - np.roll(hgt, 1, 0)) * strength
    n = np.dstack([-dx, dy, np.ones_like(hgt)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return ((n * 0.5 + 0.5) * 255).astype(np.uint8)

def save(name, col, hgt, emi=None, kind='wall', strength=3.0, rough=None):
    h, w = hgt.shape
    Image.fromarray(np.clip(col, 0, 255).astype(np.uint8), 'RGB').save(f'{OUT}/{name}.png', optimize=True)
    Image.fromarray(normal_from_height(hgt, strength), 'RGB').save(f'{OUT}/{name}_n.png', optimize=True)
    if rough is not None:
        Image.fromarray((np.clip(rough, 0, 1) * 255).astype(np.uint8), 'L').save(f'{OUT}/{name}_r.png', optimize=True)
    if emi is not None:
        Image.fromarray(np.clip(emi, 0, 255).astype(np.uint8), 'RGB').save(f'{OUT}/{name}_e.png', optimize=True)
    elif os.path.exists(f'{OUT}/{name}_e.png'):
        os.remove(f'{OUT}/{name}_e.png')
    META[name] = {'w': w // PX, 'h': h // PX, 'emission': emi is not None, 'kind': kind}

def tint(gray, rgb): return gray[..., None] * np.array(rgb, float)[None, None, :]
def rect(a, y0, x0, y1, x1, v): a[y0:y1, x0:x1] = v

def scratches(h, w, n, seed, length=40):
    """Mapa de arañazos finos (0..1)."""
    r = np.random.default_rng(seed); m = np.zeros((h, w))
    for _ in range(n):
        y, x = r.integers(0, h), r.integers(0, w); a = r.random() * np.pi; L = r.integers(length // 3, length)
        for t in range(L):
            yy = int(y + np.sin(a) * t) % h; xx = int(x + np.cos(a) * t) % w
            m[yy, xx] = max(m[yy, xx], 1 - t / L * 0.5)
    return m

def rust_streaks(h, w, sources, seed):
    """Chorretones de óxido que bajan desde puntos (remaches, juntas)."""
    r = np.random.default_rng(seed); m = np.zeros((h, w))
    for (y, x) in sources:
        L = r.integers(h // 10, h // 3); wd = r.integers(2, 6)
        for t in range(L):
            yy = (y + t) % h; f = (1 - t / L) ** 1.5
            m[yy, max(0, x - wd):x + wd] = np.maximum(m[yy, max(0, x - wd):x + wd], f * r.uniform(0.5, 1))
    return m

def bevel_panel(hgt, col, y0, x0, y1, x1, depth=0.6, edge=6, lit=1.25, dark=0.55):
    """Panel con bisel: borde superior/izquierdo iluminado, inferior/derecho en sombra."""
    hgt[y0:y1, x0:x1] += depth
    col[y0:y0 + edge, x0:x1] *= lit; col[y0:y1, x0:x0 + edge] *= lit
    col[y1 - edge:y1, x0:x1] *= dark; col[y0:y1, x1 - edge:x1] *= dark

def rivets(hgt, col, pts, r=5, c=(175, 180, 185)):
    yy, xx = np.mgrid[0:hgt.shape[0], 0:hgt.shape[1]]
    for (y, x) in pts:
        y0, y1, x0, x1 = max(0, y - r), min(hgt.shape[0], y + r + 1), max(0, x - r), min(hgt.shape[1], x + r + 1)
        d = (yy[y0:y1, x0:x1] - y) ** 2 + (xx[y0:y1, x0:x1] - x) ** 2
        m = d < r * r
        hgt[y0:y1, x0:x1][m] += (1 - d[m] / (r * r)) * 0.8
        sub = col[y0:y1, x0:x1]
        sub[m] = sub[m] * 0.35 + np.array(c) * 0.65 * (1 - d[m] / (r * r) * 0.6)[:, None]

def grime(h, w, seed, base=0.72, amp=0.4):
    g = base + amp * noise(h, w, 4, 5, seed)
    g *= 0.85 + 0.15 * np.linspace(1.0, 0.75, h)[:, None]     # más sucio abajo
    return g

def weathered_metal(H, W, base, seed, rust=0.35):
    """Metal base con suciedad, arañazos, óxido y rugosidad."""
    hgt = noise(H, W, 10, 4, seed) * 0.12
    col = tint(grime(H, W, seed + 1), base)
    sc = scratches(H, W, 140, seed + 2)
    col += sc[..., None] * 13; hgt -= sc * 0.05
    rough = 0.55 + 0.25 * noise(H, W, 8, 3, seed + 3) - sc * 0.3
    if rust > 0:
        rn = noise(H, W, 6, 5, seed + 4)
        rm = np.clip((rn - (1 - rust * 0.6)) * 4, 0, 1)
        col = col * (1 - rm[..., None]) + tint(0.6 + 0.4 * noise(H, W, 20, 2, seed + 5), (120, 62, 30)) * rm[..., None]
        rough += rm * 0.3
    return hgt, col, rough

# ================================================================== paredes (512 px = 128 unidades)
def panel_wall(name, base, seed, light_strip=None, seams=2, rust=0.3):
    H = W = 128 * PX
    hgt, col, rough = weathered_metal(H, W, base, seed, rust)
    step = W // seams
    for i in range(seams):
        x0 = i * step + 8; x1 = (i + 1) * step - 8
        for (y0, y1) in ((10, 186), (326, 502)):
            bevel_panel(hgt, col, y0, x0, y1, x1, 0.5, 6)
    # banda central acanalada con tubos
    for y in range(206, 306, 16):
        hgt[y:y + 9, :] += 0.45; col[y:y + 3, :] *= 1.25; col[y + 7:y + 9, :] *= 0.55
    hgt[196:206, :] -= 0.6; col[196:206, :] *= 0.35; hgt[306:316, :] -= 0.6; col[306:316, :] *= 0.35
    pts = [(y, x) for y in (22, 174, 338, 490) for x in range(22, W, step // 2)]
    rivets(hgt, col, pts)
    rs = rust_streaks(H, W, [(y + 5, x) for (y, x) in pts], seed + 9)
    col = col * (1 - 0.55 * rs[..., None]) + np.array([95, 48, 22]) * 0.55 * rs[..., None]
    emi = None
    if light_strip:
        emi = np.zeros((H, W, 3))
        for x0 in range(step // 2 - 14, W, step):
            rect(col, 56, x0 - 6, 150, x0 + 34, (30, 30, 32)); hgt[52:154, x0 - 10:x0 + 38] += 0.5
            for k in range(4):
                y = 64 + k * 21
                rect(col, y, x0, y + 14, x0 + 28, light_strip); rect(emi, y, x0, y + 14, x0 + 28, np.array(light_strip) * (0.8 + 0.2 * (k % 2)))
    save(name, col, hgt, emi, rough=rough)

panel_wall('FBWALL1', (118, 124, 134), 11, rust=0.25)
panel_wall('FBWALL2', (84, 88, 94), 21, light_strip=(255, 170, 60), seams=4, rust=0.35)
panel_wall('FBSECR', (90, 88, 92), 21, light_strip=(255, 150, 50), seams=3, rust=0.45)

def door():
    H = W = 128 * PX
    hgt, col, rough = weathered_metal(H, W, (104, 106, 112), 31, 0.25)
    hgt[:, 252:260] -= 1.0; col[:, 252:260] *= 0.2
    for y in range(0, H, 64):
        hgt[y:y + 5, :] -= 0.35; col[y:y + 5, :] *= 0.55
    for x0 in (24, 280):
        bevel_panel(hgt, col, 40, x0, 360, x0 + 208, 0.4, 8)
    yy, xx = np.mgrid[0:H, 0:W]
    stripe = ((xx + yy) // 32) % 2 == 0
    band = (yy > 400) & (yy < 480)
    wear = noise(H, W, 12, 3, 33) > 0.62
    col[band & stripe & ~wear] = (205, 165, 38); col[band & ~stripe] = (26, 26, 26)
    hgt[band] += 0.25
    emi = np.zeros((H, W, 3))
    for x in (80, 432):
        rect(col, 30, x - 18, 62, x + 18, (40, 10, 8)); rect(col, 36, x - 12, 56, x + 12, (255, 50, 35)); rect(emi, 36, x - 12, 56, x + 12, (255, 45, 30))
    save('FBDOOR', col, hgt, emi, rough=rough)
door()

def track():
    H, W = 128 * PX, 32 * PX
    hgt, col, rough = weathered_metal(H, W, (66, 68, 74), 41, 0.4)
    for x in (22, 96):
        hgt[:, x:x + 10] += 0.8; col[:, x:x + 3] *= 1.7; col[:, x + 7:x + 10] *= 0.5
    save('FBTRAK', col, hgt, rough=rough)
track()

def comp():
    H = W = 128 * PX
    hgt, col, rough = weathered_metal(H, W, (62, 68, 74), 51, 0.15)
    emi = np.zeros((H, W, 3))
    r = np.random.default_rng(52)
    for (y0, x0, kind) in [(40, 30, 0), (40, 272, 1), (282, 30, 2), (282, 272, 0)]:
        bevel_panel(hgt, col, y0 - 12, x0 - 12, y0 + 182, x0 + 222, 0.6, 8)
        rect(col, y0, x0, y0 + 170, x0 + 210, (6, 18, 14))
        scr = np.zeros((170, 210, 3))
        if kind == 0:     # texto
            for row in range(4, 166, 9):
                n = r.integers(40, 200)
                scr[row:row + 5, 6:6 + n] = (50, 230, 140)
                gaps = r.random(n) > 0.75
                scr[row:row + 5, 6:6 + n][:, gaps] = 0
        elif kind == 1:   # gráfica
            xs = np.arange(200); ys = (85 + 50 * np.sin(xs / 17) * np.cos(xs / 43)).astype(int)
            for x, y in zip(xs, ys): scr[max(0, y - 2):y + 2, x + 5] = (80, 255, 200)
            scr[::21, :] = np.maximum(scr[::21, :], (10, 60, 40))
        else:             # radar
            yy, xx = np.mgrid[0:170, 0:210]
            d = np.sqrt((yy - 85) ** 2 + (xx - 105) ** 2)
            ring = (np.abs(d % 28 - 14) < 1.2)
            scr[ring] = (40, 200, 120)
            for _ in range(5):
                py, px = r.integers(20, 150), r.integers(20, 190); scr[py - 3:py + 3, px - 3:px + 3] = (255, 80, 60)
        scan = (np.arange(170) % 3 == 0)[:, None, None] * 0.7 + 0.3
        scr = scr * scan
        col[y0:y0 + 170, x0:x0 + 210] = np.maximum(col[y0:y0 + 170, x0:x0 + 210], scr)
        emi[y0:y0 + 170, x0:x0 + 210] = scr * 0.9
        hgt[y0:y0 + 170, x0:x0 + 210] -= 0.3
        rough[y0:y0 + 170, x0:x0 + 210] = 0.1
    for i in range(24):        # botonera
        y, x = 238 + (i // 12) * 16, 40 + (i % 12) * 38
        c = [(255, 60, 40), (60, 255, 80), (255, 200, 60), (60, 140, 255)][r.integers(0, 4)]
        on = r.random() > 0.3
        rect(col, y, x, y + 9, x + 22, c if on else tuple(v * 0.25 for v in c))
        if on: rect(emi, y, x, y + 9, x + 22, c)
        hgt[y - 2:y + 11, x - 2:x + 24] += 0.4
    save('FBCOMP', col, hgt, emi, rough=rough)
comp()

def rock(name='FBROCK', base=(138, 62, 38), seed=61, kind='wall', size=128):
    H = W = size * PX
    n = noise(H, W, 5, 6, seed)
    f1, f2 = worley(H, W, 5, seed + 1)
    g1, g2 = worley(H, W, 13, seed + 3)
    warp = noise(H, W, 6, 3, seed + 4)
    cracks = np.clip(1 - (f2 - f1) * 22, 0, 1) ** 2 * (warp > 0.42) + np.clip(1 - (g2 - g1) * 30, 0, 1) ** 2 * 0.35
    strata = 0.5 + 0.5 * np.sin(np.linspace(0, 22, H)[:, None] + n * 6)
    hgt = n * 1.4 + strata * 0.3 - cracks * 1.2 + f1 * 0.4
    shade = 0.38 + 0.75 * n + 0.1 * strata - cracks * 0.6 + (g1 - 0.4) * 0.25
    col = tint(np.clip(shade, 0.05, 1.3), base)
    dust = noise(H, W, 14, 3, seed + 2)
    col += tint(np.clip(dust - 0.6, 0, 1) * 1.2, (90, 60, 40))
    rough = 0.8 + 0.15 * n
    save(name, col, hgt, None, kind, strength=5, rough=rough)
rock()

def step_riser():
    H, W = 32 * PX, 128 * PX
    hgt, col, rough = weathered_metal(H, W, (98, 102, 108), 71, 0.2)
    yy, xx = np.mgrid[0:H, 0:W]
    stripe = ((xx + yy) // 24) % 2 == 0
    band = yy < 30
    col[band & stripe] = (215, 175, 40); col[band & ~stripe] = (24, 24, 24)
    hgt[yy < 8] += 0.6; col[:6, :] *= 1.3
    save('FBSTEP', col, hgt, rough=rough)
step_riser()

def lift_side():
    H = W = 128 * PX
    hgt, col, rough = weathered_metal(H, W, (60, 60, 64), 81, 0.2)
    yy, xx = np.mgrid[0:H, 0:W]
    stripe = ((xx + yy) // 48) % 2 == 0
    wear = noise(H, W, 10, 4, 83)
    yel = np.array([205, 160, 32]) * (0.75 + 0.35 * wear)[..., None]
    col = np.where(stripe[..., None] & (wear[..., None] < 0.68), yel, col)
    for y in range(0, H, 128):
        hgt[y:y + 8, :] -= 0.6; col[y:y + 8, :] *= 0.35
    save('FBLIFT', col, hgt, rough=rough)
lift_side()

def pipes():
    H = W = 128 * PX
    hgt, col, rough = weathered_metal(H, W, (64, 72, 64), 91, 0.5)
    yy = np.arange(H)[:, None] * np.ones((1, W))
    for c0, rad, pc in ((80, 44, (82, 104, 80)), (220, 44, (90, 92, 98)), (360, 44, (82, 104, 80)), (460, 22, (120, 70, 30))):
        d = np.abs(yy - c0); m = d < rad
        prof = np.sqrt(np.clip(1 - (d / rad) ** 2, 0, 1))
        hgt[m] += prof[m] * 1.6
        col[m] = np.array(pc) * (0.35 + 0.85 * prof[m])[:, None] * grime(H, W, 92)[m][:, None]
    for x in range(40, W, 128):
        hgt[:, x:x + 16] += 0.4; col[:, x:x + 16] *= 1.25; col[:, x + 14:x + 16] *= 0.4
    save('FBPIPE', col, hgt, rough=rough)
pipes()

def switch(name, on):
    H, W = 128 * PX, 64 * PX
    hgt, col, rough = weathered_metal(H, W, (96, 100, 108), 101, 0.2)
    emi = np.zeros((H, W, 3))
    bevel_panel(hgt, col, 130, 40, 390, 216, 0.6, 8)
    rect(col, 140, 50, 380, 206, (42, 46, 52))
    c = (60, 255, 90) if on else (255, 45, 35)
    rect(col, 180, 88, 260, 168, (20, 20, 20)); rect(col, 186, 94, 254, 162, c); rect(emi, 186, 94, 254, 162, c)
    lever_y = 290 if on else 330
    rect(col, lever_y, 116, lever_y + 50, 140, (210, 210, 220) if on else (130, 130, 140)); hgt[lever_y:lever_y + 50, 116:140] += 0.8
    rect(col, 50, 40, 104, 216, (16, 16, 16))
    for x in range(54, 200, 38):
        rect(col, 60, x, 94, x + 26, (255, 40, 28)); rect(emi, 60, x, 94, x + 26, (255, 40, 28))
    save(name, col, hgt, emi, rough=rough)
switch('SW1EXIT', False); switch('SW2EXIT', True)

# ================================================================== suelos y techos (256 px = 64 unidades)
def floor_plates(name, base, seed, grate=False):
    H = W = 64 * PX
    hgt, col, rough = weathered_metal(H, W, base, seed, 0.2)
    for v in (0, 128):
        hgt[v:v + 4, :] -= 0.8; hgt[:, v:v + 4] -= 0.8; col[v:v + 4, :] *= 0.3; col[:, v:v + 4] *= 0.3
    yy, xx = np.mgrid[0:H, 0:W]
    if grate:
        holes = ((xx % 16) < 10) & ((yy % 16) < 10)
        hgt[holes] -= 0.9; col[holes] *= 0.12
        col[~holes & ((xx % 16) == 10)] *= 1.3
    else:
        dia = (((xx + yy) % 20) < 4) | (((xx - yy) % 20) < 4)
        hgt[dia] += 0.25; col[dia] *= 1.18
        worn = noise(H, W, 3, 4, seed + 7)
        col *= (0.9 + 0.25 * np.clip(worn - 0.5, 0, 1))[..., None]
    rivets(hgt, col, [(y, x) for y in (12, 116, 140, 244) for x in (12, 116, 140, 244)], 4)
    save(name, col, hgt, None, 'flat', rough=rough)
floor_plates('FBFLOOR', (92, 96, 102), 111)
floor_plates('FBGRATE', (86, 88, 80), 121, grate=True)
floor_plates('FBPLAT', (112, 104, 88), 131)

def lift_floor():
    H = W = 64 * PX
    hgt, col, rough = weathered_metal(H, W, (104, 104, 110), 141, 0.1)
    yy, xx = np.mgrid[0:H, 0:W]
    edge = (xx < 20) | (xx > 235) | (yy < 20) | (yy > 235)
    stripe = ((xx + yy) // 20) % 2 == 0
    col[edge & stripe] = (215, 170, 38); col[edge & ~stripe] = (26, 26, 26)
    hgt[edge] += 0.3
    save('FBLIFTF', col, hgt, rough=rough, kind='flat')
lift_floor()

rock('FBDIRT', (112, 52, 32), 151, 'flat', 64)

def ceiling(name, base, seed, lights=True, strips=False):
    H = W = 64 * PX
    hgt, col, rough = weathered_metal(H, W, base, seed, 0.1)
    emi = None
    for v in (0, 128):
        hgt[v:v + 4, :] -= 0.6; col[v:v + 4, :] *= 0.4
    if lights:
        emi = np.zeros((H, W, 3))
        bevel_panel(hgt, col, 72, 72, 184, 184, -0.6, 8, 0.6, 1.2)
        rect(col, 84, 84, 172, 172, (250, 240, 218)); rect(emi, 84, 84, 172, 172, (255, 238, 205))
        for k in range(88, 170, 16): col[k:k + 2, 84:172] *= 0.8
    if strips:
        emi = np.zeros((H, W, 3))
        x0 = 112
        rect(col, 0, x0, H, x0 + 32, (26, 26, 28)); hgt[:, x0:x0 + 32] -= 0.4
        for y in range(16, H, 128):
            rect(col, y, x0 + 8, y + 96, x0 + 24, (190, 200, 220)); rect(emi, y, x0 + 8, y + 96, x0 + 24, (95, 105, 130))
        for y in range(0, H, 32): hgt[y:y + 3, :] -= 0.3; col[y:y + 3, :] *= 0.6
    save(name, col, hgt, emi, 'flat', rough=rough)
ceiling('FBCEIL', (84, 88, 94), 161)
ceiling('FBCEIL2', (56, 60, 62), 171, lights=False, strips=True)

def nukage():
    H = W = 64 * PX
    n = noise(H, W, 4, 5, 181)
    f1, f2 = worley(H, W, 5, 182)
    foam = np.clip(1 - (f2 - f1) * 9, 0, 1) ** 6 * (noise(H, W, 3, 3, 183) > 0.45)
    hgt = n * 0.6 + foam * 0.5
    col = tint(0.2 + 0.6 * n, (36, 150, 42)) + tint(foam * 0.6, (120, 230, 110))
    emi = tint(0.15 + 0.6 * n, (26, 150, 34)) + tint(foam * 0.5, (80, 200, 80))
    save('NUKAGE1', col, hgt, emi, 'flat', strength=2, rough=np.full((H, W), 0.15))
nukage()

# ================================================================== cielo de Marte (2048x512)
def sky():
    H, W = 512, 2048
    y = np.linspace(0, 1, H)[:, None]
    top, hor = np.array([10, 4, 8]), np.array([150, 58, 32])
    col = np.broadcast_to(top[None, None, :] * (1 - y[..., None] ** 1.7) + hor[None, None, :] * y[..., None] ** 1.7, (H, W, 3)).copy()
    neb = noise(H, W, 3, 5, 194)
    col += tint(np.clip(neb - 0.55, 0, 1) * (1 - y) * 1.5, (90, 30, 50))
    stars = (rng.random((H, W)) > 0.9982) & (y < 0.55)
    col[stars] = (230, 222, 205)
    yy, xx = np.mgrid[0:H, 0:W]
    d = np.sqrt((yy - 110) ** 2 + (xx - 600) ** 2)
    moon = d < 30
    col[moon] = tint(0.65 + 0.35 * noise(H, W, 30, 2, 195), (205, 185, 165))[moon]
    col += tint(np.clip(1 - d / 80, 0, 1) ** 2 * 0.35, (200, 160, 130))
    m = noise(1, W, 8, 6, 191)[0]; ridge = (300 + m * 150).astype(int)
    tex = noise(H, W, 20, 4, 192)
    for x in range(W):
        col[ridge[x]:, x] = np.array([56, 22, 16])[None, :] * (0.75 + 0.5 * tex[ridge[x]:, x])[:, None]
    m2 = noise(1, W, 14, 5, 193)[0]; ridge2 = (390 + m2 * 90).astype(int)
    for x in range(W):
        col[ridge2[x]:, x] = np.array([30, 11, 9])[None, :] * (0.8 + 0.4 * tex[ridge2[x]:, x])[:, None]
    Image.fromarray(np.clip(col, 0, 255).astype(np.uint8), 'RGB').save(f'{OUT}/SKY1.png', optimize=True)
    META['SKY1'] = {'w': 256, 'h': 128, 'emission': False, 'kind': 'sky'}
sky()

json.dump(META, open(f'{OUT}/textures.json', 'w'), indent=1)
print(len(META), 'texturas en', os.path.abspath(OUT))
