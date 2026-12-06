#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""理想态小屋：一张「我心目中最好的样子」的等距像素场景。

不依赖游戏运行时，复用 HomeGame 的等距投影常数（64x32 菱形、z 方向 32px/单位）
与同一套暖色板，手绘一张可作为美术目标的高分辨率场景图。

用法：
    /opt/anaconda3/bin/python3 vision.py [输出路径] [放大倍数]
"""

import math
import os
import random

HALF_TW = 32.0
HALF_TH = 16.0
ZH = 32.0

OUT = os.path.dirname(os.path.abspath(__file__))


# ---------------------------------------------------------------- 颜色工具

def hx(s):
    return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16))


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return (a[0] + (b[0] - a[0]) * t,
            a[1] + (b[1] - a[1]) * t,
            a[2] + (b[2] - a[2]) * t)


def shade(c, f):
    return (c[0] * f, c[1] * f, c[2] * f)


# ---------------------------------------------------------------- 色板

FLOOR_A = hx("C48F5C")
FLOOR_B = hx("B37B4A")
FLOOR_C = hx("D0A072")
FLOOR_D = hx("A16E43")
FLOOR_SEAM = hx("8A5C34")

WALL_MID = hx("EADCC4")
WALL_HI = hx("F6EDDA")
WALL_LO = hx("C9B598")
WALL_EDGE = hx("B9A385")

WOOD_HI = hx("F0C89B")
WOOD_L = hx("D9A876")
WOOD = hx("B27C49")
WOOD_M = hx("8A5B33")
WOOD_D = hx("5F3B1F")
WOOD_X = hx("3A2210")

LINEN = hx("FCF4E4")
LINEN_S = hx("E5D2B2")
QUILT = hx("D2745A")
QUILT_D = hx("A44E3A")
QUILT_L = hx("E49279")

STONE_HI = hx("CDBEA2")
STONE = hx("B5A488")
STONE_D = hx("92816A")
STONE_X = hx("6A5D49")
MORTAR = hx("7B6E58")

FIRE_CORE = hx("FFEFB8")
FIRE_HI = hx("FFD070")
FIRE_MID = hx("F2913C")
FIRE_LO = hx("C74E22")
FIRE_DEEP = hx("6E2410")

SKY_HI = hx("8FC0DC")
SKY_MID = hx("CBE2E6")
SKY_LO = hx("FDF2D6")

LEAF_HI = hx("B0C783")
LEAF = hx("7F9E58")
LEAF_D = hx("546D3B")
POT = hx("C4703F")
POT_D = hx("964E28")

SKIN = hx("EAB792")
SKIN_S = hx("CE916C")
HAIR = hx("4A3326")
HAIR_HI = hx("6E4C34")
SHIRT = hx("7E9C93")
SHIRT_D = hx("5C7870")
SHIRT_X = hx("445C56")
PANTS = hx("4B5D68")
PANTS_D = hx("37464F")

CAT_A = hx("DCAE7C")
CAT_B = hx("B87F4C")
CAT_W = hx("F7EDDC")

RUG_A = hx("A6553F")
RUG_B = hx("C4705A")
RUG_D = hx("783C2F")
RUG_ACC = hx("E2B78E")

BOOKS = [hx("9C4F45"), hx("4B5D68"), hx("5C7F7A"), hx("A97824"),
         hx("7E4032"), hx("748853"), hx("8A5B33"), hx("B85A4E"),
         hx("37464F"), hx("A55A43"), hx("C98F6C")]

BG = hx("241C17")


# ---------------------------------------------------------------- 画布

class Canvas:
    def __init__(self, w, h, bg=BG):
        self.w = w
        self.h = h
        self.buf = [[bg[0], bg[1], bg[2]] for _ in range(w * h)]

    def blend(self, x, y, c, a=1.0):
        if 0 <= x < self.w and 0 <= y < self.h:
            p = self.buf[y * self.w + x]
            p[0] = p[0] + (c[0] - p[0]) * a
            p[1] = p[1] + (c[1] - p[1]) * a
            p[2] = p[2] + (c[2] - p[2]) * a

    def add(self, x, y, c, a=1.0):
        if 0 <= x < self.w and 0 <= y < self.h:
            p = self.buf[y * self.w + x]
            p[0] = min(255, p[0] + c[0] * a)
            p[1] = min(255, p[1] + c[1] * a)
            p[2] = min(255, p[2] + c[2] * a)

    def poly(self, pts, c, a=1.0, additive=False, jitter=0.0):
        if len(pts) < 3:
            return
        n = len(pts)
        ys = [p[1] for p in pts]
        lo = max(0, int(math.floor(min(ys))))
        hi = min(self.h - 1, int(math.ceil(max(ys))))
        for row in range(lo, hi + 1):
            scan = row + 0.5
            xs = []
            for i in range(n):
                x0, y0 = pts[i]
                x1, y1 = pts[(i + 1) % n]
                if y0 == y1:
                    continue
                if (y0 <= scan < y1) or (y1 <= scan < y0):
                    t = (scan - y0) / (y1 - y0)
                    xs.append(x0 + t * (x1 - x0))
            if len(xs) < 2:
                continue
            xs.sort()
            for i in range(0, len(xs) - 1, 2):
                a0 = max(0, int(math.ceil(xs[i])))
                b0 = min(self.w - 1, int(math.floor(xs[i + 1])))
                for x in range(a0, b0 + 1):
                    if jitter:
                        d = random.uniform(-jitter, jitter)
                        cc = (c[0] + d, c[1] + d, c[2] + d)
                    else:
                        cc = c
                    if additive:
                        self.add(x, row, cc, a)
                    else:
                        self.blend(x, row, cc, a)

    def dot(self, x, y, c, r=0, a=1.0, additive=False):
        x = int(round(x))
        y = int(round(y))
        for dy in range(-r, r + 1):
            for dx in range(-r, r + 1):
                if additive:
                    self.add(x + dx, y + dy, c, a)
                else:
                    self.blend(x + dx, y + dy, c, a)

    def to_image(self):
        from PIL import Image
        data = bytearray(self.w * self.h * 3)
        i = 0
        for p in self.buf:
            data[i] = 0 if p[0] < 0 else (255 if p[0] > 255 else int(p[0]))
            data[i + 1] = 0 if p[1] < 0 else (255 if p[1] > 255 else int(p[1]))
            data[i + 2] = 0 if p[2] < 0 else (255 if p[2] > 255 else int(p[2]))
            i += 3
        return Image.frombytes("RGB", (self.w, self.h), bytes(data))


class Cam:
    def __init__(self, ox, oy):
        self.ox = ox
        self.oy = oy

    def p(self, x, y, z=0.0):
        return ((x - y) * HALF_TW + self.ox,
                (x + y) * HALF_TH - z * ZH + self.oy)


# ---------------------------------------------------------------- 图元

def line3d(cv, cam, a, b, c, r=0, alpha=1.0, additive=False):
    ax, ay, az = a
    bx, by, bz = b
    steps = max(1, int(max(abs(bx - ax), abs(by - ay), abs(bz - az)) * 70))
    for i in range(steps + 1):
        t = i / steps
        px, py = cam.p(ax + (bx - ax) * t, ay + (by - ay) * t, az + (bz - az) * t)
        cv.dot(px, py, c, r, alpha, additive)


def quad(cam, a, b, c, d):
    return [cam.p(*a), cam.p(*b), cam.p(*c), cam.p(*d)]


def box(cv, cam, x0, y0, x1, y1, z0, z1, top, left, right, jitter=0.0):
    cv.poly([cam.p(x0, y0, z1), cam.p(x1, y0, z1),
             cam.p(x1, y1, z1), cam.p(x0, y1, z1)], top, jitter=jitter)
    cv.poly([cam.p(x0, y1, z0), cam.p(x1, y1, z0),
             cam.p(x1, y1, z1), cam.p(x0, y1, z1)], left, jitter=jitter)
    cv.poly([cam.p(x1, y0, z0), cam.p(x1, y1, z0),
             cam.p(x1, y1, z1), cam.p(x1, y0, z1)], right, jitter=jitter)


def diamond(cv, cam, cx, cy, rx, ry, z, c, a=1.0, additive=False):
    pts = []
    for i in range(44):
        t = 2 * math.pi * i / 44
        pts.append(cam.p(cx + rx * math.cos(t), cy + ry * math.sin(t), z))
    cv.poly(pts, c, a, additive)


def arch_width(z, halfw, z_spring, arch):
    if z <= z_spring:
        return halfw
    d = (z - z_spring) / arch
    if d >= 1.0:
        return 0.0
    return halfw * math.sqrt(max(0.0, 1.0 - d * d))


def arch_fill(cv, cam, plane, center, halfw, z0, z_spring, arch, color_fn,
              steps=52, jitter=0.0, alpha=1.0):
    """在墙面平面上填充「矩形 + 半圆拱」形状，按 z 分带。"""
    ztop = z_spring + arch
    for i in range(steps):
        za = z0 + (ztop - z0) * i / steps
        zb = z0 + (ztop - z0) * (i + 1) / steps
        wa = arch_width(za, halfw, z_spring, arch)
        wb = arch_width(zb, halfw, z_spring, arch)
        if wa <= 0.002 and wb <= 0.002:
            continue
        c = color_fn(i / max(1, steps - 1))
        if plane == "x":
            pts = [cam.p(0, center - wa, za), cam.p(0, center + wa, za),
                   cam.p(0, center + wb, zb), cam.p(0, center - wb, zb)]
        else:
            pts = [cam.p(center - wa, 0, za), cam.p(center + wa, 0, za),
                   cam.p(center + wb, 0, zb), cam.p(center - wb, 0, zb)]
        cv.poly(pts, c, alpha, jitter=jitter)


def arch_outline(cv, cam, plane, center, halfw, z0, z_spring, arch, c, alpha=0.9):
    pts = []
    n = 16
    for i in range(n + 1):
        th = math.pi * i / n
        pts.append((center + halfw * math.cos(th), z_spring + arch * math.sin(th)))
    pts.insert(0, (center + halfw, z0))
    pts.append((center - halfw, z0))
    for i in range(len(pts) - 1):
        y0, z0a = pts[i]
        y1, z1a = pts[i + 1]
        if plane == "x":
            line3d(cv, cam, (0, y0, z0a), (0, y1, z1a), c, 0, alpha)
        else:
            line3d(cv, cam, (y0, 0, z0a), (y1, 0, z1a), c, 0, alpha)


def cylinder(cv, cam, cx, cy, r, z0, z1, c_hi, c_lo, seg=20, top=None, r_top=None):
    """竖直圆柱：按屏幕左右方向做明暗，读起来比方块更像陶器。"""
    rt = r if r_top is None else r_top
    for i in range(seg):
        a0 = 2 * math.pi * i / seg
        a1 = 2 * math.pi * (i + 1) / seg
        am = (a0 + a1) * 0.5
        sx = (math.cos(am) - math.sin(am)) / math.sqrt(2.0)
        f = (1.0 - sx) * 0.5
        c = mix(c_lo, c_hi, f ** 1.15)
        cv.poly([cam.p(cx + r * math.cos(a0), cy + r * math.sin(a0), z0),
                 cam.p(cx + r * math.cos(a1), cy + r * math.sin(a1), z0),
                 cam.p(cx + rt * math.cos(a1), cy + rt * math.sin(a1), z1),
                 cam.p(cx + rt * math.cos(a0), cy + rt * math.sin(a0), z1)], c)
    pts = [cam.p(cx + rt * math.cos(2 * math.pi * i / seg),
                 cy + rt * math.sin(2 * math.pi * i / seg), z1) for i in range(seg)]
    cv.poly(pts, c_hi if top is None else top)


def dome(cv, cam, cx, cy, rx, ry, z0, h, c_lo, c_hi, steps=16, seg=22, squash=1.0):
    """半球/圆丘：用来画蜷起来的猫身、猫头这类圆润形体。"""
    for i in range(steps):
        t = i / (steps - 1)
        f = math.sqrt(max(0.0, 1.0 - t * t)) * squash
        z = z0 + h * t
        c = mix(c_lo, c_hi, t ** 0.85)
        pts = []
        for k in range(seg):
            th = 2 * math.pi * k / seg
            pts.append(cam.p(cx + rx * f * math.cos(th), cy + ry * f * math.sin(th), z))
        cv.poly(pts, c)


def leaf_blade(cv, cam, bx, by, bz, ang, ln, wd, c, droop=0.5):
    """一片叶子：从基部沿 ang 方向伸出，先上扬再下垂。"""
    dx, dy = math.cos(ang), math.sin(ang)
    px, py = -dy, dx
    pts = []
    n = 5
    for i in range(n + 1):
        t = i / n
        w = wd * math.sin(math.pi * min(1.0, t * 1.05))
        z = bz + ln * (0.75 * t - droop * t * t)
        pts.append(cam.p(bx + dx * ln * t + px * w, by + dy * ln * t + py * w, z))
    for i in range(n, -1, -1):
        t = i / n
        w = wd * math.sin(math.pi * min(1.0, t * 1.05))
        z = bz + ln * (0.75 * t - droop * t * t)
        pts.append(cam.p(bx + dx * ln * t - px * w, by + dy * ln * t - py * w, z))
    cv.poly(pts, c)
    # 主脉
    line3d(cv, cam, (bx, by, bz),
           (bx + dx * ln, by + dy * ln, bz + ln * (0.75 - droop)), shade(c, 0.76), 0, 0.5)


# ---------------------------------------------------------------- 场景

ROOM_W = 6.6
ROOM_D = 5.6
WALL_H = 2.18


def floor_color(x, y):
    t = (math.sin(x * 1.15 + y * 0.4) + 1) * 0.5
    c = mix(FLOOR_A, FLOOR_C, t * 0.7)
    t2 = (math.sin(y * 2.1 - x * 0.55) + 1) * 0.5
    return mix(c, FLOOR_B, t2 * 0.32)


def draw_floor(cv, cam):
    planks = 26
    for j in range(planks):
        y0 = ROOM_D * j / planks
        y1 = ROOM_D * (j + 1) / planks
        cuts = [0.0]
        for _ in range(random.randint(1, 3)):
            cuts.append(random.uniform(0.7, ROOM_W - 0.7))
        cuts.append(ROOM_W)
        cuts.sort()
        for k in range(len(cuts) - 1):
            xa, xb = cuts[k], cuts[k + 1]
            base = floor_color((xa + xb) * 0.5, (y0 + y1) * 0.5)
            base = shade(base, random.uniform(0.95, 1.05))
            cv.poly(quad(cam, (xa, y0, 0), (xb, y0, 0), (xb, y1, 0), (xa, y1, 0)),
                    base, jitter=2.6)
            line3d(cv, cam, (xa, y0, 0), (xb, y0, 0), FLOOR_SEAM, 0, 0.38)
            if xa > 0.01:
                line3d(cv, cam, (xa, y0, 0), (xa, y1, 0), FLOOR_SEAM, 0, 0.34)
        line3d(cv, cam, (0, y1, 0), (ROOM_W, y1, 0), FLOOR_SEAM, 0, 0.3)


def draw_floor_ao(cv, cam):
    for i in range(10):
        t = i / 10.0
        w = 0.04 + t * 0.40
        a = 0.26 * (1 - t) ** 1.7
        cv.poly(quad(cam, (0, 0, 0), (ROOM_W, 0, 0),
                     (ROOM_W, w, 0), (0, w, 0)), (56, 38, 26), a)
        cv.poly(quad(cam, (0, 0, 0), (0, ROOM_D, 0),
                     (w, ROOM_D, 0), (w, 0, 0)), (56, 38, 26), a)
    # 靠后整体压暗
    for i in range(14):
        t = i / 14.0
        a = 0.045 * (1 - t)
        cv.poly(quad(cam, (0, 0, 0), (ROOM_W, 0, 0),
                     (ROOM_W, ROOM_D * t, 0), (0, ROOM_D * t, 0)), (44, 28, 18), a)


def draw_wall(cv, cam, axis, a0, a1, z0, z1, mul=1.0, tint=(0.0, 0.0, 0.0)):
    steps = 76
    for i in range(steps):
        t0 = i / steps
        t1 = (i + 1) / steps
        za = z0 + (z1 - z0) * t0
        zb = z0 + (z1 - z0) * t1
        zt = (t0 + t1) * 0.5
        if zt < 0.14:
            c = mix(shade(WALL_LO, 0.88), WALL_MID, zt / 0.14)
        elif zt < 0.55:
            c = mix(WALL_MID, WALL_HI, (zt - 0.14) / 0.41)
        else:
            c = mix(WALL_HI, mix(WALL_MID, WALL_LO, 0.42), (zt - 0.55) / 0.45)
        c = (c[0] * mul + tint[0], c[1] * mul + tint[1], c[2] * mul + tint[2])
        if axis == "x":
            pts = [cam.p(0, a0, za), cam.p(0, a1, za),
                   cam.p(0, a1, zb), cam.p(0, a0, zb)]
        else:
            pts = [cam.p(a0, 0, za), cam.p(a1, 0, za),
                   cam.p(a1, 0, zb), cam.p(a0, 0, zb)]
        cv.poly(pts, c, jitter=2.0)


def draw_wall_corner_shade(cv, cam):
    """两面墙相交的墙角压暗，让空间有纵深。"""
    for i in range(20):
        t = i / 20.0
        w = 0.03 + t * 1.15
        a = 0.13 * (1 - t) ** 1.5
        cv.poly(quad(cam, (0, 0, 0), (0, w, 0), (0, w, WALL_H), (0, 0, WALL_H)),
                (64, 46, 32), a)
        cv.poly(quad(cam, (0, 0, 0), (w, 0, 0), (w, 0, WALL_H), (0, 0, WALL_H)),
                (64, 46, 32), a)


def draw_skirting(cv, cam):
    h = 0.12
    box(cv, cam, -0.02, 0.0, ROOM_W, 0.05, 0.0, h, WOOD, WOOD_M, WOOD_D)
    box(cv, cam, 0.0, 0.0, 0.05, ROOM_D, 0.0, h, WOOD, WOOD_M, WOOD_D)


def blit_arch_x(dst, src, cam, center, halfw, z0, z_spring, arch):
    """把 src 中落在 x=0 平面上拱形区域内的像素贴到 dst。"""
    ox, oy = cam.ox, cam.oy
    for sy in range(dst.h):
        for sx in range(dst.w):
            y = (ox - sx) / HALF_TW
            z = (y * HALF_TH + oy - sy) / ZH
            if z < z0 or z > z_spring + arch:
                continue
            if abs(y - center) > arch_width(z, halfw, z_spring, arch):
                continue
            i = sy * dst.w + sx
            dst.buf[i] = list(src.buf[i])


def draw_window(cv, cam):
    cy = 4.20
    halfw = 0.86
    z0 = 1.00
    z_spring = 1.62
    arch = 0.42

    # 窗框（外圈木质 + 内圈深色压边）
    arch_fill(cv, cam, "x", cy, halfw + 0.11, z0 - 0.11, z_spring, arch + 0.11,
              lambda t: WOOD_M, steps=44, jitter=1.6)
    arch_fill(cv, cam, "x", cy, halfw + 0.05, z0 - 0.05, z_spring, arch + 0.05,
              lambda t: WOOD_D, steps=40)

    # 窗外景致：先画到临时画布，再按拱形裁切贴回，避免溢出墙面
    sky = Canvas(cv.w, cv.h, (0, 0, 0))
    zlo = z0 - 0.25
    zhi = z_spring + arch + 0.25
    steps = 48
    for i in range(steps):
        za = zlo + (zhi - zlo) * i / steps
        zb = zlo + (zhi - zlo) * (i + 1) / steps
        c = mix(SKY_LO, SKY_HI, (i / (steps - 1)) ** 0.72)
        sky.poly([cam.p(0, cy - halfw - 0.3, za), cam.p(0, cy + halfw + 0.3, za),
                  cam.p(0, cy + halfw + 0.3, zb), cam.p(0, cy - halfw - 0.3, zb)],
                 c, jitter=1.2)
    # 地平线暖光
    for i in range(8):
        t = i / 7.0
        zz = 1.00 + t * 0.26
        sky.poly([cam.p(0, cy - halfw - 0.2, zz), cam.p(0, cy + halfw + 0.2, zz),
                  cam.p(0, cy + halfw + 0.2, zz + 0.05), cam.p(0, cy - halfw - 0.2, zz + 0.05)],
                 mix(hx("F8E6BE"), hx("EDCB92"), t), 0.5)
    # 远山
    for (hy, hw, hh, hc) in [(cy - 0.48, 0.60, 0.30, hx("A8BC86")),
                             (cy + 0.36, 0.52, 0.24, hx("93A972")),
                             (cy + 0.04, 0.42, 0.16, hx("7E9660"))]:
        pts = []
        for i in range(14):
            th = math.pi * i / 13
            pts.append((hy + hw * math.cos(th), 1.00 + hh * math.sin(th)))
        pts.append((hy + hw, 1.00))
        pts.append((hy - hw, 1.00))
        sky.poly([cam.p(0, y, z) for (y, z) in pts], hc, 0.95, jitter=2.0)
    # 近处小树
    ty = cy + 0.66
    line3d(sky, cam, (0, ty, 1.00), (0, ty, 1.44), hx("6B4A2E"), 0, 1.0)
    for (oy, oz, orr, oc) in [(ty - 0.04, 1.54, 0.19, hx("6E8C4E")),
                              (ty + 0.13, 1.48, 0.14, hx("82A05C")),
                              (ty + 0.01, 1.64, 0.14, hx("95B46A"))]:
        pts = []
        for i in range(16):
            th = 2 * math.pi * i / 16
            pts.append((oy + orr * math.cos(th) * 1.05, oz + orr * math.sin(th) * 0.85))
        sky.poly([cam.p(0, y, z) for (y, z) in pts], oc, 0.95, jitter=2.4)
    # 顶部过曝
    for i in range(6):
        t = i / 5.0
        zz = z_spring + arch * 0.30 + t * arch * 0.5
        sky.poly([cam.p(0, cy - halfw, zz), cam.p(0, cy + halfw, zz),
                  cam.p(0, cy + halfw, zz + 0.07), cam.p(0, cy - halfw, zz + 0.07)],
                 (255, 250, 232), 0.12, True)

    blit_arch_x(cv, sky, cam, cy, halfw, z0, z_spring, arch)

    # 玻璃斜向高光
    for i in range(3):
        t = i / 3.0
        cv.poly([cam.p(0, cy - 0.72 + t * 0.36, z0 + 0.12),
                 cam.p(0, cy - 0.56 + t * 0.36, z0 + 0.12),
                 cam.p(0, cy + 0.18 + t * 0.36, z_spring + arch * 0.86),
                 cam.p(0, cy + 0.02 + t * 0.36, z_spring + arch * 0.86)],
                (255, 255, 255), 0.045, True)

    # 竖梃 + 横梃
    line3d(cv, cam, (0, cy, z0), (0, cy, z_spring + arch * 0.95), WOOD_M, 0, 1.0)
    line3d(cv, cam, (0, cy - halfw, z_spring), (0, cy + halfw, z_spring), WOOD_M, 0, 1.0)
    arch_outline(cv, cam, "x", cy, halfw, z0, z_spring, arch, WOOD_D, 0.85)

    # 窗台
    box(cv, cam, 0.0, cy - halfw - 0.14, 0.17, cy + halfw + 0.14, z0 - 0.09, z0,
        WOOD_HI, WOOD, WOOD_M)
    # 窗台上的一小盆花
    px = 0.08
    box(cv, cam, px - 0.06, cy - 0.42, px + 0.06, cy - 0.30, z0, z0 + 0.12,
        POT, POT_D, hx("7E3F20"))
    random.seed(61)
    for i in range(6):
        a = random.uniform(0, 2 * math.pi)
        rr = random.uniform(0.04, 0.10)
        pts = []
        for k in range(9):
            th = 2 * math.pi * k / 9
            pts.append(cam.p(px + rr * math.cos(th) * 0.8,
                             cy - 0.36 + rr * math.sin(th) * 0.8,
                             z0 + 0.12 + 0.10 + rr * 0.5 * math.sin(th)))
        cv.poly(pts, mix(LEAF, LEAF_HI, random.random()))


def draw_clock(cv, cam):
    cy, cz, r = 1.42, 1.50, 0.26
    for (rr, c) in [(r, WOOD_M), (r * 0.80, LINEN)]:
        pts = []
        for i in range(24):
            th = 2 * math.pi * i / 24
            pts.append(cam.p(0, cy + rr * math.cos(th), cz + rr * math.sin(th)))
        cv.poly(pts, c)
    line3d(cv, cam, (0, cy, cz), (0, cy, cz + r * 0.56), WOOD_X, 0, 1.0)
    line3d(cv, cam, (0, cy, cz), (0, cy + r * 0.38, cz + r * 0.14), WOOD_X, 0, 1.0)


def draw_wall_shelf(cv, cam):
    y0, y1 = 2.20, 3.02
    z = 1.34
    box(cv, cam, 0.0, y0, 0.22, y1, z, z + 0.055, WOOD_L, WOOD, WOOD_M)
    # 支架
    box(cv, cam, 0.0, y0 + 0.04, 0.18, y0 + 0.10, z - 0.14, z, WOOD_M, WOOD_D, WOOD_X)
    box(cv, cam, 0.0, y1 - 0.10, 0.18, y1 - 0.04, z - 0.14, z, WOOD_M, WOOD_D, WOOD_X)
    # 陶罐三只
    random.seed(71)
    for i in range(3):
        jx = y0 + 0.16 + i * 0.26
        h = random.uniform(0.14, 0.24)
        c = random.choice([hx("C98F6C"), hx("7E9C93"), hx("C4703F")])
        box(cv, cam, 0.02, jx - 0.07, 0.18, jx + 0.07, z + 0.055, z + 0.055 + h,
            shade(c, 1.1), c, shade(c, 0.74))
    # 一只小书
    box(cv, cam, 0.03, y1 - 0.26, 0.18, y1 - 0.08, z + 0.055, z + 0.12,
        hx("A55A43"), hx("9C4F45"), hx("7E4032"))


def draw_picture(cv, cam):
    x0, x1 = 0.46, 1.52
    z0, z1 = 1.40, 2.00
    box(cv, cam, x0, 0.0, x1, 0.05, z0, z1, WOOD, WOOD_M, WOOD_D)
    cv.poly([cam.p(x0 + 0.07, 0.053, z0 + 0.07), cam.p(x1 - 0.07, 0.053, z0 + 0.07),
             cam.p(x1 - 0.07, 0.053, z1 - 0.07), cam.p(x0 + 0.07, 0.053, z1 - 0.07)],
            hx("EBDEC6"), jitter=1.4)
    # 画面：落日与远山
    for i in range(10):
        t = i / 9.0
        cv.poly([cam.p(x0 + 0.11, 0.056, z0 + 0.09 + t * 0.26),
                 cam.p(x1 - 0.11, 0.056, z0 + 0.09 + t * 0.26),
                 cam.p(x1 - 0.11, 0.056, z0 + 0.12 + t * 0.26),
                 cam.p(x0 + 0.11, 0.056, z0 + 0.12 + t * 0.26)],
                mix(hx("EFC489"), hx("D08A62"), t), 0.92)
    pts = []
    for i in range(16):
        th = 2 * math.pi * i / 16
        pts.append(cam.p(0.99 + 0.10 * math.cos(th), 0.057, 1.66 + 0.10 * math.sin(th)))
    cv.poly(pts, hx("F8DF95"))


def draw_door(cv, cam):
    """右墙上的房门：门洞、门框、门板、把手、门槛、门缝漏光。"""
    x0, x1 = 1.66, 2.50          # 门洞
    z1 = 1.85
    fx0, fx1 = 1.58, 2.58        # 门框外沿
    fd = 0.10                    # 门框出墙深度

    # 门洞里的暗部
    cv.poly([cam.p(x0, 0.0, 0.0), cam.p(x1, 0.0, 0.0),
             cam.p(x1, 0.0, z1), cam.p(x0, 0.0, z1)], hx("241710"))

    # 门板
    px0, px1 = x0 + 0.02, x1 - 0.02
    box(cv, cam, px0, 0.02, px1, 0.055, 0.0, z1 - 0.02,
        WOOD, WOOD_M, WOOD_D, jitter=1.2)
    # 竖板缝
    for i in range(1, 4):
        xx = px0 + (px1 - px0) * i / 4
        line3d(cv, cam, (xx, 0.056, 0.02), (xx, 0.056, z1 - 0.03), WOOD_D, 0, 0.32)

    # 上下两块凹板
    for (za, zb) in [(0.16, 0.74), (0.98, 1.64)]:
        cv.poly([cam.p(px0 + 0.09, 0.057, za), cam.p(px1 - 0.09, 0.057, za),
                 cam.p(px1 - 0.09, 0.057, zb), cam.p(px0 + 0.09, 0.057, zb)],
                shade(WOOD_M, 0.90))
        line3d(cv, cam, (px0 + 0.09, 0.058, zb), (px1 - 0.09, 0.058, zb), WOOD_HI, 0, 0.30)
        line3d(cv, cam, (px0 + 0.09, 0.058, za), (px1 - 0.09, 0.058, za), WOOD_X, 0, 0.65)
        line3d(cv, cam, (px0 + 0.09, 0.058, za), (px0 + 0.09, 0.058, zb), WOOD_X, 0, 0.45)
        line3d(cv, cam, (px1 - 0.09, 0.058, za), (px1 - 0.09, 0.058, zb), WOOD_HI, 0, 0.28)

    # 门把手
    box(cv, cam, 2.34, 0.056, 2.43, 0.115, 0.88, 0.97,
        hx("EBCE84"), hx("C9A24E"), hx("9C7A32"))
    cv.dot(*cam.p(2.385, 0.118, 0.925), hx("FFF0BC"), 0)

    # 门框
    box(cv, cam, fx0, 0.0, x0, fd, 0.0, z1 + 0.08, WOOD_L, WOOD, WOOD_M)
    box(cv, cam, x1, 0.0, fx1, fd, 0.0, z1 + 0.08, WOOD_L, WOOD, WOOD_M)
    box(cv, cam, fx0, 0.0, fx1, fd, z1, z1 + 0.10, WOOD_L, WOOD, WOOD_M)
    # 框内沿压深，做出门洞厚度
    line3d(cv, cam, (x0, fd, 0.0), (x0, fd, z1), WOOD_X, 0, 0.55)
    line3d(cv, cam, (x1, fd, 0.0), (x1, fd, z1), WOOD_X, 0, 0.55)
    line3d(cv, cam, (x0, fd, z1), (x1, fd, z1), WOOD_X, 0, 0.55)

    # 门槛
    box(cv, cam, fx0, 0.0, fx1, 0.17, 0.0, 0.035, WOOD_L, WOOD, WOOD_M)

    # 门缝漏光（外面走廊的光）
    for i in range(3):
        zz = 0.008 + i * 0.011
        line3d(cv, cam, (x0 + 0.02, 0.056, zz), (x1 - 0.02, 0.056, zz),
               (255, 212, 146), 0, 0.38 - i * 0.11, True)
    # 门前地面的光斑
    for i in range(4):
        t = i / 3.0
        cv.poly([cam.p(x0 - 0.04, 0.10, 0.004 + i * 0.001),
                 cam.p(x1 + 0.04, 0.10, 0.004 + i * 0.001),
                 cam.p(x1 + 0.04, 0.72 + t * 0.10, 0.004 + i * 0.001),
                 cam.p(x0 - 0.04, 0.72 + t * 0.10, 0.004 + i * 0.001)],
                (255, 208, 146), 0.022, True)


def draw_doormat(cv, cam):
    x0, x1 = 1.74, 2.40
    y0, y1 = 0.16, 0.74
    cv.poly([cam.p(x0, y0, 0.004), cam.p(x1, y0, 0.004),
             cam.p(x1, y1, 0.004), cam.p(x0, y1, 0.004)], hx("6B4A34"))
    cv.poly([cam.p(x0 + 0.05, y0 + 0.05, 0.005), cam.p(x1 - 0.05, y0 + 0.05, 0.005),
             cam.p(x1 - 0.05, y1 - 0.05, 0.005), cam.p(x0 + 0.05, y1 - 0.05, 0.005)],
            hx("8A6547"))
    for i in range(1, 5):
        yy = y0 + 0.05 + (y1 - y0 - 0.10) * i / 5
        line3d(cv, cam, (x0 + 0.05, yy, 0.006), (x1 - 0.05, yy, 0.006),
               hx("5E402C"), 0, 0.45)


def draw_fireplace(cv, cam):
    cx = 3.78
    halfw = 0.96
    z_top = 1.74

    box(cv, cam, cx - halfw, 0.0, cx + halfw, 0.28, 0.0, z_top,
        STONE, STONE_D, STONE_X, jitter=2.6)

    random.seed(7)
    rows = 12
    for r in range(rows):
        za = z_top * r / rows
        zb = z_top * (r + 1) / rows
        x = cx - halfw
        while x < cx + halfw - 0.02:
            w = random.uniform(0.18, 0.34)
            xb = min(x + w, cx + halfw)
            c = shade(STONE, random.uniform(0.88, 1.10))
            cv.poly([cam.p(x, 0.28, za), cam.p(xb, 0.28, za),
                     cam.p(xb, 0.28, zb), cam.p(x, 0.28, zb)], c, jitter=3.4)
            line3d(cv, cam, (x, 0.28, za), (xb, 0.28, za), MORTAR, 0, 0.62)
            line3d(cv, cam, (xb, 0.28, za), (xb, 0.28, zb), MORTAR, 0, 0.45)
            x = xb
        line3d(cv, cam, (cx - halfw, 0.28, zb), (cx + halfw, 0.28, zb),
               shade(STONE, 1.10), 0, 0.32)

    # 炉膛
    arch_fill(cv, cam, "y", cx, 0.50, 0.18, 0.72, 0.34,
              lambda t: hx("2A1C14"), steps=34)
    arch_fill(cv, cam, "y", cx, 0.44, 0.22, 0.72, 0.30,
              lambda t: hx("150E09"), steps=30)
    # 炭床
    cv.poly([cam.p(cx - 0.44, 0.281, 0.18), cam.p(cx + 0.44, 0.281, 0.18),
             cam.p(cx + 0.40, 0.281, 0.27), cam.p(cx - 0.40, 0.281, 0.27)],
            hx("3A1A10"))
    # 柴
    box(cv, cam, cx - 0.32, 0.281, cx + 0.02, 0.35, 0.18, 0.25,
        WOOD_X, hx("2A1A12"), hx("1E120C"))
    box(cv, cam, cx - 0.04, 0.281, cx + 0.30, 0.35, 0.19, 0.26,
        hx("4A2A16"), hx("2A1A12"), hx("1E120C"))
    # 火焰
    flames = [(cx - 0.16, 0.26, 0.30, FIRE_LO),
              (cx + 0.14, 0.25, 0.26, FIRE_LO),
              (cx - 0.01, 0.27, 0.48, FIRE_MID),
              (cx + 0.05, 0.27, 0.38, FIRE_HI),
              (cx - 0.05, 0.28, 0.24, FIRE_CORE)]
    for (fx, fz, fh, fc) in flames:
        pts = [(fx - 0.10, fz), (fx + 0.10, fz),
               (fx + 0.045, fz + fh * 0.55), (fx, fz + fh), (fx - 0.055, fz + fh * 0.5)]
        cv.poly([cam.p(x, 0.282, z) for (x, z) in pts], fc)
    # 熏黑
    for i in range(10):
        t = i / 9.0
        a = 0.42 * (1 - t) ** 1.3
        za = 0.95 + t * 0.40
        cv.poly([cam.p(cx - 0.48, 0.283, za), cam.p(cx + 0.48, 0.283, za),
                 cam.p(cx + 0.48, 0.283, za + 0.05), cam.p(cx - 0.48, 0.283, za + 0.05)],
                hx("180F07"), a)
    arch_outline(cv, cam, "y", cx, 0.50, 0.18, 0.72, 0.34, STONE_HI, 0.9)

    # 壁炉架
    box(cv, cam, cx - halfw - 0.09, 0.0, cx + halfw + 0.09, 0.44, z_top, z_top + 0.13,
        WOOD_L, WOOD, WOOD_M)
    cv.poly([cam.p(cx - halfw - 0.09, 0.44, z_top - 0.09),
             cam.p(cx + halfw + 0.09, 0.44, z_top - 0.09),
             cam.p(cx + halfw + 0.09, 0.44, z_top),
             cam.p(cx - halfw - 0.09, 0.44, z_top)], hx("2A1A10"), 0.32)

    # 架上：两支蜡烛 + 陶罐
    for (mx, mh) in [(cx - 0.66, 0.28), (cx - 0.46, 0.19)]:
        mz = z_top + 0.13
        box(cv, cam, mx - 0.042, 0.15, mx + 0.042, 0.24, mz, mz + mh,
            LINEN, LINEN_S, hx("C9B492"))
        p = cam.p(mx, 0.195, mz + mh + 0.05)
        cv.dot(p[0], p[1], FIRE_CORE, 0)
        cv.dot(p[0], p[1], FIRE_HI, 1, 0.5, True)
    box(cv, cam, cx + 0.40, 0.13, cx + 0.60, 0.33, z_top + 0.13, z_top + 0.37,
        POT, POT_D, hx("7E3F20"))


def draw_bookshelf(cv, cam):
    x0, x1 = 5.04, 6.30
    y0, y1 = 0.0, 0.76
    z1 = 1.72

    box(cv, cam, x0, y0, x1, y1, 0.0, z1, WOOD, WOOD_M, WOOD_D, jitter=1.8)
    box(cv, cam, x0 + 0.075, y0 + 0.05, x1 - 0.075, y1 - 0.02, 0.075, z1 - 0.075,
        hx("3A2210"), hx("4A2C18"), hx("2E1A0C"))

    shelves = 4
    for s in range(shelves):
        za = 0.095 + s * (z1 - 0.17) / shelves
        box(cv, cam, x0 + 0.075, y0 + 0.05, x1 - 0.075, y1 - 0.02, za, za + 0.045,
            WOOD_L, WOOD, WOOD_M)
        x = x0 + 0.12
        random.seed(20 + s)
        while x < x1 - 0.15:
            w = random.uniform(0.042, 0.078)
            h = random.uniform(0.18, 0.30)
            c = random.choice(BOOKS)
            if random.random() < 0.13:
                box(cv, cam, x, y1 - 0.19, min(x + 0.20, x1 - 0.11), y1 - 0.04,
                    za + 0.045, za + 0.095, c, shade(c, 0.82), shade(c, 0.66))
                x += 0.23
                continue
            box(cv, cam, x, y1 - 0.15, x + w, y1 - 0.03, za + 0.045, za + 0.045 + h,
                shade(c, 1.1), c, shade(c, 0.72))
            if random.random() < 0.45:
                line3d(cv, cam, (x + w * 0.5, y1 - 0.031, za + 0.045 + h * 0.70),
                       (x + w * 0.5, y1 - 0.031, za + 0.045 + h * 0.78),
                       hx("E8CFA8"), 0, 0.45)
            x += w + 0.010
        line3d(cv, cam, (x0 + 0.075, y1 - 0.02, za + 0.045),
               (x1 - 0.075, y1 - 0.02, za + 0.045), WOOD_HI, 0, 0.3)


# ---------------------------------------------------------------- 家具

def draw_bed(cv, cam):
    x0, x1 = 0.24, 1.54
    y0, y1 = 0.24, 2.58

    diamond(cv, cam, (x0 + x1) / 2 + 0.10, (y0 + y1) / 2 + 0.06,
            (x1 - x0) / 2 + 0.15, (y1 - y0) / 2 + 0.11, 0.0, (40, 26, 18), 0.18)

    for (lx, ly) in [(x0 + 0.06, y0 + 0.08), (x1 - 0.14, y0 + 0.08),
                     (x0 + 0.06, y1 - 0.16), (x1 - 0.14, y1 - 0.16)]:
        box(cv, cam, lx, ly, lx + 0.09, ly + 0.09, 0.0, 0.20, WOOD_M, WOOD_D, WOOD_X)
    box(cv, cam, x0, y0, x1, y1, 0.16, 0.38, WOOD_M, WOOD_D, WOOD_X)
    # 床头板
    box(cv, cam, x0, y0, x1, y0 + 0.15, 0.38, 0.98, WOOD, WOOD_M, WOOD_D)
    # 床头板顶饰条
    box(cv, cam, x0, y0, x1, y0 + 0.16, 0.98, 1.04, WOOD_L, WOOD, WOOD_M)
    # 床尾板
    box(cv, cam, x0, y1 - 0.11, x1, y1, 0.38, 0.62, WOOD, WOOD_M, WOOD_D)

    # 床垫
    box(cv, cam, x0 + 0.04, y0 + 0.17, x1 - 0.04, y1 - 0.13, 0.38, 0.56,
        LINEN, LINEN_S, hx("D5BF9B"))
    # 被子
    qy0 = y0 + 0.80
    box(cv, cam, x0 + 0.02, qy0, x1 - 0.02, y1 - 0.11, 0.42, 0.64,
        QUILT_L, QUILT, QUILT_D, jitter=1.2)
    # 纵向软褶（低对比，只做形体不铺花纹）
    for i in range(7):
        t = (i + 0.5) / 7.0
        xx = x0 + 0.02 + (x1 - x0 - 0.04) * t
        c = QUILT_D if i % 2 == 0 else mix(QUILT_L, LINEN, 0.30)
        line3d(cv, cam, (xx, qy0 + 0.04, 0.641), (xx, y1 - 0.13, 0.641), c, 0, 0.15)
    # 靠近翻边处压一道深褶
    line3d(cv, cam, (x0 + 0.02, qy0 + 0.06, 0.641), (x1 - 0.02, qy0 + 0.06, 0.641),
           QUILT_D, 0, 0.35)
    # 翻边
    box(cv, cam, x0 + 0.02, qy0 - 0.09, x1 - 0.02, qy0 + 0.02, 0.50, 0.66,
        LINEN, LINEN_S, hx("DCC8A6"))
    # 枕头
    box(cv, cam, x0 + 0.11, y0 + 0.20, x0 + 0.64, y0 + 0.54, 0.56, 0.73,
        LINEN, LINEN_S, hx("DCC8A6"))
    box(cv, cam, x1 - 0.64, y0 + 0.20, x1 - 0.11, y0 + 0.54, 0.56, 0.73,
        LINEN, LINEN_S, hx("DCC8A6"))
    # 枕头压痕
    for (px0, px1) in [(x0 + 0.11, x0 + 0.64), (x1 - 0.64, x1 - 0.11)]:
        line3d(cv, cam, (px0 + 0.04, y0 + 0.37, 0.731), (px1 - 0.04, y0 + 0.37, 0.731),
               hx("D2BC98"), 0, 0.6)
    # 床尾搭一条薄毯，只盖住靠窗那一半
    ty0, ty1 = y1 - 0.32, y1 - 0.12
    tx0, tx1 = x0 + 0.02, x0 + 0.86
    box(cv, cam, tx0, ty0, tx1, ty1, 0.64, 0.685,
        hx("8AA79C"), hx("6E8C82"), hx("506861"))
    cv.poly([cam.p(tx0, ty1, 0.685), cam.p(tx1, ty1, 0.685),
             cam.p(tx1, ty1, 0.60), cam.p(tx0, ty1, 0.60)], hx("6E8C82"))
    for i in range(4):
        t = (i + 0.5) / 4.0
        xx = tx0 + (tx1 - tx0) * t
        line3d(cv, cam, (xx, ty1 - 0.002, 0.685), (xx, ty1 - 0.002, 0.60),
               hx("506861"), 0, 0.45)
    # 毯边流苏
    for i in range(7):
        t = i / 6.0
        xx = tx0 + (tx1 - tx0) * t
        line3d(cv, cam, (xx, ty1 - 0.002, 0.60), (xx, ty1 + 0.02, 0.575),
               hx("A8C0B6"), 0, 0.7)


def draw_side_table(cv, cam):
    cx, cy = 1.80, 3.02
    diamond(cv, cam, cx + 0.06, cy + 0.05, 0.28, 0.28, 0.0, (40, 26, 18), 0.16)
    box(cv, cam, cx - 0.24, cy - 0.24, cx + 0.24, cy + 0.24, 0.46, 0.54,
        WOOD_L, WOOD, WOOD_M)
    for (lx, ly) in [(cx - 0.22, cy - 0.22), (cx + 0.14, cy - 0.22),
                     (cx - 0.22, cy + 0.14), (cx + 0.14, cy + 0.14)]:
        box(cv, cam, lx, ly, lx + 0.08, ly + 0.08, 0.0, 0.46, WOOD_M, WOOD_D, WOOD_X)
    # 桌上：书 + 杯子
    box(cv, cam, cx - 0.16, cy - 0.16, cx + 0.10, cy + 0.06, 0.54, 0.62,
        hx("A55A43"), hx("9C4F45"), hx("7E4032"))
    box(cv, cam, cx + 0.02, cy + 0.02, cx + 0.18, cy + 0.18, 0.54, 0.68,
        hx("F0E4CC"), hx("DCCCAE"), hx("C4B296"))


def draw_desk(cv, cam):
    x0, x1 = 0.14, 0.90
    y0, y1 = 3.14, 4.70
    zt = 0.92

    diamond(cv, cam, (x0 + x1) / 2 + 0.11, (y0 + y1) / 2 + 0.05,
            (x1 - x0) / 2 + 0.13, (y1 - y0) / 2 + 0.09, 0.0, (40, 26, 18), 0.18)

    for (lx, ly) in [(x0 + 0.05, y0 + 0.07), (x1 - 0.13, y0 + 0.07),
                     (x0 + 0.05, y1 - 0.15), (x1 - 0.13, y1 - 0.15)]:
        box(cv, cam, lx, ly, lx + 0.08, ly + 0.08, 0.0, zt - 0.07, WOOD_M, WOOD_D, WOOD_X)
    box(cv, cam, x0, y0, x1, y1, zt - 0.07, zt, WOOD_L, WOOD, WOOD_M, jitter=1.2)
    # 抽屉
    box(cv, cam, x0 + 0.07, y1 - 0.15, x1 - 0.09, y1, 0.42, zt - 0.09,
        WOOD, WOOD_M, WOOD_D)
    for i in range(2):
        za = 0.46 + i * 0.19
        box(cv, cam, x0 + 0.13, y1 - 0.145, x1 - 0.15, y1 - 0.12, za, za + 0.14,
            WOOD_L, WOOD, WOOD_M)
        hxx = (x0 + x1) / 2
        cv.poly([cam.p(hxx - 0.07, y1 - 0.115, za + 0.055),
                 cam.p(hxx + 0.07, y1 - 0.115, za + 0.055),
                 cam.p(hxx + 0.07, y1 - 0.115, za + 0.082),
                 cam.p(hxx - 0.07, y1 - 0.115, za + 0.082)], hx("D8C08A"))

    # 台灯
    lx, ly = 0.30, 3.50
    box(cv, cam, lx - 0.09, ly - 0.09, lx + 0.09, ly + 0.09, zt, zt + 0.035,
        WOOD_D, WOOD_X, hx("2A1A10"))
    box(cv, cam, lx - 0.016, ly - 0.016, lx + 0.016, ly + 0.016, zt + 0.035, zt + 0.30,
        hx("CBA55F"), hx("A8823F"), hx("8A6730"))
    ring_lo, ring_hi = [], []
    for i in range(14):
        th = 2 * math.pi * i / 14
        ring_lo.append(cam.p(lx + 0.19 * math.cos(th), ly + 0.19 * math.sin(th), zt + 0.30))
        ring_hi.append(cam.p(lx + 0.12 * math.cos(th), ly + 0.12 * math.sin(th), zt + 0.47))
    for i in range(14):
        j = (i + 1) % 14
        cv.poly([ring_lo[i], ring_lo[j], ring_hi[j], ring_hi[i]],
                hx("F6E3BC") if i % 2 else hx("E9CE9C"))
    cv.poly(ring_hi, hx("FFF0CC"))

    # 摊开的书
    cv.poly([cam.p(0.42, 3.86, zt + 0.004), cam.p(0.80, 3.86, zt + 0.004),
             cam.p(0.80, 4.30, zt + 0.004), cam.p(0.42, 4.30, zt + 0.004)], LINEN)
    line3d(cv, cam, (0.61, 3.86, zt + 0.005), (0.61, 4.30, zt + 0.005), hx("C9B492"), 0, 0.9)
    for i in range(5):
        yy = 3.94 + i * 0.068
        line3d(cv, cam, (0.46, yy, zt + 0.006), (0.58, yy, zt + 0.006), hx("B8A489"), 0, 0.55)
        line3d(cv, cam, (0.65, yy, zt + 0.006), (0.77, yy, zt + 0.006), hx("B8A489"), 0, 0.55)

    # 马克杯
    mx, my = 0.40, 4.52
    cylinder(cv, cam, mx, my, 0.068, zt, zt + 0.15, hx("F4EAD6"), hx("C4B296"), seg=18,
             top=hx("5A3A22"))

    # 小盆栽
    px, py = 0.70, 3.30
    box(cv, cam, px - 0.07, py - 0.07, px + 0.07, py + 0.07, zt, zt + 0.13,
        POT, POT_D, hx("7E3F20"))
    random.seed(31)
    for i in range(6):
        a = random.uniform(0, 2 * math.pi)
        rr = random.uniform(0.05, 0.13)
        pts = []
        for k in range(9):
            th = 2 * math.pi * k / 9
            pts.append(cam.p(px + rr * math.cos(th) * 0.9 + math.cos(a) * 0.04,
                             py + rr * math.sin(th) * 0.9 + math.sin(a) * 0.04,
                             zt + 0.13 + 0.16 + rr * 0.4 * math.sin(th)))
        cv.poly(pts, mix(LEAF, LEAF_HI, random.random()))


def draw_chair(cv, cam):
    cx, cy = 1.30, 3.86
    s = 0.40
    x0, x1 = cx - s / 2, cx + s / 2
    y0, y1 = cy - s / 2, cy + s / 2
    diamond(cv, cam, cx + 0.09, cy + 0.07, 0.31, 0.31, 0.0, (40, 26, 18), 0.16)
    for (lx, ly) in [(x0, y0), (x1 - 0.065, y0), (x0, y1 - 0.065), (x1 - 0.065, y1 - 0.065)]:
        box(cv, cam, lx, ly, lx + 0.065, ly + 0.065, 0.0, 0.40, WOOD_M, WOOD_D, WOOD_X)
    box(cv, cam, x0, y0, x1, y1, 0.40, 0.47, WOOD_L, WOOD, WOOD_M)
    # 坐垫
    box(cv, cam, x0 + 0.03, y0 + 0.03, x1 - 0.03, y1 - 0.03, 0.47, 0.52,
        QUILT_L, QUILT, QUILT_D)
    # 靠背
    box(cv, cam, x1 - 0.09, y0, x1, y1, 0.47, 0.94, WOOD, WOOD_M, WOOD_D)
    box(cv, cam, x1 - 0.065, y0 + 0.05, x1 - 0.015, y1 - 0.05, 0.55, 0.87,
        QUILT, QUILT_D, hx("8E4130"))


def draw_plant(cv, cam):
    cx, cy = 5.72, 2.94
    diamond(cv, cam, cx + 0.10, cy + 0.06, 0.32, 0.32, 0.0, (40, 26, 18), 0.18)
    # 陶盆
    cylinder(cv, cam, cx, cy, 0.24, 0.0, 0.42, POT, hx("7E3F1E"), seg=22, r_top=0.27)
    cylinder(cv, cam, cx, cy, 0.285, 0.42, 0.50, shade(POT, 1.08), hx("83431F"),
             seg=22, top=hx("33200F"))
    # 叶片
    random.seed(41)
    for i in range(13):
        a = 2 * math.pi * i / 13 + random.uniform(-0.22, 0.22)
        bz = 0.50 + random.uniform(0.0, 0.26)
        ln = random.uniform(0.34, 0.52)
        wd = random.uniform(0.055, 0.085)
        c = random.choice([LEAF, LEAF_HI, LEAF_D, mix(LEAF, LEAF_HI, 0.45)])
        leaf_blade(cv, cam, cx, cy, bz, a, ln, wd, c, droop=random.uniform(0.35, 0.62))
    # 中心新芽
    for i in range(4):
        a = 2 * math.pi * i / 4 + 0.4
        leaf_blade(cv, cam, cx, cy, 0.62, a, 0.26, 0.045, LEAF_HI, droop=0.2)


def draw_character(cv, cam):
    cx, cy = 4.32, 3.52
    diamond(cv, cam, cx + 0.09, cy + 0.07, 0.24, 0.24, 0.0, (40, 26, 18), 0.24)

    # 鞋
    box(cv, cam, cx - 0.15, cy - 0.10, cx - 0.01, cy + 0.05, 0.0, 0.09,
        hx("3E2C1E"), hx("2C1F14"), hx("1E140C"))
    box(cv, cam, cx + 0.01, cy - 0.10, cx + 0.15, cy + 0.05, 0.0, 0.09,
        hx("3E2C1E"), hx("2C1F14"), hx("1E140C"))
    # 腿
    box(cv, cam, cx - 0.14, cy - 0.08, cx - 0.01, cy + 0.04, 0.09, 0.52,
        PANTS, PANTS_D, hx("2A3540"))
    box(cv, cam, cx + 0.01, cy - 0.08, cx + 0.14, cy + 0.04, 0.09, 0.52,
        PANTS, PANTS_D, hx("2A3540"))
    # 躯干（开衫）
    box(cv, cam, cx - 0.18, cy - 0.11, cx + 0.18, cy + 0.06, 0.52, 1.00,
        SHIRT, SHIRT_D, SHIRT_X)
    # 前襟
    box(cv, cam, cx - 0.032, cy + 0.045, cx + 0.032, cy + 0.075, 0.55, 0.98,
        LINEN, LINEN_S, hx("DCC8A6"))
    for bz in (0.62, 0.74, 0.86):
        p = cam.p(cx, cy + 0.077, bz)
        cv.dot(p[0], p[1], hx("8A6A44"), 0)
    # 领子
    box(cv, cam, cx - 0.11, cy - 0.115, cx + 0.11, cy + 0.07, 0.96, 1.03,
        LINEN, LINEN_S, hx("DCC8A6"))
    # 手臂
    box(cv, cam, cx - 0.255, cy - 0.085, cx - 0.175, cy + 0.025, 0.54, 0.95,
        SHIRT_D, SHIRT_X, shade(SHIRT_X, 0.82))
    box(cv, cam, cx + 0.175, cy - 0.085, cx + 0.255, cy + 0.025, 0.54, 0.95,
        SHIRT_D, SHIRT_X, shade(SHIRT_X, 0.82))
    # 袖口
    box(cv, cam, cx - 0.258, cy - 0.088, cx - 0.172, cy + 0.028, 0.54, 0.585,
        shade(SHIRT_X, 0.9), shade(SHIRT_X, 0.72), shade(SHIRT_X, 0.6))
    box(cv, cam, cx + 0.172, cy - 0.088, cx + 0.258, cy + 0.028, 0.54, 0.585,
        shade(SHIRT_X, 0.9), shade(SHIRT_X, 0.72), shade(SHIRT_X, 0.6))
    # 手
    box(cv, cam, cx - 0.252, cy - 0.082, cx - 0.178, cy + 0.022, 0.44, 0.55,
        SKIN, SKIN_S, hx("B07A58"))
    box(cv, cam, cx + 0.178, cy - 0.082, cx + 0.252, cy + 0.022, 0.44, 0.55,
        SKIN, SKIN_S, hx("B07A58"))
    # 脖子
    box(cv, cam, cx - 0.045, cy - 0.04, cx + 0.045, cy + 0.03, 1.02, 1.08,
        SKIN, SKIN_S, hx("B07A58"))
    # 头
    box(cv, cam, cx - 0.125, cy - 0.10, cx + 0.125, cy + 0.09, 1.08, 1.34,
        SKIN, SKIN_S, hx("B07A58"))
    # 后脑与头顶的头发（在后侧，不遮脸）
    box(cv, cam, cx - 0.136, cy - 0.112, cx + 0.136, cy - 0.012, 1.05, 1.37,
        HAIR_HI, HAIR, hx("33231A"))
    box(cv, cam, cx - 0.136, cy - 0.112, cx + 0.136, cy + 0.092, 1.34, 1.44,
        HAIR_HI, HAIR, hx("33231A"))
    # 额前碎发
    box(cv, cam, cx - 0.136, cy + 0.052, cx + 0.136, cy + 0.092, 1.27, 1.35,
        HAIR, shade(HAIR, 0.84), hx("33231A"))
    # 眼睛
    for ex in (-0.058, 0.050):
        p = cam.p(cx + ex, cy + 0.092, 1.205)
        cv.dot(p[0], p[1], hx("2A1E16"), 0)
    # 嘴
    p = cam.p(cx - 0.005, cy + 0.092, 1.135)
    cv.dot(p[0], p[1], hx("B0765A"), 0, 0.85)
    # 腮红
    for ex in (-0.095, 0.085):
        p = cam.p(cx + ex, cy + 0.092, 1.165)
        cv.dot(p[0], p[1], hx("D98B72"), 0, 0.45)


def draw_cat(cv, cam):
    cx, cy = 3.06, 4.40
    # 尾巴：先画，绕在身体外侧
    for i in range(30):
        t = i / 29.0
        a = math.pi * 0.55 - t * math.pi * 1.15
        rr = 0.36 + math.sin(t * math.pi) * 0.04
        tx = cx + rr * math.cos(a)
        ty = cy + rr * math.sin(a) * 0.90
        tz = 0.03 + math.sin(t * math.pi) * 0.035
        cv.dot(*cam.p(tx, ty, tz), CAT_B, 1)
    a = math.pi * 0.55 - math.pi * 1.15
    p = cam.p(cx + 0.36 * math.cos(a), cy + 0.36 * math.sin(a) * 0.90, 0.03)
    cv.dot(p[0], p[1], mix(CAT_B, CAT_W, 0.5), 1)

    # 后臀
    dome(cv, cam, cx + 0.03, cy - 0.03, 0.25, 0.22, 0.02, 0.27,
         CAT_B, CAT_A, steps=15, seg=24)
    # 前胸（略向前倾，让坐姿成立）
    box(cv, cam, cx - 0.145, cy - 0.05, cx + 0.145, cy + 0.13, 0.08, 0.42,
        mix(CAT_A, CAT_W, 0.30), CAT_A, CAT_B)
    # 前腿
    box(cv, cam, cx - 0.125, cy + 0.07, cx - 0.040, cy + 0.15, 0.0, 0.24,
        CAT_A, CAT_B, shade(CAT_B, 0.86))
    box(cv, cam, cx + 0.040, cy + 0.07, cx + 0.125, cy + 0.15, 0.0, 0.24,
        CAT_A, CAT_B, shade(CAT_B, 0.86))
    # 爪
    for lx in (cx - 0.125, cx + 0.040):
        box(cv, cam, lx, cy + 0.075, lx + 0.085, cy + 0.155, 0.0, 0.05,
            CAT_W, mix(CAT_W, CAT_A, 0.4), mix(CAT_A, CAT_B, 0.6))
    # 头
    dome(cv, cam, cx, cy + 0.035, 0.128, 0.118, 0.40, 0.21,
         mix(CAT_A, CAT_B, 0.30), mix(CAT_A, CAT_W, 0.55), steps=13, seg=22)
    # 耳朵
    for (ex, ey, tilt) in [(cx - 0.103, cy - 0.005, -0.030),
                           (cx + 0.085, cy - 0.018, 0.030)]:
        cv.poly([cam.p(ex - 0.050, ey - 0.02, 0.565), cam.p(ex + 0.050, ey - 0.02, 0.565),
                 cam.p(ex + tilt, ey + 0.02, 0.690)], CAT_B)
        cv.poly([cam.p(ex - 0.028, ey - 0.012, 0.576), cam.p(ex + 0.028, ey - 0.012, 0.576),
                 cam.p(ex + tilt * 0.6, ey + 0.008, 0.658)], hx("D0917A"))
    # 口鼻白斑
    cv.poly([cam.p(cx - 0.050, cy + 0.152, 0.450), cam.p(cx + 0.050, cy + 0.152, 0.450),
             cam.p(cx + 0.036, cy + 0.152, 0.512), cam.p(cx - 0.036, cy + 0.152, 0.512)],
            CAT_W, 0.85)
    # 眼
    for ex in (-0.064, 0.056):
        p = cam.p(cx + ex, cy + 0.152, 0.532)
        cv.dot(p[0], p[1], hx("3A2A1E"), 0)
    # 鼻
    p = cam.p(cx - 0.004, cy + 0.153, 0.492)
    cv.dot(p[0], p[1], hx("C97B6E"), 0)
    # 胡须
    for sgn in (-1, 1):
        for k in (-1, 0, 1):
            line3d(cv, cam, (cx + sgn * 0.040, cy + 0.153, 0.488),
                   (cx + sgn * 0.150, cy + 0.153 + k * 0.024, 0.488 + k * 0.016),
                   CAT_W, 0, 0.42)


def draw_rug(cv, cam):
    cx, cy = 3.62, 3.92
    r = 1.50

    def ell(rr, z=0.004):
        pts = []
        for i in range(60):
            th = 2 * math.pi * i / 60
            pts.append(cam.p(cx + rr * math.cos(th), cy + rr * math.sin(th), z))
        return pts

    cv.poly(ell(r), RUG_D)
    cv.poly(ell(r * 0.93), RUG_A, jitter=1.8)
    cv.poly(ell(r * 0.88), RUG_B, 0.42, jitter=1.8)
    cv.poly(ell(r * 0.72), RUG_A, jitter=1.8)
    # 中央徽记
    for i in range(8):
        a = math.pi * 2 * i / 8
        px = cx + math.cos(a) * r * 0.34
        py = cy + math.sin(a) * r * 0.34
        pts = []
        for k in range(4):
            th = math.pi / 2 * k + math.pi / 4
            pts.append(cam.p(px + 0.17 * math.cos(th), py + 0.17 * math.sin(th), 0.005))
        cv.poly(pts, RUG_ACC, 0.6)
    cv.poly(ell(r * 0.17), RUG_ACC, 0.85)
    cv.poly(ell(r * 0.10), RUG_D, 0.8)
    # 环线
    for rr in (r * 0.955, r * 0.885, r * 0.74):
        for i in range(60):
            th0 = 2 * math.pi * i / 60
            th1 = 2 * math.pi * (i + 1) / 60
            line3d(cv, cam,
                   (cx + rr * math.cos(th0), cy + rr * math.sin(th0), 0.006),
                   (cx + rr * math.cos(th1), cy + rr * math.sin(th1), 0.006),
                   RUG_D, 0, 0.45)


def draw_book_stack(cv, cam):
    x, y = 2.10, 2.42
    diamond(cv, cam, x + 0.05, y + 0.05, 0.26, 0.26, 0.0, (40, 26, 18), 0.16)
    z = 0.0
    random.seed(55)
    for i in range(4):
        h = 0.065
        c = random.choice(BOOKS)
        box(cv, cam, x, y, x + 0.36, y + 0.27, z, z + h,
            shade(c, 1.12), c, shade(c, 0.74))
        z += h
        x += random.uniform(-0.03, 0.03)
        y += random.uniform(-0.02, 0.02)


# ---------------------------------------------------------------- 光效

def draw_window_shaft(cv, cam):
    L = (1.0, 0.34, -2.05)

    def proj(y, z):
        t = z / -L[2]
        return (L[0] * t, y + L[1] * t)

    y0, y1 = 3.34, 5.06
    z0, z1 = 1.00, 1.62
    a = proj(y0, z0)
    b = proj(y1, z0)
    c = proj(y1, z1)
    d = proj(y0, z1)
    cv.poly([cam.p(a[0], a[1], 0.008), cam.p(b[0], b[1], 0.008),
             cam.p(c[0], c[1], 0.008), cam.p(d[0], d[1], 0.008)],
            (255, 228, 172), 0.085, True)
    cv.poly([cam.p(a[0], a[1], 0.009), cam.p(b[0], b[1], 0.009),
             cam.p(c[0], c[1], 0.009), cam.p(d[0], d[1], 0.009)],
            (255, 240, 205), 0.05, True)
    # 空气中的体积光
    cv.poly([cam.p(0, y0, z0), cam.p(0, y1, z0), cam.p(b[0], b[1], 0.01),
             cam.p(a[0], a[1], 0.01)], (255, 236, 190), 0.038, True)
    cv.poly([cam.p(0, y0, z1), cam.p(0, y1, z1), cam.p(c[0], c[1], 0.01),
             cam.p(d[0], d[1], 0.01)], (255, 236, 190), 0.03, True)


def draw_fire_glow(cv, cam):
    cx = 3.78
    for i in range(8):
        t = i / 7.0
        rr = 1.45 * (1 - t * 0.70)
        a = 0.05 * (1 - t) ** 0.75 + 0.008
        pts = []
        for k in range(40):
            th = 2 * math.pi * k / 40
            pts.append(cam.p(cx + rr * math.cos(th),
                             0.28 + rr * 0.72 * math.sin(th) + 0.22, 0.012))
        cv.poly(pts, (255, 170, 86), a, True)
    for i in range(6):
        t = i / 5.0
        rr = 1.24 * (1 - t * 0.68)
        pts = []
        for k in range(32):
            th = 2 * math.pi * k / 32
            pts.append(cam.p(cx + rr * math.cos(th), 0.281, 0.80 + rr * 0.78 * math.sin(th)))
        cv.poly(pts, (255, 150, 70), 0.042, True)
    for i in range(5):
        t = i / 4.0
        rr = 0.52 * (1 - t * 0.68)
        pts = []
        for k in range(24):
            th = 2 * math.pi * k / 24
            pts.append(cam.p(cx + rr * math.cos(th), 0.284, 0.50 + rr * 0.68 * math.sin(th)))
        cv.poly(pts, (255, 196, 118), 0.05, True)


def draw_lamp_glow(cv, cam):
    lx, ly = 0.30, 3.50
    for i in range(5):
        t = i / 4.0
        rr = 0.80 * (1 - t * 0.62)
        pts = []
        for k in range(28):
            th = 2 * math.pi * k / 28
            pts.append(cam.p(lx + rr * math.cos(th), ly + rr * math.sin(th), 0.935))
        cv.poly(pts, (255, 214, 150), 0.04, True)


def draw_window_halo(cv, cam):
    """窗洞在左墙上洒开的柔光。"""
    for i in range(9):
        t = i / 8.0
        ry = 0.60 + t * 1.30
        rz = 0.55 + t * 1.05
        a = 0.052 * (1 - t) ** 1.4
        pts = []
        for k in range(34):
            th = 2 * math.pi * k / 34
            pts.append(cam.p(0, 4.20 + ry * math.cos(th), 1.55 + rz * math.sin(th)))
        cv.poly(pts, (255, 238, 196), a, True)


def draw_basket(cv, cam):
    cx, cy = 6.28, 4.24
    diamond(cv, cam, cx + 0.08, cy + 0.06, 0.30, 0.30, 0.0, (40, 26, 18), 0.18)
    cylinder(cv, cam, cx, cy, 0.26, 0.0, 0.34, hx("C9A468"), hx("8A6B3C"), seg=20,
             r_top=0.29, top=hx("6E5430"))
    # 编纹
    for i in range(4):
        z = 0.06 + i * 0.075
        pts = [cam.p(cx + 0.265 * math.cos(2 * math.pi * k / 20),
                     cy + 0.265 * math.sin(2 * math.pi * k / 20), z) for k in range(21)]
        for k in range(20):
            line3d(cv, cam, (cx + 0.265 * math.cos(2 * math.pi * k / 20),
                             cy + 0.265 * math.sin(2 * math.pi * k / 20), z),
                   (cx + 0.265 * math.cos(2 * math.pi * (k + 1) / 20),
                    cy + 0.265 * math.sin(2 * math.pi * (k + 1) / 20), z),
                   hx("7A5C31"), 0, 0.35)
    # 露出的毯子
    box(cv, cam, cx - 0.20, cy - 0.20, cx + 0.10, cy + 0.02, 0.34, 0.46,
        hx("8AA79C"), hx("6E8C82"), hx("506861"))
    box(cv, cam, cx - 0.12, cy - 0.14, cx + 0.16, cy + 0.06, 0.34, 0.42,
        hx("D2745A"), hx("B85E48"), hx("8E4130"))


def draw_dust(cv, cam):
    random.seed(99)
    for _ in range(190):
        x = random.uniform(0.15, 2.6)
        y = random.uniform(3.0, 5.5)
        z = random.uniform(0.25, 2.0)
        px, py = cam.p(x, y, z)
        cv.add(int(px), int(py), (255, 240, 205), random.uniform(0.04, 0.24))


def bg_glow(cv, cx, cy, r0, r1, c0, c1):
    for y in range(cv.h):
        for x in range(cv.w):
            d = math.hypot(x - cx, y - cy)
            t = max(0.0, min(1.0, (d - r0) / (r1 - r0)))
            cv.buf[y * cv.w + x] = list(mix(c0, c1, t))


def post(cv):
    w, h = cv.w, cv.h
    cx, cy = w * 0.5, h * 0.45
    maxd = math.hypot(cx, cy)
    random.seed(5)
    for y in range(h):
        for x in range(w):
            p = cv.buf[y * w + x]
            d = math.hypot(x - cx, y - cy) / maxd
            v = 1.0 - 0.30 * (d ** 2.2)
            p[0] = p[0] * v + 3.0
            p[1] = p[1] * v + 1.2
            p[2] = p[2] * v - 0.8
            g = random.uniform(-2.4, 2.4)
            p[0] += g
            p[1] += g
            p[2] += g


# ---------------------------------------------------------------- 主流程

def main(out_path=None, scale=5):
    W, H = 470, 336
    cam = Cam(214.0, 104.0)
    cv = Canvas(W, H)
    bg_glow(cv, W * 0.5, H * 0.52, 120.0, 400.0, (62, 46, 35), (26, 20, 16))

    random.seed(1)
    draw_floor(cv, cam)
    draw_floor_ao(cv, cam)
    draw_rug(cv, cam)
    draw_window_shaft(cv, cam)

    draw_wall(cv, cam, "x", 0.0, ROOM_D, 0.0, WALL_H, mul=1.02)
    draw_wall(cv, cam, "y", 0.0, ROOM_W, 0.0, WALL_H, mul=0.93, tint=(7.0, 1.0, -5.0))
    draw_wall_corner_shade(cv, cam)
    line3d(cv, cam, (0, 0, WALL_H), (0, ROOM_D, WALL_H), hx("B9A385"), 0, 0.85)
    line3d(cv, cam, (0, 0, WALL_H), (ROOM_W, 0, WALL_H), hx("B9A385"), 0, 0.85)
    draw_skirting(cv, cam)

    draw_window(cv, cam)
    draw_clock(cv, cam)
    draw_wall_shelf(cv, cam)
    draw_picture(cv, cam)
    draw_door(cv, cam)
    draw_doormat(cv, cam)
    draw_fireplace(cv, cam)
    draw_bookshelf(cv, cam)

    draw_bed(cv, cam)
    draw_side_table(cv, cam)
    draw_book_stack(cv, cam)
    draw_desk(cv, cam)
    draw_chair(cv, cam)
    draw_cat(cv, cam)
    draw_character(cv, cam)
    draw_plant(cv, cam)
    draw_basket(cv, cam)

    draw_fire_glow(cv, cam)
    draw_window_halo(cv, cam)
    draw_lamp_glow(cv, cam)
    draw_dust(cv, cam)
    post(cv)

    img = cv.to_image()
    img = img.resize((W * scale, H * scale), 0)
    path = out_path or os.path.join(OUT, "vision.png")
    img.save(path)
    print("saved:", path, img.size)
    return path


if __name__ == "__main__":
    import sys
    p = sys.argv[1] if len(sys.argv) > 1 else None
    s = int(sys.argv[2]) if len(sys.argv) > 2 else 5
    main(p, s)
