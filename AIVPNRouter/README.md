# AI VPN Router — 選單列 App

把 `fix_ai_vpn.sh` 的 AI 流量分流（繞過 VPN 隧道）包成 macOS 選單列小工具。
點一下就能在「開啟分流 / 還原」之間切換，免開 Terminal、免反覆輸密碼。

## 原理
用 `route` 指令把 AI 服務的 IPv4 網段強制走 Wi-Fi 網關直連、繞過 VPN 的 utun 隧道，
同時 `-reject` 封鎖對應 IPv6 前綴，逼流量 fallback 到直連 IPv4。
涵蓋 Cloudflare(ChatGPT)、Anthropic(Claude)、Google(Gemini)、Microsoft(Copilot) 等網段。

## 免密 helper 設計
首次點「安裝 helper」會跳**一次**系統管理員授權框，做兩件事：
1. 把核心腳本安裝到 root 擁有的 `/usr/local/bin/ai-vpn-router`（755、使用者不可寫）。
2. 寫一條 `sudoers.d` 規則，只允許你的帳號**免密執行這一支腳本**。

之後 App 每次切換就跑 `sudo -n /usr/local/bin/ai-vpn-router fix|unfix`，不再跳密碼。
安裝時會用 `visudo -c` 驗證語法，失敗自動移除，避免鎖死 sudo。

## 檔案結構
```
AIVPNRouter/
  Sources/main.swift              # 選單列 App（AppKit NSStatusItem）
  Resources/ai-vpn-router.sh      # root 執行的核心路由腳本（fix/unfix/status）
  build.sh                        # 編譯+組裝成 .app
  README.md
build/AIVPNRouter.app             # 產物
```

## 編譯
```bash
./AIVPNRouter/build.sh
open build/AIVPNRouter.app
```
> 用 Command Line Tools 的 swiftc + MacOSX15 SDK 編譯，繞過完整 Xcode 的授權限制，不必開 Xcode 專案。

## 使用
1. 開啟後 Dock 與選單列都會出現圖示（選單列顯示 `AI` 文字 + 閃電）。
2. 點選單列圖示下拉：
   - 🚀 開啟分流（走 Wi-Fi 直連）
   - ↩️ 還原（交回 VPN）
   - ⚙️ 安裝 / 🔧 重新安裝 helper
   - 開機自動啟動（勾選即註冊登入項，用 SMAppService）
   - 結束
3. 選單列文字 `AI⚡︎`＝分流啟用中；`AI`＝未啟用。

## 顯示模式
- 一般 App（Dock + 選單列都顯示）：Info.plist `LSUIElement=false` + `setActivationPolicy(.regular)`。
- 若想改回「純選單列、不佔 Dock」：把上述改成 `true` / `.accessory` 重 build。

## 開機自動啟動
選單勾「開機自動啟動」即可（macOS 13+ 的 `SMAppService.mainApp`）。
若系統要求核准，到『系統設定 → 一般 → 登入項目』開啟。

## 移除
```bash
sudo rm /usr/local/bin/ai-vpn-router /etc/sudoers.d/ai-vpn-router
```
（並把 App 拖到垃圾桶）

## 自訂網段
編輯 `Resources/ai-vpn-router.sh` 裡的 `ROUTES_V4` / `ROUTES_V6`，重 build 即可。
