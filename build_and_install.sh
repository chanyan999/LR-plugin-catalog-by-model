#!/bin/zsh
set -euo pipefail
unset PATH_LOCALE
export LANG="en_US.UTF-8"
export LC_ALL="en_US.UTF-8"
export LC_CTYPE="en_US.UTF-8"
export PYTHONUTF8=1

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
MODULES_DIR="$HOME/Library/Application Support/Adobe/Lightroom/Modules"

DO_INSTALL=0
SELECTED_LANG=""

show_help() {
  cat << 'EOF'
用法 / Usage: ./build_and_install.sh [options]

Options:
  --install              編譯並安裝全部 3 個插件至 Lightroom Classic Modules 目錄
  --lang <code|1..4>     指定插件介面語言: zh-TW | zh-CN | en-US | ja
                         (若安裝時未指定，將於終端機提供互動式語言選單)
  -h, --help             顯示本說明

Examples:
  ./build_and_install.sh --install
  ./build_and_install.sh --install --lang zh-TW
  ./build_and_install.sh --install --lang zh-CN
  ./build_and_install.sh --install --lang en-US
  ./build_and_install.sh --install --lang ja
EOF
}

while (( $# > 0 )); do
  case "$1" in
    --install)
      DO_INSTALL=1
      shift
      ;;
    --lang)
      if (( $# < 2 )); then
        echo "❌ --lang 需要語言代碼 (zh-TW | zh-CN | en-US | ja)"
        exit 1
      fi
      SELECTED_LANG="$2"
      shift 2
      ;;
    --lang=*)
      SELECTED_LANG="${1#*=}"
      shift
      ;;
    -h|--help)
      show_help
      exit 0
      ;;
    *)
      echo "❌ 未知參數：$1"
      show_help
      exit 1
      ;;
  esac
done

normalize_lang() {
  case "${1:-}" in
    1|zh-TW|zh_TW|zh-tw|tw) echo "zh-TW" ;;
    2|zh-CN|zh_CN|zh-cn|cn) echo "zh-CN" ;;
    3|en-US|en_US|en-us|en) echo "en-US" ;;
    4|ja|ja-JP|ja_JP|jp)    echo "ja" ;;
    *)                      echo "" ;;
  esac
}

mkdir -p "$SCRIPT_DIR/engine"

echo "1. 編譯共用 macOS RAW 解碼與人像去背輔助程式 (engine/raw_helper)..."
swiftc -O "$SCRIPT_DIR/src/raw_helper.swift" \
  -o "$SCRIPT_DIR/engine/raw_helper" \
  -framework Vision -framework CoreImage -framework ImageIO -framework CoreGraphics -framework UniformTypeIdentifiers
chmod +x "$SCRIPT_DIR/engine/raw_helper"

echo "2. 編譯 AntigravityAutoTagger (標籤與相似度分組引擎)..."
swiftc -O "$SCRIPT_DIR/src/analyze_cli.swift" \
  -o "$SCRIPT_DIR/AntigravityAutoTagger.lrplugin/analyze_cli" \
  -framework Vision -framework ImageIO -framework CoreGraphics
chmod +x "$SCRIPT_DIR/AntigravityAutoTagger.lrplugin/analyze_cli"

echo "3. 編譯 AntigravityFaceGrouper Apple 備援引擎與人物分組浮動面板..."
swiftc -O "$SCRIPT_DIR/src/face_group_cli.swift" \
  -o "$SCRIPT_DIR/AntigravityFaceGrouper.lrplugin/face_group_cli" \
  -framework Vision -framework ImageIO -framework CoreGraphics
chmod +x "$SCRIPT_DIR/AntigravityFaceGrouper.lrplugin/face_group_cli"

swiftc -O "$SCRIPT_DIR/src/face_panel_app.swift" \
  -o "$SCRIPT_DIR/engine/face_panel_app" \
  -framework AppKit
chmod +x "$SCRIPT_DIR/engine/face_panel_app"

echo "4. 編譯 AntigravitySkinRetouch Apple 備援引擎與浮動置前面板..."
swiftc -O "$SCRIPT_DIR/src/skin_retouch_cli.swift" \
  -o "$SCRIPT_DIR/AntigravitySkinRetouch.lrplugin/skin_retouch_cli" \
  -framework Vision -framework CoreImage -framework ImageIO -framework CoreGraphics -framework Accelerate -framework UniformTypeIdentifiers
chmod +x "$SCRIPT_DIR/AntigravitySkinRetouch.lrplugin/skin_retouch_cli"

swiftc -O "$SCRIPT_DIR/src/retouch_panel_app.swift" \
  -o "$SCRIPT_DIR/engine/retouch_panel_app" \
  -framework AppKit
chmod +x "$SCRIPT_DIR/engine/retouch_panel_app"

chmod +x \
  "$SCRIPT_DIR/engine/skin_retouch_engine.py" \
  "$SCRIPT_DIR/engine/face_group_engine.py" \
  "$SCRIPT_DIR/engine/config_cli.py" \
  "$SCRIPT_DIR/engine/apply_lang.py" \
  "$SCRIPT_DIR/download_models.sh"

echo "✅ 全部原生引擎編譯完成！"

if (( DO_INSTALL == 0 )); then
  echo ""
  echo "如需安裝到 Lightroom Classic Modules 目錄並選擇語言，請執行："
  echo "  ./build_and_install.sh --install"
  exit 0
fi

# Language selection (interactive if TTY and --lang not provided)
if [[ -n "$SELECTED_LANG" ]]; then
  SELECTED_LANG="$(normalize_lang "$SELECTED_LANG")"
  if [[ -z "$SELECTED_LANG" ]]; then
    echo "❌ 不支援的語言選項，請使用: zh-TW | zh-CN | en-US | ja"
    exit 1
  fi
else
  if [[ -t 0 ]]; then
    echo ""
    echo "============================================================"
    echo "請選擇 Lightroom 插件介面語言 / Select Plugin Language:"
    echo "  1) 繁體中文 (zh-TW) [預設 / Default]"
    echo "  2) 简体中文 (zh-CN)"
    echo "  3) English (US) (en-US)"
    echo "  4) 日本語 (ja)"
    echo "============================================================"
    printf "請輸入選項 [1-4] (直接按 Enter 預設 1): "
    read -r lang_choice || lang_choice=""
    SELECTED_LANG="$(normalize_lang "${lang_choice:-1}")"
    if [[ -z "$SELECTED_LANG" ]]; then
      echo "⚠️  輸入無效，將使用預設語言：zh-TW"
      SELECTED_LANG="zh-TW"
    fi
  else
    SELECTED_LANG="zh-TW"
  fi
fi

mkdir -p "$MODULES_DIR"
LUA_ESCAPED_ROOT="${SCRIPT_DIR//\\/\\\\}"
LUA_ESCAPED_ROOT="${LUA_ESCAPED_ROOT//\"/\\\"}"

for p in AntigravityAutoTagger.lrplugin AntigravityFaceGrouper.lrplugin AntigravitySkinRetouch.lrplugin; do
  rm -rf "$MODULES_DIR/$p"
  cp -R "$SCRIPT_DIR/$p" "$MODULES_DIR/"
  printf 'return "%s"\n' "$LUA_ESCAPED_ROOT" > "$MODULES_DIR/$p/engine_root.lua"
done

# Apply chosen UI language to installed Lightroom plugins
PY_EXEC="$SCRIPT_DIR/.venv/bin/python"
if [[ ! -x "$PY_EXEC" ]]; then
  PY_EXEC="python3"
fi
"$PY_EXEC" "$SCRIPT_DIR/engine/apply_lang.py" "$MODULES_DIR" "$SELECTED_LANG"

echo "✅ 已安裝全部 3 個插件至 $MODULES_DIR（介面語言：$SELECTED_LANG）！"
echo "   請重新啟動 Lightroom Classic 以套用最新插件選單。"
