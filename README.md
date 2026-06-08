# AI VPN Router

macOS 小工具：一鍵把 AI 服務（ChatGPT / Claude / Gemini / Copilot）的流量強制走 Wi-Fi 直連、**繞過 VPN 隧道**，免開 Terminal、免反覆輸密碼。提供視窗介面（大按鈕直接切換）＋ 選單列輔助圖示。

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
./AIVPNRouter/build.sh        # 編出通用版（Intel + Apple Silicon）
open build/AIVPNRouter.app
```
> 用 Command Line Tools 的 swiftc + MacOSX15 SDK 編譯，不需開完整 Xcode 專案。
> 產物為 universal binary（`x86_64 arm64`），Intel 與 Apple Silicon 皆可執行。

詳細說明見 [AIVPNRouter/README.md](AIVPNRouter/README.md)。

## 給朋友安裝（不需自己編譯）
App 未做付費簽章，朋友第一次打開需手動放行：

1. 解壓 `AIVPNRouter.zip`，把 `AIVPNRouter.app` 拖到「應用程式」。
2. 第一次打開：在 App 上**右鍵 → 打開**；若顯示「已損毀/無法驗證」，在終端機執行：
   ```bash
   xattr -dr com.apple.quarantine /Applications/AIVPNRouter.app
   ```
3. 選單列出現「AI」圖示 → 選「⚙️ 安裝 helper」輸入一次自己的密碼。
4. 點「🚀 開啟分流」即可。

完整圖文步驟見 [AIVPNRouter/INSTALL_給朋友.txt](AIVPNRouter/INSTALL_給朋友.txt)。

> 沒有 Apple 開發者帳號（$99/年）+ 公證，就無法免除上述 Gatekeeper 放行步驟，這是 macOS 的限制，非 bug。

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
