#!/usr/bin/env bash
#
# 安装仓库内的 git hooks。
# 用法：bash Tools/install-hooks.sh
#
# 为什么不用 husky / lefthook：
#   这个仓库没有 Node 工具链，也没有 Python 包依赖。
#   为两个 shell 钩子引入一整套 npm 依赖不划算，直接复制进 .git/hooks 即可。
#   代价是 hooks 不会被 git 自动分发，新克隆后需要跑一次本脚本。
#
set -euo pipefail

ROOT="$(git rev-parse --show-toplevel)"
SRC="$ROOT/Tools/hooks"
DEST="$ROOT/.git/hooks"

[ -d "$SRC" ] || { echo "找不到 $SRC" >&2; exit 1; }
mkdir -p "$DEST"

for f in "$SRC"/*; do
    [ -f "$f" ] || continue
    name="$(basename "$f")"
    cp "$f" "$DEST/$name"
    chmod +x "$DEST/$name"
    echo "✓ .git/hooks/$name"
done

echo
echo "钩子已安装。下次改到 .swift 文件并提交时，会自动跑设计审计。"
echo "临时绕过：git commit --no-verify"
