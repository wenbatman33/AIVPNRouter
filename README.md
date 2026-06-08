# AI VPN Router

macOS 選單列小工具：一鍵把 AI 服務（ChatGPT / Claude / Gemini / Copilot）的流量強制走 Wi-Fi 直連、**繞過 VPN 隧道**，免開 Terminal、免反覆輸密碼。

![icon](AIVPNRouter/Resources/icon_1024.png)

## 功能
- 🚀 選單列一鍵切換「開啟分流 / 還原」
- 🔒 裝一次免密 helper（`sudoers.d` 白名單，只放行單一 root 腳本），之後切換不必再輸密碼
- 🟢 即時顯示目前分流狀態（FIX / UNFIX / PARTIAL）
- 🖥️ Dock + 選單列雙圖示，可設開機自動啟動（`SMAppService`）

## 原理
用 `route` 指令把 AI 服務的 IPv4 網段強制走 Wi-Fi 網關直連、繞過 VPN 的 utun 隧道，
同時 `-reject` 封鎖對應 IPv6 前綴，逼流量 fallback 到直連 IPv4。

## 編譯與安裝
```bash
./AIVPNRouter/build.sh
open build/AIVPNRouter.app
```
> 用 Command Line Tools 的 swiftc + MacOSX15 SDK 編譯，不需開完整 Xcode 專案。

詳細說明見 [AIVPNRouter/README.md](AIVPNRouter/README.md)。

## 專案結構
```
AIVPNRouter/
  Sources/main.swift            # 選單列 App（AppKit）
  Resources/ai-vpn-router.sh    # root 執行的核心路由腳本
  Resources/icon_1024.png       # App 圖示原檔
  build.sh                      # 編譯 + 組裝 .app + 產生 .icns
fix_ai_vpn.sh                   # 最初的命令列版本（保留參考）
```

## 免責
本工具修改本機路由表，僅供個人在自有裝置上調整 AI 服務連線路徑使用。
