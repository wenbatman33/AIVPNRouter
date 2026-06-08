#!/bin/bash
set -euo pipefail

# MODE=fix     : (預設) 強制 AI 流量走 Wi-Fi 直連（繞過 utun 隧道）+ 封鎖 IPv6
# MODE=unfix   : 移除 fix 模式加入的所有路由，恢復原狀
# MODE=vpn     : 移除舊的 Wi-Fi IPv4 bypass 路由，交給 VPN/IPv6 處理
# MODE=direct  : 強制 AI IPv4 流量走 Wi-Fi 網關（舊行為）
MODE=${MODE:-fix}
IFACE=${IFACE:-en0}

# --- AI 服務的 IPv4 路由 ---
ROUTES_V4=(
    "-net 104.16.0.0/12"   # Cloudflare (ChatGPT / OpenAI)
    "-net 172.64.0.0/13"   # Cloudflare 備用
    "-net 160.79.0.0/16"   # Claude (Anthropic)
    "-net 142.250.0.0/15"  # Google & Gemini
    "-net 172.217.0.0/16"  # Google
    "-net 216.58.0.0/16"   # Google
    "-net 74.125.0.0/16"   # Google
    "-net 108.177.0.0/16"  # Google
    "-net 13.107.0.0/16"   # Microsoft / Copilot
    "-net 157.230.0.0/16"  # DigitalOcean (部分 AI 服務)
    "-net 3.5.0.0/16"      # AWS (部分 AI 服務)
)

# --- AI 服務的 IPv6 前綴（封鎖用）---
ROUTES_V6=(
    "2a06:98c1::/32"       # Cloudflare (ChatGPT / OpenAI)
    "2607:6bc0::/32"       # Claude (Anthropic)
    "2607:f8b0::/32"       # Google (Gemini)
)

flush_cache() {
    sudo dscacheutil -flushcache
    sudo killall -HUP mDNSResponder 2>/dev/null || true
}

require_sudo() {
    if ! sudo -v; then
        echo "❌ 需要 sudo 權限才能修改 macOS 路由。"
        echo "   請在 Terminal 執行: /Users/willcoming/fix_ai_vpn.sh"
        exit 1
    fi
}

get_wifi_gateway() {
    local gw
    gw=$(route -n get -ifscope "$IFACE" default 2>/dev/null | awk '/gateway:/{print $2; exit}')
    if [ -z "$gw" ]; then
        echo "❌ 找不到 ${IFACE} 的預設網關，請確認 Wi-Fi 已連線。" >&2
        echo "   如需指定介面: IFACE=en0 $0" >&2
        echo "   如需手動指定 gateway: GW=192.168.1.1 $0" >&2
        exit 1
    fi
    echo "$gw"
}

# 新增或更新 IPv4 路由，強制走指定網關
add_v4_route() {
    local kind="$1"
    local target="$2"
    local gw="$3"

    # 先嘗試刪除舊路由（忽略錯誤）
    sudo route -n delete "$kind" "$target" >/dev/null 2>&1 || true
    if sudo route -n add "$kind" "$target" "$gw" >/dev/null 2>&1; then
        echo "+ 路由: ${kind} ${target} -> ${gw} (Wi-Fi 直連)"
    else
        echo "⚠ 失敗: ${kind} ${target}"
    fi
}

delete_v4_route() {
    local kind="$1"
    local target="$2"

    if sudo route -n delete "$kind" "$target" >/dev/null 2>&1; then
        echo "- 移除路由: ${kind} ${target}"
    else
        echo "✓ 無需移除: ${kind} ${target}"
    fi
}

add_v6_reject() {
    local prefix="$1"
    sudo route -n delete -inet6 -net "$prefix" >/dev/null 2>&1 || true
    if sudo route -n add -inet6 -net "$prefix" -reject >/dev/null 2>&1; then
        echo "+ 封鎖 IPv6: ${prefix}"
    else
        echo "⚠ 無法封鎖 IPv6: ${prefix}"
    fi
}

delete_v6_reject() {
    local prefix="$1"
    if sudo route -n delete -inet6 -net "$prefix" >/dev/null 2>&1; then
        echo "- 移除 IPv6 封鎖: ${prefix}"
    else
        echo "✓ 無需移除: ${prefix}"
    fi
}

case "$MODE" in
    fix)
        echo "🚀 MODE=fix：強制 AI 服務流量走 Wi-Fi 直連（繞過 VPN/隧道）"
        echo ""

        require_sudo
        GW=${GW:-$(get_wifi_gateway)}

        # 偵測目前預設路由介面
        default_iface=$(route -n get default 2>/dev/null | awk '/interface:/{print $2; exit}')
        if [ "$default_iface" = "$IFACE" ]; then
            echo "ℹ️  目前預設路由已走 ${IFACE}，但仍會加入明確路由以確保優先。"
        else
            echo "⚠️  目前預設路由走 ${default_iface}（非 Wi-Fi），將強制 AI 流量走 ${IFACE}。"
        fi

        echo ""
        echo "📡 Wi-Fi 網關: ${GW} (${IFACE})"
        echo ""

        echo "--- IPv4 路由（強制走 Wi-Fi）---"
        for item in "${ROUTES_V4[@]}"; do
            # shellcheck disable=SC2086
            add_v4_route $item "$GW"
        done

        echo ""
        echo "--- IPv6 封鎖（強制 fallback IPv4）---"
        for prefix in "${ROUTES_V6[@]}"; do
            add_v6_reject "$prefix"
        done

        flush_cache
        echo ""
        echo "✅ 完成！請重新整理 ChatGPT / Claude / Gemini 頁面。"
        echo "   如果還不行，請 ⌘Q 關閉 Chrome 再重開。"
        echo ""
        echo "💡 恢復原狀：MODE=unfix $0"
        ;;

    unfix)
        echo "🚀 MODE=unfix：移除所有 AI 分流路由，恢復原狀..."
        require_sudo

        echo ""
        echo "--- 移除 IPv4 路由 ---"
        for item in "${ROUTES_V4[@]}"; do
            # shellcheck disable=SC2086
            delete_v4_route $item
        done

        echo ""
        echo "--- 移除 IPv6 封鎖 ---"
        for prefix in "${ROUTES_V6[@]}"; do
            delete_v6_reject "$prefix"
        done

        flush_cache
        echo ""
        echo "✅ 已恢復原狀。"
        ;;

    vpn)
        echo "🚀 MODE=vpn：移除舊的 AI IPv4 Wi-Fi 分流路由，交給目前 VPN/IPv6 處理..."
        require_sudo
        for item in "${ROUTES_V4[@]}"; do
            # shellcheck disable=SC2086
            delete_v4_route $item
        done
        flush_cache
        echo "✅ 完成。請重新整理 ChatGPT / Gemini / Claude；必要時重開 Chrome。"
        ;;

    direct)
        require_sudo
        GW=${GW:-$(get_wifi_gateway)}

        echo "🚀 MODE=direct：偵測到 ${IFACE} 預設網關 ${GW}，正在配置 AI IPv4 直連分流..."
        for item in "${ROUTES_V4[@]}"; do
            # shellcheck disable=SC2086
            add_v4_route $item "$GW"
        done
        flush_cache
        echo "✅ 完成（可重複執行）。"
        ;;

    *)
        echo "❌ 不支援的 MODE: ${MODE}"
        echo ""
        echo "   用法:"
        echo "     $0              # 預設 fix，強制 AI 流量走 Wi-Fi + 封鎖 IPv6"
        echo "     MODE=unfix $0   # 恢復原狀"
        echo "     MODE=vpn $0     # 移除舊的 IPv4 分流"
        echo "     MODE=direct $0  # 強制走 Wi-Fi IPv4（舊行為）"
        exit 2
        ;;
esac

