#!/usr/bin/env bash
set -euo pipefail

fail() {
    printf '错误：%s\n' "$1" >&2
    exit 1
}

os=$(uname -s)
arch=$(uname -m)
default_dir=/apps/mihomo
binary=mihomo
case "$os" in
    Linux)   platform=linux ;;
    Darwin)  platform=darwin; default_dir="$HOME/apps/mihomo" ;;
    FreeBSD) platform=freebsd ;;
    MINGW*|MSYS*|CYGWIN*) platform=windows; binary=mihomo.exe; default_dir="$HOME/apps/mihomo" ;;
    *) platform='' ;;
esac
case "$platform-$arch" in
    freebsd-x86_64|freebsd-amd64) variant=amd64 ;;
    *-x86_64|*-amd64) variant=amd64-v1 ;; # 优先兼容旧 CPU 和虚拟机
    *-i?86) variant=386 ;;
    *-aarch64|*-arm64) variant=arm64 ;;
    windows-armv7*) variant=arm32v7 ;;
    linux-armv8l|linux-armv7*) variant=armv7 ;;
    linux-armv6*) variant=armv6 ;;
    linux-armv5*) variant=armv5 ;;
    linux-riscv64|linux-mips64|linux-mips64le) variant=$arch ;;
    linux-loongarch64) variant=loong64 ;;
    *) variant='' ;;
esac
printf '检测到 %s %s（内核 %s）\n' "$os" "$arch" "$(uname -r)"
if [[ -n $platform && -n $variant ]]; then
    printf '推荐选择 mihomo-%s-%s 版本。\n' "$platform" "$variant"
else
    printf '无法自动匹配系统或架构，请在发布页核对版本。\n'
fi
printf '官方下载页：\033[1;4;36mhttps://github.com/MetaCubeX/mihomo/releases/latest\033[0m\n'

unset CDPATH
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
source_dir=$(cd -- "$script_dir/../mihomo" && pwd -P)
[[ -f $source_dir/config.yaml ]] || fail '找不到配置，请保留仓库目录结构。'
template="$script_dir/mihomo.service.tpl"
unit=/etc/systemd/system/mihomo.service
use_systemd=false
if [[ $os == Linux && -d /run/systemd/system ]] && command -v systemctl >/dev/null; then
    (( EUID == 0 )) || fail "配置 systemd 自启需要管理员权限，请使用 sudo bash \"$0\" 运行。"
    [[ -f $template ]] || fail "找不到服务模板 $template"
    use_systemd=true
fi

printf '安装目录（回车使用 %s）：' "$default_dir"
IFS= read -r reply || fail '未读取到输入，安装已取消。'
target=${reply:-$default_dir}
if [[ $platform == windows ]]; then
    target=$(cygpath -au "$target")
elif [[ $target != /* ]]; then
    target="$(pwd -P)/$target"
fi

check_target() {
    [[ $1 != / && $1/ != "$source_dir/"* && $source_dir/ != "$1/"* ]] ||
        fail '请指定独立的安装目录，避免与配置源目录重叠。'
    # 路径会写入 systemd 命令行和 YAML 双引号字符串。
    case "$1" in
        *['"\$%']*|*[[:cntrl:]]*) fail '目录不能包含双引号、反斜杠、美元符号、百分号或控制字符。' ;;
    esac
}

check_target "$target"
mkdir -p -- "$target"
target=$(cd -- "$target" && pwd -P)
check_target "$target"

config_dir=$target
if [[ $platform == windows ]]; then
    config_dir=$(cygpath -am "$target")
fi
# 保留已有配置和用户上传的内核，只补齐缺失的资源。
cd "$source_dir"
for item in country.mmdb geoip.dat geosite.dat proxy.sh rules ui; do
    if [[ ! -e $target/$item && ! -L $target/$item ]]; then
        cp -R -- "$item" "$target/"
    fi
done
if [[ -d providers ]]; then
    mkdir -p -- "$target/providers"
    for f in providers/*; do
        [[ -e $f ]] || continue
        base=$(basename -- "$f")
        if [[ ! -e $target/providers/$base && ! -L $target/providers/$base ]]; then
            cp -- "$f" "$target/providers/$base"
        fi
    done
fi
if [[ -e $target/config.yaml || -L $target/config.yaml ]]; then
    printf '保留已有 config.yaml，请确认 external-ui 指向 "%s/ui"。\n' "$config_dir"
else
    while IFS= read -r line || [[ -n $line ]]; do
        case "$line" in
            external-ui:*) printf 'external-ui: "%s/ui"\n' "$config_dir" ;;
            *) printf '%s\n' "$line" ;;
        esac
    done < config.yaml > "$target/config.yaml"
    chmod 600 "$target/config.yaml"
fi

printf '\n配置已安装到 %s，请将解压后的程序放到 %s/%s。\n' "$config_dir" "$config_dir" "$binary"
printf '启动前请检查 config.yaml 中的代理账号和控制器密钥。\n'
if [[ $use_systemd == false ]]; then
    printf '未检测到运行中的 systemd，跳过开机自启。手动启动命令如下：\n'
    if [[ $platform != windows ]]; then
        printf '  chmod +x %q\n' "$target/$binary"
    fi
    printf '  %q -d %q\n' "$target/$binary" "$config_dir"
    exit 0
fi

# 仅替换启动命令，保留模板中的 $MAINPID 等 systemd 变量。
tmp=$(mktemp)
trap 'rm -f -- "$tmp"' EXIT
while IFS= read -r line || [[ -n $line ]]; do
    case "$line" in
        ExecStart=*) printf 'ExecStart="%s/mihomo" -d "%s"\n' "$target" "$target" ;;
        *) printf '%s\n' "$line" ;;
    esac
done < "$template" > "$tmp"
install -m 0644 "$tmp" "$unit"
systemctl daemon-reload
systemctl enable mihomo.service

printf '已配置开机自启，本次未启动服务。上传后执行：\n'
printf '  sudo chmod +x %q\n' "$target/mihomo"
printf '  sudo systemctl start mihomo.service\n'
printf '  sudo systemctl status mihomo.service\n'
