#!/usr/bin/env python3
"""Melvor 无关：把等距家具画成逐像素字符网格 sprite。

输出两类东西：
1. PNG 预览（放大 4 倍，带地板底色），用来目视检查
2. 直接可贴进 Swift 的字符网格行（HomePixelArt.swift 用）
"""

import math
import os

OUT = os.path.dirname(os.path.abspath(__file__))

PAL = {
    # 家具新增色阶
    '1': 'F0C89B', '2': 'D9A876', '3': 'B27C49', '4': '8A5B33',
    '5': '5F3B1F', '6': '3A2210',
    '7': 'FBF2E0', '8': 'E3CFAE',
    '9': 'D2745A', '0': 'A44E3A',
    '!': '7E9C93',
    '+': 'E8DFCD', '=': 'C4B9A3', '-': '9C9078', '_': '6E6454',
    '~': 'FFD98A', '@': 'E89A4E', '#': '4A3A30',
    # 既有调色板
    'K': '2A211B', 'k': '2A211B', 'x': '17120F',
    's': 'E8B48F', 'S': 'C98F6C', 'h': '4A3326', 'H': '2F2018',
    't': 'C96F5A', 'T': 'A35545', 'b': '4B5D68', 'B': '37464F', 'i': '5C7F7A',
    'c': 'F6EBD7', 'C': 'E2CFB0', 'w': 'F0E4CC', 'W': 'E2D2B4', 'v': 'CDB997',
    'f': 'C9A679', 'F': 'B98F60', 'g': 'A5784B',
    'o': 'C08A57', 'O': '9A653B', 'p': '6B4327',
    'm': '91A96B', 'M': '5E7A46', 'y': 'F0C86B', 'Y': 'D9A441', 'u': 'A97824',
    'l': 'FFE2A0', 'L': 'F29A4A', 'd': 'C7612E',
    'n': 'A9C9C6', 'N': '7FA8A8', 'a': 'E07D6E', 'A': 'B85A4E',
    'r': 'D98B72', 'R': 'C06A58', 'q': '9C4F45', 'z': 'FFF6E4',
    'G': 'A9BA7C', 'J': '748853', 'D': 'CFC6B5', 'E': 'B1A793', 'Q': '8C8271',
    'V': 'C97B5B', 'X': 'A55A43', 'Z': '7E4032', 'P': 'E8B4B8',
}


class Grid:
    def __init__(self, w, h, bg='.'):
        self.w = w
        self.h = h
        self.g = [[bg] * w for _ in range(h)]

    def put(self, x, y, c):
        x = int(round(x))
        y = int(round(y))
        if 0 <= x < self.w and 0 <= y < self.h:
            self.g[y][x] = c

    def get(self, x, y):
        if 0 <= x < self.w and 0 <= y < self.h:
            return self.g[y][x]
        return '.'

    def poly(self, pts, c):
        ys = [p[1] for p in pts]
        lo = max(0, int(math.floor(min(ys))))
        hi = min(self.h - 1, int(math.ceil(max(ys))))
        n = len(pts)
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
            xs.sort()
            for i in range(0, len(xs) - 1, 2):
                a = int(math.ceil(xs[i]))
                b = int(math.floor(xs[i + 1]))
                for x in range(max(0, a), min(self.w - 1, b) + 1):
                    self.g[row][x] = c

    def face(self, pts, base, light=None, dark=None):
        """填一个面，并自动在上下边缘压一档亮/暗，做出体积。"""
        self.poly(pts, base)
        if light is None and dark is None:
            return
        ys = [p[1] for p in pts]
        lo = max(0, int(math.floor(min(ys))))
        hi = min(self.h - 1, int(math.ceil(max(ys))))
        xs = [p[0] for p in pts]
        xlo = max(0, int(math.floor(min(xs))))
        xhi = min(self.w - 1, int(math.ceil(max(xs))))
        for x in range(xlo, xhi + 1):
            top = None
            bottom = None
            for y in range(lo, hi + 1):
                if self.g[y][x] == base:
                    if top is None:
                        top = y
                    bottom = y
            if top is None:
                continue
            if light:
                self.g[top][x] = light
            if dark:
                self.g[bottom][x] = dark

    def hline(self, x0, x1, y, c):
        for x in range(int(min(x0, x1)), int(max(x0, x1)) + 1):
            self.put(x, y, c)

    def vline(self, x, y0, y1, c):
        for y in range(int(min(y0, y1)), int(max(y0, y1)) + 1):
            self.put(x, y, c)

    def outline(self, color='6'):
        """把轮廓边缘（非空且邻接空）改成描边色，不改变尺寸。"""
        target = []
        for y in range(self.h):
            for x in range(self.w):
                if self.g[y][x] == '.':
                    continue
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = x + dx, y + dy
                    if not (0 <= nx < self.w and 0 <= ny < self.h) or self.g[ny][nx] == '.':
                        target.append((x, y))
                        break
        for x, y in target:
            self.g[y][x] = color

    def rows(self):
        return [''.join(r) for r in self.g]

    def png(self, path, scale=4, bg='#A5784B'):
        from PIL import Image
        img = Image.new('RGB', (self.w, self.h), bg)
        px = img.load()
        for y in range(self.h):
            for x in range(self.w):
                ch = self.g[y][x]
                if ch == '.':
                    continue
                h = PAL.get(ch)
                if h is None:
                    continue
                px[x, y] = tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))
        img = img.resize((self.w * scale, self.h * scale), Image.NEAREST)
        img.save(path)
        return path


# ---------------------------------------------------------------- 等距投影

HALF_TW = 32.0
HALF_TH = 16.0
ZH = 32.0


class Iso:
    def __init__(self, x0, y0, x1, y1, top_z):
        self.u0 = (x0 - y1) * HALF_TW
        self.v0 = (x0 + y0) * HALF_TH - top_z * ZH
        self.w = int(round((x1 + y1 - x0 - y0) * HALF_TW))
        self.h = int(round((x1 + y1 - x0 - y0) * HALF_TH + top_z * ZH))

    def p(self, x, y, z):
        return ((x - y) * HALF_TW - self.u0, (x + y) * HALF_TH - z * ZH - self.v0)

    def box_faces(self, x0, y0, x1, y1, z0, z1):
        """返回 (top, left, right) 三个可见面的多边形。"""
        top = [self.p(x0, y0, z1), self.p(x1, y0, z1), self.p(x1, y1, z1), self.p(x0, y1, z1)]
        left = [self.p(x0, y1, z0), self.p(x1, y1, z0), self.p(x1, y1, z1), self.p(x0, y1, z1)]
        right = [self.p(x1, y0, z0), self.p(x1, y1, z0), self.p(x1, y1, z1), self.p(x1, y0, z1)]
        return top, left, right
