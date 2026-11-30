<p align="center">
  <a href="./README.md">繁體中文</a> |
  <b>简体中文</b> |
  <a href="./README.en-US.md">English (US)</a> |
  <a href="./README.ja.md">日本語</a>
</p>

# Antigravity Lightroom Classic AI Plugins（macOS 本地离线 AI 插件套件）

专为 **macOS（Apple Silicon）+ Adobe Lightroom Classic** 设计的开源本地 AI 选片、人物分组与无损 RAW 修肤插件套件。  
**全程 100% 本地离线运算、绝不删除或改动任何原始照片文件**，支持在 Lightroom 内直接切换模型、调整阈值、实时进度条与中途取消。

---

## 快速安装（首次使用只需 2 行命令）

> 本仓库**不包含**大型 `.onnx` 模型权重文件；请先通过内置脚本自动下载开源模型并初始化环境。

### 系统要求
- macOS（建议 Apple Silicon M1/M2/M3/M4）
- Xcode Command Line Tools（如未安装可执行 `xcode-select --install`）
- Python 3.9+（macOS 自带 `python3` 即可）
- Adobe Lightroom Classic

### 安装步骤
```zsh
git clone https://github.com/chanyan999/LR-plugin-catalog-by-model.git
cd LR-plugin-catalog-by-model

# 1. 创建独立 Python 虚拟环境 (.venv) 并自动下载全部开源 ONNX 模型
chmod +x download_models.sh build_and_install.sh
./download_models.sh --all

# 2. 编译原生工具并安装全部 3 个插件（安装时可交互选择界面语言：繁中 / 简中 / EN / 日本语）
./build_and_install.sh --install
```

也可以在安装命令中直接指定语言（免交互提问）：
```zsh
./build_and_install.sh --install --lang zh-CN   # 简体中文
./build_and_install.sh --install --lang zh-TW   # 繁體中文
./build_and_install.sh --install --lang en-US   # English (US)
./build_and_install.sh --install --lang ja      # 日本語
```

安装完成后**重新启动 Lightroom Classic**，即可在顶部菜单 **图库 → 增效模块额外信息** 使用全部功能。

### 模型下载选项（`download_models.sh`）
可按需要只下载部分模型，支持断点续传与文件完整性检查：

```zsh
./download_models.sh --all      # 下载全部 7 个模型（约 875 MB）
./download_models.sh --skin     # 仅下载皮肤瑕疵修复模型（约 446 MB）
./download_models.sh --face     # 仅下载人物识别分组模型（约 446 MB）
./download_models.sh --fast     # 仅下载千张极速人物分组轻量模型（仅 15 MB）
./download_models.sh --no-venv  # 仅下载模型，跳过 .venv 安装

# 如 HuggingFace 下载较慢，可使用国内镜像加速：
HF_ENDPOINT=https://hf-mirror.com ./download_models.sh --all
```

---

## 三大插件功能

### 1. `AntigravityAutoTagger.lrplugin` — AI 照片筛选标签 & 图片相似度分组（默认 > 0.9，可自定义）
- 自动标记颜色标签与关键字（绝不删除任何照片）：
  - 🔴 **红色** / `AI_並沒有五官`（无五官）
  - 🟡 **黄色** / `AI_已合起雙眼`（闭眼，自动排除单眼 Wink）
  - 🔵 **蓝色** / `AI_人眼並沒有望著我`（未看镜头）
  - 🟣 **紫色** / `AI_相似度超過<阈值>`（默认 `0.9`，支持在插件内自由调节 `0.70–0.99`）
- **保留原文件夹结构分组**：在左侧「收藏夹」面板建立 `AI 相似分组 (><阈值>) → <原文件夹层级> → 相似组 #01、#02...`，不同文件夹互不混淆。

### 2. `AntigravityFaceGrouper.lrplugin` — InsightFace ArcFace 人物自动分组（`A / B / A,B / A,B,C`）
- 自动识别单人与多人合照，加入「同张合照必为不同人（Cannot-Link）」约束，按原文件夹层级建立 `Group A`、`Group B`、`Group A,B`、`Group B,C`、`Group A,B,C` 收藏夹与关键字。
- **千张大型活动优化**：直读 RAW 内嵌预览、4 线程并行检测、Batch 32 批量推理、$O(F^2)$ 增量向量化聚类、本地 SQLite 特征缓存（重跑或调阈值 < 0.2 秒）。
- 支持在 Lightroom 菜单内直接切换模型：
  - `SCRFD-500M + w600k_mbf`（极速，1,000 张 RAW 约 24 秒）
  - `SCRFD-500M + w600k_r50`（平衡高精度）
  - `SCRFD-10G + glintr100`（65M 旗舰最高精度）
  - `Apple Vision` 原生备选 / 自定义 `.onnx` 模型

### 3. `AntigravitySkinRetouch.lrplugin` — SegFormer + FaceParsing 无损 RAW 皮肤瑕疵修复
- **双语义分割模型**：结合 `SegFormer-B2 Clothes`（全身 18 类）＋ `SegFormer-B5 Face Parsing`（脸部 19 类）＋ Apple 人像抠图精准锁定纯皮肤，100% 避开眼睛、睫毛、眉毛、嘴唇、刘海发丝与衣物。
- **精简菜单＋无损应用于原 RAW 文件**（单一「AI 皮肤去瑕」＋「一键清除自动修肤」＋「设定模型与强度」）：
  - 原生 Lightroom 污点修复点（`RetouchAreas`）＋ 合并为**单一洁净皮肤蒙版**（支持标准 2 层／极细 3 层自适应画笔）。
  - 设定界面支持调节至 **Lightroom Classic 完整极限**（蒙版总量 `0–200%`、纹理／清晰度／锐度 `-100 ~ +100`、降噪 `0 ~ +100`、最多 `150` 处污点修复点与瑕疵灵敏度），并附「自然轻度 / 标准中度 / 强力修肤 / LR 极限」快速预设。
  - 重跑会自动替换旧的 AI 设置，完整保留你原有的调色与手动修复点。

---

## 在 Lightroom Classic 内直接选择模型与阈值

无需手动编辑配置文件，通过以下任一入口即可选择模型、浏览自定义 `.onnx` 文件与调节阈值（保存后立即生效，无需重启 Lightroom）：
- **顶部菜单栏**：**图库 → 增效模块额外信息** → `⚙️ 设定相似度阈值 (默认 0.9)...` / `⚙️ 选择与设定 AI 修肤模型...` / `⚙️ 选择与设定 AI 人物识别模型...`
- **增效模块管理器**：**文件 → 增效模块管理器** → 选中插件 → 点击对应设置按钮。

---

## 开源模型来源与规格

| 模型文件 | 来源 | 参数量 | 大小 | 用途 |
| :--- | :--- | :---: | :---: | :--- |
| `segformer_b2_clothes.onnx` | `mattmdjaga/segformer_b2_clothes` | ~27M | 105 MB | 全身服装／四肢 18 类分割 |
| `face_parsing.onnx` | `jonathandinu/face-parsing` | ~85M | 325 MB | 脸部五官／皮肤／发丝 19 类分割 |
| `det_500m.onnx` | InsightFace `buffalo_s` | ~0.5M | 2.4 MB | 极速人脸检测与 5 点对齐 |
| `det_10g.onnx` | InsightFace `buffalo_l` | ~4M | 16 MB | 高精度人脸检测与 5 点对齐 |
| `w600k_mbf.onnx` | InsightFace `buffalo_s` | ~3.4M | 13 MB | 极速 512 维人脸识别 |
| `w600k_r50.onnx` | InsightFace `buffalo_l` | ~44M | 166 MB | 标准高精度 512 维人脸识别 |
| `glintr100.onnx` | InsightFace `antelopev2` | ~65M | 249 MB | 旗舰最高精度 512 维人脸识别 |

---

## 目录结构

```text
LR-plugin-catalog-by-model/
├── README.md                          # 繁體中文說明
├── README.zh-CN.md                    # 简体中文说明
├── README.en-US.md                    # English (US) documentation
├── README.ja.md                       # 日本語ドキュメント
├── .gitignore                         # 自动忽略 models/*.onnx、.venv、cache 与编译产物
├── requirements.txt                   # Python 依赖清单
├── config.json                        # 统一模型、阈值与语言配置文件
├── download_models.sh                 # 一键下载开源 ONNX 模型并初始化 .venv
├── build_and_install.sh               # 一键编译原生工具并选择语言安装全部插件至 Lightroom
├── models/                            # 模型存放目录（运行 download_models.sh 后填充）
├── engine/                            # 共用 ONNX 推理、多语言与配置桥接引擎
├── src/                               # macOS 原生 Swift 源码
├── AntigravityAutoTagger.lrplugin/    # 插件 1：标签与自定义阈值相似度分组
├── AntigravityFaceGrouper.lrplugin/   # 插件 2：人物识别自动分组
└── AntigravitySkinRetouch.lrplugin/   # 插件 3：无损 RAW 皮肤瑕疵修复
```

---

## 授权声明（License）

- **本项目源代码**（Lua 插件、Python 推理脚本、Swift 原生工具与安装脚本）采用 **[MIT License](./LICENSE)** 开源授权。
- **第三方开源预训练模型**：本仓库不包含任何 `.onnx` 模型权重文件，用户通过 `download_models.sh` 自行从上游下载的模型须遵守各上游原始授权条款（详见 [THIRD_PARTY_LICENSES.md](./THIRD_PARTY_LICENSES.md)）：
  - **InsightFace 预训练模型**（`det_500m`、`det_10g`、`w600k_mbf`、`w600k_r50`、`glintr100`）：依 InsightFace 官方条款，预训练权重仅限**非商业研究用途**（商业用途请另行向 InsightFace 取得授权）。
  - **Face Parsing 模型**（`jonathandinu/face-parsing`，基于 CelebAMask-HQ）：依 CelebAMask-HQ 数据集条款，仅限**非商业研究用途**。
  - **SegFormer-B2 Clothes**（`mattmdjaga/segformer_b2_clothes`）：MIT License。
