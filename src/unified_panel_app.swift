import Foundation
import AppKit
import CoreGraphics

struct UnifiedStrings {
    let title: String
    let pinTop: String
    let ready: String
    let sending: String
    let tabSkin: String
    let tabFace: String
    let tabTag: String
    // Skin tab
    let skinDesc: String
    let skinCur: String
    let skinSel: String
    let skinClr: String
    let skinCfg: String
    // Face tab
    let sharpCheck: String
    let sharpLbl: String
    let faceRun: String
    let faceSecDel: String
    let faceDelGroup: String
    let faceDelLR: String
    let faceDelFS: String
    let faceCfg: String
    // Tagger tab
    let tagSelectAll: String
    let tagColorHdr: String
    let tagItemNoFace: String
    let tagItemEyes: String
    let tagItemNotLook: String
    let tagItemSimilar: String
    let tagEyeLbl: String
    let tagSimLbl: String
    let tagGazeYawLbl: String
    let tagGazePitchLbl: String
    let tagGazePupilXLbl: String
    let tagGazePupilYLbl: String
    let tagGazeComboYawLbl: String
    let tagGazeComboXLbl: String
    let tagGazeSubjectChk: String
    let tagRunHint: String
    let tagAll: String
    let tagCfg: String
    let colorLabels: [String]
}

func stringsForLang(_ lang: String) -> UnifiedStrings {
    switch lang {
    case "zh-CN":
        return UnifiedStrings(
            title: "Antigravity AI 浮动工具栏",
            pinTop: "📌 仅在 Lightroom 上方置顶（随 LR 收起）",
            ready: "就绪：切换上方标签页即可一键操作",
            sending: "⏳ 正在发送至 Lightroom Classic...",
            tabSkin: "✨ 修肤",
            tabFace: "👥 人物分组",
            tabTag: "🏷️ 选片分组",
            skinDesc: "无损套用至原 RAW，可直接在「修改照片」中使用：",
            skinCur: "✨ 修肤：当前照片 (1 张)",
            skinSel: "✨ 批量修肤：已选中照片",
            skinClr: "🧹 清除当前照片 AI 修肤",
            skinCfg: "⚙️ 修肤模型与强度设定...",
            sharpCheck: "🔍 面容清晰度主体筛选（过滤模糊路人）",
            sharpLbl: "清晰度门槛：",
            faceRun: "✨ 执行 AI 人物识别分组 (A/B/C)",
            faceSecDel: "对当前选中照片执行：",
            faceDelGroup: "📂 移出当前 Group (删除在 Group)",
            faceDelLR: "🗑️ 从 LR 目录移除 (保留硬盘原档)",
            faceDelFS: "🔥 删除硬盘文件 (移至废纸篓 + 移出 LR)",
            faceCfg: "⚙️ AI 人物识别模型设定...",
            tagSelectAll: "全选所有分析项目",
            tagColorHdr: "标签颜色",
            tagItemNoFace: "并没有五官 (无人脸)",
            tagItemEyes: "已合起双眼 (闭眼/眨眼)",
            tagItemNotLook: "并没有望向我 (+Group)",
            tagItemSimilar: "相似连拍 (+相似分组)",
            tagEyeLbl: "闭眼 ≥",
            tagSimLbl: "相似度",
            tagGazeYawLbl: "转头 Yaw",
            tagGazePitchLbl: "俯仰 Pitch",
            tagGazePupilXLbl: "眼珠左右",
            tagGazePupilYLbl: "眼珠上下",
            tagGazeComboYawLbl: "复合转头",
            tagGazeComboXLbl: "复合眼珠",
            tagGazeSubjectChk: "只判定主要人物（忽略背景小脸路人）",
            tagRunHint: "（未勾选项目会自动跳过；颜色与参数实时保存）",
            tagAll: "✨ 执行 AI 全自动分析 (依勾选项目)",
            tagCfg: "⚙️ 选片项目、颜色与参数详细设定...",
            colorLabels: ["🔴 红色", "🟡 黄色", "🟢 绿色", "🔵 蓝色", "🟣 紫色", "⚪ 不标色"]
        )
    case "en-US":
        return UnifiedStrings(
            title: "Antigravity AI Toolbar",
            pinTop: "📌 Float Above Lightroom Only (Auto-Hide)",
            ready: "Ready: Switch tabs above for Skin, Faces, or Culling.",
            sending: "⏳ Sent to Lightroom Classic...",
            tabSkin: "✨ Skin",
            tabFace: "👥 Faces",
            tabTag: "🏷️ Culling",
            skinDesc: "Non-destructive RAW retouch (works in Develop):",
            skinCur: "✨ Retouch Active Photo (1)",
            skinSel: "✨ Batch Retouch Selected Photos",
            skinClr: "🧹 Clear Active Photo AI Retouch",
            skinCfg: "⚙️ Skin Model & Strength Settings...",
            sharpCheck: "🔍 Face Sharpness Subject Filter",
            sharpLbl: "Clarity ≥",
            faceRun: "✨ Run AI Person Clustering (A/B/C)",
            faceSecDel: "Selected Photo Actions:",
            faceDelGroup: "📂 Remove from Group",
            faceDelLR: "🗑️ Remove from Lightroom Catalog",
            faceDelFS: "🔥 Delete File on Disk (Move to Trash)",
            faceCfg: "⚙️ Face AI Model Settings...",
            tagSelectAll: "Select All Checks",
            tagColorHdr: "Label Color",
            tagItemNoFace: "No Face / Features",
            tagItemEyes: "Eyes Closed / Blinking",
            tagItemNotLook: "Not Looking (+Group)",
            tagItemSimilar: "Similar Shots (+Group)",
            tagEyeLbl: "Blink ≥",
            tagSimLbl: "Sim ≥",
            tagGazeYawLbl: "Yaw ≥",
            tagGazePitchLbl: "Pitch ≥",
            tagGazePupilXLbl: "Pupil X ≥",
            tagGazePupilYLbl: "Pupil Y ≥",
            tagGazeComboYawLbl: "Combo Y",
            tagGazeComboXLbl: "Combo X",
            tagGazeSubjectChk: "Main Subject Only (ignore small bg faces)",
            tagRunHint: "(Unchecked checks are skipped; changes auto-save)",
            tagAll: "✨ Run AI Auto-Culling (Checked Items)",
            tagCfg: "⚙️ Detailed Culling Rules & Colors...",
            colorLabels: ["🔴 Red", "🟡 Yellow", "🟢 Green", "🔵 Blue", "🟣 Purple", "⚪ None"]
        )
    case "ja":
        return UnifiedStrings(
            title: "Antigravity AI ツールバー",
            pinTop: "📌 Lightroom 上のみ最前面（LR に連動して隠す）",
            ready: "準備完了：上のタブで機能モードを切り替えられます",
            sending: "⏳ Lightroom Classic へ送信中...",
            tabSkin: "✨ 肌補正",
            tabFace: "👥 人物分類",
            tabTag: "🏷️ セレクト",
            skinDesc: "元 RAW へ非破壊適用（現像モジュールのまま実行可）：",
            skinCur: "✨ 表示中の写真をレタッチ (1枚)",
            skinSel: "✨ 選択中の写真を一括レタッチ",
            skinClr: "🧹 表示中の写真の AI 補正を解除",
            skinCfg: "⚙️ 肌レタッチ モデル・強度設定...",
            sharpCheck: "🔍 顔の鮮明度フィルター（ぼけ背景を除外）",
            sharpLbl: "鮮明度 ≥",
            faceRun: "✨ AI 人物自動グルーピングを実行",
            faceSecDel: "選択中の写真に対する操作：",
            faceDelGroup: "📂 Group から除外 (コレクション削除)",
            faceDelLR: "🗑️ LR カタログから削除 (ファイル保持)",
            faceDelFS: "🔥 ディスクから削除 (ゴミ箱へ移動 + LR除外)",
            faceCfg: "⚙️ 人物認識 AI モデル設定...",
            tagSelectAll: "すべての項目を選択",
            tagColorHdr: "ラベル色",
            tagItemNoFace: "顔・目鼻立ちなし",
            tagItemEyes: "目を閉じている (まばたき)",
            tagItemNotLook: "カメラ目線以外 (+Group)",
            tagItemSimilar: "類似写真 (+類似グループ)",
            tagEyeLbl: "閉眼 ≥",
            tagSimLbl: "類似度",
            tagGazeYawLbl: "横向きYaw",
            tagGazePitchLbl: "上下Pitch",
            tagGazePupilXLbl: "瞳の横ずれ",
            tagGazePupilYLbl: "瞳の縦ずれ",
            tagGazeComboYawLbl: "複合横向き",
            tagGazeComboXLbl: "複合瞳X",
            tagGazeSubjectChk: "主要人物のみ判定（背景の小さな顔を除外）",
            tagRunHint: "（未チェック項目は高速スキップ・変更は即時保存）",
            tagAll: "✨ AI 自動セレクトを実行 (チェック項目)",
            tagCfg: "⚙️ セレクト項目・色・しきい値詳細設定...",
            colorLabels: ["🔴 赤", "🟡 黄", "🟢 緑", "🔵 青", "🟣 紫", "⚪ なし"]
        )
    default:
        return UnifiedStrings(
            title: "Antigravity AI 浮動工具列",
            pinTop: "📌 僅喺 Lightroom 上方置前（跟 LR 自動收起）",
            ready: "就緒：切換上方分頁即可一鍵執行各功能",
            sending: "⏳ 正在傳送至 Lightroom Classic...",
            tabSkin: "✨ 修膚",
            tabFace: "👥 人物分組",
            tabTag: "🏷️ 選片分組",
            skinDesc: "無損套用至原 RAW，直接留喺「編輯相片」即可執行：",
            skinCur: "✨ 修膚：目前照片 (1 張)",
            skinSel: "✨ 批次修膚：已選取照片",
            skinClr: "🧹 清除目前照片 AI 修膚",
            skinCfg: "⚙️ 修膚模型與強度設定...",
            sharpCheck: "🔍 面容清晰度主體篩選（過濾模糊路人）",
            sharpLbl: "清晰度門檻：",
            faceRun: "✨ 執行 AI 人物辨識分組 (A/B/C)",
            faceSecDel: "對目前選取照片執行：",
            faceDelGroup: "📂 從 Group 移出 (刪除在 Group)",
            faceDelLR: "🗑️ 從 LR 編目移除 (刪除在 LR)",
            faceDelFS: "🔥 刪除硬碟檔案 (移至垃圾桶 + 移出 LR)",
            faceCfg: "⚙️ AI 人物辨識模型設定...",
            tagSelectAll: "全選所有分析項目",
            tagColorHdr: "標籤顏色",
            tagItemNoFace: "並沒有五官 (無人臉)",
            tagItemEyes: "已合起雙眼 (閉眼/眨眼)",
            tagItemNotLook: "並沒有望向我 (+Group)",
            tagItemSimilar: "相似連拍 (+相似分組)",
            tagEyeLbl: "閉眼 ≥",
            tagSimLbl: "相似度",
            tagGazeYawLbl: "轉頭 Yaw",
            tagGazePitchLbl: "俯仰 Pitch",
            tagGazePupilXLbl: "眼珠左右",
            tagGazePupilYLbl: "眼珠上下",
            tagGazeComboYawLbl: "複合轉頭",
            tagGazeComboXLbl: "複合眼珠",
            tagGazeSubjectChk: "只判定主要人物（忽略背景小臉路人）",
            tagRunHint: "（未勾選項目自動跳過；顏色與參數即時儲存）",
            tagAll: "✨ 執行 AI 全自動分析 (依勾選項目)",
            tagCfg: "⚙️ 選片項目、顏色與參數詳細設定...",
            colorLabels: ["🔴 紅色", "🟡 黃色", "🟢 綠色", "🔵 藍色", "🟣 紫色", "⚪ 不標色"]
        )
    }
}

func argValue(_ flag: String, defaultValue: String) -> String {
    let args = CommandLine.arguments
    if let idx = args.firstIndex(of: flag), idx + 1 < args.count {
        return args[idx + 1]
    }
    return defaultValue
}

let lang = argValue("--lang", defaultValue: "zh-TW")
let configPath = argValue("--config", defaultValue: "")
let initTabArg = Int(argValue("--tab", defaultValue: "-1")) ?? -1
let cmdFile = argValue("--cmd", defaultValue: "/tmp/agy_unified_panel_cmd.txt")
let statusFile = argValue("--status", defaultValue: "/tmp/agy_unified_panel_status.txt")
let ctrlFile = argValue("--ctrl", defaultValue: "/tmp/agy_unified_panel_ctrl.txt")
let hbFile = argValue("--heartbeat", defaultValue: "/tmp/agy_unified_panel_hb.txt")
let pidFile = argValue("--pid", defaultValue: "/tmp/agy_unified_panel.pid")
let L = stringsForLang(lang)

func writeAtomic(_ text: String, to path: String) {
    let tmp = path + ".tmp"
    if (try? text.write(toFile: tmp, atomically: false, encoding: .utf8)) != nil {
        _ = rename(tmp, path)
    }
}

let colorCodes = ["red", "yellow", "green", "blue", "purple", "none"]

struct PanelConfig {
    var sharpOn: Bool = false
    var sharpThresh: Int = 45
    var simThresh: Double = 0.90
    var eyeClosedPct: Int = 60
    var enableNoFace: Bool = true
    var enableEyesClosed: Bool = true
    var enableNotLooking: Bool = true
    var enableSimilar: Bool = true
    var colorNoFace: String = "red"
    var colorEyesClosed: String = "yellow"
    var colorNotLooking: String = "blue"
    var colorSimilar: String = "purple"
    var gazeMaxYaw: Double = 60.0
    var gazeMaxPitch: Double = 30.0
    var gazeMaxPupilX: Double = 16.5
    var gazeMaxPupilY: Double = 24.0
    var gazeComboYaw: Double = 44.0
    var gazeComboPupilX: Double = 13.5
    var gazeSubjectOnly: Bool = false
}

func readConfigValues() -> PanelConfig {
    var c = PanelConfig()
    guard !configPath.isEmpty,
          let data = FileManager.default.contents(atPath: configPath),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        return c
    }
    let fg = obj["face_grouper"] as? [String: Any]
    let at = obj["auto_tagger"] as? [String: Any]
    c.sharpOn = (fg?["sharpness_filter_enabled"] as? Bool) ?? false
    c.sharpThresh = max(0, min(100, (fg?["face_sharpness_threshold"] as? NSNumber)?.intValue ?? 45))
    c.simThresh = max(0.70, min(0.99, (at?["similarity_threshold"] as? NSNumber)?.doubleValue ?? 0.90))
    c.eyeClosedPct = max(20, min(95, (at?["eye_closed_percent"] as? NSNumber)?.intValue ?? 60))
    c.enableNoFace = (at?["enable_no_face"] as? Bool) ?? true
    c.enableEyesClosed = (at?["enable_eyes_closed"] as? Bool) ?? true
    c.enableNotLooking = (at?["enable_not_looking"] as? Bool) ?? true
    c.enableSimilar = (at?["enable_similar"] as? Bool) ?? true
    if let s = at?["color_no_face"] as? String, colorCodes.contains(s) { c.colorNoFace = s }
    if let s = at?["color_eyes_closed"] as? String, colorCodes.contains(s) { c.colorEyesClosed = s }
    if let s = at?["color_not_looking"] as? String, colorCodes.contains(s) { c.colorNotLooking = s }
    if let s = at?["color_similar"] as? String, colorCodes.contains(s) { c.colorSimilar = s }
    c.gazeMaxYaw = max(15.0, min(85.0, (at?["gaze_max_yaw"] as? NSNumber)?.doubleValue ?? 60.0))
    c.gazeMaxPitch = max(10.0, min(60.0, (at?["gaze_max_pitch"] as? NSNumber)?.doubleValue ?? 30.0))
    c.gazeMaxPupilX = max(5.0, min(35.0, (at?["gaze_max_pupil_x"] as? NSNumber)?.doubleValue ?? 16.5))
    c.gazeMaxPupilY = max(8.0, min(45.0, (at?["gaze_max_pupil_y"] as? NSNumber)?.doubleValue ?? 24.0))
    c.gazeComboYaw = max(15.0, min(75.0, (at?["gaze_combo_yaw"] as? NSNumber)?.doubleValue ?? 44.0))
    c.gazeComboPupilX = max(5.0, min(30.0, (at?["gaze_combo_pupil_x"] as? NSNumber)?.doubleValue ?? 13.5))
    c.gazeSubjectOnly = (at?["gaze_subject_only"] as? Bool) ?? false
    return c
}

func updateConfig(_ mutator: (inout [String: Any]) -> Void) {
    guard !configPath.isEmpty,
          let data = FileManager.default.contents(atPath: configPath),
          var obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        return
    }
    mutator(&obj)
    if let outData = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
       var txt = String(data: outData, encoding: .utf8) {
        txt += "\n"
        writeAtomic(txt, to: configPath)
    }
}

writeAtomic("\(ProcessInfo.processInfo.processIdentifier)\n", to: pidFile)

class UnifiedPanelDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var panel: NSPanel!
    var pinCheckbox: NSButton!
    var tabSegment: NSSegmentedControl!
    var tabView: NSTabView!
    var statusLabel: NSTextField!

    // Face tab live controls
    var sharpCheckbox: NSButton!
    var sharpSlider: NSSlider!
    var sharpValueLabel: NSTextField!

    // Tagger tab live controls
    var chkTagAll: NSButton!
    var chkNoFace: NSButton!
    var chkEyesClosed: NSButton!
    var chkNotLooking: NSButton!
    var chkSimilar: NSButton!
    var popNoFace: NSPopUpButton!
    var popEyesClosed: NSPopUpButton!
    var popNotLooking: NSPopUpButton!
    var popSimilar: NSPopUpButton!
    var simSlider: NSSlider!
    var simValueLabel: NSTextField!
    var eyeSlider: NSSlider!
    var eyeValueLabel: NSTextField!
    var gazeYawSlider: NSSlider!
    var gazeYawVal: NSTextField!
    var gazePitchSlider: NSSlider!
    var gazePitchVal: NSTextField!
    var gazePupilXSlider: NSSlider!
    var gazePupilXVal: NSTextField!
    var gazePupilYSlider: NSSlider!
    var gazePupilYVal: NSTextField!
    var gazeComboYawSlider: NSSlider!
    var gazeComboYawVal: NSTextField!
    var gazeComboXSlider: NSSlider!
    var gazeComboXVal: NSTextField!
    var chkGazeSubject: NSButton!

    var actionButtons: [NSButton] = []
    var isBusy: Bool = false
    var pollTimer: Timer?
    var lastStatus: String = ""
    var trackedLrApps: [NSRunningApplication] = []

    let defaultsKeyPin = "AntigravityUnifiedPanelAlwaysOnTop"
    let defaultsKeyTab = "AntigravityUnifiedPanelLastTab"
    let frameAutosaveName = "AntigravityUnifiedPanelFrameV3"

    func isLightroomApp(_ app: NSRunningApplication) -> Bool {
        if app.processIdentifier == ProcessInfo.processInfo.processIdentifier {
            return false
        }
        let bid = (app.bundleIdentifier ?? "").lowercased()
        let name = (app.localizedName ?? "").lowercased()
        return bid.contains("lightroom") || name.contains("lightroom")
    }

    func isSelfApp(_ app: NSRunningApplication) -> Bool {
        return app.processIdentifier == ProcessInfo.processInfo.processIdentifier
    }

    func hasVisibleLightroomWindow() -> Bool {
        guard !trackedLrApps.isEmpty else { return true }
        if trackedLrApps.allSatisfy({ $0.isHidden }) {
            return false
        }
        let lrPids = Set(trackedLrApps.map { $0.processIdentifier })
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return true
        }
        for info in list {
            if let pid = info[kCGWindowOwnerPID as String] as? pid_t,
               lrPids.contains(pid),
               let layer = info[kCGWindowLayer as String] as? Int,
               layer == 0,
               let bounds = info[kCGWindowBounds as String] as? [String: Any],
               let w = bounds["Width"] as? Double,
               let h = bounds["Height"] as? Double,
               w >= 80 && h >= 80 {
                return true
            }
        }
        return false
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let allLr = NSWorkspace.shared.runningApplications.filter { isLightroomApp($0) && !$0.isTerminated }
        let regLr = allLr.filter { $0.activationPolicy == .regular }
        trackedLrApps = regLr.isEmpty ? allLr : regLr

        let wsNC = NSWorkspace.shared.notificationCenter
        wsNC.addObserver(self, selector: #selector(onWorkspaceAppTerminated(_:)), name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        wsNC.addObserver(self, selector: #selector(onWorkspaceFocusChanged(_:)), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        wsNC.addObserver(self, selector: #selector(onWorkspaceFocusChanged(_:)), name: NSWorkspace.didDeactivateApplicationNotification, object: nil)
        wsNC.addObserver(self, selector: #selector(onWorkspaceFocusChanged(_:)), name: NSWorkspace.didHideApplicationNotification, object: nil)
        wsNC.addObserver(self, selector: #selector(onWorkspaceFocusChanged(_:)), name: NSWorkspace.didUnhideApplicationNotification, object: nil)

        let width: CGFloat = 354
        let height: CGFloat = 592

        let style: NSWindow.StyleMask = [.titled, .closable, .utilityWindow, .nonactivatingPanel]
        panel = NSPanel(
            contentRect: NSRect(x: 140, y: 400, width: width, height: height),
            styleMask: style,
            backing: .buffered,
            defer: false
        )
        panel.title = L.title
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.backgroundColor = NSColor(calibratedWhite: 0.16, alpha: 0.98)
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.delegate = self

        let root = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        panel.contentView = root

        // 1. Top Always-on-Top toggle (LR-scoped only)
        let savedPin: Bool
        if UserDefaults.standard.object(forKey: defaultsKeyPin) == nil {
            savedPin = true
        } else {
            savedPin = UserDefaults.standard.bool(forKey: defaultsKeyPin)
        }
        pinCheckbox = NSButton(checkboxWithTitle: L.pinTop, target: self, action: #selector(onTogglePin(_:)))
        pinCheckbox.frame = NSRect(x: 14, y: height - 30, width: width - 28, height: 20)
        pinCheckbox.font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
        pinCheckbox.state = savedPin ? .on : .off
        root.addSubview(pinCheckbox)

        // 2. Segmented Tab Bar: Skin | Face | Tagger
        tabSegment = NSSegmentedControl(labels: [L.tabSkin, L.tabFace, L.tabTag], trackingMode: .selectOne, target: self, action: #selector(onTabChanged(_:)))
        tabSegment.frame = NSRect(x: 14, y: height - 66, width: width - 28, height: 28)
        tabSegment.segmentStyle = .rounded
        let segW = (width - 36) / 3.0
        for idx in 0..<3 {
            tabSegment.setWidth(segW, forSegment: idx)
        }
        root.addSubview(tabSegment)

        // 3. Shared live status box
        let statusBox = NSBox(frame: NSRect(x: 14, y: height - 118, width: width - 28, height: 44))
        statusBox.boxType = .custom
        statusBox.cornerRadius = 6
        statusBox.borderWidth = 1
        statusBox.borderColor = NSColor(calibratedWhite: 0.28, alpha: 1.0)
        statusBox.fillColor = NSColor(calibratedWhite: 0.11, alpha: 1.0)
        statusBox.titlePosition = .noTitle
        root.addSubview(statusBox)

        statusLabel = NSTextField(wrappingLabelWithString: L.ready)
        statusLabel.frame = NSRect(x: 8, y: 5, width: width - 46, height: 34)
        statusLabel.font = NSFont.systemFont(ofSize: 11)
        statusLabel.textColor = NSColor(calibratedWhite: 0.88, alpha: 1.0)
        statusLabel.maximumNumberOfLines = 2
        statusLabel.lineBreakMode = .byTruncatingTail
        statusBox.addSubview(statusLabel)

        let topSep = NSBox(frame: NSRect(x: 14, y: height - 126, width: width - 28, height: 1))
        topSep.boxType = .separator
        root.addSubview(topSep)

        // 4. Tab View content container (borderless, driven by tabSegment)
        let tabH = height - 134
        tabView = NSTabView(frame: NSRect(x: 0, y: 0, width: width, height: tabH))
        tabView.tabViewType = .noTabsNoBorder
        tabView.drawsBackground = false
        root.addSubview(tabView)

        let cfgVals = readConfigValues()

        // --- TAB 0: SKIN RETOUCH ---
        let skinItem = NSTabViewItem(identifier: "skin")
        let skinView = NSView(frame: NSRect(x: 0, y: 0, width: width, height: tabH))
        skinItem.view = skinView

        let skinDescLbl = NSTextField(wrappingLabelWithString: L.skinDesc)
        skinDescLbl.frame = NSRect(x: 14, y: tabH - 36, width: width - 28, height: 28)
        skinDescLbl.font = NSFont.systemFont(ofSize: 11)
        skinDescLbl.textColor = NSColor(calibratedWhite: 0.72, alpha: 1.0)
        skinView.addSubview(skinDescLbl)

        let btnSkinCur = NSButton(title: L.skinCur, target: self, action: #selector(onSkinCur))
        btnSkinCur.bezelStyle = .rounded
        btnSkinCur.controlSize = .large
        btnSkinCur.font = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
        btnSkinCur.frame = NSRect(x: 14, y: tabH - 80, width: width - 28, height: 36)
        if #available(macOS 11.0, *) { btnSkinCur.bezelColor = NSColor.controlAccentColor }
        skinView.addSubview(btnSkinCur)

        let btnSkinSel = NSButton(title: L.skinSel, target: self, action: #selector(onSkinSel))
        btnSkinSel.bezelStyle = .rounded
        btnSkinSel.font = NSFont.systemFont(ofSize: 12, weight: .regular)
        btnSkinSel.frame = NSRect(x: 14, y: tabH - 120, width: width - 28, height: 32)
        skinView.addSubview(btnSkinSel)

        let btnSkinClr = NSButton(title: L.skinClr, target: self, action: #selector(onSkinClr))
        btnSkinClr.bezelStyle = .rounded
        btnSkinClr.font = NSFont.systemFont(ofSize: 12, weight: .regular)
        btnSkinClr.frame = NSRect(x: 14, y: tabH - 158, width: width - 28, height: 30)
        skinView.addSubview(btnSkinClr)

        let skinSep = NSBox(frame: NSRect(x: 14, y: 48, width: width - 28, height: 1))
        skinSep.boxType = .separator
        skinView.addSubview(skinSep)

        let btnSkinCfg = NSButton(title: L.skinCfg, target: self, action: #selector(onSkinCfg))
        btnSkinCfg.bezelStyle = .rounded
        btnSkinCfg.font = NSFont.systemFont(ofSize: 11.5)
        btnSkinCfg.frame = NSRect(x: 14, y: 12, width: width - 28, height: 28)
        skinView.addSubview(btnSkinCfg)
        tabView.addTabViewItem(skinItem)

        // --- TAB 1: FACE GROUPER ---
        let faceItem = NSTabViewItem(identifier: "face")
        let faceView = NSView(frame: NSRect(x: 0, y: 0, width: width, height: tabH))
        faceItem.view = faceView

        sharpCheckbox = NSButton(checkboxWithTitle: L.sharpCheck, target: self, action: #selector(onSharpnessChanged))
        sharpCheckbox.frame = NSRect(x: 14, y: tabH - 26, width: width - 28, height: 20)
        sharpCheckbox.font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
        sharpCheckbox.state = cfgVals.sharpOn ? .on : .off
        faceView.addSubview(sharpCheckbox)

        let sharpLbl = NSTextField(labelWithString: L.sharpLbl)
        sharpLbl.frame = NSRect(x: 20, y: tabH - 50, width: 78, height: 18)
        sharpLbl.font = NSFont.systemFont(ofSize: 11)
        sharpLbl.textColor = NSColor(calibratedWhite: 0.78, alpha: 1.0)
        faceView.addSubview(sharpLbl)

        sharpSlider = NSSlider(value: Double(cfgVals.sharpThresh), minValue: 0, maxValue: 100, target: self, action: #selector(onSharpnessChanged))
        sharpSlider.frame = NSRect(x: 98, y: tabH - 52, width: width - 148, height: 22)
        sharpSlider.isContinuous = true
        sharpSlider.isEnabled = cfgVals.sharpOn
        faceView.addSubview(sharpSlider)

        sharpValueLabel = NSTextField(labelWithString: "\(cfgVals.sharpThresh)")
        sharpValueLabel.frame = NSRect(x: width - 44, y: tabH - 50, width: 32, height: 18)
        sharpValueLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
        sharpValueLabel.alignment = .right
        sharpValueLabel.textColor = cfgVals.sharpOn ? NSColor.controlAccentColor : NSColor(calibratedWhite: 0.55, alpha: 1.0)
        faceView.addSubview(sharpValueLabel)

        let btnFaceRun = NSButton(title: L.faceRun, target: self, action: #selector(onFaceRun))
        btnFaceRun.bezelStyle = .rounded
        btnFaceRun.controlSize = .large
        btnFaceRun.font = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
        btnFaceRun.frame = NSRect(x: 14, y: tabH - 92, width: width - 28, height: 34)
        if #available(macOS 11.0, *) { btnFaceRun.bezelColor = NSColor.controlAccentColor }
        faceView.addSubview(btnFaceRun)

        let faceSep1 = NSBox(frame: NSRect(x: 14, y: tabH - 102, width: width - 28, height: 1))
        faceSep1.boxType = .separator
        faceView.addSubview(faceSep1)

        let delLbl = NSTextField(labelWithString: L.faceSecDel)
        delLbl.frame = NSRect(x: 14, y: tabH - 122, width: width - 28, height: 16)
        delLbl.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        delLbl.textColor = NSColor(calibratedWhite: 0.72, alpha: 1.0)
        faceView.addSubview(delLbl)

        let btnFaceDelGroup = NSButton(title: L.faceDelGroup, target: self, action: #selector(onFaceDelGroup))
        btnFaceDelGroup.bezelStyle = .rounded
        btnFaceDelGroup.font = NSFont.systemFont(ofSize: 12)
        btnFaceDelGroup.frame = NSRect(x: 14, y: tabH - 154, width: width - 28, height: 28)
        faceView.addSubview(btnFaceDelGroup)

        let btnFaceDelLR = NSButton(title: L.faceDelLR, target: self, action: #selector(onFaceDelLR))
        btnFaceDelLR.bezelStyle = .rounded
        btnFaceDelLR.font = NSFont.systemFont(ofSize: 12)
        btnFaceDelLR.frame = NSRect(x: 14, y: tabH - 186, width: width - 28, height: 28)
        faceView.addSubview(btnFaceDelLR)

        let btnFaceDelFS = NSButton(title: L.faceDelFS, target: self, action: #selector(onFaceDelFS))
        btnFaceDelFS.bezelStyle = .rounded
        btnFaceDelFS.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        btnFaceDelFS.frame = NSRect(x: 14, y: tabH - 218, width: width - 28, height: 28)
        if #available(macOS 11.0, *) {
            btnFaceDelFS.hasDestructiveAction = true
            btnFaceDelFS.bezelColor = NSColor.systemRed.withAlphaComponent(0.75)
        }
        faceView.addSubview(btnFaceDelFS)

        let faceSep2 = NSBox(frame: NSRect(x: 14, y: 48, width: width - 28, height: 1))
        faceSep2.boxType = .separator
        faceView.addSubview(faceSep2)

        let btnFaceCfg = NSButton(title: L.faceCfg, target: self, action: #selector(onFaceCfg))
        btnFaceCfg.bezelStyle = .rounded
        btnFaceCfg.font = NSFont.systemFont(ofSize: 11.5)
        btnFaceCfg.frame = NSRect(x: 14, y: 12, width: width - 28, height: 28)
        faceView.addSubview(btnFaceCfg)
        tabView.addTabViewItem(faceItem)

        // --- TAB 2: AUTO TAGGER & SIMILARITY ---
        let tagItem = NSTabViewItem(identifier: "tag")
        let tagView = NSView(frame: NSRect(x: 0, y: 0, width: width, height: tabH))
        tagItem.view = tagView

        func makeColorPopup(frame: NSRect, selectedCode: String) -> NSPopUpButton {
            let pop = NSPopUpButton(frame: frame, pullsDown: false)
            pop.controlSize = .small
            pop.font = NSFont.systemFont(ofSize: 11)
            pop.addItems(withTitles: L.colorLabels)
            let idx = colorCodes.firstIndex(of: selectedCode) ?? 0
            pop.selectItem(at: idx)
            pop.target = self
            pop.action = #selector(onTaggerOptionsChanged)
            return pop
        }

        // Row 0: Select All + Label Color header
        chkTagAll = NSButton(checkboxWithTitle: L.tagSelectAll, target: self, action: #selector(onToggleTagSelectAll))
        chkTagAll.allowsMixedState = true
        chkTagAll.frame = NSRect(x: 14, y: tabH - 22, width: 204, height: 18)
        chkTagAll.font = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
        tagView.addSubview(chkTagAll)

        let colorHdr = NSTextField(labelWithString: L.tagColorHdr)
        colorHdr.frame = NSRect(x: width - 116, y: tabH - 21, width: 102, height: 16)
        colorHdr.font = NSFont.systemFont(ofSize: 10.5, weight: .medium)
        colorHdr.alignment = .center
        colorHdr.textColor = NSColor(calibratedWhite: 0.65, alpha: 1.0)
        tagView.addSubview(colorHdr)

        let hdrSep = NSBox(frame: NSRect(x: 14, y: tabH - 28, width: width - 28, height: 1))
        hdrSep.boxType = .separator
        tagView.addSubview(hdrSep)

        // Row 1: No Face
        chkNoFace = NSButton(checkboxWithTitle: L.tagItemNoFace, target: self, action: #selector(onTaggerOptionsChanged))
        chkNoFace.frame = NSRect(x: 14, y: tabH - 54, width: 208, height: 20)
        chkNoFace.font = NSFont.systemFont(ofSize: 11.5)
        chkNoFace.state = cfgVals.enableNoFace ? .on : .off
        tagView.addSubview(chkNoFace)

        popNoFace = makeColorPopup(frame: NSRect(x: width - 116, y: tabH - 55, width: 102, height: 22), selectedCode: cfgVals.colorNoFace)
        tagView.addSubview(popNoFace)

        // Row 2: Eyes Closed + Eye Slider
        chkEyesClosed = NSButton(checkboxWithTitle: L.tagItemEyes, target: self, action: #selector(onTaggerOptionsChanged))
        chkEyesClosed.frame = NSRect(x: 14, y: tabH - 82, width: 208, height: 20)
        chkEyesClosed.font = NSFont.systemFont(ofSize: 11.5)
        chkEyesClosed.state = cfgVals.enableEyesClosed ? .on : .off
        tagView.addSubview(chkEyesClosed)

        popEyesClosed = makeColorPopup(frame: NSRect(x: width - 116, y: tabH - 83, width: 102, height: 22), selectedCode: cfgVals.colorEyesClosed)
        tagView.addSubview(popEyesClosed)

        let eyeLbl = NSTextField(labelWithString: L.tagEyeLbl)
        eyeLbl.frame = NSRect(x: 28, y: tabH - 104, width: 52, height: 16)
        eyeLbl.font = NSFont.systemFont(ofSize: 10.5)
        eyeLbl.textColor = NSColor(calibratedWhite: 0.72, alpha: 1.0)
        tagView.addSubview(eyeLbl)

        eyeSlider = NSSlider(value: Double(cfgVals.eyeClosedPct), minValue: 20, maxValue: 95, target: self, action: #selector(onEyeClosedChanged))
        eyeSlider.frame = NSRect(x: 80, y: tabH - 106, width: width - 134, height: 20)
        eyeSlider.controlSize = .small
        eyeSlider.isContinuous = true
        tagView.addSubview(eyeSlider)

        eyeValueLabel = NSTextField(labelWithString: "\(cfgVals.eyeClosedPct)%")
        eyeValueLabel.frame = NSRect(x: width - 52, y: tabH - 104, width: 38, height: 16)
        eyeValueLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        eyeValueLabel.alignment = .right
        eyeValueLabel.textColor = NSColor.systemYellow
        tagView.addSubview(eyeValueLabel)

        // Row 3: Not Looking (+Group) + all Gaze parameters
        chkNotLooking = NSButton(checkboxWithTitle: L.tagItemNotLook, target: self, action: #selector(onTaggerOptionsChanged))
        chkNotLooking.frame = NSRect(x: 14, y: tabH - 134, width: 214, height: 20)
        chkNotLooking.font = NSFont.systemFont(ofSize: 11.5)
        chkNotLooking.state = cfgVals.enableNotLooking ? .on : .off
        tagView.addSubview(chkNotLooking)

        popNotLooking = makeColorPopup(frame: NSRect(x: width - 116, y: tabH - 135, width: 102, height: 22), selectedCode: cfgVals.colorNotLooking)
        tagView.addSubview(popNotLooking)

        func addGazeRow(y: CGFloat, title: String, value: Double, minV: Double, maxV: Double, text: String) -> (NSSlider, NSTextField) {
            let lbl = NSTextField(labelWithString: title)
            lbl.frame = NSRect(x: 26, y: y, width: 62, height: 16)
            lbl.font = NSFont.systemFont(ofSize: 10.5)
            lbl.textColor = NSColor(calibratedWhite: 0.72, alpha: 1.0)
            tagView.addSubview(lbl)

            let sld = NSSlider(value: value, minValue: minV, maxValue: maxV, target: self, action: #selector(onGazeParamsChanged))
            sld.frame = NSRect(x: 88, y: y - 2, width: width - 144, height: 20)
            sld.controlSize = .small
            sld.isContinuous = true
            tagView.addSubview(sld)

            let valLbl = NSTextField(labelWithString: text)
            valLbl.frame = NSRect(x: width - 54, y: y, width: 40, height: 16)
            valLbl.font = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .semibold)
            valLbl.alignment = .right
            valLbl.textColor = NSColor.systemCyan
            tagView.addSubview(valLbl)
            return (sld, valLbl)
        }

        (gazeYawSlider, gazeYawVal) = addGazeRow(y: tabH - 154, title: L.tagGazeYawLbl, value: cfgVals.gazeMaxYaw, minV: 15, maxV: 85, text: "\(Int(round(cfgVals.gazeMaxYaw)))°")
        (gazePitchSlider, gazePitchVal) = addGazeRow(y: tabH - 174, title: L.tagGazePitchLbl, value: cfgVals.gazeMaxPitch, minV: 10, maxV: 60, text: "\(Int(round(cfgVals.gazeMaxPitch)))°")
        (gazePupilXSlider, gazePupilXVal) = addGazeRow(y: tabH - 194, title: L.tagGazePupilXLbl, value: cfgVals.gazeMaxPupilX, minV: 5.0, maxV: 35.0, text: String(format: "%.1f%%", cfgVals.gazeMaxPupilX))
        (gazePupilYSlider, gazePupilYVal) = addGazeRow(y: tabH - 214, title: L.tagGazePupilYLbl, value: cfgVals.gazeMaxPupilY, minV: 8.0, maxV: 45.0, text: String(format: "%.1f%%", cfgVals.gazeMaxPupilY))
        (gazeComboYawSlider, gazeComboYawVal) = addGazeRow(y: tabH - 234, title: L.tagGazeComboYawLbl, value: cfgVals.gazeComboYaw, minV: 15, maxV: 75, text: "\(Int(round(cfgVals.gazeComboYaw)))°")
        (gazeComboXSlider, gazeComboXVal) = addGazeRow(y: tabH - 254, title: L.tagGazeComboXLbl, value: cfgVals.gazeComboPupilX, minV: 5.0, maxV: 30.0, text: String(format: "%.1f%%", cfgVals.gazeComboPupilX))

        chkGazeSubject = NSButton(checkboxWithTitle: L.tagGazeSubjectChk, target: self, action: #selector(onGazeParamsChanged))
        chkGazeSubject.frame = NSRect(x: 26, y: tabH - 276, width: width - 40, height: 18)
        chkGazeSubject.controlSize = .small
        chkGazeSubject.font = NSFont.systemFont(ofSize: 10.5)
        chkGazeSubject.state = cfgVals.gazeSubjectOnly ? .on : .off
        tagView.addSubview(chkGazeSubject)

        // Row 4: Similar (+Group) + Similarity Slider
        chkSimilar = NSButton(checkboxWithTitle: L.tagItemSimilar, target: self, action: #selector(onTaggerOptionsChanged))
        chkSimilar.frame = NSRect(x: 14, y: tabH - 304, width: 214, height: 20)
        chkSimilar.font = NSFont.systemFont(ofSize: 11.5)
        chkSimilar.state = cfgVals.enableSimilar ? .on : .off
        tagView.addSubview(chkSimilar)

        popSimilar = makeColorPopup(frame: NSRect(x: width - 116, y: tabH - 305, width: 102, height: 22), selectedCode: cfgVals.colorSimilar)
        tagView.addSubview(popSimilar)

        let simLbl = NSTextField(labelWithString: L.tagSimLbl)
        simLbl.frame = NSRect(x: 26, y: tabH - 326, width: 62, height: 16)
        simLbl.font = NSFont.systemFont(ofSize: 10.5)
        simLbl.textColor = NSColor(calibratedWhite: 0.72, alpha: 1.0)
        tagView.addSubview(simLbl)

        simSlider = NSSlider(value: cfgVals.simThresh, minValue: 0.70, maxValue: 0.99, target: self, action: #selector(onSimChanged))
        simSlider.frame = NSRect(x: 88, y: tabH - 328, width: width - 144, height: 20)
        simSlider.controlSize = .small
        simSlider.isContinuous = true
        tagView.addSubview(simSlider)

        simValueLabel = NSTextField(labelWithString: String(format: "%.2f", cfgVals.simThresh))
        simValueLabel.frame = NSRect(x: width - 54, y: tabH - 326, width: 40, height: 16)
        simValueLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        simValueLabel.alignment = .right
        simValueLabel.textColor = NSColor.controlAccentColor
        tagView.addSubview(simValueLabel)

        let tagMidSep = NSBox(frame: NSRect(x: 14, y: tabH - 338, width: width - 28, height: 1))
        tagMidSep.boxType = .separator
        tagView.addSubview(tagMidSep)

        let btnTagAll = NSButton(title: L.tagAll, target: self, action: #selector(onTagAll))
        btnTagAll.bezelStyle = .rounded
        btnTagAll.controlSize = .large
        btnTagAll.font = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
        btnTagAll.frame = NSRect(x: 14, y: tabH - 380, width: width - 28, height: 34)
        if #available(macOS 11.0, *) { btnTagAll.bezelColor = NSColor.controlAccentColor }
        tagView.addSubview(btnTagAll)

        let runHint = NSTextField(labelWithString: L.tagRunHint)
        runHint.frame = NSRect(x: 14, y: tabH - 400, width: width - 28, height: 16)
        runHint.font = NSFont.systemFont(ofSize: 10.5)
        runHint.alignment = .center
        runHint.textColor = NSColor(calibratedWhite: 0.62, alpha: 1.0)
        tagView.addSubview(runHint)

        let tagSep = NSBox(frame: NSRect(x: 14, y: 48, width: width - 28, height: 1))
        tagSep.boxType = .separator
        tagView.addSubview(tagSep)

        let btnTagCfg = NSButton(title: L.tagCfg, target: self, action: #selector(onTagCfg))
        btnTagCfg.bezelStyle = .rounded
        btnTagCfg.font = NSFont.systemFont(ofSize: 11.5)
        btnTagCfg.frame = NSRect(x: 14, y: 12, width: width - 28, height: 28)
        tagView.addSubview(btnTagCfg)
        tabView.addTabViewItem(tagItem)

        syncTaggerControlStates()

        actionButtons = [
            btnSkinCur, btnSkinSel, btnSkinClr, btnSkinCfg,
            btnFaceRun, btnFaceDelGroup, btnFaceDelLR, btnFaceDelFS, btnFaceCfg,
            btnTagAll, btnTagCfg
        ]

        // Select initial tab (CLI override or saved last tab)
        let startTab: Int
        if initTabArg >= 0 && initTabArg <= 2 {
            startTab = initTabArg
        } else {
            let saved = UserDefaults.standard.integer(forKey: defaultsKeyTab)
            startTab = (saved >= 0 && saved <= 2) ? saved : 0
        }
        selectTab(startTab)

        if !panel.setFrameUsingName(frameAutosaveName) {
            if let screen = NSScreen.main?.visibleFrame {
                let px = screen.maxX - width - 36
                let py = screen.maxY - height - 96
                panel.setFrameOrigin(NSPoint(x: px, y: py))
            }
        }
        panel.setFrameAutosaveName(frameAutosaveName)

        applyPinState(savedPin)
        updateLightroomVisibility()

        pollTimer = Timer.scheduledTimer(timeInterval: 0.2, target: self, selector: #selector(onPollTick), userInfo: nil, repeats: true)
    }

    func selectTab(_ index: Int) {
        let clamped = max(0, min(2, index))
        tabSegment.selectedSegment = clamped
        tabView.selectTabViewItem(at: clamped)
        UserDefaults.standard.set(clamped, forKey: defaultsKeyTab)
    }

    @objc func onTabChanged(_ sender: NSSegmentedControl) {
        selectTab(sender.selectedSegment)
    }

    func applyPinState(_ pinned: Bool) {
        UserDefaults.standard.set(pinned, forKey: defaultsKeyPin)
        if pinned && !isBusy {
            panel.isFloatingPanel = true
            panel.hidesOnDeactivate = false
            panel.level = .floating
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        } else {
            panel.isFloatingPanel = false
            panel.hidesOnDeactivate = false
            panel.level = .normal
            panel.collectionBehavior = [.moveToActiveSpace]
        }
        updateLightroomVisibility()
    }

    func updateLightroomVisibility() {
        guard !trackedLrApps.isEmpty else {
            if !panel.isVisible { panel.orderFrontRegardless() }
            return
        }
        let front = NSWorkspace.shared.frontmostApplication
        let lrOrSelfFront = (front != nil) && (isLightroomApp(front!) || isSelfApp(front!))
        let shouldShow = lrOrSelfFront && hasVisibleLightroomWindow()

        if shouldShow {
            let pinned = (pinCheckbox.state == .on) && !isBusy
            panel.isFloatingPanel = pinned
            panel.level = pinned ? .floating : .normal
            panel.collectionBehavior = pinned ? [.canJoinAllSpaces, .fullScreenAuxiliary] : [.moveToActiveSpace]
            if !panel.isVisible {
                if pinned {
                    panel.orderFrontRegardless()
                } else {
                    panel.orderFront(nil)
                }
            }
        } else {
            if panel.isVisible {
                panel.orderOut(nil)
            }
        }
    }

    @objc func onTogglePin(_ sender: NSButton) {
        applyPinState(sender.state == .on)
    }

    @objc func onSharpnessChanged() {
        let on = (sharpCheckbox.state == .on)
        let val = Int(round(sharpSlider.doubleValue))
        sharpSlider.isEnabled = on
        sharpValueLabel.stringValue = "\(val)"
        sharpValueLabel.textColor = on ? NSColor.controlAccentColor : NSColor(calibratedWhite: 0.55, alpha: 1.0)
        updateConfig { obj in
            var fg = (obj["face_grouper"] as? [String: Any]) ?? [:]
            fg["sharpness_filter_enabled"] = on
            fg["face_sharpness_threshold"] = val
            obj["face_grouper"] = fg
        }
    }

    func selectedColorCode(_ pop: NSPopUpButton, fallback: String) -> String {
        let idx = pop.indexOfSelectedItem
        if idx >= 0 && idx < colorCodes.count { return colorCodes[idx] }
        return fallback
    }

    func syncTaggerControlStates() {
        let nf = (chkNoFace.state == .on)
        let ec = (chkEyesClosed.state == .on)
        let nl = (chkNotLooking.state == .on)
        let sm = (chkSimilar.state == .on)

        popNoFace.isEnabled = nf
        popEyesClosed.isEnabled = ec
        eyeSlider.isEnabled = ec
        eyeValueLabel.textColor = ec ? NSColor.systemYellow : NSColor(calibratedWhite: 0.45, alpha: 1.0)
        popNotLooking.isEnabled = nl
        let gazeColor = nl ? NSColor.systemCyan : NSColor(calibratedWhite: 0.45, alpha: 1.0)
        for s in [gazeYawSlider, gazePitchSlider, gazePupilXSlider, gazePupilYSlider, gazeComboYawSlider, gazeComboXSlider] {
            s?.isEnabled = nl
        }
        for l in [gazeYawVal, gazePitchVal, gazePupilXVal, gazePupilYVal, gazeComboYawVal, gazeComboXVal] {
            l?.textColor = gazeColor
        }
        chkGazeSubject.isEnabled = nl
        popSimilar.isEnabled = sm
        simSlider.isEnabled = sm
        simValueLabel.textColor = sm ? NSColor.controlAccentColor : NSColor(calibratedWhite: 0.45, alpha: 1.0)

        let countOn = [nf, ec, nl, sm].filter { $0 }.count
        if countOn == 4 {
            chkTagAll.state = .on
        } else if countOn == 0 {
            chkTagAll.state = .off
        } else {
            chkTagAll.state = .mixed
        }
    }

    func saveTaggerOptionsToConfig() {
        let nf = (chkNoFace.state == .on)
        let ec = (chkEyesClosed.state == .on)
        let nl = (chkNotLooking.state == .on)
        let sm = (chkSimilar.state == .on)
        let cNF = selectedColorCode(popNoFace, fallback: "red")
        let cEC = selectedColorCode(popEyesClosed, fallback: "yellow")
        let cNL = selectedColorCode(popNotLooking, fallback: "blue")
        let cSM = selectedColorCode(popSimilar, fallback: "purple")
        updateConfig { obj in
            var at = (obj["auto_tagger"] as? [String: Any]) ?? [:]
            at["enable_no_face"] = nf
            at["enable_eyes_closed"] = ec
            at["enable_not_looking"] = nl
            at["enable_similar"] = sm
            at["color_no_face"] = cNF
            at["color_eyes_closed"] = cEC
            at["color_not_looking"] = cNL
            at["color_similar"] = cSM
            obj["auto_tagger"] = at
        }
    }

    @objc func onToggleTagSelectAll() {
        let allCurrentlyOn = (chkNoFace.state == .on && chkEyesClosed.state == .on && chkNotLooking.state == .on && chkSimilar.state == .on)
        let nextState: NSControl.StateValue = allCurrentlyOn ? .off : .on
        chkNoFace.state = nextState
        chkEyesClosed.state = nextState
        chkNotLooking.state = nextState
        chkSimilar.state = nextState
        syncTaggerControlStates()
        saveTaggerOptionsToConfig()
    }

    @objc func onTaggerOptionsChanged() {
        syncTaggerControlStates()
        saveTaggerOptionsToConfig()
    }

    @objc func onSimChanged() {
        let val = (simSlider.doubleValue * 100.0).rounded() / 100.0
        simValueLabel.stringValue = String(format: "%.2f", val)
        updateConfig { obj in
            var at = (obj["auto_tagger"] as? [String: Any]) ?? [:]
            at["similarity_threshold"] = val
            obj["auto_tagger"] = at
        }
    }

    @objc func onEyeClosedChanged() {
        let val = max(20, min(95, Int(round(eyeSlider.doubleValue))))
        eyeValueLabel.stringValue = "\(val)%"
        updateConfig { obj in
            var at = (obj["auto_tagger"] as? [String: Any]) ?? [:]
            at["eye_closed_percent"] = val
            obj["auto_tagger"] = at
        }
    }

    @objc func onGazeParamsChanged() {
        let yaw = max(15.0, min(85.0, round(gazeYawSlider.doubleValue)))
        let pitch = max(10.0, min(60.0, round(gazePitchSlider.doubleValue)))
        let px = max(5.0, min(35.0, (gazePupilXSlider.doubleValue * 2.0).rounded() / 2.0))
        let py = max(8.0, min(45.0, (gazePupilYSlider.doubleValue * 2.0).rounded() / 2.0))
        let cyaw = max(15.0, min(75.0, round(gazeComboYawSlider.doubleValue)))
        let cpx = max(5.0, min(30.0, (gazeComboXSlider.doubleValue * 2.0).rounded() / 2.0))
        let subj = (chkGazeSubject.state == .on)

        gazeYawVal.stringValue = "\(Int(yaw))°"
        gazePitchVal.stringValue = "\(Int(pitch))°"
        gazePupilXVal.stringValue = String(format: "%.1f%%", px)
        gazePupilYVal.stringValue = String(format: "%.1f%%", py)
        gazeComboYawVal.stringValue = "\(Int(cyaw))°"
        gazeComboXVal.stringValue = String(format: "%.1f%%", cpx)

        updateConfig { obj in
            var at = (obj["auto_tagger"] as? [String: Any]) ?? [:]
            at["gaze_max_yaw"] = Int(yaw)
            at["gaze_max_pitch"] = Int(pitch)
            at["gaze_max_pupil_x"] = px
            at["gaze_max_pupil_y"] = py
            at["gaze_combo_yaw"] = Int(cyaw)
            at["gaze_combo_pupil_x"] = cpx
            at["gaze_subject_only"] = subj
            obj["auto_tagger"] = at
        }
    }

    func reloadConfigControls() {
        let v = readConfigValues()
        sharpCheckbox.state = v.sharpOn ? .on : .off
        sharpSlider.doubleValue = Double(v.sharpThresh)
        sharpSlider.isEnabled = v.sharpOn
        sharpValueLabel.stringValue = "\(v.sharpThresh)"
        sharpValueLabel.textColor = v.sharpOn ? NSColor.controlAccentColor : NSColor(calibratedWhite: 0.55, alpha: 1.0)

        chkNoFace.state = v.enableNoFace ? .on : .off
        chkEyesClosed.state = v.enableEyesClosed ? .on : .off
        chkNotLooking.state = v.enableNotLooking ? .on : .off
        chkSimilar.state = v.enableSimilar ? .on : .off

        popNoFace.selectItem(at: colorCodes.firstIndex(of: v.colorNoFace) ?? 0)
        popEyesClosed.selectItem(at: colorCodes.firstIndex(of: v.colorEyesClosed) ?? 1)
        popNotLooking.selectItem(at: colorCodes.firstIndex(of: v.colorNotLooking) ?? 3)
        popSimilar.selectItem(at: colorCodes.firstIndex(of: v.colorSimilar) ?? 4)

        simSlider.doubleValue = v.simThresh
        simValueLabel.stringValue = String(format: "%.2f", v.simThresh)

        eyeSlider.doubleValue = Double(v.eyeClosedPct)
        eyeValueLabel.stringValue = "\(v.eyeClosedPct)%"

        gazeYawSlider.doubleValue = v.gazeMaxYaw
        gazeYawVal.stringValue = "\(Int(round(v.gazeMaxYaw)))°"
        gazePitchSlider.doubleValue = v.gazeMaxPitch
        gazePitchVal.stringValue = "\(Int(round(v.gazeMaxPitch)))°"
        gazePupilXSlider.doubleValue = v.gazeMaxPupilX
        gazePupilXVal.stringValue = String(format: "%.1f%%", v.gazeMaxPupilX)
        gazePupilYSlider.doubleValue = v.gazeMaxPupilY
        gazePupilYVal.stringValue = String(format: "%.1f%%", v.gazeMaxPupilY)
        gazeComboYawSlider.doubleValue = v.gazeComboYaw
        gazeComboYawVal.stringValue = "\(Int(round(v.gazeComboYaw)))°"
        gazeComboXSlider.doubleValue = v.gazeComboPupilX
        gazeComboXVal.stringValue = String(format: "%.1f%%", v.gazeComboPupilX)
        chkGazeSubject.state = v.gazeSubjectOnly ? .on : .off

        syncTaggerControlStates()
    }

    func setBusyState(_ busy: Bool) {
        isBusy = busy
        for btn in actionButtons {
            btn.isEnabled = !busy
        }
        if busy {
            panel.isFloatingPanel = false
            panel.level = .normal
        } else {
            applyPinState(pinCheckbox.state == .on)
        }
    }

    func sendCommand(_ cmd: String) {
        if isBusy { return }
        setBusyState(true)
        try? FileManager.default.removeItem(atPath: statusFile)
        lastStatus = ""
        statusLabel.stringValue = L.sending
        writeAtomic(cmd + "\n", to: cmdFile)
    }

    @objc func onSkinCur() { sendCommand("skin_run_current") }
    @objc func onSkinSel() { sendCommand("skin_run_selected") }
    @objc func onSkinClr() { sendCommand("skin_clear_current") }
    @objc func onSkinCfg() { sendCommand("skin_settings") }

    @objc func onFaceRun() { sendCommand("face_run_group") }
    @objc func onFaceDelGroup() { sendCommand("face_remove_group") }
    @objc func onFaceDelLR() { sendCommand("face_remove_lr") }
    @objc func onFaceDelFS() { sendCommand("face_delete_fs") }
    @objc func onFaceCfg() { sendCommand("face_settings") }

    @objc func onTagAll() { sendCommand("tag_run_all") }
    @objc func onTagCfg() { sendCommand("tag_settings") }

    @objc func onWorkspaceAppTerminated(_ note: Notification) {
        guard !trackedLrApps.isEmpty else { return }
        if trackedLrApps.allSatisfy({ $0.isTerminated }) {
            cleanupAndExit()
        }
    }

    @objc func onWorkspaceFocusChanged(_ note: Notification) {
        updateLightroomVisibility()
    }

    @objc func onPollTick() {
        if !trackedLrApps.isEmpty && trackedLrApps.allSatisfy({ $0.isTerminated }) {
            cleanupAndExit()
            return
        }
        updateLightroomVisibility()

        if let txt = try? String(contentsOfFile: statusFile, encoding: .utf8) {
            let trimmed = txt.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty && trimmed != lastStatus {
                lastStatus = trimmed
                statusLabel.stringValue = trimmed
            }
        }

        if FileManager.default.fileExists(atPath: ctrlFile),
           let ctrl = try? String(contentsOfFile: ctrlFile, encoding: .utf8) {
            try? FileManager.default.removeItem(atPath: ctrlFile)
            let lines = ctrl.components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            for c in lines {
                if c == "quit" {
                    cleanupAndExit()
                    return
                } else if c == "show" {
                    updateLightroomVisibility()
                    if panel.isVisible { panel.orderFrontRegardless() }
                } else if c.hasPrefix("tab:") {
                    if let idx = Int(c.dropFirst(4)) {
                        selectTab(idx)
                    }
                    updateLightroomVisibility()
                    if panel.isVisible { panel.orderFrontRegardless() }
                } else if c == "busy" {
                    setBusyState(true)
                } else if c == "idle" {
                    setBusyState(false)
                } else if c == "reload_cfg" {
                    reloadConfigControls()
                }
            }
        }

        if let attrs = try? FileManager.default.attributesOfItem(atPath: hbFile),
           let mdate = attrs[.modificationDate] as? Date {
            if Date().timeIntervalSince(mdate) > 12.0 {
                cleanupAndExit()
                return
            }
        }
    }

    func windowWillClose(_ notification: Notification) {
        writeAtomic("closed\n", to: cmdFile)
        cleanupAndExit()
    }

    func cleanupAndExit() {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        pollTimer?.invalidate()
        try? FileManager.default.removeItem(atPath: pidFile)
        try? FileManager.default.removeItem(atPath: ctrlFile)
        try? FileManager.default.removeItem(atPath: cmdFile)
        NSApplication.shared.terminate(nil)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = UnifiedPanelDelegate()
app.delegate = delegate
app.run()
