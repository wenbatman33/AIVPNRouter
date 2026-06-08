#!/bin/bash
# AI VPN Router — 核心路由腳本（以 root 身分由選單列 App 呼叫）
# 用法: ai-vpn-router {fix|unfix|status}
#   fix    : 強制 AI 流量走 Wi-Fi 直連（繞過 VPN/隧道）+ 封鎖 IPv6
#   unfix  : 移除所有分流路由，恢復原狀
#   status : 回報目前狀態（第一行為 FIX / UNFIX / PARTIAL）
set -uo pipefail

IFACE="${IFACE:-en0}"
MODE="${1:-status}"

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
    dscacheutil -flushcache 2>/dev/null || true
    killall -HUP mDNSResponder 2>/dev/null || true
}

get_wifi_gateway() {
    local gw
    gw=$(route -n get -ifscope "$IFACE" default 2>/dev/null | awk '/gateway:/{print $2; exit}')
    if [ -z "$gw" ]; then
        echo "❌ 找不到 ${IFACE} 的預設網關，請確認 Wi-Fi 已連線。" >&2
        exit 1
    fi
    echo "$gw"
}

add_v4_route() {
    local kind="$1" target="$2" gw="$3"
    route -n delete "$kind" "$target" >/dev/null 2>&1 || true
    if route -n add "$kind" "$target" "$gw" >/dev/null 2>&1; then
        echo "+ 路由: ${kind} ${target} -> ${gw} (Wi-Fi 直連)"
    else
        echo "⚠ 失敗: ${kind} ${target}"
    fi
}

delete_v4_route() {
    local kind="$1" target="$2"
    if route -n delete "$kind" "$target" >/dev/null 2>&1; then
        echo "- 移除路由: ${kind} ${target}"
    else
        echo "✓ 無需移除: ${kind} ${target}"
    fi
}

add_v6_reject() {
    local prefix="$1"
    route -n delete -inet6 -net "$prefix" >/dev/null 2>&1 || true
    if route -n add -inet6 -net "$prefix" -reject >/dev/null 2>&1; then
        echo "+ 封鎖 IPv6: ${prefix}"
    else
        echo "⚠ 無法封鎖 IPv6: ${prefix}"
    fi
}

delete_v6_reject() {
    local prefix="$1"
    if route -n delete -inet6 -net "$prefix" >/dev/null 2>&1; then
        echo "- 移除 IPv6 封鎖: ${prefix}"
    else
        echo "✓ 無需移除: ${prefix}"
    fi
}

# 計算目前已套用幾條代表性 IPv4 分流路由
count_applied() {
    netstat -rn -f inet 2>/dev/null | grep -c -E '^(104\.16|160\.79|172\.64|142\.250)' || true
}

case "$MODE" in
    fix)
        GW="${GW:-$(get_wifi_gateway)}"
        echo "📡 Wi-Fi 網關: ${GW} (${IFACE})"
        echo "--- IPv4 路由（強制走 Wi-Fi）---"
        for item in "${ROUTES_V4[@]}"; do
            # shellcheck disable=SC2086
            add_v4_route $item "$GW"
        done
        echo "--- IPv6 封鎖（強制 fallback IPv4）---"
        for prefix in "${ROUTES_V6[@]}"; do
            add_v6_reject "$prefix"
        done
        flush_cache
        echo "✅ 完成！請重新整理 ChatGPT / Claude / Gemini 頁面。"
        ;;

    unfix)
        echo "--- 移除 IPv4 路由 ---"
        for item in "${ROUTES_V4[@]}"; do
            # shellcheck disable=SC2086
            delete_v4_route $item
        done
        echo "--- 移除 IPv6 封鎖 ---"
        for prefix in "${ROUTES_V6[@]}"; do
            delete_v6_reject "$prefix"
        done
        flush_cache
        echo "✅ 已恢復原狀。"
        ;;

    status)
        n=$(count_applied)
        n=${n//[^0-9]/}
        n=${n:-0}
        if [ "$n" -ge 4 ]; then
            echo "FIX"
            echo "分流啟用中（已套用 ${n}/4 條代表性路由）"
        elif [ "$n" -eq 0 ]; then
            echo "UNFIX"
            echo "未啟用，AI 流量走目前的 VPN/預設路由"
        else
            echo "PARTIAL"
            echo "部分套用（${n}/4），建議重新執行『開啟分流』"
        fi
        ;;

    *)
        echo "用法: ai-vpn-router {fix|unfix|status}" >&2
        exit 2
        ;;
esac
