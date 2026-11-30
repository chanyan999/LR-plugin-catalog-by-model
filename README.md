<p align="center">
  <b>繁體中文</b> |
  <a href="./README.zh-CN.md">简体中文</a> |
  <a href="./README.en-US.md">English (US)</a> |
  <a href="./README.ja.md">日本語</a>
</p>

# Antigravity Lightroom Classic AI Plugins（macOS 本地離線 AI 插件套件）

專為 **macOS（Apple Silicon）+ Adobe Lightroom Classic** 設計的開源本地 AI 選片、人物分組與無損 RAW 修膚插件套件。  
**全程 100% 本地離線運算、絕不刪除或改動任何原始照片檔案**，支援在 Lightroom 內直接切換模型、調整門檻、即時進度條與中途取消。

---

## 快速安裝（首次使用只需 2 行指令）

> 本倉庫**不包含**大型 `.onnx` 模型權重檔；請先透過內附腳本自動下載開源模型與初始化環境。

### 系統需求
- macOS（建議 Apple Silicon M1/M2/M3/M4）
- Xcode Command Line Tools（如未安裝可執行 `xcode-select --install`）
- Python 3.9+（macOS 內建 `python3` 即可）
- Adobe Lightroom Classic

### 安裝步驟
```zsh
git clone https://github.com/chanyan999/LR-plugin-catalog-by-model.git
cd LR-plugin-catalog-by-model

# 1. 建立獨立 Python 虛擬環境 (.venv) 並自動下載全部開源 ONNX 模型
chmod +x download_models.sh build_and_install.sh
./download_models.sh --all

# 2. 編譯原生工具並安裝全部 3 個插件（安裝時可互動選擇介面語言：繁中 / 簡中 / EN / 日本語）
./build_and_install.sh --install
```

亦可在安裝指令直接指定語言（免互動提問）：
```zsh
./build_and_install.sh --install --lang zh-TW   # 繁體中文
./build_and_install.sh --install --lang zh-CN   # 简体中文
./build_and_install.sh --install --lang en-US   # English (US)
./build_and_install.sh --install --lang ja      # 日本語
```

安裝完成後**重新啟動 Lightroom Classic**，即可在頂部選單 **圖庫 → 增效模組額外資訊** 使用全部功能。

### 模型下載選項（`download_models.sh`）
可按需要只下載部分模型，支援斷點續傳與檔案完整性檢查：

```zsh
./download_models.sh --all      # 下載全部 7 個模型（約 875 MB）
./download_models.sh --skin     # 只下載皮膚瑕疵修復模型（約 446 MB）
./download_models.sh --face     # 只下載人物辨識分組模型（約 446 MB）
./download_models.sh --fast     # 只下載千張極速人物分組輕量模型（僅 15 MB）
./download_models.sh --no-venv  # 僅下載模型，跳過 .venv 安裝

# 如 HuggingFace 下載較慢，可使用鏡像加速：
HF_ENDPOINT=https://hf-mirror.com ./download_models.sh --all
```

---

## 三大插件功能

### 1. `AntigravityAutoTagger.lrplugin` — AI 照片篩選標籤 & 圖片相似度分組（預設 > 0.9，可自訂）
- 自動標記顏色標籤與關鍵字（絕不刪除任何照片）：
  - 🔴 **紅色** / `AI_並沒有五官`
  - 🟡 **黃色** / `AI_已合起雙眼`（自動排除單眼 Wink）
  - 🔵 **藍色** / `AI_人眼並沒有望著我`
  - 🟣 **紫色** / `AI_相似度超過<門檻>`（預設 `0.9`，支援在插件內自由調整 `0.70–0.99`）
- **依原資料夾結構分組**：在左側「集合」面板建立 `AI 相似分組 (><門檻>) → <原本資料夾階層> → 相似組 #01、#02...`，不同資料夾不會混在一起。

### 2. `AntigravityFaceGrouper.lrplugin` — InsightFace ArcFace 人物自動分組（`A / B / A,B / A,B,C`）
- 自動辨識單人與多人合照，加上「同張合照必為不同人（Cannot-Link）」限制，依原資料夾階層建立 `Group A`、`Group B`、`Group A,B`、`Group B,C`、`Group A,B,C` 集合與關鍵字。
- **千張大型活動優化**：直讀 RAW 內嵌預覽、4 執行緒平行偵測、Batch 32 批次推論、$O(F^2)$ 增量向量化聚類、本機 SQLite 特徵快取（重跑或調門檻 < 0.2 秒）。
- 支援在 Lightroom 選單內直接切換模型：
  - `SCRFD-500M + w600k_mbf`（極速，1,000 張 RAW 約 24 秒）
  - `SCRFD-500M + w600k_r50`（平衡高精度）
  - `SCRFD-10G + glintr100`（65M 旗艦最高精度）
  - `Apple Vision` 原生備援 / 自訂 `.onnx` 模型

### 3. `AntigravitySkinRetouch.lrplugin` — SegFormer + FaceParsing 無損 RAW 皮膚瑕疵修復
- **雙語義分割模型**：以 `SegFormer-B2 Clothes`（全身 18 類）＋ `SegFormer-B5 Face Parsing`（臉部 19 類）＋ Apple 人像去背精準鎖定純皮膚，100% 避開眼睛、睫毛、眉毛、嘴唇、瀏海髮絲與衣物。
- **精簡選單＋無損套用於原 RAW 檔**（單一「AI 皮膚去瑕」＋「一鍵清除自動修膚」＋「設定模型與強度」）：
  - 原生 Lightroom 污點修復點（`RetouchAreas`）＋ 合併為**單一潔淨皮膚遮色片**（支援標準 2 層／極細 3 層自適應筆刷）。
  - 設定介面支援調校至 **Lightroom Classic 完整極限**（遮色片總量 `0–200%`、紋理／清晰度／銳利度 `-100 ~ +100`、雜訊減少 `0 ~ +100`、最多 `150` 處污點修復點與瑕疵靈敏度），並附「自然輕度 / 標準中度 / 強力修膚 / LR 極限」快速預設。
  - 重跑會自動取代舊 AI 設定，完整保留你的調色與手動修復點。

---

## 在 Lightroom Classic 內直接選擇模型與門檻

無需手動修改設定檔，直接從以下任一入口即可選擇模型、瀏覽自訂 `.onnx` 檔與微調門檻（儲存後即時生效，免重開 Lightroom）：
- **頂部選單列**：**圖庫 → 增效模組額外資訊** → `⚙️ 設定相似度門檻 (預設 0.9)...` / `⚙️ 選擇與設定 AI 修膚模型...` / `⚙️ 選擇與設定 AI 人物辨識模型...`
- **增效模組管理員**：**檔案 → 增效模組管理員** → 選取插件 → 點對應設定按鈕。

---

## 開源模型來源與規格

| 模型檔案 | 來源 | 參數量 | 大小 | 用途 |
| :--- | :--- | :---: | :---: | :--- |
| `segformer_b2_clothes.onnx` | `mattmdjaga/segformer_b2_clothes` | ~27M | 105 MB | 全身服裝／四肢 18 類分割 |
| `face_parsing.onnx` | `jonathandinu/face-parsing` | ~85M | 325 MB | 臉部五官／皮膚／髮絲 19 類分割 |
| `det_500m.onnx` | InsightFace `buffalo_s` | ~0.5M | 2.4 MB | 極速人臉偵測與 5 點對齊 |
| `det_10g.onnx` | InsightFace `buffalo_l` | ~4M | 16 MB | 高精度人臉偵測與 5 點對齊 |
| `w600k_mbf.onnx` | InsightFace `buffalo_s` | ~3.4M | 13 MB | 極速 512 維人臉識別 |
| `w600k_r50.onnx` | InsightFace `buffalo_l` | ~44M | 166 MB | 標準高精度 512 維人臉識別 |
| `glintr100.onnx` | InsightFace `antelopev2` | ~65M | 249 MB | 旗艦最高精度 512 維人臉識別 |

---

## 目錄結構

```text
LR-plugin-catalog-by-model/
├── README.md                          # 繁體中文說明
├── README.zh-CN.md                    # 简体中文说明
├── README.en-US.md                    # English (US) documentation
├── README.ja.md                       # 日本語ドキュメント
├── .gitignore                         # 自動排除 models/*.onnx、.venv、cache 與編譯產物
├── requirements.txt                   # Python 依賴清單
├── config.json                        # 統一模型、門檻與語言設定檔
├── download_models.sh                 # 一鍵下載開源 ONNX 模型與建立 .venv
├── build_and_install.sh               # 一鍵編譯原生工具並選擇語言安裝全部插件至 Lightroom
├── models/                            # 模型存放目錄（執行 download_models.sh 後填充）
├── engine/                            # 共用 ONNX 推論、多語言與設定橋接引擎
├── src/                               # macOS 原生 Swift 原始碼
├── AntigravityAutoTagger.lrplugin/    # 插件 1：標籤與自訂門檻相似度分組
├── AntigravityFaceGrouper.lrplugin/   # 插件 2：人物辨識自動分組
└── AntigravitySkinRetouch.lrplugin/   # 插件 3：無損 RAW 皮膚瑕疵修復
```

---

## 授權聲明（License）

- **本專案程式碼**（Lua 插件、Python 推論腳本、Swift 原生工具與安裝腳本）採用 **[MIT License](./LICENSE)** 開源授權。
- **第三方開源預訓練模型**：本倉庫不包含任何 `.onnx` 模型權重檔，使用者透過 `download_models.sh` 自行從上游下載的模型須遵守各上游原始授權條款（詳見 [THIRD_PARTY_LICENSES.md](./THIRD_PARTY_LICENSES.md)）：
  - **InsightFace 預訓練模型**（`det_500m`、`det_10g`、`w600k_mbf`、`w600k_r50`、`glintr100`）：依 InsightFace 官方條款，預訓練權重僅限**非商業研究用途**（商業用途請另行向 InsightFace 取得授權）。
  - **Face Parsing 模型**（`jonathandinu/face-parsing`，基於 CelebAMask-HQ）：依 CelebAMask-HQ 資料集條款，僅限**非商業研究用途**。
  - **SegFormer-B2 Clothes**（`mattmdjaga/segformer_b2_clothes`）：MIT License。
