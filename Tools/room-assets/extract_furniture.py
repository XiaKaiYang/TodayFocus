#!/usr/bin/env python3
"""从本机 My Dream Setup 安装包提取逐件家具的真实几何。

数据源
------
`MDS.app/Contents/Resources/Data/StreamingAssets/aa/StandaloneOSX/*_assets_all_*.bundle`
一个 Addressables 包，里面是全部家具 prefab。

已核实的原始事实（可用 `--probe <名称>` 复现）
------------------------------------------------
1. 世界单位 = 米。`Cozy bed` 世界包围盒 1.30 x 0.99 x 1.81，`minY = 0.000`。
   prefab 根节点 `m_LocalScale = 100`，网格顶点以「厘米」级数值存储，
   乘上根缩放后正好还原成米。
2. 三种挂载语义，都能从几何直接判定，不靠名字猜：
   - 落地：`minY ≈ 0`，XZ 居中。
   - 挂墙：`minX ≈ 0`，朝 +X 伸展，Y/Z 居中（pivot 在墙面）。
   - 吊顶：`maxY ≈ 0`，朝 -Y 下垂（pivot 在天花板）。
3. 原版的 pivot 约定并不统一（落地件有埋在正中的、挂墙件有挂在底边的），
   挂墙件的伸展轴还和本项目差 90°。**输出前统一改写**成放置层唯一认的那套：
   落地件底面贴 y=0 并水平居中、挂墙件板面贴 z=0 并沿墙/上下居中、吊顶件顶面贴 y=0。
   下游只认这套坐标，不再做任何挂载相关的补偿。
4. 材质绝大多数是纯色 `_BaseColor`，全库只有 100 张纹理。

输出
----
- `MDSFurnitureCatalog.swift`：逐件目录（id / 名称 / 族 / 挂载 / 尺寸 / 旗标）。
- `MDSFurnitureGeometry.swift`：逐件造型数据（base64 打包的 16 字节部件记录）。

部件记录（小端，16 字节）
--------------------------
    u8   shape | axis<<4    0 盒 1 圆柱 2 圆台 3 球；axis 0=X 1=Y 2=Z
    i16  center.x, center.y, center.z     毫米
    u16  size.x, size.y, size.z           毫米
    u8   r, g, b                          线性基色
"""

from __future__ import annotations

import argparse
import base64
import json
import math
import os
import re
import struct
import sys
import time
from array import array
from collections import OrderedDict
from dataclasses import dataclass, field

try:
    import UnityPy
    from UnityPy.helpers.MeshHelper import MeshHandler
except ImportError:  # pragma: no cover
    sys.exit("需要 UnityPy：请先运行 pip install UnityPy")

GAME_APP = os.path.expanduser(
    "~/Library/Application Support/Steam/steamapps/common/"
    "My dream setup/MDS.app"
)
BUNDLE = (
    GAME_APP
    + "/Contents/Resources/Data/StreamingAssets/aa/StandaloneOSX/"
    "defaultlocalgroup_assets_all_3e2b7b45d8f1081c7896e69d588e99c4.bundle"
)

PROJECT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
ROOM_DIR = os.path.join(PROJECT, "Apps/FocusSessionApp/HomeGame/Room")

# ---------------------------------------------------------------------------
# 数学
# ---------------------------------------------------------------------------


def quat_matrix(q):
    x, y, z, w = q.x, q.y, q.z, q.w
    n = math.sqrt(x * x + y * y + z * z + w * w) or 1.0
    x, y, z, w = x / n, y / n, z / n, w / n
    return (
        (1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)),
        (2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)),
        (2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)),
    )


def mat_mul(a, b):
    return tuple(
        tuple(sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)) for i in range(3)
    )


def mat_apply(m, v):
    return (
        m[0][0] * v[0] + m[0][1] * v[1] + m[0][2] * v[2],
        m[1][0] * v[0] + m[1][1] * v[1] + m[1][2] * v[2],
        m[2][0] * v[0] + m[2][1] * v[1] + m[2][2] * v[2],
    )


IDENTITY = ((1.0, 0.0, 0.0), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0))


def transform_of(tr, parent=None):
    """返回 (线性部分, 平移)。父变换已含缩放。"""
    r = quat_matrix(tr.m_LocalRotation)
    s = tr.m_LocalScale
    lin = tuple(tuple(r[i][j] * (s.x, s.y, s.z)[j] for j in range(3)) for i in range(3))
    pos = (tr.m_LocalPosition.x, tr.m_LocalPosition.y, tr.m_LocalPosition.z)
    if parent is None:
        return lin, pos
    plin, ppos = parent
    return mat_mul(plin, lin), tuple(a + b for a, b in zip(mat_apply(plin, pos), ppos))


# Unity (左手, Y 上, +Z 前) → SceneKit (右手, Y 上, +Z 朝观察者)
def to_scn(p):
    return (p[0], p[1], -p[2])


# ---------------------------------------------------------------------------
# 包读取
# ---------------------------------------------------------------------------


class Game:
    def __init__(self):
        self.env = UnityPy.load(BUNDLE)
        self.objects = {}
        for o in self.env.objects:
            self.objects[o.path_id] = o
        self.script_names = {}
        for o in self.env.objects:
            if o.type.name == "MonoScript":
                try:
                    self.script_names[o.path_id] = o.read().m_ClassName
                except Exception:
                    pass
        self._mesh_cache = {}
        self._verts_cache = OrderedDict()
        self._material_cache = {}

    def transform(self, path_id):
        return self.objects[path_id].read()

    def mesh_topology(self, mesh_ptr):
        """按网格缓存「连通块 + 子网格」拓扑，不缓存顶点，避免上百 MB 常驻。

        返回 [(submesh_index, array('i') 顶点索引), ...]
        """
        pid = mesh_ptr.path_id
        if pid in self._mesh_cache:
            return self._mesh_cache[pid]
        result = []
        try:
            mesh = mesh_ptr.read()
            h = MeshHandler(mesh)
            h.process()
        except Exception:
            self._mesh_cache[pid] = result
            return result
        verts = h.m_Vertices
        ib = h.m_IndexBuffer
        if not verts or not ib:
            self._mesh_cache[pid] = result
            return result
        n = len(verts)
        parent = list(range(n))

        def find(a):
            while parent[a] != a:
                parent[a] = parent[parent[a]]
                a = parent[a]
            return a

        tri_total = len(ib) // 3
        for t in range(tri_total):
            a, b, c = ib[t * 3], ib[t * 3 + 1], ib[t * 3 + 2]
            if a >= n or b >= n or c >= n:
                continue
            ra, rb, rc = find(a), find(b), find(c)
            if ra != rb:
                parent[rb] = ra
            if ra != rc:
                parent[rc] = ra

        sub_of_tri = {}
        for si, sm in enumerate(mesh.m_SubMeshes):
            first = sm.firstByte // 2 if mesh.m_Use16BitIndices else sm.firstByte // 4
            count = sm.indexCount // 3
            for t in range(first, min(first + count, tri_total)):
                sub_of_tri[t] = si

        buckets = {}
        for t in range(tri_total):
            a = ib[t * 3]
            if a >= n:
                continue
            buckets.setdefault((sub_of_tri.get(t, 0), find(a)), []).append(t)

        for (si, _root), tris in buckets.items():
            if len(tris) < 2:
                continue
            seen = set()
            vids = []
            for t in tris:
                for k in range(3):
                    vi = ib[t * 3 + k]
                    if vi < n and vi not in seen:
                        seen.add(vi)
                        vids.append(vi)
            result.append((si, array("i", vids)))
        self._mesh_cache[pid] = result
        return result

    def mesh_vertices(self, mesh_ptr):
        """顶点按需解码，只保留最近若干网格，控制常驻内存。"""
        pid = mesh_ptr.path_id
        hit = self._verts_cache.get(pid)
        if hit is not None:
            self._verts_cache.move_to_end(pid)
            return hit
        try:
            mesh = mesh_ptr.read()
            h = MeshHandler(mesh)
            h.process()
            flat = array("f")
            for v in h.m_Vertices or ():
                flat.append(v[0])
                flat.append(v[1])
                flat.append(v[2])
        except Exception:
            flat = array("f")
        self._verts_cache[pid] = flat
        if len(self._verts_cache) > 220:
            self._verts_cache.popitem(last=False)
        return flat

    def material_color(self, mat_ptr):
        pid = mat_ptr.path_id if mat_ptr else 0
        if pid in self._material_cache:
            return self._material_cache[pid]
        color = (0.72, 0.72, 0.74)
        if pid:
            try:
                m = mat_ptr.read()
                props = m.m_SavedProperties
                base = None
                for k, v in props.m_Colors:
                    if k == "_BaseColor":
                        base = v
                        break
                if base is None:
                    for k, v in props.m_Colors:
                        if k == "_Color":
                            base = v
                            break
                if base is not None:
                    color = (base.r, base.g, base.b)
                    # 纯白往往是「靠贴图出颜色」，交给纹理均值兜底
                    if min(color) > 0.985:
                        tint = self._texture_tint(props)
                        if tint:
                            color = tint
            except Exception:
                pass
        self._material_cache[pid] = color
        return color

    def _texture_tint(self, props):
        try:
            for k, v in props.m_TexEnvs:
                if k in ("_BaseMap", "_MainTex") and v.m_Texture and v.m_Texture.path_id:
                    tex = v.m_Texture.read()
                    img = tex.image.convert("RGB").resize((16, 16))
                    px = list(img.getdata())
                    r = sum(p[0] for p in px) / len(px) / 255.0
                    g = sum(p[1] for p in px) / len(px) / 255.0
                    b = sum(p[2] for p in px) / len(px) / 255.0
                    if r + g + b > 0.15:
                        return (r, g, b)
        except Exception:
            pass
        return None


# ---------------------------------------------------------------------------
# 部件拟合
# ---------------------------------------------------------------------------


def lin2srgb(c):
    """Unity 的 _BaseColor 是线性色，SceneKit 要 sRGB，直接搬会整体压暗。"""
    c = max(0.0, min(1.0, c))
    return 12.92 * c if c <= 0.0031308 else 1.055 * (c ** (1 / 2.4)) - 0.055


@dataclass
class Part:
    shape: int  # 0 盒 1 圆柱 2 圆台 3 球
    axis: int  # 0 X 1 Y 2 Z
    center: tuple
    size: tuple
    color: tuple
    weight: float = 0.0

    def record(self):
        def mm(v):
            return max(-32768, min(32767, int(round(v * 1000))))

        def umm(v):
            # 退化到 0 的尺寸会让盒子塌成没有厚度的片，统一兜底 3mm
            return max(3, min(65535, int(round(v * 1000))))

        return struct.pack(
            "<BhhhHHHBBB",
            (self.shape & 0x0F) | ((self.axis & 0x0F) << 4),
            mm(self.center[0]),
            mm(self.center[1]),
            mm(self.center[2]),
            umm(self.size[0]),
            umm(self.size[1]),
            umm(self.size[2]),
            int(max(0, min(255, lin2srgb(self.color[0]) * 255))),
            int(max(0, min(255, lin2srgb(self.color[1]) * 255))),
            int(max(0, min(255, lin2srgb(self.color[2]) * 255))),
        )


def pca_axes(points):
    n = len(points)
    cx = sum(p[0] for p in points) / n
    cy = sum(p[1] for p in points) / n
    cz = sum(p[2] for p in points) / n
    c = (cx, cy, cz)
    xx = xy = xz = yy = yz = zz = 0.0
    for p in points:
        dx, dy, dz = p[0] - cx, p[1] - cy, p[2] - cz
        xx += dx * dx
        xy += dx * dy
        xz += dx * dz
        yy += dy * dy
        yz += dy * dz
        zz += dz * dz
    cov = ((xx, xy, xz), (xy, yy, yz), (xz, yz, zz))
    # 幂迭代取主方向，再用叉积补全正交基
    v = (0.577, 0.577, 0.577)
    for _ in range(24):
        w = mat_apply(cov, v)
        norm = math.sqrt(sum(x * x for x in w)) or 1.0
        v = tuple(x / norm for x in w)
    a1 = v
    # 第二方向：对 cov - λ1 a1a1ᵀ 再迭代
    lam1 = sum(a1[i] * mat_apply(cov, a1)[i] for i in range(3))
    deflated = tuple(
        tuple(cov[i][j] - lam1 * a1[i] * a1[j] for j in range(3)) for i in range(3)
    )
    v2 = (0.0, 1.0, 0.0) if abs(a1[1]) < 0.9 else (1.0, 0.0, 0.0)
    for _ in range(24):
        w = mat_apply(deflated, v2)
        norm = math.sqrt(sum(x * x for x in w)) or 1.0
        v2 = tuple(x / norm for x in w)
    a2 = v2
    a3 = (
        a1[1] * a2[2] - a1[2] * a2[1],
        a1[2] * a2[0] - a1[0] * a2[2],
        a1[0] * a2[1] - a1[1] * a2[0],
    )
    return c, (a1, a2, a3)


def _overlap_volume(a, b):
    lo = [max(a.center[i] - a.size[i] / 2, b.center[i] - b.size[i] / 2) for i in range(3)]
    hi = [min(a.center[i] + a.size[i] / 2, b.center[i] + b.size[i] / 2) for i in range(3)]
    d = [hi[i] - lo[i] for i in range(3)]
    if min(d) <= 0:
        return 0.0
    return d[0] * d[1] * d[2]


def _volume(p):
    return p.size[0] * p.size[1] * p.size[2]


def _same_color(a, b, tol=0.06):
    return all(abs(a.color[i] - b.color[i]) <= tol for i in range(3))


def _surface(p):
    a, b, c = p.size
    return 2 * (a * b + b * c + c * a)


def _merge(a, b):
    lo = [min(a.center[i] - a.size[i] / 2, b.center[i] - b.size[i] / 2) for i in range(3)]
    hi = [max(a.center[i] + a.size[i] / 2, b.center[i] + b.size[i] / 2) for i in range(3)]
    center = tuple((lo[i] + hi[i]) / 2 for i in range(3))
    size = tuple(max(1e-4, hi[i] - lo[i]) for i in range(3))
    return Part(a.shape, a.axis, center, size, a.color, a.weight + b.weight)


def simplify(parts):
    """合并重复/被包住的部件，避免同色重叠面互相遮挡。"""
    # 1. 同色且大面积重叠 → 合并成并集
    changed = True
    while changed:
        changed = False
        n = len(parts)
        for i in range(n):
            for j in range(i + 1, n):
                a, b = parts[i], parts[j]
                if not _same_color(a, b):
                    continue
                ov = _overlap_volume(a, b)
                if ov <= 0:
                    continue
                small = min(_volume(a), _volume(b))
                if small > 0 and ov / small > 0.72:
                    merged = _merge(a, b)
                    # 关键：只有合并后确实还像一个紧凑块时才合并。
                    # 否则会把四柱床架、梯子这类细杆并成一整个实心盒子。
                    if _volume(merged) <= (_volume(a) + _volume(b)) * 1.7:
                        parts[i] = merged
                        del parts[j]
                        changed = True
                        break
            if changed:
                break

    # 2. 被更大的同色件几乎完全包住 → 丢弃
    keep = []
    for i, a in enumerate(parts):
        hidden = False
        for j, b in enumerate(parts):
            if i == j or not _same_color(a, b, 0.10):
                continue
            if _volume(b) <= _volume(a) * 1.05:
                continue
            if _overlap_volume(a, b) / max(_volume(a), 1e-9) > 0.90:
                hidden = True
                break
        if not hidden:
            keep.append(a)
    return keep


def _bounds(points):
    mn = [min(p[i] for p in points) for i in range(3)]
    mx = [max(p[i] for p in points) for i in range(3)]
    return mn, mx


def _volume_of_bounds(mn, mx):
    return max(1e-9, (mx[0] - mn[0]) * (mx[1] - mn[1]) * (mx[2] - mn[2]))


def _box_volume(mn, mx):
    return max(1e-9, (mx[0] - mn[0]) * (mx[1] - mn[1]) * (mx[2] - mn[2]))


def decompose(points, depth=0, out=None):
    """把一块连通网格拆成互不重叠的盒，而不是直接套一个大 AABB。

    判据：只有当「切开后两个子盒的体积之和」明显小于父盒时才切。
    实心方梁怎么切都不省体积，因此保持整块；U 形床架、L 形桌腿这类
    包住大片空气的形状会被切成真正的几条边，不会互相遮挡。
    """
    if out is None:
        out = []
    if len(points) <= 64 or depth >= 3:
        out.append(points)
        return out

    mn, mx = _bounds(points)
    parent_vol = _box_volume(mn, mx)
    best = None
    for axis in range(3):
        span = mx[axis] - mn[axis]
        if span < 0.02:
            continue
        vals = sorted(p[axis] for p in points)
        cut = vals[len(vals) // 2]
        lo = [p for p in points if p[axis] <= cut]
        hi = [p for p in points if p[axis] > cut]
        if len(lo) < 12 or len(hi) < 12:
            continue
        lmn, lmx = _bounds(lo)
        hmn, hmx = _bounds(hi)
        gain = (_box_volume(lmn, lmx) + _box_volume(hmn, hmx)) / parent_vol
        if best is None or gain < best[0]:
            best = (gain, lo, hi)

    if best is None or best[0] > 0.80:
        out.append(points)
        return out
    decompose(best[1], depth + 1, out)
    decompose(best[2], depth + 1, out)
    return out


def fit_part(points, color, tri_count):
    mn, mx = _bounds(points)
    center = tuple((mn[i] + mx[i]) / 2 for i in range(3))
    size = tuple(max(1e-4, mx[i] - mn[i]) for i in range(3))

    order = sorted(range(3), key=lambda i: size[i])
    cross = [size[i] for i in order[:2]]
    long_axis = order[2]
    if max(cross) > 1e-6 and min(cross) / max(cross) > 0.86:
        # 候选圆柱：截面顶点若都贴在同一个圆上，就用圆柱而不是方盒
        a, b = [i for i in range(3) if i != long_axis]
        rad = max(cross) / 2
        dists = [math.hypot(p[a] - center[a], p[b] - center[b]) for p in points]
        far = sorted(dists)[max(0, int(len(dists) * 0.90)) :]
        ratio = (sum(far) / len(far)) / rad if rad > 1e-6 else 9.0
        if ratio < 1.12:
            if min(size) / max(size) > 0.84:
                return Part(3, 0, center, size, color, tri_count)
            return Part(1, long_axis, center, size, color, tri_count)
    return Part(0, 0, center, size, color, tri_count)


# ---------------------------------------------------------------------------
# 单件提取
# ---------------------------------------------------------------------------


@dataclass
class Item:
    path_id: int
    name: str
    surface: str = "floor"
    min: list = field(default_factory=lambda: [0.0, 0.0, 0.0])
    max: list = field(default_factory=lambda: [0.0, 0.0, 0.0])
    parts: list = field(default_factory=list)
    triangles: int = 0


MAX_PARTS = 44


def extract_item(game: Game, path_id: int, name: str) -> Item:
    item = Item(path_id, name)
    root = game.transform(path_id)
    parts = []
    mn = [1e9, 1e9, 1e9]
    mx = [-1e9, -1e9, -1e9]

    def walk(tr, parent):
        nonlocal mn, mx
        lin, pos = transform_of(tr, parent)
        try:
            go = tr.m_GameObject.read()
        except Exception:
            go = None
        if go is not None:
            for comp in go.m_Component:
                ptr = comp.component if hasattr(comp, "component") else comp
                try:
                    co = ptr.read()
                except Exception:
                    continue
                if type(co).__name__ != "MeshFilter" or not co.m_Mesh or not co.m_Mesh.path_id:
                    continue
                mats = []
                try:
                    rend = next(
                        (
                            c.component.read()
                            for c in go.m_Component
                            if hasattr(c, "component")
                            and type(c.component.read()).__name__ == "MeshRenderer"
                        ),
                        None,
                    )
                    if rend is not None:
                        for mp in rend.m_Materials:
                            mats.append(game.material_color(mp))
                except Exception:
                    pass
                topo = game.mesh_topology(co.m_Mesh)
                if not topo:
                    continue
                flat = game.mesh_vertices(co.m_Mesh)
                limit = len(flat) - 2
                for si, vids in topo:
                    pts = []
                    for vi in vids:
                        o = vi * 3
                        if o > limit:
                            continue
                        w = mat_apply(lin, (flat[o], flat[o + 1], flat[o + 2]))
                        pts.append(to_scn((w[0] + pos[0], w[1] + pos[1], w[2] + pos[2])))
                    if len(pts) < 3:
                        continue
                    for p in pts:
                        for i in range(3):
                            if p[i] < mn[i]:
                                mn[i] = p[i]
                            if p[i] > mx[i]:
                                mx[i] = p[i]
                    color = mats[si] if si < len(mats) else (0.72, 0.72, 0.74)
                    parts.append((pts, color, len(vids) // 3))
        for ch in tr.m_Children:
            try:
                ct = ch.read()
            except Exception:
                continue
            walk(ct, (lin, pos))

    walk(root, None)
    if mn[0] > 1e8:
        return item

    item.min = mn
    item.max = mx
    item.triangles = sum(p[2] for p in parts)

    # 护栏：个别家具（整排货架、成堆篮子）会有上千个连通块，
    # 全量做分解会让单件耗时炸到分钟级。按顶点数取最大的若干块。
    if len(parts) > 260:
        parts.sort(key=lambda item: len(item[0]), reverse=True)
        parts = parts[:260]

    fitted = []
    total_volume = 0.0
    for pts, color, tri in parts:
        chunks = decompose(pts)
        for chunk in chunks:
            if len(chunk) < 4:
                continue
            part = fit_part(chunk, color, max(1, tri // len(chunks)))
            vol = part.size[0] * part.size[1] * part.size[2]
            part.weight = vol
            total_volume += vol
            fitted.append(part)

    # 噪声过滤：只看「小到看不见」，不看体积占比。
    # 细长杆件（床柱、梯子、灯杆）体积接近零但结构上不可缺，必须留下。
    keep = []
    for part in fitted:
        if _surface(part) < 0.0015 and _volume(part) < 2e-5:
            continue
        keep.append(part)
    if not keep:
        keep = fitted

    # simplify 是带合并的 O(n^2)，先把明显看不见的小件剪掉再进去
    if len(keep) > 120:
        keep.sort(key=lambda p: _surface(p), reverse=True)
        keep = keep[:120]
    keep = simplify(keep)
    # 按表面积排序：表面积才代表「看得见多少」，体积会系统性丢掉细杆
    keep.sort(key=lambda p: _surface(p), reverse=True)
    if len(keep) > MAX_PARTS:
        dropped = keep[MAX_PARTS:]
        keep = keep[:MAX_PARTS]
        lo = [min(p.center[i] - p.size[i] / 2 for p in dropped) for i in range(3)]
        hi = [max(p.center[i] + p.size[i] / 2 for p in dropped) for i in range(3)]
        # 只有当残余小件确实聚成一小团时才补一个盒子，散落全屋的就不补了
        if _volume_of_bounds(lo, hi) < _volume_of_bounds(item.min, item.max) * 0.35:
            center = tuple((lo[i] + hi[i]) / 2 for i in range(3))
            size = tuple(max(1e-3, hi[i] - lo[i]) for i in range(3))
            keep.append(Part(0, 0, center, size, dropped[0].color, 0.0))

    item.surface = classify_surface(mn, mx, name)

    # 挂墙件先转轴，再归一化 pivot。
    #
    # 原版把「板面贴墙」写成 x = 0、朝 +x 长；放置层和手写美术都是
    # 「板面贴墙」写成 z = 0、朝 +z 长。差一个绕 Y 的 90°。
    # 这一条不做，全库三百多件挂墙家具全部是「一片刀片插在墙里」——
    # 正对着看只剩一条边，比任何尺寸问题都离谱。
    #
    # 但只有**原版朝向**的那批需要转。判据是「薄的那一轴在哪」：
    # X 比 Z 窄 = 厚度在 X = 原版「朝 +x 长」，要转；反之厚度已经在 Z，
    # 跟放置层一致，再转一次就变成侧对墙面。
    #
    # 这一条顺带修正了 20 件朝向本来就统一的挂墙件 —— 淋浴柱、壁挂自行车、
    # 招牌、马桶、转角架、摄像头。它们原版的厚度已经写在 Z 上，无条件转 90°
    # 会把宽度和进深整个对调（淋浴柱 53×20 变成 20×53）。
    if item.surface == "wall" and (mx[0] - mn[0]) < (mx[2] - mn[2]):
        keep = [rotate_y90(p) for p in keep]

    # 归一化用的包围盒必须取自**真正会画出来的部件**，不能取自顶点。
    #
    # 顶点里有些东西最后被剪掉了（超过 120 块时按表面积截断、细杆合并、
    # 上千块的货架只留最大的若干块）。拿顶点包围盒去对齐，等于按「看不见的
    # 那部分」对齐：131 件落地件的可见模型会离地 3 厘米到 23 厘米
    # （双层床悬空 23 厘米、Bed6 悬空 8.7 厘米），吊顶件里还有挂着绳索
    # 被剪掉、整件往下掉一米的。按部件的包围盒对齐，画出来就一定贴面。
    mn, mx = parts_bounds(keep)

    # 统一 pivot。
    #
    # 放置层只认一套约定：落地件 pivot 在底面中心、挂墙件在板面中心、吊顶件在顶面。
    # 原版并不遵守 —— 31 件落地件的 pivot 在模型正中（摆下去半截埋进地里），
    # 37 件落地件的底边离 pivot 有几厘米到几十厘米（放下去悬在半空），
    # 13 件挂墙件的 pivot 在底边（挂上去整个陷进墙里）。
    # 逐件手改治不完，也不可能覆盖以后新增的资产；
    # 在生成阶段把几何平移到位，后面所有代码就只需要认一套坐标。
    shift = pivot_shift(item.surface, mn, mx)
    if shift[0] or shift[1] or shift[2]:
        keep = [
            Part(
                p.shape,
                p.axis,
                (p.center[0] + shift[0], p.center[1] + shift[1], p.center[2] + shift[2]),
                p.size,
                p.color,
                p.weight,
            )
            for p in keep
        ]
        mn = tuple(mn[i] + shift[i] for i in range(3))
        mx = tuple(mx[i] + shift[i] for i in range(3))
    item.parts = keep
    item.min = mn
    item.max = mx
    return item


def parts_bounds(parts):
    """部件实际覆盖的包围盒。空列表时退化成一个 1 毫米的立方体。"""
    if not parts:
        return (0.0, 0.0, 0.0), (0.001, 0.001, 0.001)
    lo = [min(p.center[i] - p.size[i] / 2 for p in parts) for i in range(3)]
    hi = [max(p.center[i] + p.size[i] / 2 for p in parts) for i in range(3)]
    return tuple(lo), tuple(hi)


def rotate_y90(part):
    """绕 Y 轴 +90°：局部 +X 转到 -Z，原来的 Z 宽度转到 X。

    挂墙件的原版坐标是「板面在 x = 0，朝 +x 长」，而放置层要的是
    「板面在 z = 0，朝 +z 长」（和手写的 `makeWallArt` / `makeWallShelf` 一致）。
    不转的话每一件挂墙家具都像刀一样插进墙里 —— 一幅 1.39 米宽的画会变成
    4.6 厘米宽、垂直穿墙 1.39 米。
    """
    axis = {0: 2, 2: 0}.get(part.axis, part.axis)
    return Part(
        part.shape,
        axis,
        (part.center[2], part.center[1], -part.center[0]),
        (part.size[2], part.size[1], part.size[0]),
        part.color,
        part.weight,
    )


def pivot_shift(surface, mn, mx):
    """把模型平移到「放置层假设的那个 pivot」。

    `mn` / `mx` 必须是**已经转过**的包围盒（挂墙件先过 `rotate_y90`）。
    """
    center_x = -(mn[0] + mx[0]) / 2
    center_z = -(mn[2] + mx[2]) / 2
    if surface == "floor":
        # 底面落在 y = 0，水平居中 —— 碰撞框和模型才对得上。
        return (center_x, -mn[1], center_z)
    if surface == "wall":
        # 板面贴到 z = 0（往房间里长），沿墙居中，上下居中。
        return (center_x, -(mn[1] + mx[1]) / 2, -mn[2])
    # 吊顶件：顶面在 y = 0，朝 -y 垂下。
    return (center_x, -mx[1], center_z)


def classify_surface(mn, mx, name=""):
    """挂载语义由几何决定；只有「薄板」这一类要借族来分是挂的还是站的。"""
    height = mx[1] - mn[1]
    width = mx[0] - mn[0]
    if abs(mx[1]) < 0.006 and mn[1] < -0.012 and height > 0.01:
        return "ceiling"
    if abs(mn[0]) < 0.006 and mx[0] > 0.008 and height > 0.02:
        # 「贴着墙」不等于「挂得上」。真正挂墙的东西从墙面往外伸不会超过 90 厘米
        # —— 再深就是背靠墙站着的大件：1.31 米的阁楼床、1.25 米的上下铺、
        # 1.24 米的写字台、0.94 米的双层床。这些按挂墙件处理会被吊在半空，
        # 转 90° 之后还会横过来，是最不像家具的一类。
        # 原版挂墙件里最深的是「墙上挂的自行车」86 厘米，90 厘米这条线两边都不碰。
        if width <= 0.90:
            return "wall"
    # 一部分挂墙件（画、海报、灯带、洞洞板）的 pivot 在板子中间而不是墙面，
    # minX 因此不是 0，只按上面两条会被判成落地件 —— 结果就是「一幅画站在地上」。
    # 它们在几何上都是「很薄的板 + 有一定高度」，补这条把七十多件收回来。
    #
    # 只看绝对厚度不够：画框实测 5～8cm，立式水龙头 6cm、蜡烛 6cm、手刹 6cm
    # 也在同一个区间，用 6cm 当阈值就会把它们一起判成挂墙件。
    # 真正的区别在「相对厚度」——画板的厚度只有另一个方向的 3%～8%，
    # 水龙头是 19%、蜡烛 23%。按 10% 切开，两者分得干干净净。
    depth = mx[2] - mn[2]
    thin = width <= 0.08 and width <= 0.10 * max(height, depth)
    if thin and height >= 0.25:
        return "wall"

    # 还有一类薄板，几何上完全判不出来：画框 vs 落地屏风。
    # 两者都是「一块很薄的板 + 有一定高度」，尺寸区间还重叠
    # （CustomPicture1 30×50cm，Room divider 183×196cm）。
    # 区别只在「挂」还是「站」，只能看族：wallDecor 是挂的，
    # prop / structure（屏风、玻璃隔墙、纱门）是站的。
    #
    # 量的是 XZ 两轴里较薄的那一轴 —— 画框的薄边可能朝 X 也可能朝 Z，
    # 按固定轴量会漏掉一半。
    span_x = mx[0] - mn[0]
    span_z = mx[2] - mn[2]
    thickness = min(span_x, span_z)
    breadth = max(span_x, span_z)
    if (family_of(name, "floor") == "wallDecor"
            and thickness <= 0.08 and breadth >= 0.20 and height >= 0.20):
        return "wall"
    return "floor"


# ---------------------------------------------------------------------------
# 分类（仅用于家具库浏览，不参与造型）
# ---------------------------------------------------------------------------

FAMILY_RULES = [
    ("light", ("lamp", "light", "chandelier", "sconce", "lantern", "garland", "neon", "led")),
    ("computer", ("monitor", "pc ", "pc_", "keyboard", "mouse", "laptop", "gpu", "printer",
                  "console", "gamepad", "joystick", "webcam", "router", "hard drive",
                  "motherboard", "cpu", "headphone", "microphone", "speaker")),
    ("sanitary", ("toilet", "sink", "bathtub", "bath", "shower", "towel", "soap", "mirror")),
    ("kitchen", ("fridge", "oven", "stove", "kettle", "microwave", "dishwasher", "cooker",
                 "coffee", "toaster", "blender", "cutting board", "pan", "pot", "spice")),
    ("flora", ("plant", "flower", "tree", "cactus", "grass", "leaf", "leaves", "bonsai",
               "succulent", "herb", "pumpkin", "greens")),
    ("textile", ("rug", "carpet", "curtain", "pillow", "cushion", "blanket", "quilt", "mat",
                 "mattress", "towel", "tapestry", "cloth", "sheet")),
    ("bed", ("bed", "bunk", "crib")),
    ("seating", ("chair", "sofa", "couch", "stool", "bench", "armchair", "seat", "pouf",
                 "beanbag", "ottoman")),
    ("table", ("table", "desk", "counter", "nightstand", "sideboard", "vanity")),
    ("casework", ("cabinet", "closet", "wardrobe", "drawer", "dresser", "cupboard", "locker",
                  "chest")),
    ("shelving", ("shelf", "shelves", "rack", "bookcase", "bookshelf", "stand", "pegboard",
                  "hanger")),
    ("screen", ("tv", "television", "projector", "screen", "whiteboard", "blackboard")),
    ("wallDecor", ("poster", "picture", "painting", "frame", "clock", "flag", "banner",
                   "wall panel", "wall decor", "map", "photo", "art")),
    ("appliance", ("washer", "dryer", "vacuum", "fan", "heater", "air conditioner",
                   "humidifier", "purifier", "iron")),
    ("machine", ("3d printer", "laser", "cnc", "drill", "saw", "lathe", "welder", "server")),
    ("instrument", ("guitar", "piano", "drum", "violin", "keyboard synth", "synth", "amp",
                    "turntable", "vinyl", "cello", "ukulele", "saxophone", "trumpet")),
    ("gym", ("dumbbell", "barbell", "treadmill", "bench press", "yoga", "bike", "bicycle",
             "skateboard", "punching", "weight")),
    ("cage", ("cage", "aquarium", "terrarium", "pet", "cat house", "birdhouse", "dog")),
    ("vehicle", ("car", "suv", "truck", "motorcycle", "scooter", "wheels", "tire")),
    ("tool", ("tool", "wrench", "hammer", "screwdriver", "pliers", "toolbox")),
    ("storage", ("box", "basket", "bin", "crate", "container", "bag", "jar", "bottle", "can")),
    ("structure", ("door", "window", "stairs", "staircase", "column", "pillar", "wall",
                   "ceiling", "floor", "divider", "panel", "beam", "arch")),
    ("prop", ("book", "vase", "trophy", "ball", "toy", "figure", "statue", "decoration",
              "decor", "candle", "food", "fruit", "vegetable", "drink", "cup", "plate")),
]


def family_of(name: str, surface: str) -> str:
    low = name.lower()
    for fam, keys in FAMILY_RULES:
        for k in keys:
            if k in low:
                return fam
    if surface == "wall":
        return "wallDecor"
    if surface == "ceiling":
        return "light"
    return "prop"


# ---------------------------------------------------------------------------
# 生成 Swift
# ---------------------------------------------------------------------------


def swift_string(s):
    return s.replace("\\", "\\\\").replace('"', '\\"')


def catalog_swift(items, order_ids):
    by_id = {}
    for it in items:
        by_id.setdefault(it["id"], it)
    lines = []
    lines.append("import Foundation")
    lines.append("")
    lines.append("/// MDS 全量家具表（由 `Tools/room-assets/extract_furniture.py` 自动生成，勿手改）。")
    lines.append("///")
    lines.append("/// 数据来源：本机 `MDS.app` 的 Addressables 主包，逐件读取 prefab 的")
    lines.append("/// MeshFilter → Mesh 顶点，沿 Transform 层级（含根节点 100 倍缩放）合成世界坐标，")
    lines.append("/// 再取 AABB。已核实世界单位为**米**，`Cozy bed` = 1.30 × 0.99 × 1.81。")
    lines.append("///")
    lines.append("/// `surface` 由几何本身判定，不靠名字猜：")
    lines.append("/// - `floor`：`minY ≈ 0`，XZ 居中，pivot 在地面；")
    lines.append("/// - `wall`：`minX ≈ 0` 且朝 +X 伸展，pivot 在墙面；")
    lines.append("/// - `ceiling`：`maxY ≈ 0` 且朝 -Y 下垂，pivot 在天花板。")
    lines.append("///")
    lines.append("/// 尺寸和造型都已经过**放置层归一化**：落地件底面贴 y=0、水平居中；")
    lines.append("/// 挂墙件板面贴 z=0（朝 +z 往房间里长）、沿墙与上下居中；吊顶件顶面贴 y=0。")
    lines.append("/// 所以这里读到的宽/深就是家具在房间里真正的横向/纵深尺寸，")
    lines.append("/// 挂墙件的「深」是离墙凸出的厚度。")
    lines.append("enum MDSFurnitureCatalog {")
    lines.append("    /// 每行：`id|名称|族|挂载|宽cm|高cm|深cm|旗标`")
    lines.append("    /// 旗标：1 可染色 · 2 可镜像 · 4 有碰撞")
    lines.append("    static let tables: [String] = [")
    current = None
    for it in items:
        if it["family"] != current:
            current = it["family"]
            lines.append(f'        // {current} · {FAMILY_TITLE.get(current, current)} · {sum(1 for x in items if x["family"] == current)} 件')
            lines.append('        """')
        lines.append(
            f'        {it["id"]}|{it["name"]}|{it["family"]}|{it["surface"]}|'
            f'{it["w"]}|{it["h"]}|{it["d"]}|{it["flags"]}'
        )
        nxt = items[items.index(it) + 1] if items.index(it) + 1 < len(items) else None
        if nxt is None or nxt["family"] != current:
            # 每个族是一个独立的多行字符串，必须用逗号分隔；Swift 允许尾随逗号。
            lines.append('        """,')
    lines.append("    ]")
    lines.append("}")
    return "\n".join(lines) + "\n"


FAMILY_TITLE = {
    "bed": "床", "seating": "座椅沙发", "table": "桌台", "casework": "柜类",
    "shelving": "架类", "screen": "屏幕", "computer": "电脑外设", "light": "灯具",
    "flora": "绿植", "textile": "织物", "wallDecor": "墙面装饰", "sanitary": "卫浴",
    "kitchen": "厨房", "appliance": "家电", "machine": "机械", "instrument": "乐器",
    "prop": "摆件杂物", "storage": "收纳", "gym": "健身", "cage": "笼舍",
    "vehicle": "载具", "tool": "工具", "structure": "结构件",
}


def geometry_swift(items):
    payload = bytearray()
    for it in items:
        payload += struct.pack("<H", len(it["parts"]))
        for p in it["parts"]:
            payload += p.record()
    blob = base64.b64encode(bytes(payload)).decode("ascii")
    chunks = [blob[i : i + 120] for i in range(0, len(blob), 120)]
    lines = [
        "import Foundation",
        "",
        "/// 逐件家具造型数据（由 `Tools/room-assets/extract_furniture.py` 自动生成，勿手改）。",
        "///",
        "/// 每件家具是一组真实部件：从原版 prefab 的网格顶点聚类出连通块，再逐块拟合",
        "/// 成盒 / 圆柱 / 圆台 / 球，并记录世界位置、真实尺寸和材质基色。",
        "/// 因此同族家具不再共用同一套轮廓——每件都来自它自己的模型。",
        "///",
        "/// 编码：base64 → 逐件 `u16 部件数` + N × 16 字节记录。",
        "/// 记录：`u8 shape|axis<<4`、`i16 center.xyz`（毫米）、`u16 size.xyz`（毫米）、`u8 rgb`。",
        "enum MDSFurnitureGeometryData {",
        f"    /// {len(items)} 件，{sum(len(i['parts']) for i in items)} 个部件，"
        f"{len(payload)} 字节。",
        "    /// 与 payload 里的记录一一对应（同一顺序）。",
        "    static let itemIDs: [String] = [",
    ]
    id_chunks = [items[i : i + 8] for i in range(0, len(items), 8)]
    for group in id_chunks:
        joined = ", ".join('"' + it["id"] + '"' for it in group)
        lines.append("        " + joined + ",")
    lines.append("    ]")
    lines.append("")
    lines.append("    static let payloadBase64: String = [")
    for c in chunks:
        lines.append(f'        "{c}",')
    lines.append('    ].joined()')
    lines.append("}")
    return "\n".join(lines) + "\n"


def export_obj(game: Game, path_id: int, name: str, out_path: str) -> int:
    """把原版网格按世界坐标导成 OBJ，用于和拟合结果做同视角对照。"""
    verts = []
    faces = []
    colors = []

    def walk(tr, parent):
        lin, pos = transform_of(tr, parent)
        try:
            go = tr.m_GameObject.read()
        except Exception:
            go = None
        if go is not None:
            mats = []
            try:
                rend = next(
                    (
                        c.component.read()
                        for c in go.m_Component
                        if hasattr(c, "component")
                        and type(c.component.read()).__name__ == "MeshRenderer"
                    ),
                    None,
                )
                if rend is not None:
                    for mp in rend.m_Materials:
                        mats.append(game.material_color(mp))
            except Exception:
                pass
            for comp in go.m_Component:
                ptr = comp.component if hasattr(comp, "component") else comp
                try:
                    co = ptr.read()
                except Exception:
                    continue
                if type(co).__name__ != "MeshFilter" or not co.m_Mesh or not co.m_Mesh.path_id:
                    continue
                try:
                    mesh = co.m_Mesh.read()
                    h = MeshHandler(mesh)
                    h.process()
                except Exception:
                    continue
                if not h.m_Vertices or not h.m_IndexBuffer:
                    continue
                base = len(verts)
                for v in h.m_Vertices:
                    w = mat_apply(lin, (v[0], v[1], v[2]))
                    verts.append(to_scn((w[0] + pos[0], w[1] + pos[1], w[2] + pos[2])))
                ib = h.m_IndexBuffer
                tri_total = len(ib) // 3
                for si, sm in enumerate(mesh.m_SubMeshes):
                    first = sm.firstByte // 2 if mesh.m_Use16BitIndices else sm.firstByte // 4
                    count = sm.indexCount // 3
                    col = mats[si] if si < len(mats) else (0.7, 0.7, 0.7)
                    for t in range(first, min(first + count, tri_total)):
                        a, b, c = ib[t * 3], ib[t * 3 + 1], ib[t * 3 + 2]
                        if max(a, b, c) >= len(h.m_Vertices):
                            continue
                        faces.append((base + a + 1, base + b + 1, base + c + 1))
                        colors.append(col)
        for ch in tr.m_Children:
            try:
                ct = ch.read()
            except Exception:
                continue
            walk(ct, (lin, pos))

    walk(game.transform(path_id), None)
    with open(out_path, "w", encoding="ascii") as f:
        f.write(f"# {name} - My Dream Setup\n")
        for p in verts:
            f.write(f"v {p[0]:.5f} {p[1]:.5f} {p[2]:.5f}\n")
        for a, b, c in faces:
            f.write(f"f {a} {b} {c}\n")
    with open(out_path + ".colors", "w", encoding="ascii") as f:
        for col in colors:
            f.write(f"{col[0]:.4f} {col[1]:.4f} {col[2]:.4f}\n")
    return len(faces)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--probe", help="只打印这一件家具的层级/包围盒/部件")
    ap.add_argument("--obj", help="把这一件的原版网格导出到指定目录（对照用）")
    ap.add_argument("--limit", type=int, default=0)
    ap.add_argument("--write", action="store_true", help="写回项目 Swift 文件")
    ap.add_argument("--report", help="把逐件结果写成 json 供核对")
    args = ap.parse_args()

    game = Game()
    roots = []
    for o in game.env.objects:
        if o.type.name != "Transform":
            continue
        try:
            t = o.read()
        except Exception:
            continue
        if t.m_Father and t.m_Father.path_id != 0:
            continue
        try:
            go = t.m_GameObject.read()
        except Exception:
            continue
        roots.append((o.path_id, go.m_Name))

    if args.obj:
        os.makedirs(args.obj, exist_ok=True)
        for pid, name in roots:
            if args.probe and name != args.probe:
                continue
            item = extract_item(game, pid, name)
            if not item.parts:
                continue
            safe = re.sub(r"[^A-Za-z0-9._-]+", "_", name)
            n = export_obj(game, pid, name, os.path.join(args.obj, safe + ".obj"))
            print(f"{name}: {n} 三角形 → {safe}.obj")
        return

    if args.probe:
        for pid, name in roots:
            if name != args.probe:
                continue
            item = extract_item(game, pid, name)
            print(f"{name}: surface={item.surface} bbox="
                  f"({item.min[0]:.3f},{item.min[1]:.3f},{item.min[2]:.3f}).."
                  f"({item.max[0]:.3f},{item.max[1]:.3f},{item.max[2]:.3f}) "
                  f"tris={item.triangles} parts={len(item.parts)}")
            for p in item.parts:
                print(f"   shape={p.shape} axis={p.axis} c=({p.center[0]:.3f},{p.center[1]:.3f},{p.center[2]:.3f}) "
                      f"s=({p.size[0]:.3f},{p.size[1]:.3f},{p.size[2]:.3f}) "
                      f"rgb=({p.color[0]:.2f},{p.color[1]:.2f},{p.color[2]:.2f}) w={p.weight:.4f}")
            if args.report:
                json.dump(
                    {
                        "name": name,
                        "surface": item.surface,
                        "min": item.min,
                        "max": item.max,
                        "parts": [
                            {
                                "shape": p.shape,
                                "axis": p.axis,
                                "center": list(p.center),
                                "size": list(p.size),
                                "color": [lin2srgb(p.color[0]), lin2srgb(p.color[1]), lin2srgb(p.color[2])],
                            }
                            for p in item.parts
                        ],
                    },
                    open(args.report, "w"),
                )
                print("部件已写入", args.report)
        return

    # 复用现有目录，保证 id 与玩家存档一致
    cat_path = os.path.join(ROOM_DIR, "MDSFurnitureCatalog.swift")
    existing = []
    if os.path.exists(cat_path):
        text = open(cat_path, encoding="utf-8").read()
        for line in text.splitlines():
            m = re.match(r"\s+(mds\.[a-z0-9.]+)\|([^|]*)\|([^|]*)\|([^|]*)\|", line)
            if m:
                existing.append((m.group(1), m.group(2)))
    # 这三件的 prefab 名称带尾随空格，早先的流水线用精确匹配没对上，
    # 一度从目录里掉出去过。这里补回来，保证玩家存档里的 id 仍然能解析。
    recovered = [
        ("mds.monitor.on.mount.single", "Monitor on mount single"),
        ("mds.pixel.led.diplay.2", "Pixel led diplay 2"),
        ("mds.cup.2", "Cup 2"),
    ]
    known = {item_id for item_id, _ in existing}
    for item_id, name in recovered:
        if item_id not in known:
            existing.append((item_id, name))

    print(f"现有目录 {len(existing)} 条")

    # prefab 名称里带尾随空格、连续空格（'Cup  2 '、'Pixel led diplay 2 '），
    # 目录里的显示名是归一化过的，查表前必须同样归一化，否则会误判为缺失。
    def norm(name):
        return " ".join(name.split())

    # 原版里有 93 组同名 prefab。其中十来组是「同一件家具的另一份实例」，
    # 但根节点缩放是 1 而不是 100 —— 整件缩成几厘米，进目录就成了「2cm 的床」。
    # 名字完全一样，尺寸差 100 倍，靠名字分不出谁对。
    # 判据只有一条：真实家具没有小于 5cm 的（踢脚线转角那种 2cm 模块确实存在，
    # 但它们没有同名兄弟，走不到这条分支）。所以第一份是退化残件时，改取最大的一份。
    by_name = {}
    for pid, name in roots:
        by_name.setdefault(norm(name), []).append(pid)

    def diagonal(pid, name):
        try:
            it = extract_item(game, pid, name)
        except Exception:
            return 0.0
        if not it.parts:
            return 0.0
        return math.dist(it.min, it.max)

    resolved = {}
    for key, pids in by_name.items():
        first = pids[0]
        if len(pids) == 1 or diagonal(first, key) >= 0.05:
            resolved[key] = first
            continue
        rivals = sorted(((diagonal(p, key), p) for p in pids[1:]), key=lambda t: -t[0])
        if rivals and rivals[0][0] >= 0.05:
            resolved[key] = rivals[0][1]
            print(f"  同名残件已替换：{key!r} 取最大的一份")
        else:
            resolved[key] = first
    by_name = resolved

    run_start = time.time()
    batch_start = run_start
    items = []
    missing = []
    for idx, (item_id, name) in enumerate(existing):
        pid = by_name.get(norm(name))
        if pid is None:
            missing.append((item_id, name))
            continue
        item = extract_item(game, pid, name)
        if not item.parts:
            missing.append((item_id, name))
            continue
        w = item.max[0] - item.min[0]
        h = item.max[1] - item.min[1]
        d = item.max[2] - item.min[2]
        items.append(
            {
                "id": item_id,
                "name": name,
                "family": family_of(name, item.surface),
                "surface": item.surface,
                "w": max(1, int(round(w * 100))),
                "h": max(1, int(round(h * 100))),
                "d": max(1, int(round(d * 100))),
                "flags": 7,
                "parts": item.parts,
                "min": item.min,
                "max": item.max,
                "tris": item.triangles,
            }
        )
        if (idx + 1) % 100 == 0:
            now = time.time()
            print(
                f"  {idx + 1}/{len(existing)} … 本批 {now - batch_start:.1f}s  "
                f"累计 {now - run_start:.0f}s",
                flush=True,
            )
            batch_start = now

    print(f"提取成功 {len(items)} 件，缺失 {len(missing)} 件")
    for m in missing[:20]:
        print("   缺:", m)
    if args.report:
        json.dump(
            [
                {k: v for k, v in it.items() if k != "parts"}
                | {"parts": len(it["parts"])}
                for it in items
            ],
            open(args.report, "w"),
            ensure_ascii=False,
        )
    if args.write:
        order = {f: i for i, f in enumerate(FAMILY_TITLE)}
        items.sort(key=lambda it: (order.get(it["family"], 99), it["id"]))
        open(cat_path, "w", encoding="utf-8").write(catalog_swift(items, existing))
        open(os.path.join(ROOM_DIR, "MDSFurnitureGeometry.swift"), "w", encoding="utf-8").write(
            geometry_swift(items)
        )
        print("已写入目录与造型数据")


if __name__ == "__main__":
    main()
