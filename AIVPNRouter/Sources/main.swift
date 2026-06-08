import Cocoa
import ServiceManagement

// MARK: - 路徑常數
let kHelperPath = "/usr/local/bin/ai-vpn-router"
let kSudoersPath = "/etc/sudoers.d/ai-vpn-router"

// MARK: - App 委派
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var statusItem: NSStatusItem!
    var currentState: String = "UNKNOWN"   // FIX / UNFIX / PARTIAL / UNKNOWN
    var detailText: String = "讀取中…"

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        updateButtonIcon()
        // 首次啟動若尚未安裝 helper，提示安裝
        if !isHelperInstalled() {
            DispatchQueue.main.async { self.promptInstall(firstRun: true) }
        } else {
            refreshStatus()
        }
    }

    // MARK: helper 安裝偵測
    func isHelperInstalled() -> Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: kHelperPath) && fm.fileExists(atPath: kSudoersPath)
    }

    // MARK: 狀態列圖示
    func updateButtonIcon() {
        guard let button = statusItem.button else { return }
        let symbol = (currentState == "FIX") ? "bolt.horizontal.circle.fill" : "bolt.horizontal.circle"
        if let img = NSImage(systemSymbolName: symbol, accessibilityDescription: "AI VPN Router") {
            img.isTemplate = true
            button.image = img
            button.imagePosition = .imageLeading
        }
        // 文字當保險：即使 SF Symbol 載入失敗或圖示太淡，也一定看得到 "AI"
        button.title = (currentState == "FIX") ? "AI⚡︎" : "AI"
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
            detailText = "尚未安裝 helper"
            updateButtonIcon()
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
    }

    // MARK: 選單即時重建
    func menuNeedsUpdate(_ menu: NSMenu) {
        refreshStatus()
        menu.removeAllItems()

        let stateLabel: String
        switch currentState {
        case "FIX":     stateLabel = "● 分流啟用中"
        case "UNFIX":   stateLabel = "○ 未啟用（走 VPN）"
        case "PARTIAL": stateLabel = "◐ 部分套用"
        default:        stateLabel = "？ 狀態未知"
        }
        let header = NSMenuItem(title: stateLabel, action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        let detail = NSMenuItem(title: "  \(detailText)", action: nil, keyEquivalent: "")
        detail.isEnabled = false
        menu.addItem(detail)

        menu.addItem(.separator())

        if isHelperInstalled() {
            let fixItem = NSMenuItem(title: "🚀 開啟分流（走 Wi-Fi 直連）",
                                     action: #selector(doFix), keyEquivalent: "f")
            fixItem.target = self
            fixItem.isEnabled = (currentState != "FIX")
            menu.addItem(fixItem)

            let unfixItem = NSMenuItem(title: "↩️ 還原（交回 VPN）",
                                       action: #selector(doUnfix), keyEquivalent: "u")
            unfixItem.target = self
            unfixItem.isEnabled = (currentState != "UNFIX")
            menu.addItem(unfixItem)

            menu.addItem(.separator())
            let reinstall = NSMenuItem(title: "🔧 重新安裝 helper",
                                       action: #selector(reinstallHelper), keyEquivalent: "")
            reinstall.target = self
            menu.addItem(reinstall)
        } else {
            let installItem = NSMenuItem(title: "⚙️ 安裝 helper（首次需輸入密碼一次）",
                                         action: #selector(installNow), keyEquivalent: "")
            installItem.target = self
            menu.addItem(installItem)
        }

        menu.addItem(.separator())
        let login = NSMenuItem(title: "開機自動啟動",
                               action: #selector(toggleLoginItem), keyEquivalent: "")
        login.target = self
        login.state = (SMAppService.mainApp.status == .enabled) ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())
        let quit = NSMenuItem(title: "結束 AI VPN Router", action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }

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
    }

    // MARK: 動作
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
    @objc func reinstallHelper() { promptInstall(firstRun: false) }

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

        // 寫一支臨時安裝腳本，避免在 AppleScript 內處理過多跳脫
        let installScript = """
        #!/bin/bash
        set -e
        mkdir -p /usr/local/bin
        install -o root -g wheel -m 755 "\(srcScript)" "\(kHelperPath)"
        printf '%s\\n' '\(user) ALL=(root) NOPASSWD: \(kHelperPath)' > "\(kSudoersPath)"
        chown root:wheel "\(kSudoersPath)"
        chmod 440 "\(kSudoersPath)"
        # 驗證 sudoers 語法，失敗則移除避免鎖死 sudo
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
                showAlert("安裝完成 ✅", "helper 已就緒，現在可以從選單切換 AI 分流，不必再輸入密碼。")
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
app.setActivationPolicy(.regular)   // 一般 App：Dock 與選單列都顯示圖示
let delegate = AppDelegate()
app.delegate = delegate
app.run()
