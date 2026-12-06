#!/usr/bin/env python3
"""将本机 My Dream Setup 安装包中的 2,018 件家具原始 3D 网格（含顶点、法线、子网格与材质）
直接打包写入 TodayFocus 项目资源 `Apps/FocusSessionApp/HomeGame/Resources/MDSFurnitureMeshes.bin`。

二进制格式 (MDSM v1, 小端序)
----------------------------
Header:
  4B  magic = b"MDSM"
  u32 version = 1
  u32 itemCount

Directory (itemCount 条):
  u8  idLen
  ... id UTF-8 字节
  u32 offset           (距文件头的字节偏移)
  u32 compressedSize   (Raw Deflate RFC-1951 字节数，供 Swift NSData.decompressed(using: .zlib) 直接解压)
  u32 uncompressedSize (解压后字节数)

Item Payload (解压后):
  f32 minX, minY, minZ (12B)
  f32 spanX, spanY, spanZ (12B)
  u32 vertexCount      (4B)
  u16 submeshCount     (2B)
  u8  indexBytes       (1B: 2 表示 UInt16 索引, 4 表示 UInt32 索引)
  u8  flags            (1B: 预留 0)
  --- 32B Header 结束 ---
  Positions: vertexCount * 3 * u16 (6 * vertexCount 字节)
  Normals:   vertexCount * 3 * i8  (3 * vertexCount 字节，末尾按 4 字节对齐补零)
  Submeshes (submeshCount 个，每个均 4 字节对齐):
    u8  r, g, b, a                     (sRGB 基色与透明度)
    u8  roughness, metalness, emission, flags
    u32 triangleCount
    Indices: triangleCount * 3 * indexBytes 字节 (末尾按 4 字节对齐补零)
"""

from __future__ import annotations

import math
import os
import re
import struct
import sys
import time
import zlib

import numpy as np
import UnityPy
from UnityPy.helpers.MeshHelper import MeshHandler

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
RES_DIR = os.path.join(PROJECT, "Apps/FocusSessionApp/HomeGame/Resources")
OUT_BIN = os.path.join(RES_DIR, "MDSFurnitureMeshes.bin")


def lin2srgb_u8(c: float) -> int:
    c = max(0.0, min(1.0, float(c)))
    s = 12.92 * c if c <= 0.0031308 else 1.055 * (c ** (1.0 / 2.4)) - 0.055
    return int(max(0, min(255, round(s * 255.0))))


def quat_matrix_np(q) -> np.ndarray:
    x, y, z, w = float(q.x), float(q.y), float(q.z), float(q.w)
    n = math.sqrt(x * x + y * y + z * z + w * w) or 1.0
    x, y, z, w = x / n, y / n, z / n, w / n
    return np.array(
        [
            [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
            [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
            [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
        ],
        dtype=np.float32,
    )


def transform_of_np(tr, parent=None):
    r = quat_matrix_np(tr.m_LocalRotation)
    s = np.array([tr.m_LocalScale.x, tr.m_LocalScale.y, tr.m_LocalScale.z], dtype=np.float32)
    lin = r * s[None, :]
    pos = np.array([tr.m_LocalPosition.x, tr.m_LocalPosition.y, tr.m_LocalPosition.z], dtype=np.float32)
    if parent is None:
        return lin, pos
    plin, ppos = parent
    return plin @ lin, plin @ pos + ppos


def pivot_shift(surface: str, mn: np.ndarray, mx: np.ndarray) -> np.ndarray:
    cx = -(mn[0] + mx[0]) * 0.5
    cz = -(mn[2] + mx[2]) * 0.5
    if surface == "floor":
        return np.array([cx, -mn[1], cz], dtype=np.float32)
    if surface == "wall":
        return np.array([cx, -(mn[1] + mx[1]) * 0.5, -mn[2]], dtype=np.float32)
    return np.array([cx, -mx[1], cz], dtype=np.float32)


class BundleExtractor:
    def __init__(self, bundle_path: str):
        t0 = time.time()
        self.env = UnityPy.load(bundle_path)
        self.objects = {o.path_id: o for o in self.env.objects}
        self.mesh_cache = {}
        self.mat_cache = {}
        self.tex_cache = {}
        print(f"[1/4] 已加载 MDS 资源包 ({len(self.objects):,} 个对象, {time.time() - t0:.1f}s)")

    def get_texture_array(self, tex_ptr) -> np.ndarray | None:
        pid = tex_ptr.path_id if tex_ptr else 0
        if not pid:
            return None
        if pid in self.tex_cache:
            return self.tex_cache[pid]
        arr = None
        try:
            tex = tex_ptr.read()
            img = tex.image.convert("RGB")
            arr = np.asarray(img, dtype=np.uint8)
        except Exception:
            arr = None
        self.tex_cache[pid] = arr
        return arr

    def get_material_info(self, mat_ptr):
        """返回 (r_u8, g_u8, b_u8, a_u8, rough_u8, metal_u8, emis_u8, tex_array_or_None)"""
        pid = mat_ptr.path_id if mat_ptr else 0
        if pid in self.mat_cache:
            return self.mat_cache[pid]
        r_lin, g_lin, b_lin, a_lin = 0.72, 0.72, 0.74, 1.0
        roughness = 0.82
        metalness = 0.0
        emission = 0.0
        tex_arr = None
        if pid:
            try:
                m = mat_ptr.read()
                props = m.m_SavedProperties
                cdict = dict(props.m_Colors)
                fdict = dict(props.m_Floats)
                base = cdict.get("_BaseColor") or cdict.get("_Color")
                if base is not None:
                    r_lin, g_lin, b_lin = float(base.r), float(base.g), float(base.b)
                    if fdict.get("_Surface", 0.0) == 1.0 and float(base.a) < 0.95:
                        a_lin = max(0.25, float(base.a))
                if "_Smoothness" in fdict:
                    roughness = 1.0 - max(0.0, min(1.0, float(fdict["_Smoothness"])))
                if "_Metallic" in fdict:
                    metalness = max(0.0, min(1.0, float(fdict["_Metallic"])))
                em = cdict.get("_EmissionColor") or cdict.get("_EMISSION_COLOR")
                if em is not None:
                    em_max = max(float(em.r), float(em.g), float(em.b))
                    if em_max > 0.05:
                        emission = min(1.0, em_max)
                        if r_lin + g_lin + b_lin < 0.15:
                            r_lin, g_lin, b_lin = (
                                float(em.r) / em_max,
                                float(em.g) / em_max,
                                float(em.b) / em_max,
                            )
                for k, v in props.m_TexEnvs:
                    if k in ("_BaseMap", "_MainTex") and v.m_Texture and v.m_Texture.path_id:
                        tex_arr = self.get_texture_array(v.m_Texture)
                        if tex_arr is not None:
                            break
            except Exception:
                pass
        info = (
            lin2srgb_u8(r_lin),
            lin2srgb_u8(g_lin),
            lin2srgb_u8(b_lin),
            int(round(a_lin * 255.0)),
            int(round(roughness * 255.0)),
            int(round(metalness * 255.0)),
            int(round(emission * 255.0)),
            tex_arr,
        )
        self.mat_cache[pid] = info
        return info

    def get_mesh(self, mesh_ptr):
        """返回 (verts_f32[N,3], norms_f32[N,3], uvs_f32[N,2] or None, submeshes_list[tris_u32[M,3]])"""
        pid = mesh_ptr.path_id if mesh_ptr else 0
        if pid in self.mesh_cache:
            return self.mesh_cache[pid]
        try:
            mesh = mesh_ptr.read()
            h = MeshHandler(mesh)
            h.process()
            if not h.m_Vertices or not h.m_IndexBuffer:
                self.mesh_cache[pid] = None
                return None
            verts = np.asarray(h.m_Vertices, dtype=np.float32)[:, :3]
            n_verts = len(verts)
            if h.m_Normals and len(h.m_Normals) == n_verts:
                norms = np.asarray(h.m_Normals, dtype=np.float32)[:, :3]
            else:
                norms = None
            if h.m_UV0 and len(h.m_UV0) == n_verts:
                uvs = np.asarray(h.m_UV0, dtype=np.float32)[:, :2]
            else:
                uvs = None
            ib = np.asarray(h.m_IndexBuffer, dtype=np.uint32)
            submeshes = []
            for sm in mesh.m_SubMeshes:
                first = sm.firstByte // 2 if mesh.m_Use16BitIndices else sm.firstByte // 4
                cnt = (sm.indexCount // 3) * 3
                sub_ib = ib[first : first + cnt]
                if len(sub_ib) >= 3:
                    tris = sub_ib.reshape(-1, 3)
                    valid = (tris[:, 0] < n_verts) & (tris[:, 1] < n_verts) & (tris[:, 2] < n_verts)
                    tris = tris[valid]
                    if len(tris) > 0:
                        submeshes.append(tris)
                    else:
                        submeshes.append(np.zeros((0, 3), dtype=np.uint32))
                else:
                    submeshes.append(np.zeros((0, 3), dtype=np.uint32))
            if norms is None:
                norms = np.zeros_like(verts)
                for tris in submeshes:
                    if len(tris) > 0:
                        v0 = verts[tris[:, 0]]
                        v1 = verts[tris[:, 1]]
                        v2 = verts[tris[:, 2]]
                        fn = np.cross(v1 - v0, v2 - v0)
                        np.add.at(norms, tris[:, 0], fn)
                        np.add.at(norms, tris[:, 1], fn)
                        np.add.at(norms, tris[:, 2], fn)
                lengths = np.linalg.norm(norms, axis=1, keepdims=True)
                norms = np.where(lengths > 1e-8, norms / lengths, np.array([0.0, 1.0, 0.0], dtype=np.float32))
            res = (verts, norms, uvs, submeshes)
        except Exception:
            res = None
        self.mesh_cache[pid] = res
        return res

    def extract_item_payload(self, root_pid: int, surface: str) -> bytes | None:
        root_tr = self.objects[root_pid].read()

        def collect(require_enabled: bool):
            chunks_v = []
            chunks_n = []
            # mat_key -> list of global triangle arrays
            mat_tris: dict[tuple[int, int, int, int, int, int, int], list[np.ndarray]] = {}
            v_offset = 0

            def walk(tr, parent):
                nonlocal v_offset
                try:
                    go = tr.m_GameObject.read()
                except Exception:
                    return
                if require_enabled and not getattr(go, "m_IsActive", 1):
                    return
                lin, pos = transform_of_np(tr, parent)

                mf = None
                mr = None
                for c in go.m_Component:
                    ptr = c.component if hasattr(c, "component") else c
                    try:
                        co = ptr.read()
                    except Exception:
                        continue
                    tname = type(co).__name__
                    if tname == "MeshFilter":
                        mf = co
                    elif tname == "MeshRenderer":
                        mr = co

                if mf is not None and mf.m_Mesh and mf.m_Mesh.path_id:
                    if not require_enabled or (mr is not None and getattr(mr, "m_Enabled", 1)):
                        mdata = self.get_mesh(mf.m_Mesh)
                        if mdata is not None:
                            verts, norms, uvs, submeshes = mdata
                            mats = []
                            if mr is not None:
                                for mp in mr.m_Materials:
                                    mats.append(self.get_material_info(mp))
                            if not mats:
                                mats.append((184, 184, 189, 255, 210, 0, 0, None))

                            # 世界坐标转换 + Unity 左手系转 SceneKit 右手系 (z -> -z)
                            w_verts = verts @ lin.T + pos
                            w_verts[:, 2] = -w_verts[:, 2]

                            det = float(np.linalg.det(lin))
                            if abs(det) > 1e-10:
                                n_mat = np.linalg.inv(lin).T
                            else:
                                n_mat = lin
                            w_norms = norms @ n_mat.T
                            w_norms[:, 2] = -w_norms[:, 2]
                            n_len = np.linalg.norm(w_norms, axis=1, keepdims=True)
                            w_norms = np.where(
                                n_len > 1e-8,
                                w_norms / n_len,
                                np.array([0.0, 1.0, 0.0], dtype=np.float32),
                            )

                            # Z 轴翻转改变了手系：当 det(lin) > 0 时需要翻转三角形绕序 (0, 2, 1)
                            flip_winding = det >= 0.0

                            base_v = v_offset
                            chunks_v.append(w_verts)
                            chunks_n.append(w_norms)
                            v_offset += len(w_verts)

                            for si, tris in enumerate(submeshes):
                                if len(tris) == 0:
                                    continue
                                if flip_winding:
                                    g_tris = tris[:, [0, 2, 1]] + base_v
                                else:
                                    g_tris = tris + base_v

                                mat_info = mats[si] if si < len(mats) else mats[-1]
                                r, g, b, a, rough, metal, emis, tex_arr = mat_info

                                if tex_arr is not None and uvs is not None:
                                    # 从贴图在每个三角形 UV 重心采样真实色彩
                                    H, W, _ = tex_arr.shape
                                    uv0 = uvs[tris[:, 0]]
                                    uv1 = uvs[tris[:, 1]]
                                    uv2 = uvs[tris[:, 2]]
                                    uv_c = (uv0 + uv1 + uv2) / 3.0
                                    px = np.clip(((uv_c[:, 0] % 1.0) * (W - 1)).astype(np.int32), 0, W - 1)
                                    py = np.clip((((1.0 - (uv_c[:, 1] % 1.0)) % 1.0) * (H - 1)).astype(np.int32), 0, H - 1)
                                    sampled = tex_arr[py, px]  # [M, 3] uint8 (已在 sRGB 空间)
                                    # 量化到 16 阶色板以聚合相同色块，避免连续渐变贴图拆成上千子网格
                                    q_rgb = (sampled // 16) * 16 + 8
                                    packed_rgb = (
                                        (q_rgb[:, 0].astype(np.uint32) << 16)
                                        | (q_rgb[:, 1].astype(np.uint32) << 8)
                                        | q_rgb[:, 2].astype(np.uint32)
                                    )
                                    uniq_cols, inv_cols = np.unique(packed_rgb, return_inverse=True)
                                    if len(uniq_cols) <= 24:
                                        for ci, col_val in enumerate(uniq_cols):
                                            cr = int((col_val >> 16) & 0xFF)
                                            cg = int((col_val >> 8) & 0xFF)
                                            cb = int(col_val & 0xFF)
                                            key = (cr, cg, cb, a, rough, metal, emis)
                                            mat_tris.setdefault(key, []).append(g_tris[inv_cols == ci])
                                    else:
                                        # 连续高细节照片贴图：取采样中位/均值主色
                                        mean_rgb = sampled.mean(axis=0)
                                        key = (
                                            int(round(mean_rgb[0])),
                                            int(round(mean_rgb[1])),
                                            int(round(mean_rgb[2])),
                                            a,
                                            rough,
                                            metal,
                                            emis,
                                        )
                                        mat_tris.setdefault(key, []).append(g_tris)
                                else:
                                    key = (r, g, b, a, rough, metal, emis)
                                    mat_tris.setdefault(key, []).append(g_tris)

                for ch in tr.m_Children:
                    try:
                        ct = ch.read()
                    except Exception:
                        continue
                    walk(ct, (lin, pos))

            walk(root_tr, None)
            return chunks_v, chunks_n, mat_tris

        chunks_v, chunks_n, mat_tris = collect(require_enabled=True)
        if not chunks_v or not mat_tris:
            chunks_v, chunks_n, mat_tris = collect(require_enabled=False)
        if not chunks_v or not mat_tris:
            return None

        all_v = np.vstack(chunks_v)
        all_n = np.vstack(chunks_n)

        # 仅保留被有效三角形引用的顶点，剔除游离废点
        submesh_list = []
        for key, tri_arrays in mat_tris.items():
            merged = np.vstack(tri_arrays).astype(np.uint32)
            if len(merged) > 0:
                submesh_list.append((key, merged))
        if not submesh_list:
            return None

        used_mask = np.zeros(len(all_v), dtype=bool)
        for _, tris in submesh_list:
            used_mask[tris.ravel()] = True
        if not np.any(used_mask):
            return None

        mn_raw = all_v[used_mask].min(axis=0)
        mx_raw = all_v[used_mask].max(axis=0)

        # 挂墙件：若 X 比 Z 薄，绕 +Y 轴旋转 +90°: (x, y, z) -> (z, y, -x)
        if surface == "wall" and (mx_raw[0] - mn_raw[0]) < (mx_raw[2] - mn_raw[2]):
            vx = all_v[:, 0].copy()
            vz = all_v[:, 2].copy()
            all_v[:, 0] = vz
            all_v[:, 2] = -vx

            nx = all_n[:, 0].copy()
            nz = all_n[:, 2].copy()
            all_n[:, 0] = nz
            all_n[:, 2] = -nx

            mn_raw = all_v[used_mask].min(axis=0)
            mx_raw = all_v[used_mask].max(axis=0)

        # 统一对齐到房间放置层 Pivot
        shift = pivot_shift(surface, mn_raw, mx_raw)
        all_v += shift
        mn = mn_raw + shift
        mx = mx_raw + shift
        span = np.maximum(mx - mn, 1e-5)

        # 量化顶点坐标 (u16 x 3) 与法线 (i8 x 3)，并焊接完全重合的 (pos, norm) 顶点
        qv = np.clip(np.round((all_v - mn) / span * 65535.0), 0, 65535).astype(np.uint16)
        qn = np.clip(np.round(all_n * 127.0), -127, 127).astype(np.int8)

        # 仅在被引用的顶点上做 unique 焊接
        used_indices = np.flatnonzero(used_mask)
        remap_used = np.zeros(len(all_v), dtype=np.uint32)
        packed = np.empty(
            len(used_indices),
            dtype=[
                ("x", "<u2"),
                ("y", "<u2"),
                ("z", "<u2"),
                ("nx", "i1"),
                ("ny", "i1"),
                ("nz", "i1"),
            ],
        )
        packed["x"] = qv[used_indices, 0]
        packed["y"] = qv[used_indices, 1]
        packed["z"] = qv[used_indices, 2]
        packed["nx"] = qn[used_indices, 0]
        packed["ny"] = qn[used_indices, 1]
        packed["nz"] = qn[used_indices, 2]

        uniq_verts, inv = np.unique(packed, return_inverse=True)
        remap_used[used_indices] = inv.astype(np.uint32)

        v_count = len(uniq_verts)
        idx_bytes = 2 if v_count <= 65535 else 4
        idx_dtype = "<u2" if idx_bytes == 2 else "<u4"

        pos_out = np.empty((v_count, 3), dtype="<u2")
        pos_out[:, 0] = uniq_verts["x"]
        pos_out[:, 1] = uniq_verts["y"]
        pos_out[:, 2] = uniq_verts["z"]

        norm_out = np.empty((v_count, 3), dtype="i1")
        norm_out[:, 0] = uniq_verts["nx"]
        norm_out[:, 1] = uniq_verts["ny"]
        norm_out[:, 2] = uniq_verts["nz"]

        buf = bytearray()
        buf += struct.pack(
            "<ffffffIHBB",
            float(mn[0]),
            float(mn[1]),
            float(mn[2]),
            float(span[0]),
            float(span[1]),
            float(span[2]),
            v_count,
            len(submesh_list),
            idx_bytes,
            0,
        )
        buf += pos_out.tobytes()
        norm_bytes = norm_out.tobytes()
        buf += norm_bytes
        if len(buf) % 4 != 0:
            buf += b"\x00" * (4 - (len(buf) % 4))

        for (r, g, b, a, rough, metal, emis), tris in submesh_list:
            mapped_tris = remap_used[tris].astype(idx_dtype)
            tri_cnt = len(mapped_tris)
            buf += struct.pack("<BBBBBBBBI", r, g, b, a, rough, metal, emis, 0, tri_cnt)
            idx_raw = mapped_tris.tobytes()
            buf += idx_raw
            if len(buf) % 4 != 0:
                buf += b"\x00" * (4 - (len(buf) % 4))

        return bytes(buf)


def main():
    t_start = time.time()
    extractor = BundleExtractor(BUNDLE)

    # 读取所有根 Transform
    roots_by_name: dict[str, list[int]] = {}
    for o in extractor.env.objects:
        if o.type.name != "Transform":
            continue
        try:
            t = o.read()
            if t.m_Father and t.m_Father.path_id != 0:
                continue
            go = t.m_GameObject.read()
            norm_name = " ".join(go.m_Name.split())
            roots_by_name.setdefault(norm_name, []).append(o.path_id)
        except Exception:
            continue

    def bbox_diag(pid: int) -> float:
        try:
            tr = extractor.objects[pid].read()
            s = tr.m_LocalScale
            return float(max(abs(s.x), abs(s.y), abs(s.z)))
        except Exception:
            return 0.0

    resolved_roots: dict[str, int] = {}
    for key, pids in roots_by_name.items():
        if len(pids) == 1:
            resolved_roots[key] = pids[0]
        else:
            # 优先选取根缩放最大（100 倍正常比例而非退化 1 倍残件）的 prefab
            best_pid = max(pids, key=bbox_diag)
            resolved_roots[key] = best_pid

    cat_path = os.path.join(ROOM_DIR, "MDSFurnitureCatalog.swift")
    text = open(cat_path, encoding="utf-8").read()
    rows = re.findall(
        r"\s+(mds\.[a-z0-9.]+)\|([^|]*)\|([^|]*)\|([^|]*)\|(\d+)\|(\d+)\|(\d+)\|(\d+)",
        text,
    )
    print(f"[2/4] 目录共 {len(rows):,} 件家具，开始提取原始 3D 网格与材质...")

    entries = []
    total_verts = 0
    total_tris = 0
    total_raw_bytes = 0
    total_comp_bytes = 0

    for idx, (item_id, name, family, surface, w, h, d, flags) in enumerate(rows):
        norm_name = " ".join(name.split())
        pid = resolved_roots.get(norm_name)
        if pid is None:
            print(f"  [WARN] 未找到 prefab: {item_id} ({name})")
            continue
        payload = extractor.extract_item_payload(pid, surface)
        if payload is None:
            print(f"  [WARN] 空网格: {item_id} ({name})")
            continue

        v_cnt, sm_cnt = struct.unpack_from("<IH", payload, 24)
        total_verts += v_cnt

        c_obj = zlib.compressobj(6, zlib.DEFLATED, -15)
        comp = c_obj.compress(payload) + c_obj.flush()

        entries.append((item_id, comp, len(payload)))
        total_raw_bytes += len(payload)
        total_comp_bytes += len(comp)

        if (idx + 1) % 250 == 0 or (idx + 1) == len(rows):
            print(
                f"  已处理 {idx + 1:4d}/{len(rows)} 件 | 累计顶点: {total_verts:,} | "
                f"未压缩: {total_raw_bytes / 1048576:.1f} MB -> 压缩后: {total_comp_bytes / 1048576:.1f} MB "
                f"({time.time() - t_start:.1f}s)",
                flush=True,
            )

    os.makedirs(RES_DIR, exist_ok=True)
    header = bytearray(struct.pack("<4sII", b"MDSM", 1, len(entries)))
    dir_size = sum(1 + len(item_id.encode("utf-8")) + 12 for item_id, _, _ in entries)
    data_offset = len(header) + dir_size

    directory = bytearray()
    cur_offset = data_offset
    for item_id, comp, raw_len in entries:
        id_bytes = item_id.encode("utf-8")
        directory += struct.pack("<B", len(id_bytes))
        directory += id_bytes
        directory += struct.pack("<III", cur_offset, len(comp), raw_len)
        cur_offset += len(comp)

    with open(OUT_BIN, "wb") as f:
        f.write(header)
        f.write(directory)
        for _, comp, _ in entries:
            f.write(comp)

    file_mb = os.path.getsize(OUT_BIN) / 1048576.0
    print(
        f"[4/4] 写入完成: {OUT_BIN}\n"
        f"      收录模型: {len(entries):,}/{len(rows):,} 件\n"
        f"      总顶点数: {total_verts:,}\n"
        f"      文件大小: {file_mb:.2f} MB (解压前流大小: {total_raw_bytes / 1048576:.2f} MB)\n"
        f"      总耗时:   {time.time() - t_start:.1f}s"
    )


if __name__ == "__main__":
    main()
