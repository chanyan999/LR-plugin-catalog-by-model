#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
MODULES_DIR="$HOME/Library/Application Support/Adobe/Lightroom/Modules"

mkdir -p "$SCRIPT_DIR/engine"

echo "1. 編譯共用 macOS RAW 解碼與人像去背輔助程式 (engine/raw_helper)..."
swiftc -O "$SCRIPT_DIR/src/raw_helper.swift" \
  -o "$SCRIPT_DIR/engine/raw_helper" \
  -framework Vision -framework ImageIO -framework CoreGraphics -framework UniformTypeIdentifiers
chmod +x "$SCRIPT_DIR/engine/raw_helper"

echo "2. 編譯 AntigravityAutoTagger (標籤與相似度 >0.9 分組引擎)..."
swiftc -O "$SCRIPT_DIR/src/analyze_cli.swift" \
  -o "$SCRIPT_DIR/AntigravityAutoTagger.lrplugin/analyze_cli" \
  -framework Vision -framework ImageIO -framework CoreGraphics
chmod +x "$SCRIPT_DIR/AntigravityAutoTagger.lrplugin/analyze_cli"

echo "3. 編譯 AntigravityFaceGrouper Apple 備援引擎..."
swiftc -O "$SCRIPT_DIR/src/face_group_cli.swift" \
  -o "$SCRIPT_DIR/AntigravityFaceGrouper.lrplugin/face_group_cli" \
  -framework Vision -framework ImageIO -framework CoreGraphics
chmod +x "$SCRIPT_DIR/AntigravityFaceGrouper.lrplugin/face_group_cli"

echo "4. 編譯 AntigravitySkinRetouch Apple 備援引擎..."
swiftc -O "$SCRIPT_DIR/src/skin_retouch_cli.swift" \
  -o "$SCRIPT_DIR/AntigravitySkinRetouch.lrplugin/skin_retouch_cli" \
  -framework Vision -framework CoreImage -framework ImageIO -framework CoreGraphics -framework Accelerate -framework UniformTypeIdentifiers
chmod +x "$SCRIPT_DIR/AntigravitySkinRetouch.lrplugin/skin_retouch_cli"

chmod +x "$SCRIPT_DIR/engine/skin_retouch_engine.py" "$SCRIPT_DIR/engine/face_group_engine.py" "$SCRIPT_DIR/engine/config_cli.py" "$SCRIPT_DIR/download_models.sh"

echo "✅ 全部引擎與 3 個插件編譯完成！"
echo "  • $SCRIPT_DIR/AntigravityAutoTagger.lrplugin"
echo "  • $SCRIPT_DIR/AntigravityFaceGrouper.lrplugin"
echo "  • $SCRIPT_DIR/AntigravitySkinRetouch.lrplugin"
echo ""
echo "如需安裝到 Lightroom Classic Modules 目錄，請加上 --install 參數執行："
echo "  ./build_and_install.sh --install"

if [[ "${1:-}" == "--install" ]]; then
  mkdir -p "$MODULES_DIR"
  LUA_ESCAPED_ROOT="${SCRIPT_DIR//\\/\\\\}"
  LUA_ESCAPED_ROOT="${LUA_ESCAPED_ROOT//\"/\\\"}"

  for p in AntigravityAutoTagger.lrplugin AntigravityFaceGrouper.lrplugin AntigravitySkinRetouch.lrplugin; do
    rm -rf "$MODULES_DIR/$p"
    cp -R "$SCRIPT_DIR/$p" "$MODULES_DIR/"
    # Record repo root path so the installed plugin always reads your repo's config.json, .venv, and models/
    printf 'return "%s"\n' "$LUA_ESCAPED_ROOT" > "$MODULES_DIR/$p/engine_root.lua"
  done

  echo "✅ 已安裝全部 3 個插件至 $MODULES_DIR！"
  echo "   （已自動連結至目前資料夾的 config.json 與 models/，無需手動修改任何路徑）"
fi
