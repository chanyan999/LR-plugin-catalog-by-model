#!/usr/bin/env python3
"""
Apply chosen UI language (zh-TW / zh-CN / en-US / ja) to installed Lightroom Classic plugins
inside ~/Library/Application Support/Adobe/Lightroom/Modules/ without modifying tracked Git files.
"""
import os
import sys
import json

ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CONFIG_PATH = os.path.join(ROOT_DIR, "config.json")

TRANSLATIONS = {
    "zh-TW": {
        "tagger_name": "Antigravity AI 標籤與相似分組",
        "tagger_menu_all": "AI 全自動選片分析與分組 (依勾選項目，不刪除照片)",
        "tagger_menu_sim": "圖片相似度自動分組 (僅分組，極速模式)",
        "tagger_menu_panel": "🪟 開啟 Antigravity AI 浮動工具列 (選片分頁)...",
        "tagger_menu_cfg": "⚙️ 設定選片啟用項目、標籤顏色與門檻...",
        "tagger_pm_title": "全自動選片設定（啟用項目 / 顏色 / 門檻）",
        "tagger_pm_desc": "可勾選啟用的分析項目（無五官／閉眼／未望向我／相似連拍）、自訂各項標籤顏色與門檻，儲存後立即生效。",
        "tagger_pm_btn": "設定選片規則與顏色...",

        "face_name": "Antigravity AI 人物自動分組 (A/B/C)",
        "face_menu_run": "AI 人物辨識自動分組 (A / B / A,B / A,B,C，不刪除照片)",
        "face_menu_panel": "🪟 開啟 Antigravity AI 浮動工具列 (人物分組分頁)...",
        "face_menu_cfg": "⚙️ 選擇與設定 AI 人物辨識模型...",
        "face_pm_title": "AI 人物辨識模型選擇 (config.json)",
        "face_pm_desc": "可隨時切換 InsightFace ArcFace (w600k_mbf / w600k_r50 / glintr100)、Apple Vision 或自訂 .onnx 模型。",
        "face_pm_btn": "選擇與設定 AI 模型...",

        "skin_name": "Antigravity AI 皮膚瑕疵修復",
        "skin_menu_run": "AI 皮膚去瑕 (無損套用至原 RAW)",
        "skin_menu_clear": "AI 清除自動修膚 (僅移除 AI 修復點與遮罩)",
        "skin_menu_panel": "🪟 開啟 Antigravity AI 浮動工具列 (修膚分頁)...",
        "skin_menu_cfg": "⚙️ 選擇與設定 AI 修膚模型與強度...",
        "skin_pm_title": "AI 修膚模型與強度設定 (config.json)",
        "skin_pm_desc": "可切換 ONNX / Apple Vision 模型，並調整修膚強度至 Lightroom 極限（總量 200%、紋理/清晰度/銳利度 -100、雜訊 +100）。",
        "skin_pm_btn": "選擇模型與修膚強度...",
    },
    "zh-CN": {
        "tagger_name": "Antigravity AI 标签与相似分组",
        "tagger_menu_all": "AI 全自动选片分析与分组 (依勾选项目，不删除照片)",
        "tagger_menu_sim": "图片相似度自动分组 (仅分组，极速模式)",
        "tagger_menu_panel": "🪟 打开 Antigravity AI 浮动工具栏 (选片标签页)...",
        "tagger_menu_cfg": "⚙️ 设定选片启用项目、标签颜色与阈值...",
        "tagger_pm_title": "全自动选片设定（启用项目 / 颜色 / 阈值）",
        "tagger_pm_desc": "可勾选启用的分析项目（无五官／闭眼／未望向我／相似连拍）、自定义各项标签颜色与阈值，保存后立即生效。",
        "tagger_pm_btn": "设定选片规则与颜色...",

        "face_name": "Antigravity AI 人物自动分组 (A/B/C)",
        "face_menu_run": "AI 人物识别自动分组 (A / B / A,B / A,B,C，不删除照片)",
        "face_menu_panel": "🪟 打开 Antigravity AI 浮动工具栏 (人物分组标签页)...",
        "face_menu_cfg": "⚙️ 选择与设定 AI 人物识别模型...",
        "face_pm_title": "AI 人物识别模型选择 (config.json)",
        "face_pm_desc": "可随时切换 InsightFace ArcFace (w600k_mbf / w600k_r50 / glintr100)、Apple Vision 或自定义 .onnx 模型。",
        "face_pm_btn": "选择与设定 AI 模型...",

        "skin_name": "Antigravity AI 皮肤瑕疵修复",
        "skin_menu_run": "AI 皮肤去瑕 (无损应用至原 RAW)",
        "skin_menu_clear": "AI 清除自动修肤 (仅移除 AI 修复点与蒙版)",
        "skin_menu_panel": "🪟 打开 Antigravity AI 浮动工具栏 (修肤标签页)...",
        "skin_menu_cfg": "⚙️ 选择与设定 AI 修肤模型与强度...",
        "skin_pm_title": "AI 修肤模型与强度设定 (config.json)",
        "skin_pm_desc": "可切换 ONNX / Apple Vision 模型，并调节修肤强度至 Lightroom 极限（总量 200%、纹理/清晰度/锐度 -100、降噪 +100）。",
        "skin_pm_btn": "选择模型与修肤强度...",
    },
    "en-US": {
        "tagger_name": "Antigravity AI Tagger & Similarity Grouper",
        "tagger_menu_all": "AI Auto-Culling Analysis & Grouping (Checked Items)",
        "tagger_menu_sim": "Similarity Auto-Grouping Only (Fast Mode)",
        "tagger_menu_panel": "🪟 Open Antigravity AI Floating Toolbar (Culling Tab)...",
        "tagger_menu_cfg": "⚙️ Culling Checks, Label Colors & Thresholds...",
        "tagger_pm_title": "Auto-Culling Rules (Checks / Colors / Thresholds)",
        "tagger_pm_desc": "Toggle individual AI checks (No Face / Blink / Not Looking / Similar), customize label colors, and adjust thresholds.",
        "tagger_pm_btn": "Culling Settings...",

        "face_name": "Antigravity AI Face Grouper (A/B/C)",
        "face_menu_run": "AI Person Clustering (Group A / B / A,B / A,B,C)",
        "face_menu_panel": "🪟 Open Antigravity AI Floating Toolbar (Faces Tab)...",
        "face_menu_cfg": "⚙️ Face Recognition AI Model Settings...",
        "face_pm_title": "AI Face Recognition Model (config.json)",
        "face_pm_desc": "Switch between InsightFace ArcFace (w600k_mbf / w600k_r50 / glintr100), Apple Vision, or custom .onnx models.",
        "face_pm_btn": "Select AI Model...",

        "skin_name": "Antigravity AI Skin Blemish Retouch",
        "skin_menu_run": "AI Skin Retouch (Non-Destructive RAW)",
        "skin_menu_clear": "AI Clear Auto Skin Retouch (Keep Manual Edits)",
        "skin_menu_panel": "🪟 Open Antigravity AI Floating Toolbar (Skin Tab)...",
        "skin_menu_cfg": "⚙️ Skin Retouch AI Model & Strength Settings...",
        "skin_pm_title": "AI Skin Retouch Model & Strength (config.json)",
        "skin_pm_desc": "Switch ONNX / Apple Vision models and tune retouch strength up to full Lightroom limits (Amount 200%, Texture/Clarity/Sharpness -100, Noise +100).",
        "skin_pm_btn": "Model & Strength Settings...",
    },
    "ja": {
        "tagger_name": "Antigravity AI タグ付け & 類似グルーピング",
        "tagger_menu_all": "AI 自動セレクト分析 & グルーピング (チェック項目)",
        "tagger_menu_sim": "類似写真のみ自動グルーピング (高速モード)",
        "tagger_menu_panel": "🪟 Antigravity AI フローティングツールバーを開く (セレクトタブ)...",
        "tagger_menu_cfg": "⚙️ セレクト項目・ラベル色・しきい値設定...",
        "tagger_pm_title": "自動セレクト設定（項目 / ラベル色 / しきい値）",
        "tagger_pm_desc": "有効にする判定項目（顔なし／閉眼／視線外れ／類似）、各ラベル色、しきい値を自由に設定できます。",
        "tagger_pm_btn": "セレクト設定...",

        "face_name": "Antigravity AI 人物別自動グルーピング (A/B/C)",
        "face_menu_run": "AI 人物認識自動グルーピング (A / B / A,B / A,B,C)",
        "face_menu_panel": "🪟 Antigravity AI フローティングツールバーを開く (人物分類タブ)...",
        "face_menu_cfg": "⚙️ 人物認識 AI モデル設定...",
        "face_pm_title": "AI 人物認識モデル設定 (config.json)",
        "face_pm_desc": "InsightFace ArcFace (w600k_mbf / w600k_r50 / glintr100)・Apple Vision・カスタム .onnx モデルを切り替えられます。",
        "face_pm_btn": "AI モデルを選択...",

        "skin_name": "Antigravity AI 肌レタッチ・しみ補正",
        "skin_menu_run": "AI 肌レタッチ (元 RAW へ非破壊適用)",
        "skin_menu_clear": "AI 自動肌レタッチを解除 (手動補正は保持)",
        "skin_menu_panel": "🪟 Antigravity AI フローティングツールバーを開く (肌補正タブ)...",
        "skin_menu_cfg": "⚙️ 肌レタッチ AI モデル・強度設定...",
        "skin_pm_title": "AI 肌レタッチモデル・強度設定 (config.json)",
        "skin_pm_desc": "ONNX / Apple Vision モデル切替および Lightroom 上限（適用量 200%、テクスチャ/明瞭度/シャープ -100、ノイズ軽減 +100）までの強度調整が可能です。",
        "skin_pm_btn": "モデル・強度設定...",
    },
}


def lua_str(s):
    return s.replace("\\", "\\\\").replace("'", "\\'")


def write_file(path, content):
    with open(path, "w", encoding="utf-8") as f:
        f.write(content)


def make_pm_provider(title, desc, btn, settings_file):
    return f"""local LrView = import 'LrView'
local LrPathUtils = import 'LrPathUtils'

return {{
    sectionsForTopOfDialog = function(f, propertyTable)
        return {{
            {{
                title = '{lua_str(title)}',
                f:row {{
                    spacing = f:control_spacing(),
                    f:static_text {{
                        title = '{lua_str(desc)}',
                        fill_horizontal = 1,
                    }},
                    f:push_button {{
                        title = '{lua_str(btn)}',
                        action = function()
                            dofile(LrPathUtils.child(_PLUGIN.path, '{lua_str(settings_file)}'))
                        end,
                    }},
                }},
            }},
        }}
    end,
}}
"""


def main():
    if len(sys.argv) < 3:
        sys.stderr.write("Usage: apply_lang.py <modules_dir> <zh-TW|zh-CN|en-US|ja>\n")
        sys.exit(1)

    modules_dir = sys.argv[1]
    lang = sys.argv[2]
    if lang not in TRANSLATIONS:
        sys.stderr.write(f"Unsupported lang: {lang}. Fallback to zh-TW.\n")
        lang = "zh-TW"

    t = TRANSLATIONS[lang]

    # Update config.json language setting
    if os.path.exists(CONFIG_PATH):
        with open(CONFIG_PATH, "r", encoding="utf-8") as f:
            cfg = json.load(f)
        cfg["language"] = lang
        with open(CONFIG_PATH, "w", encoding="utf-8") as f:
            json.dump(cfg, f, indent=2, ensure_ascii=False)
            f.write("\n")

    # 1. AntigravityAutoTagger.lrplugin
    p1 = os.path.join(modules_dir, "AntigravityAutoTagger.lrplugin")
    if os.path.isdir(p1):
        write_file(os.path.join(p1, "engine_lang.lua"), f'return "{lang}"\n')
        write_file(
            os.path.join(p1, "Info.lua"),
            f"""return {{
    LrSdkVersion = 14.3,
    LrSdkMinimumVersion = 4.0,
    LrToolkitIdentifier = 'com.antigravity.autotagger',
    LrPluginName = '{lua_str(t["tagger_name"])}',
    LrPluginInfoProvider = 'PluginInfoProvider.lua',
    LrExportMenuItems = {{
        {{
            title = '{lua_str(t["tagger_menu_all"])}',
            file = 'AnalyzeAndTag.lua',
        }},
        {{
            title = '{lua_str(t["tagger_menu_sim"])}',
            file = 'GroupSimilarOnly.lua',
        }},
        {{
            title = '{lua_str(t["tagger_menu_panel"])}',
            file = 'TaggerPanel.lua',
        }},
        {{
            title = '{lua_str(t["tagger_menu_cfg"])}',
            file = 'ThresholdSettings.lua',
        }},
    }},
    LrLibraryMenuItems = {{
        {{
            title = '{lua_str(t["tagger_menu_all"])}',
            file = 'AnalyzeAndTag.lua',
        }},
        {{
            title = '{lua_str(t["tagger_menu_sim"])}',
            file = 'GroupSimilarOnly.lua',
        }},
        {{
            title = '{lua_str(t["tagger_menu_panel"])}',
            file = 'TaggerPanel.lua',
        }},
        {{
            title = '{lua_str(t["tagger_menu_cfg"])}',
            file = 'ThresholdSettings.lua',
        }},
    }},
    VERSION = {{ major = 2, minor = 3, revision = 0, build = 1 }},
}}
""",
        )
        write_file(
            os.path.join(p1, "PluginInfoProvider.lua"),
            make_pm_provider(t["tagger_pm_title"], t["tagger_pm_desc"], t["tagger_pm_btn"], "ThresholdSettings.lua"),
        )

    # 2. AntigravityFaceGrouper.lrplugin
    p2 = os.path.join(modules_dir, "AntigravityFaceGrouper.lrplugin")
    if os.path.isdir(p2):
        write_file(os.path.join(p2, "engine_lang.lua"), f'return "{lang}"\n')
        write_file(
            os.path.join(p2, "Info.lua"),
            f"""return {{
    LrSdkVersion = 14.3,
    LrSdkMinimumVersion = 4.0,
    LrToolkitIdentifier = 'com.antigravity.facegrouper',
    LrPluginName = '{lua_str(t["face_name"])}',
    LrPluginInfoProvider = 'PluginInfoProvider.lua',
    LrExportMenuItems = {{
        {{
            title = '{lua_str(t["face_menu_run"])}',
            file = 'GroupFaces.lua',
        }},
        {{
            title = '{lua_str(t["face_menu_panel"])}',
            file = 'FacePanel.lua',
        }},
        {{
            title = '{lua_str(t["face_menu_cfg"])}',
            file = 'ModelSettings.lua',
        }},
    }},
    LrLibraryMenuItems = {{
        {{
            title = '{lua_str(t["face_menu_run"])}',
            file = 'GroupFaces.lua',
        }},
        {{
            title = '{lua_str(t["face_menu_panel"])}',
            file = 'FacePanel.lua',
        }},
        {{
            title = '{lua_str(t["face_menu_cfg"])}',
            file = 'ModelSettings.lua',
        }},
    }},
    VERSION = {{ major = 1, minor = 3, revision = 0, build = 1 }},
}}
""",
        )
        write_file(
            os.path.join(p2, "PluginInfoProvider.lua"),
            make_pm_provider(t["face_pm_title"], t["face_pm_desc"], t["face_pm_btn"], "ModelSettings.lua"),
        )

    # 3. AntigravitySkinRetouch.lrplugin
    p3 = os.path.join(modules_dir, "AntigravitySkinRetouch.lrplugin")
    if os.path.isdir(p3):
        write_file(os.path.join(p3, "engine_lang.lua"), f'return "{lang}"\n')
        write_file(
            os.path.join(p3, "Info.lua"),
            f"""return {{
    LrSdkVersion = 14.3,
    LrSdkMinimumVersion = 4.0,
    LrToolkitIdentifier = 'com.antigravity.skinretouch',
    LrPluginName = '{lua_str(t["skin_name"])}',
    LrPluginInfoProvider = 'PluginInfoProvider.lua',
    LrExportMenuItems = {{
        {{
            title = '{lua_str(t["skin_menu_run"])}',
            file = 'RetouchApply.lua',
        }},
        {{
            title = '{lua_str(t["skin_menu_clear"])}',
            file = 'RetouchClear.lua',
        }},
        {{
            title = '{lua_str(t["skin_menu_panel"])}',
            file = 'RetouchPanel.lua',
        }},
        {{
            title = '{lua_str(t["skin_menu_cfg"])}',
            file = 'ModelSettings.lua',
        }},
    }},
    LrLibraryMenuItems = {{
        {{
            title = '{lua_str(t["skin_menu_run"])}',
            file = 'RetouchApply.lua',
        }},
        {{
            title = '{lua_str(t["skin_menu_clear"])}',
            file = 'RetouchClear.lua',
        }},
        {{
            title = '{lua_str(t["skin_menu_panel"])}',
            file = 'RetouchPanel.lua',
        }},
        {{
            title = '{lua_str(t["skin_menu_cfg"])}',
            file = 'ModelSettings.lua',
        }},
    }},
    VERSION = {{ major = 1, minor = 7, revision = 0, build = 1 }},
}}
""",
        )
        write_file(
            os.path.join(p3, "PluginInfoProvider.lua"),
            make_pm_provider(t["skin_pm_title"], t["skin_pm_desc"], t["skin_pm_btn"], "ModelSettings.lua"),
        )

    print(f"✅ Applied plugin UI language: {lang}")


if __name__ == "__main__":
    main()
