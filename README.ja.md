<p align="center">
  <a href="./README.md">繁體中文</a> |
  <a href="./README.zh-CN.md">简体中文</a> |
  <a href="./README.en-US.md">English (US)</a> |
  <b>日本語</b>
</p>

# Antigravity Lightroom Classic AI Plugins（macOS ローカル完結 AI プラグイン集）

**macOS（Apple Silicon）+ Adobe Lightroom Classic** 向けに設計された、完全ローカル・オフライン動作のオープンソース AI セレクト／人物グループ化／非破壊 RAW 肌レタッチプラグイン集です。  
**元の写真ファイルを削除・変更することは一切ありません。** Lightroom 上からモデル切り替え・しきい値調整・リアルタイム進捗バー・途中キャンセルに対応しています。

---

## クイックインストール（初回は 2 コマンドのみ）

> 大容量の `.onnx` モデルファイルはリポジトリに**含まれていません**。付属スクリプトからオープンソースモデルを自動ダウンロードしてください。

### 動作環境
- macOS（Apple Silicon M1/M2/M3/M4 推奨）
- Xcode Command Line Tools（未導入の場合は `xcode-select --install`）
- Python 3.9 以上（macOS 標準の `python3` で動作）
- Adobe Lightroom Classic

### インストール手順
```zsh
git clone https://github.com/chanyan999/LR-plugin-catalog-by-model.git
cd LR-plugin-catalog-by-model

# 1. 専用 Python 仮想環境 (.venv) を作成し、オープンソース ONNX モデルを自動ダウンロード
chmod +x download_models.sh build_and_install.sh
./download_models.sh --all

# 2. ネイティブツールをビルドして 3 つのプラグインをインストール（言語選択プロンプトが表示されます）
./build_and_install.sh --install
```

コマンド引数で直接言語を指定してインストールすることも可能です：
```zsh
./build_and_install.sh --install --lang ja      # 日本語
./build_and_install.sh --install --lang en-US   # English (US)
./build_and_install.sh --install --lang zh-TW   # 繁體中文
./build_and_install.sh --install --lang zh-CN   # 简体中文
```

インストール後、**Lightroom Classic を再起動**し、上部メニューの **ライブラリ → プラグインエクストラ** から各機能をご利用いただけます。

### モデルダウンロードオプション（`download_models.sh`）
必要なモデルだけを選択してダウンロード可能（レジューム対応・整合性チェック付き）：

```zsh
./download_models.sh --all      # 全 7 モデルをダウンロード（約 875 MB）
./download_models.sh --skin     # 肌レタッチ用モデルのみ（約 446 MB）
./download_models.sh --face     # 人物グルーピング用モデルのみ（約 446 MB）
./download_models.sh --fast     # 1,000 枚超高速人物グルーピング軽量セットのみ（15 MB）
./download_models.sh --no-venv  # ONNX モデルのみダウンロード（.venv 構築をスキップ）

# ミラー指定例（HuggingFace が遅い場合）：
HF_ENDPOINT=https://hf-mirror.com ./download_models.sh --all
```

---

## 3 つのプラグイン機能

### 1. `AntigravityAutoTagger.lrplugin` — AI セレクトタグ付け & 類似写真グルーピング（初期値 > 0.9・変更可）
- 写真を削除せず、カラーラベルとキーワードで自動分類：
  - 🔴 **赤** — 顔・目鼻立ちなし
  - 🟡 **黄** — 両目つむり（片目ウインクは自動除外）
  - 🔵 **青** — カメラ目線ではない
  - 🟣 **紫** — 設定しきい値を超える類似写真（初期値 `0.90`、Lightroom 内で `0.70–0.99` に自由変更可能）
- **元フォルダ階層を維持したグルーピング**：左パネル「コレクション」に `AI 類似グループ (>0.9) → <元フォルダ階層> → グループ #01、#02...` を自動生成し、異なるフォルダを混在させません。

### 2. `AntigravityFaceGrouper.lrplugin` — InsightFace ArcFace 人物別自動グルーピング（`A / B / A,B / A,B,C`）
- ソロ撮影と複数人ショットを自動判別し、「同じ写真に写る顔は別人（Cannot-Link 制約）」付きクラスタリングで元フォルダ別に `Group A`、`Group B`、`Group A,B`、`Group B,C`、`Group A,B,C` コレクションとキーワードを生成します。
- **1,000 枚規模のイベント向け高速化**：RAW 内蔵プレビュー直読み、4 スレッド並列検出、Batch 32 推論、$O(F^2)$ 増分ベクトル化クラスタリング、ローカル SQLite キャッシュ（再実行やしきい値調整は 0.2 秒未満）。
- Lightroom 内でモデルを直接切替可能：
  - `SCRFD-500M + w600k_mbf`（超高速：RAW 1,000 枚で約 24 秒）
  - `SCRFD-500M + w600k_r50`（バランス高精度）
  - `SCRFD-10G + glintr100`（65M フラッグシップ最高精度）
  - `Apple Vision` ネイティブ / カスタム `.onnx` モデル

### 3. `AntigravitySkinRetouch.lrplugin` — SegFormer + FaceParsing 非破壊 RAW 肌レタッチ
- **デュアルセマンティック分割**：`SegFormer-B2 Clothes`（全身 18 クラス）＋ `SegFormer-B5 Face Parsing`（顔 19 クラス）＋ Apple 人物セグメンテーションで純粋な肌領域のみを抽出。目・まつ毛・眉・唇・前髪・衣装を 100% 保護します。
- **シンプル構成＋元 RAW へ完全非破壊適用**（「AI 肌レタッチ」＋「AI 自動肌レタッチを解除」＋「モデル・強度設定」の 3 項目）：
  - Lightroom 標準の修復スポット（`RetouchAreas`）＋ **1 つに統合された肌マスク**（標準 2 段階／極細 3 段階ブラシ）。
  - 設定ダイアログから **Lightroom Classic の上限値まで自由に調整可能**（マスク適用量 `0–200%`、テクスチャ／明瞭度／シャープ `-100〜+100`、ノイズ軽減 `0〜+100`、最大修復スポット `150` 点＆しみ感度）＋ ナチュラル弱／標準中／しっかり強／LR 上限プリセット付き。
  - 再実行すると古い AI 調整のみを自動置換し、手動の現像設定やカラーグレーディングはそのまま保持します。

---

## Lightroom Classic 内からのモデル・しきい値設定

JSON を手動編集する必要はありません。以下のどちらからでも設定可能で、保存直後に反映されます（再起動不要）：
- **上部メニュー**：**ライブラリ → プラグインエクストラ** → `⚙️ 類似度しきい値設定...` / `⚙️ 肌レタッチ AI モデル設定...` / `⚙️ 人物認識 AI モデル設定...`
- **プラグインマネージャー**：**ファイル → プラグインマネージャー** → 対象プラグインを選択 → 設定ボタンをクリック。

---

## 使用しているオープンソースモデル

| モデルファイル | 配布元 | パラメータ数 | 容量 | 用途 |
| :--- | :--- | :---: | :---: | :--- |
| `segformer_b2_clothes.onnx` | `mattmdjaga/segformer_b2_clothes` | ~27M | 105 MB | 全身 18 クラス衣服・手足セグメンテーション |
| `face_parsing.onnx` | `jonathandinu/face-parsing` | ~85M | 325 MB | 顔 19 クラス肌・目・唇・髪セグメンテーション |
| `det_500m.onnx` | InsightFace `buffalo_s` | ~0.5M | 2.4 MB | 超高速顔検出・5 点ランドマーク |
| `det_10g.onnx` | InsightFace `buffalo_l` | ~4M | 16 MB | 高精度顔検出・5 点ランドマーク |
| `w600k_mbf.onnx` | InsightFace `buffalo_s` | ~3.4M | 13 MB | 超高速 512 次元 ArcFace 顔認識 |
| `w600k_r50.onnx` | InsightFace `buffalo_l` | ~44M | 166 MB | 標準高精度 512 次元 ArcFace 顔認識 |
| `glintr100.onnx` | InsightFace `antelopev2` | ~65M | 249 MB | フラッグシップ 512 次元 ArcFace 顔認識 |

---

## ディレクトリ構成

```text
LR-plugin-catalog-by-model/
├── README.md                          # 繁體中文
├── README.zh-CN.md                    # 简体中文
├── README.en-US.md                    # English (US)
├── README.ja.md                       # 日本語
├── .gitignore                         # models/*.onnx・.venv・cache・ビルド成果物を自動除外
├── requirements.txt                   # Python 依存ライブラリ
├── config.json                        # モデル・しきい値・言語の統合設定ファイル
├── download_models.sh                 # ONNX モデル一括ダウンロード & .venv 構築
├── build_and_install.sh               # ネイティブビルド & 言語選択付き Lightroom インストーラー
├── models/                            # ローカル ONNX モデル格納先（download_models.sh で取得）
├── engine/                            # 共通 ONNX 推論・多言語・設定ブリッジ
├── src/                               # macOS ネイティブ Swift ソースコード
├── AntigravityAutoTagger.lrplugin/    # プラグイン 1：セレクトタグ & 類似グルーピング
├── AntigravityFaceGrouper.lrplugin/   # プラグイン 2：人物別自動グルーピング
└── AntigravitySkinRetouch.lrplugin/   # プラグイン 3：非破壊 RAW 肌レタッチ
```

---

## ライセンス（License）

- **本リポジトリのソースコード**（Lua プラグイン・Python スクリプト・Swift ネイティブツール・インストールスクリプト）は **[MIT License](./LICENSE)** の下で公開されています。
- **サードパーティ製学習済みモデル**：本リポジトリに `.onnx` モデル重みファイルは含まれていません。`download_models.sh` で各自ダウンロードするモデルは、各配布元のライセンス規約に従ってください（詳細は [THIRD_PARTY_LICENSES.md](./THIRD_PARTY_LICENSES.md) を参照）：
  - **InsightFace 学習済みモデル**（`det_500m`、`det_10g`、`w600k_mbf`、`w600k_r50`、`glintr100`）：InsightFace 公式規約により**非商用研究目的のみ**（商用利用の場合は InsightFace へ別途ライセンスをご確認ください）。
  - **Face Parsing モデル**（`jonathandinu/face-parsing`、CelebAMask-HQ 学習）：CelebAMask-HQ データセット規約により**非商用研究目的のみ**。
  - **SegFormer-B2 Clothes**（`mattmdjaga/segformer_b2_clothes`）：MIT License。
