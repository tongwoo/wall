#!/usr/bin/env bash
set -euo pipefail

unset CDPATH
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
cd "$root"

# 先同步本地 rule-providers 预置文件，避免冷启动拉取失败。
bash "$root/scripts/sync-providers.sh"

# 安装包包含本地配置，默认仅允许当前用户读取。
umask 077
mkdir -p dist
work=$(mktemp -d "$root/dist/.mihomo.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
name=mihomo-install
bundle="$work/$name"
mkdir -p "$bundle/scripts" "$bundle/mihomo"

# 保持安装脚本与配置目录的相对位置，只打包安装依赖。
cp scripts/install-mihomo.sh scripts/mihomo.service.tpl scripts/sync-providers.sh "$bundle/scripts/"
cp -R mihomo/{config.yaml,country.mmdb,geoip.dat,geosite.dat,providers,proxy.sh,rules,ui} "$bundle/mihomo/"
cat > "$bundle/install.sh" <<'EOF'
#!/usr/bin/env bash
exec bash "$(dirname -- "$0")/scripts/install-mihomo.sh" "$@"
EOF
chmod +x "$bundle/install.sh" "$bundle/scripts/install-mihomo.sh"

# 从 macOS 打包时排除 Finder 文件及扩展属性。
COPYFILE_DISABLE=1 tar -czf "$work/$name.tar.gz" \
    --exclude='.DS_Store' --exclude='._*' -C "$work" "$name"
mv -f "$work/$name.tar.gz" "dist/$name.tar.gz"

printf '安装包已生成：%s/dist/%s.tar.gz\n' "$root" "$name"
printf '上传到服务器后，在压缩包所在目录执行：\n'
printf '  tar -xzf %s.tar.gz && sudo bash %s/install.sh\n' "$name" "$name"
printf '安装包不含 Mihomo 可执行文件，请在安装后按提示单独上传。\n'
