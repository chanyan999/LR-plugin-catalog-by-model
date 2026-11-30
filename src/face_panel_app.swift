import Foundation
import AppKit

struct FacePanelStrings {
    let title: String
    let pinTop: String
    let ready: String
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

writeAtomic("\(ProcessInfo.processInfo.processIdentifier)\n", to: pidFile)

class FacePanelDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var panel: NSPanel!
    var pinCheckbox: NSButton!
    var statusLabel: NSTextField!
    var pollTimer: Timer?
    var lastStatus: String = ""
    var trackedLrApps: [NSRunningApplication] = []
    let defaultsKeyPin = "AntigravityFaceGrouperAlwaysOnTop"
    let frameAutosaveName = "AntigravityFaceGrouperPanelFrameV1"

    func isLightroomApp(_ app: NSRunningApplication) -> Bool {
        if app.processIdentifier == ProcessInfo.processInfo.processIdentifier {
            return false
        }
        let bid = (app.bundleIdentifier ?? "").lowercased()
        let name = (app.localizedName ?? "").lowercased()
        return bid.contains("lightroom") || name.contains("lightroom")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        trackedLrApps = NSWorkspace.shared.runningApplications.filter { isLightroomApp($0) && !$0.isTerminated }
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(onWorkspaceAppTerminated(_:)),
            name: NSWorkspace.didTerminateApplicationNotification,
            object: nil
        )

        let width: CGFloat = 312
        let height: CGFloat = 316

        let style: NSWindow.StyleMask = [.titled, .closable, .utilityWindow, .nonactivatingPanel]
        panel = NSPanel(
            contentRect: NSRect(x: 140, y: 460, width: width, height: height),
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

        // 1. Always-on-Top checkbox (instant toggle)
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

        // 3. Primary clustering action button
        let btnGroup = NSButton(title: L.btnGroup, target: self, action: #selector(onRunGroup))
        btnGroup.bezelStyle = .rounded
        btnGroup.controlSize = .large
        btnGroup.font = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
        btnGroup.frame = NSRect(x: 14, y: height - 134, width: width - 28, height: 34)
        if #available(macOS 11.0, *) {
            btnGroup.bezelColor = NSColor.controlAccentColor
        }
        root.addSubview(btnGroup)

        let sep2 = NSBox(frame: NSRect(x: 14, y: height - 144, width: width - 28, height: 1))
        sep2.boxType = .separator
        root.addSubview(sep2)

        // 4. Delete / Remove action section
        let secLbl = NSTextField(labelWithString: L.secDelete)
        secLbl.frame = NSRect(x: 14, y: height - 166, width: width - 28, height: 16)
        secLbl.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        secLbl.textColor = NSColor(calibratedWhite: 0.72, alpha: 1.0)
        root.addSubview(secLbl)

        let btnDelGroup = NSButton(title: L.btnDelGroup, target: self, action: #selector(onRemoveGroup))
        btnDelGroup.bezelStyle = .rounded
        btnDelGroup.font = NSFont.systemFont(ofSize: 12, weight: .regular)
        btnDelGroup.frame = NSRect(x: 14, y: height - 200, width: width - 28, height: 29)
        root.addSubview(btnDelGroup)

        let btnDelLR = NSButton(title: L.btnDelLR, target: self, action: #selector(onRemoveLR))
        btnDelLR.bezelStyle = .rounded
        btnDelLR.font = NSFont.systemFont(ofSize: 12, weight: .regular)
        btnDelLR.frame = NSRect(x: 14, y: height - 234, width: width - 28, height: 29)
        root.addSubview(btnDelLR)

        let btnDelFS = NSButton(title: L.btnDelFS, target: self, action: #selector(onDeleteFS))
        btnDelFS.bezelStyle = .rounded
        btnDelFS.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        btnDelFS.frame = NSRect(x: 14, y: height - 268, width: width - 28, height: 29)
        if #available(macOS 11.0, *) {
            btnDelFS.hasDestructiveAction = true
            btnDelFS.bezelColor = NSColor.systemRed.withAlphaComponent(0.75)
        }
        root.addSubview(btnDelFS)

        let sep3 = NSBox(frame: NSRect(x: 14, y: 46, width: width - 28, height: 1))
        sep3.boxType = .separator
        root.addSubview(sep3)

        // 5. Model settings button
        let btnCfg = NSButton(title: L.btnCfg, target: self, action: #selector(onOpenSettings))
        btnCfg.bezelStyle = .rounded
        btnCfg.font = NSFont.systemFont(ofSize: 11.5, weight: .regular)
        btnCfg.frame = NSRect(x: 14, y: 12, width: width - 28, height: 28)
        root.addSubview(btnCfg)

        if !panel.setFrameUsingName(frameAutosaveName) {
            if let screen = NSScreen.main?.visibleFrame {
                let px = screen.maxX - width - 36
                let py = screen.maxY - height - 340
                panel.setFrameOrigin(NSPoint(x: px, y: py))
            }
        }
        panel.setFrameAutosaveName(frameAutosaveName)

        applyPinState(savedPin)
        panel.orderFrontRegardless()

        pollTimer = Timer.scheduledTimer(timeInterval: 0.2, target: self, selector: #selector(onPollTick), userInfo: nil, repeats: true)
    }

    func applyPinState(_ pinned: Bool) {
        UserDefaults.standard.set(pinned, forKey: defaultsKeyPin)
        if pinned {
            panel.isFloatingPanel = true
            panel.hidesOnDeactivate = false
            panel.level = .floating
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.orderFrontRegardless()
        } else {
            panel.isFloatingPanel = false
            panel.hidesOnDeactivate = false
            panel.level = .normal
            panel.collectionBehavior = [.moveToActiveSpace]
        }
    }

    @objc func onTogglePin(_ sender: NSButton) {
        applyPinState(sender.state == .on)
    }

    func sendCommand(_ cmd: String) {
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
