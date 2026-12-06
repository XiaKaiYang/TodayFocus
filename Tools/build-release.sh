#!/usr/bin/env bash
#
# 构建 Release 并把 /Applications/TodayFocus.app 替换掉。
#
# 为什么要带 -Xfrontend -disable-sandbox：
#   SwiftData 的 @Model 是外部宏，编译时由 swift-plugin-server 加载
#   SwiftDataMacros 插件。swift-plugin-server 自己会再套一层 sandbox-exec。
#   如果构建进程已经处在一层沙箱里（CI、某些终端环境），嵌套的限制性
#   profile 会被内核拒绝，表现为：
#     external macro implementation type 'SwiftDataMacros.PersistentModelMacro'
#     could not be found for macro 'Model()'
#     '/…/swift-plugin-server' produced malformed response
#   进而连锁报出 StoredXxx does not conform to 'PersistentModel'。
#   这不是代码问题，加这个开关即可。
#
# 另外锁 ARCHS=arm64：通用二进制里 x86_64 切片只会拖慢构建、放大报错噪音。
#
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DD="$ROOT/build/release-dd"
APP="$DD/Build/Products/Release/TodayFocus.app"
DEST="/Applications/TodayFocus.app"
STAMP="$(date +%Y%m%d-%H%M%S)"

echo "==> 构建 Release (arm64)"
xcodebuild \
  -project "$ROOT/FocusSession.xcodeproj" \
  -scheme FocusSessionApp \
  -configuration Release \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$DD" \
  -skipMacroValidation \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=YES \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  OTHER_SWIFT_FLAGS='$(inherited) -Xfrontend -disable-sandbox' \
  build

if [ ! -x "$APP/Contents/MacOS/TodayFocus" ]; then
  echo "构建产物缺失：$APP" >&2
  exit 1
fi

if [ -d "$DEST" ]; then
  echo "==> 备份旧版"
  mkdir -p "$ROOT/artifacts/releases"
  BACKUP="$ROOT/artifacts/releases/TodayFocus-backup-$STAMP.zip"
  ditto -c -k --sequesterRsrc --keepParent "$DEST" "$BACKUP"
  echo "    $BACKUP"
fi

# 必须先退出正在跑的实例，否则会踩这个坑：
#   app 运行中 → 我们把旧 .app 移进废纸篓 → 进程继续用废纸篓里那份资源活着
#   → 新 .app 就位后 `open` 只会把旧窗口提到前台（LaunchServices 按 bundle id
#   认为是同一个 app），用户看到的还是旧代码旧资源，而且毫无报错。
if pgrep -x TodayFocus >/dev/null; then
  echo "==> 退出正在运行的 TodayFocus"
  osascript -e 'tell application id "com.example.FocusSession" to quit' >/dev/null 2>&1 || true
  for _ in $(seq 1 20); do pgrep -x TodayFocus >/dev/null || break; sleep 0.5; done
  if pgrep -x TodayFocus >/dev/null; then
    echo "    未能优雅退出，发送 SIGTERM"
    pkill -TERM -x TodayFocus || true
    for _ in $(seq 1 10); do pgrep -x TodayFocus >/dev/null || break; sleep 0.5; done
  fi
  if pgrep -x TodayFocus >/dev/null; then
    echo "TodayFocus 仍在运行，请手动退出后重试" >&2
    exit 1
  fi
fi

echo "==> 替换 $DEST"
# 不用 rm -rf：安全删除钩子会拦截批量删除，且旧版留在废纸篓里便于回滚。
if [ -d "$DEST" ]; then
  TRASH="$HOME/.Trash/TodayFocus-replaced-$STAMP.app"
  mkdir -p "$HOME/.Trash"
  mv "$DEST" "$TRASH"
  echo "    旧版已移入废纸篓：$TRASH"
fi
ditto "$APP" "$DEST"

# 与历史版本保持一致：无 entitlements 的 adhoc 签名。
# 带 iCloud / app-sandbox entitlement 的 adhoc 签名在本机跑不起来。
echo "==> adhoc 重签"
codesign --force --sign - --identifier com.example.FocusSession "$DEST"
codesign --verify --strict --verbose=2 "$DEST"

echo "==> 完成：open $DEST"
