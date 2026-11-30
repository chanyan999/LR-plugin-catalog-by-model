#!/bin/zsh
set -euo pipefail
unset PATH_LOCALE
export LANG="en_US.UTF-8"
export LC_ALL="en_US.UTF-8"
export LC_CTYPE="en_US.UTF-8"
export PYTHONUTF8=1

# ==============================================================================
# Antigravity Lightroom Classic AI Plugins — Open-Source Model Downloader
# 下載所有開源 ONNX 模型並初始化獨立 Python 虛擬環境 (.venv)
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
MODELS_DIR="$SCRIPT_DIR/models"
VENV_DIR="$SCRIPT_DIR/.venv"
HF_BASE="${HF_ENDPOINT:-https://huggingface.co}"
HF_BASE="${HF_BASE%/}"

MODE="all"
SETUP_VENV=1

show_help() {
  cat << 'EOF'
用法: ./download_models.sh [選項]

選項:
  --all        下載全部 6 個模型（預設：皮膚分割 + 人物識別全套，約 875 MB）
  --skin       只下載「皮膚瑕疵修復」所需模型（SegFormer-B2 + FaceParsing-B5 + SCRFD-10G，約 446 MB）
  --face       只下載「人物辨識分組」所需模型（det_500m/10g + w600k_mbf/r50 + glintr100，約 446 MB）
  --fast       只下載「千張極速人物分組」輕量模型（det_500m + w600k_mbf，僅 15 MB）
  --no-venv    僅下載 ONNX 模型，略過 Python .venv 環境安裝
  -h, --help   顯示本說明

進階提示（鏡像加速）:
  如 HuggingFace 下載較慢，可透過環境變數指定鏡像：
    HF_ENDPOINT=https://hf-mirror.com ./download_models.sh --all
EOF
}

for arg in "$@"; do
  case "$arg" in
    --all)      MODE="all" ;;
    --skin)     MODE="skin" ;;
    --face)     MODE="face" ;;
    --fast)     MODE="fast" ;;
    --no-venv)  SETUP_VENV=0 ;;
    -h|--help)  show_help; exit 0 ;;
    *)
      echo "❌ 未知參數：$arg"
      show_help
      exit 1
      ;;
  esac
done

mkdir -p "$MODELS_DIR"

# Model registry: filename | min_bytes | relative_hf_path | description
download_model() {
  local filename="$1"
  local min_bytes="$2"
  local hf_path="$3"
  local desc="$4"
  local dest="$MODELS_DIR/$filename"
  local part="$dest.part"
  local url="$HF_BASE/$hf_path"

  if [[ -f "$dest" ]]; then
    local cur_size
    cur_size=$(stat -f%z "$dest" 2>/dev/null || stat -c%s "$dest" 2>/dev/null || echo 0)
    if (( cur_size >= min_bytes )); then
      echo "✅ 已存在（跳過）：$filename  ($(( cur_size / 1024 / 1024 )) MB) — $desc"
      return 0
    else
      echo "⚠️  偵測到不完整檔案，重新下載：$filename"
      rm -f "$dest"
    fi
  fi

  echo "⬇️  正在下載：$filename — $desc"
  echo "    來源：$url"
  curl -fL -C - --retry 3 --retry-delay 2 --progress-bar "$url" -o "$part"

  local part_size
  part_size=$(stat -f%z "$part" 2>/dev/null || stat -c%s "$part" 2>/dev/null || echo 0)
  if (( part_size < min_bytes )); then
    echo "❌ 下載檔案過小（$part_size bytes < $min_bytes bytes），可能下載中斷或網址失效：$filename"
    rm -f "$part"
    exit 1
  fi

  mv -f "$part" "$dest"
  echo "✅ 下載完成：$filename ($(( part_size / 1024 / 1024 )) MB)"
}

echo "============================================================"
echo "  Antigravity Lightroom AI — 模型與環境安裝腳本"
echo "  模式：$MODE  |  來源：$HF_BASE"
echo "============================================================"

if (( SETUP_VENV == 1 )); then
  echo ""
  echo "📦 [步驟 1/2] 初始化本機 Python 虛擬環境 (.venv)..."
  if [[ ! -x "$VENV_DIR/bin/python" ]]; then
    python3 -m venv "$VENV_DIR"
  fi
  "$VENV_DIR/bin/pip" install --upgrade pip >/dev/null
  "$VENV_DIR/bin/pip" install -r "$SCRIPT_DIR/requirements.txt"
  echo "✅ Python 環境就緒：$VENV_DIR/bin/python"
fi

echo ""
echo "🤖 [步驟 2/2] 下載 ONNX 模型至 models/..."

if [[ "$MODE" == "all" || "$MODE" == "skin" ]]; then
  download_model \
    "segformer_b2_clothes.onnx" 90000000 \
    "mattmdjaga/segformer_b2_clothes/resolve/main/onnx/model.onnx" \
    "全身 18 類服裝與四肢語義分割 (~27M)"

  download_model \
    "face_parsing.onnx" 280000000 \
    "jonathandinu/face-parsing/resolve/main/onnx/model.onnx" \
    "臉部 19 類五官／皮膚／髮絲語義分割 (~85M)"

  download_model \
    "det_10g.onnx" 12000000 \
    "public-data/insightface/resolve/main/models/buffalo_l/det_10g.onnx" \
    "InsightFace SCRFD-10G 高精度人臉偵測 (~4M)"
fi

if [[ "$MODE" == "all" || "$MODE" == "face" || "$MODE" == "fast" ]]; then
  download_model \
    "det_500m.onnx" 2000000 \
    "immich-app/buffalo_s/resolve/main/detection/model.onnx" \
    "InsightFace SCRFD-500M 極速人臉偵測 (2.4 MB)"

  download_model \
    "w600k_mbf.onnx" 10000000 \
    "immich-app/buffalo_s/resolve/main/recognition/model.onnx" \
    "InsightFace ArcFace MobileFaceNet 極速識別 (~3.4M)"
fi

if [[ "$MODE" == "all" || "$MODE" == "face" ]]; then
  if [[ "$MODE" == "face" ]]; then
    download_model \
      "det_10g.onnx" 12000000 \
      "public-data/insightface/resolve/main/models/buffalo_l/det_10g.onnx" \
      "InsightFace SCRFD-10G 高精度人臉偵測 (~4M)"
  fi

  download_model \
    "w600k_r50.onnx" 140000000 \
    "public-data/insightface/resolve/main/models/buffalo_l/w600k_r50.onnx" \
    "InsightFace ArcFace ResNet-50 平衡高精度識別 (~44M)"

  download_model \
    "glintr100.onnx" 200000000 \
    "immich-app/antelopev2/resolve/main/recognition/model.onnx" \
    "InsightFace ArcFace ResNet-100 旗艦最高精度識別 (~65M)"
fi

echo ""
echo "🎉 全部完成！目前 models/ 內容："
ls -lh "$MODELS_DIR"/*.onnx 2>/dev/null || true
echo ""
echo "下一步：編譯原生 macOS 輔助工具並安裝插件到 Lightroom Classic："
echo "  ./build_and_install.sh --install"
