#!/usr/bin/env python3
"""书架：1.25 x 0.75 世界单位，高 1.75。"""

import math
import os
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from painter import Grid, Iso  # noqa: E402

W_X, D_Y, TOP_Z = 1.25, 0.75, 1.75

iso = Iso(0, 0, W_X, D_Y, TOP_Z)
g = Grid(iso.w, iso.h)


def box(x0, y0, x1, y1, z0, z1, base, light=None, dark=None, top=None,
        top_light=None, top_dark=None, draw_top=True):
    topf, left, right = iso.box_faces(x0, y0, x1, y1, z0, z1)
    if draw_top:
        g.face(topf, top or base, top_light or light, top_dark or dark)
    g.face(left, base, light, dark)
    g.face(right, base, light, dark)
    return topf, left, right


def face_quad(y, x0, x1, z0, z1, color):
    g.poly([iso.p(x0, y, z0), iso.p(x1, y, z0), iso.p(x1, y, z1), iso.p(x0, y, z1)], color)


BOOK_TONES = ['q', 'M', 'Y', 'B', 'A', 'm', 'R', 'N']

# ---- 柜体
box(0.0, 0.0, W_X, D_Y, 0.0, TOP_Z, '4', '3', '5', top='3', top_light='2', top_dark='4')
# 内腔（正面挖空）
face_quad(D_Y, 0.06, W_X - 0.06, 0.10, 1.66, '5')
# 背板
face_quad(D_Y, 0.06, W_X - 0.06, 0.10, 1.66, 'p')

# ---- 顶面木纹
for y in (0.14, 0.34, 0.54):
    g.line_iso = None
    a = iso.p(0.04, y, TOP_Z)
    b = iso.p(W_X - 0.04, y, TOP_Z)
    n = max(2, int(abs(b[0] - a[0])))
    for i in range(n + 1):
        t = i / n
        g.put(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, '4')

# ---- 右侧板内凹装饰
rx = W_X
g.poly([iso.p(rx, 0.10, 0.14), iso.p(rx, 0.65, 0.14),
        iso.p(rx, 0.65, 1.60), iso.p(rx, 0.10, 1.60)], '5')
g.poly([iso.p(rx, 0.14, 0.18), iso.p(rx, 0.61, 0.18),
        iso.p(rx, 0.61, 1.56), iso.p(rx, 0.14, 1.56)], '3')

# ---- 隔板
SHELVES = [0.10, 0.52, 0.94, 1.36, 1.66]
for z in SHELVES:
    box(0.04, D_Y - 0.05, W_X - 0.04, D_Y, z - 0.035, z, '3', '2', '4',
        top='2', top_light='1', top_dark='3')

# ---- 书
import random  # noqa: E402

rnd = random.Random(7)
for si in range(len(SHELVES) - 1):
    z0 = SHELVES[si]
    z1 = SHELVES[si + 1] - 0.04
    cursor = 0.10
    idx = 0
    while cursor < W_X - 0.14:
        w = 0.055 + rnd.random() * 0.05
        if cursor + w > W_X - 0.10:
            break
        h = (z1 - z0) * (0.62 + rnd.random() * 0.34)
        tone = BOOK_TONES[(si * 3 + idx) % len(BOOK_TONES)]
        face_quad(D_Y, cursor, cursor + w, z0 + 0.01, z0 + 0.01 + h, tone)
        # 书脊压线
        face_quad(D_Y, cursor + w - 0.012, cursor + w, z0 + 0.01, z0 + 0.01 + h, '5')
        face_quad(D_Y, cursor, cursor + w, z0 + 0.01 + h * 0.72, z0 + 0.01 + h * 0.78, 'Y')
        cursor += w + 0.012
        idx += 1
    # 最上层留一本书斜靠
    if si == 1:
        face_quad(D_Y, cursor + 0.02, cursor + 0.16, z0 + 0.01, z1, 'A')

# ---- 顶层：小盆栽 + 陶罐
pot = iso.p(0.30, 0.30, TOP_Z)
g.put(pot[0], pot[1] - 1, 'R')
g.put(pot[0] + 1, pot[1] - 1, 'q')
g.put(pot[0], pot[1] - 2, 'R')
g.put(pot[0] + 1, pot[1] - 2, 'q')
for dx, dy in ((-1, -3), (0, -3), (1, -3), (0, -4), (-1, -4), (1, -4), (2, -3)):
    g.put(pot[0] + dx, pot[1] + dy, 'm')
g.put(pot[0], pot[1] - 5, 'm')
g.put(pot[0] + 1, pot[1] - 5, 'M')

jar = iso.p(0.86, 0.28, TOP_Z)
for dy in range(1, 4):
    for dx in range(0, 3):
        g.put(jar[0] + dx, jar[1] - dy, '8' if dx == 1 else 'C')
g.put(jar[0], jar[1] - 4, 'C')
g.put(jar[0] + 1, jar[1] - 4, '8')
g.put(jar[0] + 2, jar[1] - 4, 'C')

g.outline('6')

g.png(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'shelf.png'), scale=5)
print('size', g.w, g.h)
