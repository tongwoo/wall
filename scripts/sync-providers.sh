#!/usr/bin/env bash
set -euo pipefail

unset CDPATH
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
root=$(cd -- "$script_dir/.." && pwd -P)
rules_dir="$root/mihomo/rules"
providers_dir="$root/mihomo/providers"
ad_url="https://anti-ad.net/clash.yaml"

fetch_ad=false
for arg in "$@"; do
    case "$arg" in
        --fetch-ad) fetch_ad=true ;;
        *)
            printf '用法：%s [--fetch-ad]\n' "$0" >&2
            exit 1
            ;;
    esac
done

mkdir -p "$providers_dir"

for name in local develop ai ai-flow other; do
    src="$rules_dir/$name.yaml"
    dst="$providers_dir/$name.yaml"
    if [[ ! -f $src ]]; then
        printf '错误：找不到规则源文件 %s\n' "$src" >&2
        exit 1
    fi
    if ! grep -Eq '^payload:[[:space:]]*$' "$src"; then
        printf '错误：%s 缺少顶层 payload: 字段\n' "$src" >&2
        exit 1
    fi
    cp -- "$src" "$dst"
    printf '已生成：%s\n' "$dst"
done

ad_dst="$providers_dir/ad.yaml"
if [[ $fetch_ad == true ]]; then
    command -v curl >/dev/null || {
        printf '错误：未找到 curl，无法拉取 %s\n' "$ad_url" >&2
        exit 1
    }
    tmp=$(mktemp "$providers_dir/.ad.yaml.XXXXXX")
    trap 'rm -f -- "$tmp"' EXIT
    curl -fsSL --connect-timeout 15 --max-time 60 "$ad_url" -o "$tmp"
    if ! grep -Eq '^payload:' "$tmp"; then
        printf '错误：下载的 ad.yaml 格式异常（缺少 payload: 字段）\n' >&2
        exit 1
    fi
    mv -f -- "$tmp" "$ad_dst"
    printf '已拉取：%s\n' "$ad_dst"
elif [[ ! -e $ad_dst ]]; then
    printf 'payload: []\n' > "$ad_dst"
    printf '已创建占位文件：%s（可运行 --fetch-ad 在线拉取）\n' "$ad_dst"
else
    printf '保留已有：%s\n' "$ad_dst"
fi
