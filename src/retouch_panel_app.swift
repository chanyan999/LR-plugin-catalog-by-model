import Foundation
import AppKit
import CoreGraphics

struct PanelStrings {
    let title: String
    let pinTop: String
    let ready: String
    let btnCur: String
    let btnSel: String
    let btnClr: String
    let btnCfg: String
    let sending: String
}

func stringsForLang(_ lang: String) -> PanelStrings {
    switch lang {
    case "zh-CN":
        return PanelStrings(
            title: "AI 皮肤去瑕浮窗",
            pinTop: "📌 窗口置顶 (Always on Top)",
            ready: "就绪：可直接在「修改照片」中一键修肤",
            btnCur: "✨ 修肤：当前照片 (1 张)",
            btnSel: "✨ 批量修肤：已选中照片",
            btnClr: "🧹 清除当前修肤",
            btnCfg: "⚙️ 模型与强度...",
            sending: "⏳ 已发送至 Lightroom Classic..."
        )
    case "en-US":
        return PanelStrings(
            title: "AI Skin Retouch",
            pinTop: "📌 Always on Top",
            ready: "Ready: Click to retouch directly in Develop.",
            btnCur: "✨ Retouch Active Photo (1)",
            btnSel: "✨ Batch Retouch Selected",
            btnClr: "🧹 Clear Active",
            btnCfg: "⚙️ Settings...",
            sending: "⏳ Sent to Lightroom Classic..."
        )
    case "ja":
        return PanelStrings(
            title: "AI 肌レタッチ",
            pinTop: "📌 常に最前面に表示",
            ready: "準備完了：現像モジュールのままワンクリックで実行",
            btnCur: "✨ 表示中の写真をレタッチ (1枚)",
            btnSel: "✨ 選択中の写真を一括レタッチ",
            btnClr: "🧹 補正を解除",
            btnCfg: "⚙️ モデル・強度...",
            sending: "⏳ Lightroom Classic へ送信中..."
        )
    default:
        return PanelStrings(
            title: "AI 編輯區浮動修膚面板",
            pinTop: "📌 視窗置前 (Always on Top)",
            ready: "就緒：可直接喺「編輯相片」一鍵修膚",
            btnCur: "✨ 修膚：目前照片 (1 張)",
            btnSel: "✨ 批次修膚：已選取照片",
            btnClr: "🧹 清除目前修膚",
            btnCfg: "⚙️ 模型與強度...",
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
let cmdFile = argValue("--cmd", defaultValue: "/tmp/agy_skin_panel_cmd.txt")
let statusFile = argValue("--status", defaultValue: "/tmp/agy_skin_panel_status.txt")
let ctrlFile = argValue("--ctrl", defaultValue: "/tmp/agy_skin_panel_ctrl.txt")
let hbFile = argValue("--heartbeat", defaultValue: "/tmp/agy_skin_panel_hb.txt")
let pidFile = argValue("--pid", defaultValue: "/tmp/agy_skin_panel.pid")
let L = stringsForLang(lang)

func writeAtomic(_ text: String, to path: String) {
    let tmp = path + ".tmp"
    if (try? text.write(toFile: tmp, atomically: false, encoding: .utf8)) != nil {
        _ = rename(tmp, path)
    }
}

// Write our PID so Lua can manage lifecycle cleanly
writeAtomic("\(ProcessInfo.processInfo.processIdentifier)\n", to: pidFile)

class RetouchPanelDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var panel: NSPanel!
    var pinCheckbox: NSButton!
    var statusLabel: NSTextField!
    var pollTimer: Timer?
    var lastStatus: String = ""
    var trackedLrApps: [NSRunningApplication] = []
    let defaultsKeyPin = "AntigravitySkinRetouchAlwaysOnTop"
    let frameAutosaveName = "AntigravitySkinRetouchPanelFrameV1"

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
        // Track running Lightroom Classic instances so we stay ONLY above LR and follow hide/minimize/quit!
        let allLr = NSWorkspace.shared.runningApplications.filter { isLightroomApp($0) && !$0.isTerminated }
        let regLr = allLr.filter { $0.activationPolicy == .regular }
        trackedLrApps = regLr.isEmpty ? allLr : regLr

        let wsNC = NSWorkspace.shared.notificationCenter
        wsNC.addObserver(self, selector: #selector(onWorkspaceAppTerminated(_:)), name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        wsNC.addObserver(self, selector: #selector(onWorkspaceFocusChanged(_:)), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        wsNC.addObserver(self, selector: #selector(onWorkspaceFocusChanged(_:)), name: NSWorkspace.didDeactivateApplicationNotification, object: nil)
        wsNC.addObserver(self, selector: #selector(onWorkspaceFocusChanged(_:)), name: NSWorkspace.didHideApplicationNotification, object: nil)
        wsNC.addObserver(self, selector: #selector(onWorkspaceFocusChanged(_:)), name: NSWorkspace.didUnhideApplicationNotification, object: nil)
        let width: CGFloat = 296
        let height: CGFloat = 224

        let style: NSWindow.StyleMask = [.titled, .closable, .utilityWindow, .nonactivatingPanel]
        panel = NSPanel(
            contentRect: NSRect(x: 120, y: 520, width: width, height: height),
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

        // 1. Always-on-Top checkbox at the very top (instant toggle!)
        let savedPin: Bool
        if UserDefaults.standard.object(forKey: defaultsKeyPin) == nil {
            savedPin = true // default ON so Develop workflow stays visible immediately
        } else {
            savedPin = UserDefaults.standard.bool(forKey: defaultsKeyPin)
        }

        pinCheckbox = NSButton(checkboxWithTitle: L.pinTop, target: self, action: #selector(onTogglePin(_:)))
        pinCheckbox.frame = NSRect(x: 14, y: height - 32, width: width - 28, height: 22)
        pinCheckbox.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        pinCheckbox.state = savedPin ? .on : .off
        root.addSubview(pinCheckbox)

        // Divider
        let sep = NSBox(frame: NSRect(x: 14, y: height - 40, width: width - 28, height: 1))
        sep.boxType = .separator
        root.addSubview(sep)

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

        // 3. Primary action button: Active Photo (1)
        let btnCur = NSButton(title: L.btnCur, target: self, action: #selector(onRunCurrent))
        btnCur.bezelStyle = .rounded
        btnCur.controlSize = .large
        btnCur.font = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
        btnCur.frame = NSRect(x: 14, y: 86, width: width - 28, height: 34)
        if #available(macOS 11.0, *) {
            btnCur.hasDestructiveAction = false
            btnCur.bezelColor = NSColor.controlAccentColor
        }
        root.addSubview(btnCur)

        // 4. Secondary action button: Selected Photos batch
        let btnSel = NSButton(title: L.btnSel, target: self, action: #selector(onRunSelected))
        btnSel.bezelStyle = .rounded
        btnSel.font = NSFont.systemFont(ofSize: 12, weight: .regular)
        btnSel.frame = NSRect(x: 14, y: 50, width: width - 28, height: 30)
        root.addSubview(btnSel)

        // 5. Bottom row: Clear + Settings
        let halfW = (width - 36) / 2.0
        let btnClr = NSButton(title: L.btnClr, target: self, action: #selector(onClearCurrent))
        btnClr.bezelStyle = .rounded
        btnClr.font = NSFont.systemFont(ofSize: 11.5, weight: .regular)
        btnClr.frame = NSRect(x: 14, y: 14, width: halfW, height: 28)
        root.addSubview(btnClr)

        let btnCfg = NSButton(title: L.btnCfg, target: self, action: #selector(onOpenSettings))
        btnCfg.bezelStyle = .rounded
        btnCfg.font = NSFont.systemFont(ofSize: 11.5, weight: .regular)
        btnCfg.frame = NSRect(x: 14 + halfW + 8, y: 14, width: halfW, height: 28)
        root.addSubview(btnCfg)

        // Restore saved window position if any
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

    func applyPinState(_ pinned: Bool) {
        UserDefaults.standard.set(pinned, forKey: defaultsKeyPin)
        if pinned {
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
            let pinned = (pinCheckbox.state == .on)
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

    func sendCommand(_ cmd: String) {
        statusLabel.stringValue = L.sending
        writeAtomic(cmd + "\n", to: cmdFile)
    }

    @objc func onRunCurrent() { sendCommand("run_current") }
    @objc func onRunSelected() { sendCommand("run_selected") }
    @objc func onClearCurrent() { sendCommand("clear_current") }
    @objc func onOpenSettings() { sendCommand("open_settings") }

    @objc func onWorkspaceAppTerminated(_ note: Notification) {
        guard !trackedLrApps.isEmpty else { return }
        if trackedLrApps.allSatisfy({ $0.isTerminated }) {
            cleanupAndExit()
        }
    }

    @objc func onPollTick() {
        // 0. Exit immediately if Lightroom Classic has terminated, and sync visibility (handles Cmd+M minimize!)
        if !trackedLrApps.isEmpty && trackedLrApps.allSatisfy({ $0.isTerminated }) {
            cleanupAndExit()
            return
        }
        updateLightroomVisibility()

        // 1. Check live status update from Lightroom Lua
        if let txt = try? String(contentsOfFile: statusFile, encoding: .utf8) {
            let trimmed = txt.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty && trimmed != lastStatus {
                lastStatus = trimmed
                statusLabel.stringValue = trimmed
            }
        }

        // 2. Check control commands from Lightroom Lua (show / quit)
        if FileManager.default.fileExists(atPath: ctrlFile),
           let ctrl = try? String(contentsOfFile: ctrlFile, encoding: .utf8) {
            try? FileManager.default.removeItem(atPath: ctrlFile)
            let c = ctrl.trimmingCharacters(in: .whitespacesAndNewlines)
            if c == "quit" {
                cleanupAndExit()
                return
            } else if c == "show" {
                panel.orderFrontRegardless()
            }
        }

        // 3. Auto-exit cleanly if Lightroom Lua bridge heartbeat stops (> 12 seconds stale)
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
let delegate = RetouchPanelDelegate()
app.delegate = delegate
app.run()
