#!/usr/bin/env python3
"""把三个精灵网格导出成 Swift 源码。"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bed  # noqa: E402
import desk  # noqa: E402
import shelf  # noqa: E402

# 已经存在于 HomePalette.colors 的键
EXISTING = set('KkxSsHhTtBbicCwWvfFgOopmMyYulLdnNaArRqzGJD EQVXZP'.replace(' ', ''))
# 本次新增的键
NEW = {'1': 'F0C89B', '2': 'D9A876', '3': 'B27C49', '4': '8A5B33',
       '5': '5F3B1F', '6': '3A2210', '7': 'FBF2E0', '8': 'E3CFAE',
       '9': 'D2745A', '0': 'A44E3A', '~': 'FFD98A'}

VALID = EXISTING | set(NEW)

specs = [
    ('bedQuilt', 'bed.quilt', bed.g, 1.5, 2.6, 1.05),
    ('deskOak', 'desk.oak', desk.g, 1.55, 1.05, 0.96),
    ('bookshelfOak', 'shelf.oak', shelf.g, 1.25, 0.75, 1.75),
]

lines = []
lines.append('import CoreGraphics')
lines.append('import Foundation')
lines.append('')
lines.append('/// 家具与陈设的逐像素精灵。')
lines.append('///')
lines.append('/// 这些字符网格由 `/tmp/tfharness/art` 下的绘制脚本生成后固化到这里，')
lines.append('/// 运行期不再做任何程序化造型，只做贴图与配色替换。')
lines.append('enum HomeFurnitureArt {')

for name, sid, grid, w, d, topz in specs:
    rows = grid.rows()
    used = set(''.join(rows)) - {'.'}
    bad = used - VALID
    if bad:
        raise SystemExit(f'{sid} 用了未定义的调色板键: {sorted(bad)}')
    widths = {len(r) for r in rows}
    if len(widths) != 1:
        raise SystemExit(f'{sid} 行宽不一致: {widths}')
    lines.append(f'    /// {w} x {d} 世界单位，顶面 z = {topz}，网格 {grid.w} x {grid.h}')
    lines.append(f'    static let {name} = HomeFurnitureSprite(')
    lines.append(f'        id: "{sid}",')
    lines.append(f'        width: {w},')
    lines.append(f'        depth: {d},')
    lines.append(f'        topZ: {topz},')
    lines.append(f'        rows: {name}Rows')
    lines.append('    )')
    lines.append('')
    lines.append(f'    private static let {name}Rows = [')
    for r in rows:
        lines.append(f'        "{r}",')
    lines.append('    ]')
    lines.append('')

lines.append('}')

out = '\n'.join(lines) + '\n'
path = os.path.join(
    os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))),
    'Apps/FocusSessionApp/HomeGame/Rendering/HomeFurnitureArt.swift'
)
with open(path, 'w', encoding='utf-8') as f:
    f.write(out)
print('wrote', path, len(out), 'chars')

print('新增调色板键：')
for k, v in NEW.items():
    print(f'        "{k}": PixelColor(hex: 0x{v}),')
