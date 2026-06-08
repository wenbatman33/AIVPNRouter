import Cocoa
import ServiceManagement

// MARK: - 路徑常數
let kHelperPath = "/usr/local/bin/ai-vpn-router"
let kSudoersPath = "/etc/sudoers.d/ai-vpn-router"

// MARK: - App 委派
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var window: NSWindow!
    var statusItem: NSStatusItem!

    // 視窗 UI 元件
    let dot = NSTextField(labelWithString: "●")
    let stateLabel = NSTextField(labelWithString: "讀取中…")
    let detailLabel = NSTextField(labelWithString: "")
    let toggleButton = NSButton()
    let helperButton = NSButton()
    let loginCheck = NSButton(checkboxWithTitle: "開機自動啟動", target: nil, action: nil)
    let footer = NSTextField(labelWithString: "")

    var currentState: String = "UNKNOWN"   // FIX / UNFIX / PARTIAL / UNKNOWN
    var detailText: String = "讀取中…"

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMainMenu()
        buildWindow()
        buildStatusItem()
        refreshStatus()
        showWindow(nil)
        // 首次啟動若尚未安裝 helper，提示安裝
        if !isHelperInstalled() {
            DispatchQueue.main.async { self.promptInstall(firstRun: true) }
        }
    }

    // 關掉視窗不結束 App（仍可從 Dock / 選單列叫回）
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    // 點 Dock 圖示重新開視窗
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWindow(nil)
        return true
    }

    // MARK: - 主視窗
    func buildWindow() {
        let w = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: 360),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered, defer: false)
        w.title = "AI VPN Router"
        w.center()
        w.isReleasedWhenClosed = false

        // 狀態卡片：大圓點 + 狀態文字 + 說明
        dot.font = .systemFont(ofSize: 26)
        stateLabel.font = .systemFont(ofSize: 18, weight: .semibold)
        detailLabel.font = .systemFont(ofSize: 12)
        detailLabel.textColor = .secondaryLabelColor
        detailLabel.lineBreakMode = .byWordWrapping
        detailLabel.maximumNumberOfLines = 3
        detailLabel.preferredMaxLayoutWidth = 300

        let textCol = NSStackView(views: [stateLabel, detailLabel])
        textCol.orientation = .vertical
        textCol.alignment = .leading
        textCol.spacing = 2

        let card = NSStackView(views: [dot, textCol])
        card.orientation = .horizontal
        card.alignment = .centerY
        card.spacing = 12

        // 主切換大按鈕
        toggleButton.bezelStyle = .regularSquare
        toggleButton.font = .systemFont(ofSize: 15, weight: .semibold)
        toggleButton.target = self
        toggleButton.action = #selector(toggleAction)
        toggleButton.translatesAutoresizingMaskIntoConstraints = false
        toggleButton.heightAnchor.constraint(equalToConstant: 48).isActive = true

        // helper 安裝按鈕（視狀態顯示/隱藏）
        helperButton.bezelStyle = .rounded
        helperButton.target = self
        helperButton.action = #selector(installNow)

        // 開機自動啟動
        loginCheck.target = self
        loginCheck.action = #selector(toggleLoginItem)

        footer.font = .systemFont(ofSize: 11)
        footer.textColor = .tertiaryLabelColor

        let sep = NSBox()
        sep.boxType = .separator

        let root = NSStackView(views: [card, toggleButton, helperButton, sep, loginCheck, footer])
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 14
        root.edgeInsets = NSEdgeInsets(top: 24, left: 24, bottom: 24, right: 24)
        root.translatesAutoresizingMaskIntoConstraints = false

        let content = NSView()
        content.addSubview(root)
        NSLayoutConstraint.activate([
            root.topAnchor.constraint(equalTo: content.topAnchor),
            root.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            root.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor),
            toggleButton.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 24),
            toggleButton.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -24),
        ])
        w.contentView = content
        window = w
    }

    func showWindow(_ sender: Any?) {
        updateWindowUI()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // 把目前狀態反映到視窗
    func updateWindowUI() {
        let installed = isHelperInstalled()
        switch currentState {
        case "FIX":
            dot.textColor = .systemGreen
            stateLabel.stringValue = "分流啟用中"
        case "UNFIX":
            dot.textColor = .systemGray
            stateLabel.stringValue = "未啟用（走 VPN）"
        case "PARTIAL":
            dot.textColor = .systemOrange
            stateLabel.stringValue = "部分套用"
        default:
            dot.textColor = .systemRed
            stateLabel.stringValue = "狀態未知"
        }
        detailLabel.stringValue = detailText

        if !installed {
            toggleButton.title = "請先安裝 helper"
            toggleButton.isEnabled = false
            helperButton.isHidden = false
            helperButton.title = "⚙️ 安裝 helper（首次需輸入密碼一次）"
        } else {
            toggleButton.isEnabled = true
            if currentState == "FIX" {
                toggleButton.title = "↩️  還原（交回 VPN）"
            } else {
                toggleButton.title = "🚀  開啟分流（走 Wi-Fi 直連）"
            }
            helperButton.isHidden = false
            helperButton.title = "🔧 重新安裝 helper"
        }

        loginCheck.state = (SMAppService.mainApp.status == .enabled) ? .on : .off
        footer.stringValue = "v1.1 ·  涵蓋 ChatGPT / Claude / Gemini / Copilot"
    }

    // MARK: - 主選單（讓 ⌘Q / ⌘W 可用）
    func buildMainMenu() {
        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "關閉視窗", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "結束 AI VPN Router", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        NSApp.mainMenu = mainMenu
    }

    // MARK: - 選單列圖示（輔助；主介面是視窗）
    func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        updateButtonIcon()
    }

    func updateButtonIcon() {
        guard let button = statusItem?.button else { return }
        let symbol = (currentState == "FIX") ? "bolt.horizontal.circle.fill" : "bolt.horizontal.circle"
        if let img = NSImage(systemSymbolName: symbol, accessibilityDescription: "AI VPN Router") {
            img.isTemplate = true
            button.image = img
            button.imagePosition = .imageLeading
        }
        button.title = (currentState == "FIX") ? "AI⚡︎" : "AI"
    }

    // MARK: helper 安裝偵測
    func isHelperInstalled() -> Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: kHelperPath) && fm.fileExists(atPath: kSudoersPath)
    }

    // MARK: 執行 helper（已安裝 → 免密 sudo）
    @discardableResult
    func runHelper(_ mode: String) -> (code: Int32, output: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        p.arguments = ["-n", kHelperPath, mode]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do {
            try p.run()
            p.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let out = String(data: data, encoding: .utf8) ?? ""
            return (p.terminationStatus, out)
        } catch {
            return (-1, "無法執行 helper：\(error.localizedDescription)")
        }
    }

    // MARK: 重新整理狀態
    func refreshStatus() {
        guard isHelperInstalled() else {
            currentState = "UNKNOWN"
            detailText = "尚未安裝 helper，請先點下方按鈕安裝。"
            updateButtonIcon()
            updateWindowUI()
            return
        }
        let r = runHelper("status")
        let lines = r.output.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        if r.code == 0, let first = lines.first {
            currentState = first.trimmingCharacters(in: .whitespaces)
            detailText = lines.count > 1 ? lines[1] : currentState
        } else {
            currentState = "UNKNOWN"
            detailText = r.output.isEmpty ? "無法讀取狀態（可能需重裝 helper）" : r.output
        }
        updateButtonIcon()
        updateWindowUI()
    }

    // MARK: 選單列下拉（與視窗共用後端）
    func menuNeedsUpdate(_ menu: NSMenu) {
        refreshStatus()
        menu.removeAllItems()

        let head: String
        switch currentState {
        case "FIX":     head = "● 分流啟用中"
        case "UNFIX":   head = "○ 未啟用（走 VPN）"
        case "PARTIAL": head = "◐ 部分套用"
        default:        head = "？ 狀態未知"
        }
        let header = NSMenuItem(title: head, action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        let openWin = NSMenuItem(title: "開啟主視窗…", action: #selector(showWindowMenu), keyEquivalent: "")
        openWin.target = self
        menu.addItem(openWin)
        menu.addItem(.separator())

        if isHelperInstalled() {
            let fixItem = NSMenuItem(title: "🚀 開啟分流", action: #selector(doFix), keyEquivalent: "f")
            fixItem.target = self; fixItem.isEnabled = (currentState != "FIX")
            menu.addItem(fixItem)
            let unfixItem = NSMenuItem(title: "↩️ 還原", action: #selector(doUnfix), keyEquivalent: "u")
            unfixItem.target = self; unfixItem.isEnabled = (currentState != "UNFIX")
            menu.addItem(unfixItem)
        } else {
            let installItem = NSMenuItem(title: "⚙️ 安裝 helper", action: #selector(installNow), keyEquivalent: "")
            installItem.target = self
            menu.addItem(installItem)
        }

        menu.addItem(.separator())
        let quit = NSMenuItem(title: "結束", action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }

    @objc func showWindowMenu() { showWindow(nil) }

    // MARK: 開機自動啟動
    @objc func toggleLoginItem() {
        let svc = SMAppService.mainApp
        do {
            if svc.status == .enabled {
                try svc.unregister()
            } else {
                try svc.register()
            }
        } catch {
            showAlert("設定開機啟動失敗",
                      "\(error.localizedDescription)\n\n若系統提示需核准，請到『系統設定 → 一般 → 登入項目』手動開啟。")
        }
        updateWindowUI()
    }

    // MARK: 動作
    @objc func toggleAction() {
        if currentState == "FIX" { doUnfix() } else { doFix() }
    }

    @objc func doFix() {
        let r = runHelper("fix")
        refreshStatus()
        if r.code != 0 { showAlert("開啟分流失敗", r.output) }
    }

    @objc func doUnfix() {
        let r = runHelper("unfix")
        refreshStatus()
        if r.code != 0 { showAlert("還原失敗", r.output) }
    }

    @objc func installNow() { promptInstall(firstRun: false) }

    // MARK: 安裝 helper（一次管理員授權）
    func promptInstall(firstRun: Bool) {
        if firstRun {
            let a = NSAlert()
            a.messageText = "首次設定 AI VPN Router"
            a.informativeText = "需要安裝一個系統小工具（helper）來修改網路路由。\n安裝時會跳出一次系統密碼框；之後切換分流就不必再輸入密碼。"
            a.addButton(withTitle: "安裝")
            a.addButton(withTitle: "稍後")
            if a.runModal() != .alertFirstButtonReturn { return }
        }
        guard let resourcePath = Bundle.main.resourcePath else {
            showAlert("安裝失敗", "找不到內建腳本資源。")
            return
        }
        let srcScript = resourcePath + "/ai-vpn-router.sh"
        let user = NSUserName()

        let installScript = """
        #!/bin/bash
        set -e
        mkdir -p /usr/local/bin
        install -o root -g wheel -m 755 "\(srcScript)" "\(kHelperPath)"
        printf '%s\\n' '\(user) ALL=(root) NOPASSWD: \(kHelperPath)' > "\(kSudoersPath)"
        chown root:wheel "\(kSudoersPath)"
        chmod 440 "\(kSudoersPath)"
        if ! visudo -cf "\(kSudoersPath)" >/dev/null 2>&1; then
            rm -f "\(kSudoersPath)"
            echo "sudoers 驗證失敗" >&2
            exit 1
        fi
        """
        let tmp = NSTemporaryDirectory() + "aivpn_install.sh"
        do {
            try installScript.write(toFile: tmp, atomically: true, encoding: .utf8)
        } catch {
            showAlert("安裝失敗", "無法寫入暫存安裝腳本：\(error.localizedDescription)")
            return
        }

        let appleScript = "do shell script \"/bin/bash \\\"\(tmp)\\\"\" with administrator privileges"
        let osa = Process()
        osa.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        osa.arguments = ["-e", appleScript]
        let pipe = Pipe()
        osa.standardError = pipe
        osa.standardOutput = pipe
        do {
            try osa.run()
            osa.waitUntilExit()
            let out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            try? FileManager.default.removeItem(atPath: tmp)
            if osa.terminationStatus == 0 && isHelperInstalled() {
                refreshStatus()
                showAlert("安裝完成 ✅", "helper 已就緒，現在可以直接用視窗按鈕切換 AI 分流，不必再輸入密碼。")
            } else {
                showAlert("安裝未完成", out.isEmpty ? "已取消或失敗。" : out)
            }
        } catch {
            showAlert("安裝失敗", error.localizedDescription)
        }
    }

    @objc func quitApp() { NSApp.terminate(nil) }

    func showAlert(_ title: String, _ msg: String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = msg
        a.addButton(withTitle: "好")
        a.runModal()
    }
}

// MARK: - 進入點
let app = NSApplication.shared
app.setActivationPolicy(.regular)   // 一般 App：Dock 圖示 + 主視窗
let delegate = AppDelegate()
app.delegate = delegate
app.run()
