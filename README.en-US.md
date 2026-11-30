<p align="center">
  <a href="./README.md">繁體中文</a> |
  <a href="./README.zh-CN.md">简体中文</a> |
  <b>English (US)</b> |
  <a href="./README.ja.md">日本語</a>
</p>

# Antigravity Lightroom Classic AI Plugins (Local Offline AI Suite for macOS)

An open-source, 100% local offline AI plugin suite built for **macOS (Apple Silicon) + Adobe Lightroom Classic** covering automated photo culling, person-based face clustering, and non-destructive RAW skin blemish retouching.  
**Never deletes or modifies original photo files.** Supports in-Lightroom model switching, customizable thresholds, live progress bars, and mid-run cancellation.

---

## Quick Start (2 Commands)

> Large `.onnx` model weights are **not** bundled in this repository. Use the included script to download the open-source models and initialize the local environment.

### Requirements
- macOS (Apple Silicon M1/M2/M3/M4 recommended)
- Xcode Command Line Tools (`xcode-select --install` if not installed)
- Python 3.9+ (macOS built-in `python3` works out of the box)
- Adobe Lightroom Classic

### Installation
```zsh
git clone https://github.com/chanyan999/LR-plugin-catalog-by-model.git
cd LR-plugin-catalog-by-model

# 1. Create an isolated Python .venv and download all open-source ONNX models
chmod +x download_models.sh build_and_install.sh
./download_models.sh --all

# 2. Build native macOS helpers and install all 3 plugins (interactive UI language prompt)
./build_and_install.sh --install
```

You can also specify the plugin UI language directly via `--lang` (non-interactive):
```zsh
./build_and_install.sh --install --lang en-US   # English (US)
./build_and_install.sh --install --lang zh-TW   # 繁體中文
./build_and_install.sh --install --lang zh-CN   # 简体中文
./build_and_install.sh --install --lang ja      # 日本語
```

After installation, **restart Lightroom Classic** and open **Library → Plug-in Extras** from the top menu bar.

### Model Download Options (`download_models.sh`)
Download only the models you need, with resume support (`curl -C -`) and integrity verification:

```zsh
./download_models.sh --all      # Download all 7 models (~875 MB)
./download_models.sh --skin     # Skin Retouch models only (~446 MB)
./download_models.sh --face     # Face Grouper models only (~446 MB)
./download_models.sh --fast     # Ultra-fast 1,000-photo Face Grouper pack only (15 MB)
./download_models.sh --no-venv  # Download ONNX models only, skip .venv setup

# Optional mirror override if HuggingFace is slow in your region:
HF_ENDPOINT=https://hf-mirror.com ./download_models.sh --all
```

---

## Included Plugins

### 1. `AntigravityAutoTagger.lrplugin` — AI Photo Culling Tags & Similarity Grouping (Default > 0.9, Customizable)
- Non-destructively applies Color Labels and Keywords (never deletes photos):
  - 🔴 **Red** — No visible face / facial features
  - 🟡 **Yellow** — Both eyes closed (automatically excludes single-eye winks)
  - 🔵 **Blue** — Eyes not looking at camera
  - 🟣 **Purple** — Near-duplicate similarity above threshold (default `0.90`, adjustable `0.70–0.99` inside Lightroom)
- **Folder-aware grouping**: Creates nested Collections mirroring your original folder hierarchy (`AI Similar Groups (>0.9) → <Original Folder> → Group #01, #02...`) without mixing photos across different folders.

### 2. `AntigravityFaceGrouper.lrplugin` — InsightFace ArcFace Person Clustering (`A / B / A,B / A,B,C`)
- Detects solo and multi-person shots and clusters by identity using a **Cannot-Link constraint** (two faces in the same photo can never belong to the same person), automatically creating folder-structured Collections: `Group A`, `Group B`, `Group A,B`, `Group B,C`, `Group A,B,C`.
- **Optimized for 1,000+ photo shoots**: Direct RAW embedded preview decoding, 4-thread parallel detection, Batch-32 ArcFace inference, $O(F^2)$ incremental vectorized clustering, and a local SQLite embedding cache (re-runs or threshold tweaks finish in < 0.2s).
- Switch models directly inside Lightroom:
  - `SCRFD-500M + w600k_mbf` (Ultra-fast: ~24s for 1,000 RAWs)
  - `SCRFD-500M + w600k_r50` (Balanced high accuracy)
  - `SCRFD-10G + glintr100` (65M flagship highest accuracy)
  - `Apple Vision` native fallback / Custom `.onnx` model picker

### 3. `AntigravitySkinRetouch.lrplugin` — Non-Destructive RAW Skin Blemish Removal & Semantic Skin Mask
- **Dual Semantic Segmentation**: Combines `SegFormer-B2 Clothes` (18 body/clothing classes) + `SegFormer-B5 Face Parsing` (19 facial classes) + Apple Neural Engine Person Segmentation to isolate pure skin while keeping eyes, lashes, eyebrows, lips, bangs/hair, and clothing 100% untouched.
- **Streamlined Menu & 100% Non-Destructive on Original RAW Files** (single `AI Skin Retouch` + `Clear Auto Skin Retouch` + `Model & Strength Settings`):
  - Generates native Lightroom Heal spots (`RetouchAreas` with matched nearby skin donors) + **1 single merged Skin Brush Mask** (Standard 2-tier or Ultra-fine 3-tier adaptive brush).
  - Settings dialog supports **full Lightroom Classic slider limits** (Mask Amount `0–200%`, Texture / Clarity / Sharpness `-100 to +100`, Luminance Noise `0 to +100`, up to `150` Heal spots & custom blemish threshold), plus one-click Light / Medium / Strong / LR Max presets.
  - Re-running automatically replaces previous AI adjustments while preserving all of your manual edits and color grading.

---

## Configure Models & Thresholds Inside Lightroom Classic

No manual JSON editing required — changes save automatically to `config.json` and take effect immediately without restarting Lightroom:
- **Top Menu Bar**: **Library → Plug-in Extras** → `⚙️ Similarity Threshold Settings...` / `⚙️ Skin Retouch AI Model Settings...` / `⚙️ Face Grouping AI Model Settings...`
- **Plug-in Manager**: **File → Plug-in Manager** → select any plugin → click its settings button.

---

## Open-Source Models

| Model File | Source | Params | Size | Purpose |
| :--- | :--- | :---: | :---: | :--- |
| `segformer_b2_clothes.onnx` | `mattmdjaga/segformer_b2_clothes` | ~27M | 105 MB | Full-body 18-class clothing & limb parsing |
| `face_parsing.onnx` | `jonathandinu/face-parsing` | ~85M | 325 MB | Face 19-class skin / eyes / lips / hair parsing |
| `det_500m.onnx` | InsightFace `buffalo_s` | ~0.5M | 2.4 MB | Ultra-fast face detection & 5-point landmarks |
| `det_10g.onnx` | InsightFace `buffalo_l` | ~4M | 16 MB | High-accuracy face detection & 5-point landmarks |
| `w600k_mbf.onnx` | InsightFace `buffalo_s` | ~3.4M | 13 MB | Ultra-fast 512-D ArcFace identity embedding |
| `w600k_r50.onnx` | InsightFace `buffalo_l` | ~44M | 166 MB | Balanced high-accuracy 512-D ArcFace embedding |
| `glintr100.onnx` | InsightFace `antelopev2` | ~65M | 249 MB | Flagship 512-D ArcFace identity embedding |

---

## Repository Structure

```text
LR-plugin-catalog-by-model/
├── README.md                          # Traditional Chinese
├── README.zh-CN.md                    # Simplified Chinese
├── README.en-US.md                    # English (US)
├── README.ja.md                       # Japanese
├── .gitignore                         # Excludes models/*.onnx, .venv, cache & compiled binaries
├── requirements.txt                   # Python dependencies
├── config.json                        # Unified model, threshold & language config
├── download_models.sh                 # One-command ONNX model downloader & .venv setup
├── build_and_install.sh               # Native Swift compiler & multi-language Lightroom installer
├── models/                            # Local ONNX model folder (populated via download_models.sh)
├── engine/                            # Shared ONNX inference, i18n & config bridge
├── src/                               # Native macOS Swift source code
├── AntigravityAutoTagger.lrplugin/    # Plugin 1: Culling tags & similarity grouping
├── AntigravityFaceGrouper.lrplugin/   # Plugin 2: Face identity clustering
└── AntigravitySkinRetouch.lrplugin/   # Plugin 3: Non-destructive RAW skin retouching
```

---

## License & Third-Party Notices

- **Repository Source Code** (Lua plugins, Python wrappers, Swift helpers, and scripts) is released under the **[MIT License](./LICENSE)**.
- **Third-Party Pretrained Models**: No `.onnx` model weights are bundled in this repository. Models downloaded separately via `download_models.sh` remain governed by their upstream licenses (see [THIRD_PARTY_LICENSES.md](./THIRD_PARTY_LICENSES.md)):
  - **InsightFace pretrained models** (`det_500m`, `det_10g`, `w600k_mbf`, `w600k_r50`, `glintr100`): **Non-commercial research purposes only** per InsightFace's official terms (obtain a separate commercial license from InsightFace if needed).
  - **Face Parsing model** (`jonathandinu/face-parsing`, trained on CelebAMask-HQ): **Non-commercial research purposes only** per CelebAMask-HQ dataset terms.
  - **SegFormer-B2 Clothes** (`mattmdjaga/segformer_b2_clothes`): MIT License.
