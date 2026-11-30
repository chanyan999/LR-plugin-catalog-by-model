import Foundation
import AppKit
import CoreGraphics

struct FacePanelStrings {
    let title: String
    let pinTop: String
    let ready: String
    let sharpCheck: String
    let sharpLbl: String
    let btnGroup: String
    let secDelete: String
    let btnDelGroup: String
    let btnDelLR: String
    let btnDelFS: String
    let btnCfg: String
    let sending: String
}

func stringsForLang(_ lang: String) -> FacePanelStrings {
    switch lang {
    case "zh-CN":
        return FacePanelStrings(
            title: "AI 人物分组浮动面板",
            pinTop: "📌 窗口置顶 (Always on Top)",
            ready: "就绪：可一键分组或快速移除选中照片",
            sharpCheck: "🔍 面容清晰度主体筛选（过筛模糊路人）",
            sharpLbl: "清晰度门槛：",
            btnGroup: "✨ 执行 AI 人物识别分组 (A/B/C)",
            secDelete: "对当前选中照片执行：",
            btnDelGroup: "📂 移出当前 Group (删除在 Group)",
            btnDelLR: "🗑️ 从 LR 目录移除 (保留硬盘原档)",
            btnDelFS: "🔥 删除硬盘文件 (移至废纸篓 + 移出 LR)",
            btnCfg: "⚙️ AI 人物识别模型设定...",
            sending: "⏳ 正在发送至 Lightroom Classic..."
        )
    case "en-US":
        return FacePanelStrings(
            title: "AI Face Grouper Panel",
            pinTop: "📌 Always on Top",
            ready: "Ready: Cluster faces or manage selected photos.",
            sharpCheck: "🔍 Face Sharpness Subject Filter",
            sharpLbl: "Clarity ≥",
            btnGroup: "✨ Run AI Person Clustering (A/B/C)",
            secDelete: "Selected Photo Actions:",
            btnDelGroup: "📂 Remove from Group",
            btnDelLR: "🗑️ Remove from Lightroom Catalog",
            btnDelFS: "🔥 Delete File on Disk (Move to Trash)",
            btnCfg: "⚙️ Face AI Model Settings...",
            sending: "⏳ Sent to Lightroom Classic..."
        )
    case "ja":
        return FacePanelStrings(
            title: "AI 人物グループ（フローティング）",
            pinTop: "📌 常に最前面に表示",
            ready: "準備完了：人物分類または選択写真の管理ができます",
            sharpCheck: "🔍 顔の鮮明度フィルター（ぼけ背景を除外）",
            sharpLbl: "鮮明度しきい値：",
            btnGroup: "✨ AI 人物自動グルーピングを実行",
            secDelete: "選択中の写真に対する操作：",
            btnDelGroup: "📂 Group から除外 (コレクション削除)",
            btnDelLR: "🗑️ LR カタログから削除 (ファイル保持)",
            btnDelFS: "🔥 ディスクから削除 (ゴミ箱へ移動 + LR除外)",
            btnCfg: "⚙️ 人物認識 AI モデル設定...",
            sending: "⏳ Lightroom Classic へ送信中..."
        )
    default:
        return FacePanelStrings(
            title: "AI 人物分組浮動面板",
            pinTop: "📌 視窗置前 (Always on Top)",
            ready: "就緒：可一鍵分組或快速整理已選取照片",
            sharpCheck: "🔍 面容清晰度主體篩選（過濾模糊路人）",
            sharpLbl: "清晰度門檻：",
            btnGroup: "✨ 執行 AI 人物辨識分組 (A/B/C)",
            secDelete: "對目前選取照片執行：",
            btnDelGroup: "📂 從 Group 移出 (刪除在 Group)",
            btnDelLR: "🗑️ 從 LR 編目移除 (刪除在 LR)",
            btnDelFS: "🔥 刪除硬碟檔案 (移至垃圾桶 + 移出 LR)",
            btnCfg: "⚙️ AI 人物辨識模型設定...",
            sending: "⏳ 正在傳送至 Lightroom Classic..."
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
let cmdFile = argValue("--cmd", defaultValue: "/tmp/agy_face_panel_cmd.txt")
let statusFile = argValue("--status", defaultValue: "/tmp/agy_face_panel_status.txt")
let ctrlFile = argValue("--ctrl", defaultValue: "/tmp/agy_face_panel_ctrl.txt")
let hbFile = argValue("--heartbeat", defaultValue: "/tmp/agy_face_panel_hb.txt")
let pidFile = argValue("--pid", defaultValue: "/tmp/agy_face_panel.pid")
let L = stringsForLang(lang)

func writeAtomic(_ text: String, to path: String) {
    let tmp = path + ".tmp"
    if (try? text.write(toFile: tmp, atomically: false, encoding: .utf8)) != nil {
        _ = rename(tmp, path)
    }
}

func readSharpnessFromConfig() -> (Bool, Int) {
    guard !configPath.isEmpty,
          let data = FileManager.default.contents(atPath: configPath),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let fg = obj["face_grouper"] as? [String: Any] else {
        return (false, 45)
    }
    let enabled = (fg["sharpness_filter_enabled"] as? Bool) ?? false
    let threshNum = (fg["face_sharpness_threshold"] as? NSNumber)?.intValue ?? 45
    return (enabled, max(0, min(100, threshNum)))
}

func saveSharpnessToConfig(enabled: Bool, threshold: Int) {
    guard !configPath.isEmpty,
          let data = FileManager.default.contents(atPath: configPath),
          var obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        return
    }
    var fg = (obj["face_grouper"] as? [String: Any]) ?? [:]
    fg["sharpness_filter_enabled"] = enabled
    fg["face_sharpness_threshold"] = max(0, min(100, threshold))
    obj["face_grouper"] = fg
    if let outData = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
       var txt = String(data: outData, encoding: .utf8) {
        txt += "\n"
        writeAtomic(txt, to: configPath)
    }
}

writeAtomic("\(ProcessInfo.processInfo.processIdentifier)\n", to: pidFile)

class FacePanelDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var panel: NSPanel!
    var pinCheckbox: NSButton!
    var sharpCheckbox: NSButton!
    var sharpSlider: NSSlider!
    var sharpValueLabel: NSTextField!
    var statusLabel: NSTextField!
    var actionButtons: [NSButton] = []
    var isBusy: Bool = false
    var pollTimer: Timer?
    var lastStatus: String = ""
    var trackedLrApps: [NSRunningApplication] = []
    let defaultsKeyPin = "AntigravityFaceGrouperAlwaysOnTop"
    let frameAutosaveName = "AntigravityFaceGrouperPanelFrameV2"

    func isLightroomApp(_ app: NSRunningApplication) -> Bool {
        if app.processIdentifier == ProcessInfo.processInfo.processIdentifier {
            return false
        }
        let bid = (app.bundleIdentifier ?? "").lowercased()
        let name = (app.localizedName ?? "").lowercased()
        return bid.contains("lightroom") || name.contains("lightroom")
    }

    func isSiblingPanelApp(_ app: NSRunningApplication) -> Bool {
        if app.processIdentifier == ProcessInfo.processInfo.processIdentifier {
            return true
        }
        let execName = (app.executableURL?.lastPathComponent ?? "").lowercased()
        return execName == "retouch_panel_app" || execName == "face_panel_app"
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

        let width: CGFloat = 316
        let height: CGFloat = 374

        let style: NSWindow.StyleMask = [.titled, .closable, .utilityWindow, .nonactivatingPanel]
        panel = NSPanel(
            contentRect: NSRect(x: 140, y: 420, width: width, height: height),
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

        // 1. Always-on-Top checkbox
        let savedPin: Bool
        if UserDefaults.standard.object(forKey: defaultsKeyPin) == nil {
            savedPin = true
        } else {
            savedPin = UserDefaults.standard.bool(forKey: defaultsKeyPin)
        }

        pinCheckbox = NSButton(checkboxWithTitle: L.pinTop, target: self, action: #selector(onTogglePin(_:)))
        pinCheckbox.frame = NSRect(x: 14, y: height - 32, width: width - 28, height: 22)
        pinCheckbox.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        pinCheckbox.state = savedPin ? .on : .off
        root.addSubview(pinCheckbox)

        let sep1 = NSBox(frame: NSRect(x: 14, y: height - 40, width: width - 28, height: 1))
        sep1.boxType = .separator
        root.addSubview(sep1)

        // 2. Live status box
        let statusBox = NSBox(frame: NSRect(x: 14, y: height - 92, width: width - 28, height: 44))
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

        // 3. Sharpness Subject Filter toggle + slider (live synced with config.json)
        let (initSharpOn, initSharpVal) = readSharpnessFromConfig()
        sharpCheckbox = NSButton(checkboxWithTitle: L.sharpCheck, target: self, action: #selector(onSharpnessChanged))
        sharpCheckbox.frame = NSRect(x: 14, y: height - 120, width: width - 28, height: 22)
        sharpCheckbox.font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
        sharpCheckbox.state = initSharpOn ? .on : .off
        root.addSubview(sharpCheckbox)

        let sharpLbl = NSTextField(labelWithString: L.sharpLbl)
        sharpLbl.frame = NSRect(x: 20, y: height - 144, width: 78, height: 18)
        sharpLbl.font = NSFont.systemFont(ofSize: 11)
        sharpLbl.textColor = NSColor(calibratedWhite: 0.78, alpha: 1.0)
        root.addSubview(sharpLbl)

        sharpSlider = NSSlider(value: Double(initSharpVal), minValue: 0, maxValue: 100, target: self, action: #selector(onSharpnessChanged))
        sharpSlider.frame = NSRect(x: 98, y: height - 146, width: width - 148, height: 22)
        sharpSlider.isContinuous = true
        sharpSlider.isEnabled = initSharpOn
        root.addSubview(sharpSlider)

        sharpValueLabel = NSTextField(labelWithString: "\(initSharpVal)")
        sharpValueLabel.frame = NSRect(x: width - 44, y: height - 144, width: 32, height: 18)
        sharpValueLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
        sharpValueLabel.alignment = .right
        sharpValueLabel.textColor = initSharpOn ? NSColor.controlAccentColor : NSColor(calibratedWhite: 0.55, alpha: 1.0)
        root.addSubview(sharpValueLabel)

        // 4. Primary clustering button
        let btnGroup = NSButton(title: L.btnGroup, target: self, action: #selector(onRunGroup))
        btnGroup.bezelStyle = .rounded
        btnGroup.controlSize = .large
        btnGroup.font = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
        btnGroup.frame = NSRect(x: 14, y: height - 188, width: width - 28, height: 34)
        if #available(macOS 11.0, *) {
            btnGroup.bezelColor = NSColor.controlAccentColor
        }
        root.addSubview(btnGroup)

        let sep2 = NSBox(frame: NSRect(x: 14, y: height - 198, width: width - 28, height: 1))
        sep2.boxType = .separator
        root.addSubview(sep2)

        // 5. Delete / Remove action section
        let secLbl = NSTextField(labelWithString: L.secDelete)
        secLbl.frame = NSRect(x: 14, y: height - 220, width: width - 28, height: 16)
        secLbl.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        secLbl.textColor = NSColor(calibratedWhite: 0.72, alpha: 1.0)
        root.addSubview(secLbl)

        let btnDelGroup = NSButton(title: L.btnDelGroup, target: self, action: #selector(onRemoveGroup))
        btnDelGroup.bezelStyle = .rounded
        btnDelGroup.font = NSFont.systemFont(ofSize: 12, weight: .regular)
        btnDelGroup.frame = NSRect(x: 14, y: height - 254, width: width - 28, height: 29)
        root.addSubview(btnDelGroup)

        let btnDelLR = NSButton(title: L.btnDelLR, target: self, action: #selector(onRemoveLR))
        btnDelLR.bezelStyle = .rounded
        btnDelLR.font = NSFont.systemFont(ofSize: 12, weight: .regular)
        btnDelLR.frame = NSRect(x: 14, y: height - 288, width: width - 28, height: 29)
        root.addSubview(btnDelLR)

        let btnDelFS = NSButton(title: L.btnDelFS, target: self, action: #selector(onDeleteFS))
        btnDelFS.bezelStyle = .rounded
        btnDelFS.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        btnDelFS.frame = NSRect(x: 14, y: height - 322, width: width - 28, height: 29)
        if #available(macOS 11.0, *) {
            btnDelFS.hasDestructiveAction = true
            btnDelFS.bezelColor = NSColor.systemRed.withAlphaComponent(0.75)
        }
        root.addSubview(btnDelFS)

        let sep3 = NSBox(frame: NSRect(x: 14, y: 46, width: width - 28, height: 1))
        sep3.boxType = .separator
        root.addSubview(sep3)

        // 6. Model settings button
        let btnCfg = NSButton(title: L.btnCfg, target: self, action: #selector(onOpenSettings))
        btnCfg.bezelStyle = .rounded
        btnCfg.font = NSFont.systemFont(ofSize: 11.5, weight: .regular)
        btnCfg.frame = NSRect(x: 14, y: 12, width: width - 28, height: 28)
        root.addSubview(btnCfg)

        actionButtons = [btnGroup, btnDelGroup, btnDelLR, btnDelFS, btnCfg]

        if !panel.setFrameUsingName(frameAutosaveName) {
            if let screen = NSScreen.main?.visibleFrame {
                let px = screen.maxX - width - 36
                let py = screen.maxY - height - 340
                panel.setFrameOrigin(NSPoint(x: px, y: py))
            }
        }
        panel.setFrameAutosaveName(frameAutosaveName)

        applyPinState(savedPin)
        updateLightroomVisibility()

        pollTimer = Timer.scheduledTimer(timeInterval: 0.2, target: self, selector: #selector(onPollTick), userInfo: nil, repeats: true)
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
        let lrOrSiblingFront = (front != nil) && (isLightroomApp(front!) || isSiblingPanelApp(front!))
        let shouldShow = lrOrSiblingFront && hasVisibleLightroomWindow()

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

    @objc func onWorkspaceFocusChanged(_ note: Notification) {
        updateLightroomVisibility()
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
        saveSharpnessToConfig(enabled: on, threshold: val)
    }

    func reloadConfigControls() {
        let (on, val) = readSharpnessFromConfig()
        sharpCheckbox.state = on ? .on : .off
        sharpSlider.doubleValue = Double(val)
        sharpSlider.isEnabled = on
        sharpValueLabel.stringValue = "\(val)"
        sharpValueLabel.textColor = on ? NSColor.controlAccentColor : NSColor(calibratedWhite: 0.55, alpha: 1.0)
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
        statusLabel.stringValue = L.sending
        writeAtomic(cmd + "\n", to: cmdFile)
    }

    @objc func onRunGroup() { sendCommand("run_group") }
    @objc func onRemoveGroup() { sendCommand("remove_group") }
    @objc func onRemoveLR() { sendCommand("remove_lr") }
    @objc func onDeleteFS() { sendCommand("delete_fs") }
    @objc func onOpenSettings() { sendCommand("open_settings") }

    @objc func onWorkspaceAppTerminated(_ note: Notification) {
        guard !trackedLrApps.isEmpty else { return }
        if trackedLrApps.allSatisfy({ $0.isTerminated }) {
            cleanupAndExit()
        }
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
            let c = ctrl.trimmingCharacters(in: .whitespacesAndNewlines)
            if c == "quit" {
                cleanupAndExit()
                return
            } else if c == "show" {
                panel.orderFrontRegardless()
            } else if c == "busy" {
                setBusyState(true)
            } else if c == "idle" {
                setBusyState(false)
            } else if c == "reload_cfg" {
                reloadConfigControls()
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
let delegate = FacePanelDelegate()
app.delegate = delegate
app.run()
