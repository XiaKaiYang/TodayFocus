#!/usr/bin/env python3
"""
TodayFocus 设计令牌审计 —— CI / pre-commit 守门脚本。

用法
    python3 Tools/design-audit/audit.py            # 报告模式，永远退出 0
    python3 Tools/design-audit/audit.py --strict   # 守门模式，有违规即退出 1
    python3 Tools/design-audit/audit.py --quiet    # 只输出违规摘要（pre-commit 用）

检查项
    1. 硬编码色值 Color(red:green:blue:)
    2. 字号是否落在 14 级阶梯内（仅 .font(.system(size:)，不含几何尺寸）
    3. 圆角是否落在 8 档内
    4. 间距是否落在 12 档内
    5. 珊瑚实底上的白色文字（对比度 2.9:1）

为什么字号只认 .font(.system(size:
    裸的 size: 还包含几何尺寸 —— AvatarDisplayView(size: 68)、
    ClaySphereView(size: 48)、ConcentricDialAvatarView(size: 88)。
    早期版本把它们当字号统计，虚报了越界数（327 → 实际 261）。
"""
import re
import sys
from pathlib import Path

# 阶梯：改这里之前先想清楚，它会同时改变文档和守门标准
FONT_SCALE = {6, 8, 10, 11, 12, 13, 15, 17, 20, 24, 28, 34, 40, 56}
RADIUS_SCALE = {4, 6, 8, 12, 16, 22, 28, 999}
SPACE_SCALE = {0, 2, 4, 6, 8, 12, 16, 20, 24, 32, 40, 56}

COLOR_RE = re.compile(
    r"Color\((?:\s*\.\w+,\s*)?red:\s*([^,()]+),\s*green:\s*([^,()]+),\s*blue:\s*([^,()]+)\)"
)
# \s* 允许跨行写法：.font(\n  .system(\n  size: 13.5
FONT_RE = re.compile(r"\.font\(\s*\.system\(\s*size:\s*([\d.]+)")
RADIUS_RE = re.compile(r"cornerRadius:\s*([\d.]+)")
SPACE_RE = re.compile(r"spacing:\s*([\d.]+)")


def find_app() -> Path:
    """从脚本位置向上找 Apps/FocusSessionApp，这样脚本放在哪都能跑。"""
    here = Path(__file__).resolve().parent
    for base in [here, *here.parents]:
        candidate = base / "Apps" / "FocusSessionApp"
        if candidate.exists():
            return candidate
    raise SystemExit(
        "找不到 Apps/FocusSessionApp —— 请在 TodayFocus 仓库内运行，"
        "或用 TF_APP_DIR 环境变量指定应用目录。"
    )


def scan(app: Path):
    files = sorted(app.rglob("*.swift"))
    colors, sizes, radii, spaces = [], [], [], []
    white_on_coral = []

    for path in files:
        text = path.read_text(encoding="utf-8", errors="ignore")
        lines = text.splitlines()
        rel = str(path.relative_to(app))

        for i, line in enumerate(lines, 1):
            if line.lstrip().startswith("//"):
                continue
            # AppSurfaceTheme 是令牌定义文件，色值字面量在此处合法
            if "AppSurfaceTheme.swift" not in rel:
                for m in COLOR_RE.finditer(line):
                    colors.append((rel, i, m.group(0)))
            for m in RADIUS_RE.finditer(line):
                radii.append((rel, i, float(m.group(1))))
            for m in SPACE_RE.finditer(line):
                spaces.append((rel, i, float(m.group(1))))

            # 珊瑚实底 + 白色文字：向后找 6 行内的 invertedText
            if "coralClay)" in line and ("fill(" in line or "background(" in line):
                window = lines[i - 1 : i + 5]
                if any("invertedText" in w for w in window):
                    white_on_coral.append((rel, i))

        # 字号在全文上匹配以支持跨行；仍需排除注释行
        for m in FONT_RE.finditer(text):
            line_no = text.count("\n", 0, m.start()) + 1
            if lines[line_no - 1].lstrip().startswith("//"):
                continue
            sizes.append((rel, line_no, float(m.group(1))))

    return files, colors, sizes, radii, spaces, white_on_coral


def fmt(v):
    return str(int(v)) if float(v).is_integer() else str(v)


def report(title, items, allowed, quiet, show=6):
    print(f"\n{title}")
    if not items:
        print("  ✓ 无违规")
        return 0
    bad = [(f, n, v) for f, n, v in items if v not in allowed]
    uniq = sorted({v for _, _, v in items})
    shown = uniq[:20]
    print(f"  出现 {len(items)} 处，去重 {len(uniq)} 种：{', '.join(fmt(v) for v in shown)}"
          + (" …" if len(uniq) > 20 else ""))
    print(f"  不在阶梯内 {len(bad)} 处")
    for f, n, v in bad[: (2 if quiet else show)]:
        print(f"    {f}:{n}  {fmt(v)}")
    if len(bad) > (2 if quiet else show):
        print(f"    … 另有 {len(bad) - (2 if quiet else show)} 处")
    return len(bad)


def main():
    strict = "--strict" in sys.argv
    quiet = "--quiet" in sys.argv

    if "--print-scales" in sys.argv:
        # CI 日志里留一份阶梯快照。不是断言 —— 阶梯本来就允许演进，
        # 但演进应该被 review 看见，而不是悄悄放宽。
        print("font  :", sorted(FONT_SCALE))
        print("radius:", sorted(RADIUS_SCALE))
        print("space :", sorted(SPACE_SCALE))
        return 0

    app = find_app()
    files, colors, sizes, radii, spaces, white = scan(app)

    if not quiet:
        print("=" * 58)
        print(" TodayFocus 设计令牌审计")
        print(f" 扫描 {len(files)} 个 Swift 文件")
        print("=" * 58)

    uniq_colors = len({c for _, _, c in colors})
    print(f"\n[1] 硬编码色值（AppSurfaceTheme 的令牌定义已排除）")
    print(f"  出现 {len(colors)} 处，去重 {uniq_colors} 种（目标：0）")
    if colors and not quiet:
        by_file = {}
        for f, _, _ in colors:
            by_file[f] = by_file.get(f, 0) + 1
        for f, n in sorted(by_file.items(), key=lambda kv: -kv[1])[:5]:
            print(f"    {n:4d}  {f}")

    bad_font = report("[2] 字号阶梯（仅 .font(.system(size:)，不含几何尺寸）",
                      sizes, FONT_SCALE, quiet)
    bad_radius = report("[3] 圆角档位", radii, RADIUS_SCALE, quiet)
    bad_space = report("[4] 间距档位", spaces, SPACE_SCALE, quiet)

    print("\n[5] 珊瑚实底 + 白色文字（对比度 2.9:1）")
    if white:
        for f, n in white:
            print(f"    {f}:{n}")
    else:
        print("  ✓ 无违规")

    total = uniq_colors + bad_font + bad_radius + bad_space + len(white)
    print("\n" + "-" * 58)
    print(f" 违规合计：{total}")
    print("-" * 58)

    if strict and total > 0:
        print("\nCI 未通过：设计令牌有违规，详见上方明细。")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
