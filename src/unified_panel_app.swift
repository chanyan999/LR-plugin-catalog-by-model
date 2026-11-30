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
    let tagSimLbl: String
    let tagSimHint: String
    let tagAll: String
    let tagSimOnly: String
    let tagCfg: String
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
            tagSimLbl: "相似度门槛：",
            tagSimHint: "（默认 0.90；越高越严格，实时保存）",
            tagAll: "✨ 全自动分析标签 + 相似分组",
            tagSimOnly: "⚡ 仅执行图片相似度分组 (极速模式)",
            tagCfg: "⚙️ 相似度门槛详细设定..."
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
            tagSimLbl: "Similarity ≥",
            tagSimHint: "(Default 0.90; higher = stricter, auto-saved)",
            tagAll: "✨ Auto-Tag + Similarity Grouping",
            tagSimOnly: "⚡ Similarity Grouping Only (Fast)",
            tagCfg: "⚙️ Similarity Threshold Settings..."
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
            tagSimLbl: "類似度 ≥",
            tagSimHint: "（初期値 0.90、高いほど厳密・即時保存）",
            tagAll: "✨ AI 自動タグ付け + 類似グルーピング",
            tagSimOnly: "⚡ 類似写真のみグルーピング (高速)",
            tagCfg: "⚙️ 類似度しきい値詳細設定..."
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
            tagSimLbl: "相似度門檻：",
            tagSimHint: "（預設 0.90；越高越嚴格，拉動即時儲存）",
            tagAll: "✨ 全自動分析標籤 + 相似分組",
            tagSimOnly: "⚡ 僅執行圖片相似度分組 (極速模式)",
            tagCfg: "⚙️ 相似度門檻詳細設定..."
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

func readConfigValues() -> (sharpOn: Bool, sharpThresh: Int, simThresh: Double) {
    guard !configPath.isEmpty,
          let data = FileManager.default.contents(atPath: configPath),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        return (false, 45, 0.90)
    }
    let fg = obj["face_grouper"] as? [String: Any]
    let at = obj["auto_tagger"] as? [String: Any]
    let sharpOn = (fg?["sharpness_filter_enabled"] as? Bool) ?? false
    let sharpThresh = max(0, min(100, (fg?["face_sharpness_threshold"] as? NSNumber)?.intValue ?? 45))
    let simThresh = max(0.70, min(0.99, (at?["similarity_threshold"] as? NSNumber)?.doubleValue ?? 0.90))
    return (sharpOn, sharpThresh, simThresh)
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
    var simSlider: NSSlider!
    var simValueLabel: NSTextField!

    var actionButtons: [NSButton] = []
    var isBusy: Bool = false
    var pollTimer: Timer?
    var lastStatus: String = ""
    var trackedLrApps: [NSRunningApplication] = []

    let defaultsKeyPin = "AntigravityUnifiedPanelAlwaysOnTop"
    let defaultsKeyTab = "AntigravityUnifiedPanelLastTab"
    let frameAutosaveName = "AntigravityUnifiedPanelFrameV1"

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

        let width: CGFloat = 332
        let height: CGFloat = 414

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

        let simLbl = NSTextField(labelWithString: L.tagSimLbl)
        simLbl.frame = NSRect(x: 14, y: tabH - 30, width: 82, height: 18)
        simLbl.font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
        simLbl.textColor = NSColor(calibratedWhite: 0.82, alpha: 1.0)
        tagView.addSubview(simLbl)

        simSlider = NSSlider(value: cfgVals.simThresh, minValue: 0.70, maxValue: 0.99, target: self, action: #selector(onSimChanged))
        simSlider.frame = NSRect(x: 96, y: tabH - 32, width: width - 150, height: 22)
        simSlider.isContinuous = true
        tagView.addSubview(simSlider)

        simValueLabel = NSTextField(labelWithString: String(format: "%.2f", cfgVals.simThresh))
        simValueLabel.frame = NSRect(x: width - 50, y: tabH - 30, width: 38, height: 18)
        simValueLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
        simValueLabel.alignment = .right
        simValueLabel.textColor = NSColor.controlAccentColor
        tagView.addSubview(simValueLabel)

        let simHint = NSTextField(labelWithString: L.tagSimHint)
        simHint.frame = NSRect(x: 14, y: tabH - 52, width: width - 28, height: 16)
        simHint.font = NSFont.systemFont(ofSize: 10.5)
        simHint.textColor = NSColor(calibratedWhite: 0.62, alpha: 1.0)
        tagView.addSubview(simHint)

        let btnTagAll = NSButton(title: L.tagAll, target: self, action: #selector(onTagAll))
        btnTagAll.bezelStyle = .rounded
        btnTagAll.controlSize = .large
        btnTagAll.font = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
        btnTagAll.frame = NSRect(x: 14, y: tabH - 96, width: width - 28, height: 36)
        if #available(macOS 11.0, *) { btnTagAll.bezelColor = NSColor.controlAccentColor }
        tagView.addSubview(btnTagAll)

        let btnTagSim = NSButton(title: L.tagSimOnly, target: self, action: #selector(onTagSim))
        btnTagSim.bezelStyle = .rounded
        btnTagSim.font = NSFont.systemFont(ofSize: 12)
        btnTagSim.frame = NSRect(x: 14, y: tabH - 136, width: width - 28, height: 32)
        tagView.addSubview(btnTagSim)

        let tagSep = NSBox(frame: NSRect(x: 14, y: 48, width: width - 28, height: 1))
        tagSep.boxType = .separator
        tagView.addSubview(tagSep)

        let btnTagCfg = NSButton(title: L.tagCfg, target: self, action: #selector(onTagCfg))
        btnTagCfg.bezelStyle = .rounded
        btnTagCfg.font = NSFont.systemFont(ofSize: 11.5)
        btnTagCfg.frame = NSRect(x: 14, y: 12, width: width - 28, height: 28)
        tagView.addSubview(btnTagCfg)
        tabView.addTabViewItem(tagItem)

        actionButtons = [
            btnSkinCur, btnSkinSel, btnSkinClr, btnSkinCfg,
            btnFaceRun, btnFaceDelGroup, btnFaceDelLR, btnFaceDelFS, btnFaceCfg,
            btnTagAll, btnTagSim, btnTagCfg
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

    @objc func onSimChanged() {
        let val = (simSlider.doubleValue * 100.0).rounded() / 100.0
        simValueLabel.stringValue = String(format: "%.2f", val)
        updateConfig { obj in
            var at = (obj["auto_tagger"] as? [String: Any]) ?? [:]
            at["similarity_threshold"] = val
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

        simSlider.doubleValue = v.simThresh
        simValueLabel.stringValue = String(format: "%.2f", v.simThresh)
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
    @objc func onTagSim() { sendCommand("tag_run_sim") }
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
        NSApplication.shared.terminate(nil)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = UnifiedPanelDelegate()
app.delegate = delegate
app.run()
