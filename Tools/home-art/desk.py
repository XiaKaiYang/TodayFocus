#!/usr/bin/env python3
"""书桌：1.55 x 1.05 世界单位，桌面高 0.70，桌上物件到 0.95。"""

import math
import os
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from painter import Grid, Iso  # noqa: E402

W_X, D_Y, TOP_Z = 1.55, 1.05, 0.96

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


# ---- 桌腿
for lx in (0.06, 1.40):
    for ly in (0.06, 0.90):
        box(lx, ly, lx + 0.09, ly + 0.09, 0.0, 0.58, '4', '3', '5', draw_top=False)

# ---- 桌面下横撑
box(0.06, 0.86, 1.49, 0.94, 0.52, 0.62, '4', '3', '5', draw_top=False)
box(1.40, 0.06, 1.49, 0.94, 0.52, 0.62, '4', '3', '5', draw_top=False)

# ---- 桌面
box(0.0, 0.0, W_X, D_Y, 0.62, 0.70, '3', '2', '4', top='2', top_light='1', top_dark='3')
# 木纹
for y in (0.18, 0.42, 0.66, 0.90):
    iso_line(0.06, y, 1.49, y, 0.70, '3')
# 前缘高光
iso_line(0.0, D_Y, W_X, D_Y, 0.70, '1')

# ---- 抽屉（前左面）
g.poly([iso.p(0.18, D_Y, 0.20), iso.p(1.18, D_Y, 0.20),
        iso.p(1.18, D_Y, 0.54), iso.p(0.18, D_Y, 0.54)], '3')
g.poly([iso.p(0.20, D_Y, 0.22), iso.p(1.16, D_Y, 0.22),
        iso.p(1.16, D_Y, 0.52), iso.p(0.20, D_Y, 0.52)], '2')
knob = iso.p(0.68, D_Y, 0.37)
g.put(knob[0], knob[1], 'Y')
g.put(knob[0], knob[1] + 1, 'u')
g.put(knob[0] + 1, knob[1], 'u')

# ---- 桌上：摊开的书
bx0, by0, bx1, by1 = 0.44, 0.24, 1.04, 0.62
g.poly([iso.p(bx0, by0, 0.70), iso.p(bx1, by0, 0.70),
        iso.p(bx1, by1, 0.70), iso.p(bx0, by1, 0.70)], '7')
iso_line((bx0 + bx1) / 2, by0, (bx0 + bx1) / 2, by1, 0.70, '8')
for k in range(3):
    yy = by0 + 0.10 + k * 0.10
    iso_line(bx0 + 0.06, yy, bx0 + 0.30, yy, 0.70, '8')
    iso_line(bx1 - 0.30, yy, bx1 - 0.06, yy, 0.70, '8')

# ---- 桌上：一摞书
sx, sy = 0.26, 0.74
for i, (tone, edge) in enumerate((('q', '0'), ('M', '5'), ('Y', 'u'))):
    ox = i * 0.015
    g.poly([iso.p(sx + ox, sy, 0.70 + i * 0.045),
            iso.p(sx + 0.30 + ox, sy, 0.70 + i * 0.045),
            iso.p(sx + 0.30 + ox, sy + 0.16, 0.70 + i * 0.045),
            iso.p(sx + ox, sy + 0.16, 0.70 + i * 0.045)], tone)
    g.poly([iso.p(sx + ox, sy + 0.16, 0.70 + i * 0.045),
            iso.p(sx + 0.30 + ox, sy + 0.16, 0.70 + i * 0.045),
            iso.p(sx + 0.30 + ox, sy + 0.16, 0.745 + i * 0.045),
            iso.p(sx + ox, sy + 0.16, 0.745 + i * 0.045)], edge)

# ---- 桌上：杯子
cup = iso.p(0.20, 0.34, 0.70)
for dy in range(1, 5):
    g.put(cup[0], cup[1] - dy, '7')
    g.put(cup[0] + 1, cup[1] - dy, '8')
g.put(cup[0] - 1, cup[1] - 5, '7')
g.put(cup[0], cup[1] - 5, '7')
g.put(cup[0] + 1, cup[1] - 5, '7')
g.put(cup[0] + 2, cup[1] - 4, '7')

# ---- 桌上：蜡烛
cx, cy = 1.34, 0.28
base = iso.p(cx, cy, 0.70)
for dy in range(1, 6):
    g.put(base[0], base[1] - dy, 'C' if dy % 2 else '7')
g.put(base[0], base[1] - 6, 'L')
g.put(base[0], base[1] - 7, '~')

g.outline('6')

g.png(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'desk.png'), scale=5)
print('size', g.w, g.h)
