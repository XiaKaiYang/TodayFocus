#!/usr/bin/env python3
"""床：1.5 x 2.6 世界单位，床头板高 1.05。"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from painter import Grid, Iso  # noqa: E402

W_X, D_Y, TOP_Z = 1.5, 2.6, 1.05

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


def iso_line(x0, y0, x1, y1, z, color, step=0.012):
    n = max(2, int(math.hypot(x1 - x0, y1 - y0) / step))
    for i in range(n + 1):
        t = i / n
        px, py = iso.p(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, z)
        g.put(px, py, color)


import math  # noqa: E402

# ---- 床头板
box(0.0, 0.0, 1.5, 0.12, 0.14, 0.94, '3', '2', '4', top='2', top_light='1', top_dark='3')
for x in (0.52, 1.00):
    a = iso.p(x, 0.12, 0.24)
    b = iso.p(x, 0.12, 0.88)
    g.vline(int(round(a[0])), a[1], b[1], '4')
iso_line(0.08, 0.12, 1.42, 0.12, 0.86, '2')
# 床头柱
for px in (0.0, 1.34):
    box(px, 0.0, px + 0.16, 0.22, 0.14, TOP_Z, '3', '2', '4',
        top='2', top_light='1', top_dark='3')
    cap = iso.p(px + 0.08, 0.11, TOP_Z)
    g.hline(cap[0] - 3, cap[0] + 3, cap[1], '1')

# ---- 床架底座（深色，退到后面）
box(0.0, 0.0, W_X, D_Y, 0.0, 0.14, '5', '4', '5',
    top='5', top_light='4', top_dark='5', draw_top=False)
# 床腿
for lx in (0.0, 1.36):
    for ly in (0.0, 2.44):
        box(lx, ly, lx + 0.14, ly + 0.16, 0.0, 0.14, '5', '4', '5', draw_top=False)

# ---- 床垫
box(0.10, 0.18, 1.40, 2.50, 0.14, 0.40, '8', '8', '8', top='8', top_light='8', top_dark='8')

# ---- 枕头
for x0, x1 in ((0.18, 0.68), (0.82, 1.32)):
    box(x0, 0.20, x1, 0.58, 0.40, 0.55, '7', '8', '8', top='7', top_light='7', top_dark='8')
    iso_line(x0 + 0.05, 0.46, x1 - 0.05, 0.46, 0.56, '8')

# ---- 被子（盖满整张床，两侧垂下来）
QX0, QY0, QX1, QY1 = 0.02, 0.60, 1.48, 2.58
box(QX0, QY0, QX1, QY1, 0.16, 0.50, '9', 'R', '0', top='9', top_light='9', top_dark='R')

# 被面拼布
COLS, ROWS = 5, 4
for i in range(COLS):
    for j in range(ROWS):
        ax = QX0 + (QX1 - QX0) * i / COLS
        bx = QX0 + (QX1 - QX0) * (i + 1) / COLS
        ay = QY0 + (QY1 - QY0) * j / ROWS
        by = QY0 + (QY1 - QY0) * (j + 1) / ROWS
        if (i + j) % 2 == 0:
            g.poly([iso.p(ax, ay, 0.50), iso.p(bx, ay, 0.50),
                    iso.p(bx, by, 0.50), iso.p(ax, by, 0.50)], 'm')
# 缝线
for i in range(1, COLS):
    ax = QX0 + (QX1 - QX0) * i / COLS
    iso_line(ax, QY0, ax, QY1, 0.50, '0')
for j in range(1, ROWS):
    ay = QY0 + (QY1 - QY0) * j / ROWS
    iso_line(QX0, ay, QX1, ay, 0.50, '0')
# 靠头一侧的翻折高光
iso_line(QX0 + 0.02, QY0 + 0.03, QX1 - 0.02, QY0 + 0.03, 0.50, 'r')

g.outline('6')

g.png(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'bed.png'), scale=4)
print('size', g.w, g.h)
