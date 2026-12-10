#!/usr/bin/env bash
# install-aftereffects2027.sh —— 在 Arch Linux 上用 Neutron + Mud Hut 安装 After Effects 2027
#
# 做四件事：
#   1. 检查 Neutron 部署、挂载、文件系统、磁盘空间
#   2. mudhut doctor + mudhut install --method download
#   3. 从 AE 自带资产补 Adobe Clean 字体并注册（关键步骤）
#   4. 生成启动器与 .desktop（需 --yes）
#
# 用法：
#   ./install-aftereffects2027.sh [--version 27] [--prefix <P>] [--neutron-root <NR>]
#                                 [--fonts-only] [--no-install] [--dry-run] [--yes]
#
# 退出码：0 成功 / 1 失败 / 2 参数错误 / 3 前置条件不满足
#
# 注意：
#   - 不调用 sudo，不运行 Adobe Set-up.exe，不绕过授权。
#   - 不要用 set -e（pgrep/grep 无匹配返回 1 会导致静默退出）。

set -uo pipefail

VERSION="27"
PREFIX="$HOME/.local/share/neutron/prefixes/ae2027"
NEUTRON_ROOT="${NEUTRON_ROOT:-/mnt/data/winer/neutron-deploy}"
FONTS_ONLY=0
NO_INSTALL=0
DRY_RUN=0
YES=0
LANG_OPT=""

usage() {
    sed -n '2,26p' "$0" | sed 's/^# \{0,1\}//'
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --version)      [ "$#" -ge 2 ] || { echo "--version 缺取值" >&2; exit 2; }; VERSION="$2"; shift 2 ;;
        --prefix)       [ "$#" -ge 2 ] || { echo "--prefix 缺取值" >&2; exit 2; }; PREFIX="$2"; shift 2 ;;
        --neutron-root) [ "$#" -ge 2 ] || { echo "--neutron-root 缺取值" >&2; exit 2; }; NEUTRON_ROOT="$2"; shift 2 ;;
        --lang)         [ "$#" -ge 2 ] || { echo "--lang 缺取值" >&2; exit 2; }; LANG_OPT="$2"; shift 2 ;;
        --fonts-only)   FONTS_ONLY=1; shift ;;
        --no-install)   NO_INSTALL=1; shift ;;
        --dry-run)      DRY_RUN=1; shift ;;
        --yes)          YES=1; shift ;;
        -h|--help)      usage; exit 0 ;;
        *) echo "未知参数: $1" >&2; usage >&2; exit 2 ;;
    esac
done

say()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m  ✓\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m  !\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31m  ✗\033[0m %s\n' "$*" >&2; exit "${2:-1}"; }

# ---------------------------------------------------------------- 前置检查
say "检查 Neutron 部署"
[ -f "$NEUTRON_ROOT/env.sh" ] || die "找不到 $NEUTRON_ROOT/env.sh（数据盘未挂载？）" 3
# shellcheck disable=SC1090,SC1091
. "$NEUTRON_ROOT/env.sh" >/dev/null 2>&1 || die "source env.sh 失败" 3
command -v neutron >/dev/null 2>&1 || die "PATH 里没有 neutron（env.sh 未生效？）" 3
command -v mudhut  >/dev/null 2>&1 || die "PATH 里没有 mudhut" 3
ok "neutron: $(neutron --version 2>/dev/null | head -1)"
ok "mudhut:  $(mudhut --version 2>/dev/null | head -1)"

say "检查 prefix 所在文件系统"
PREFIX_PARENT="$(dirname "$PREFIX")"
mkdir -p "$PREFIX_PARENT" 2>/dev/null || die "无法创建 $PREFIX_PARENT" 3
FSTYPE="$(df -T "$PREFIX_PARENT" 2>/dev/null | awk 'NR==2{print $2}')"
case "$FSTYPE" in
    ext4|ext3|xfs|btrfs) ok "$PREFIX_PARENT 在 $FSTYPE" ;;
    *) warn "$PREFIX_PARENT 是 $FSTYPE；prefix 建议放 ext4（不要 ntfs3）" ;;
esac
FREE_GB="$(df -BG --output=avail "$PREFIX_PARENT" 2>/dev/null | tail -1 | tr -dc '0-9')"
if [ -n "$FREE_GB" ]; then
    ok "可用空间: ${FREE_GB} GB"
else
    warn "无法读取可用空间"
fi
[ -n "$FREE_GB" ] && [ "$FREE_GB" -lt 20 ] && warn "空间可能不够：prefix 约 12 GB + 缓存"

say "mudhut doctor"
if ! mudhut doctor --prefix "$PREFIX"; then
    die "mudhut doctor 未通过，先按输出修复（见 docs/05-troubleshooting.md）" 3
fi

# ---------------------------------------------------------------- 安装
if [ "$FONTS_ONLY" -eq 0 ] && [ "$NO_INSTALL" -eq 0 ]; then
    say "安装 After Effects $VERSION"
    INSTALL_ARGS=(install --method download --version "$VERSION" --prefix "$PREFIX")
    [ -n "$LANG_OPT" ] && INSTALL_ARGS+=(--lang "$LANG_OPT")
    [ "$DRY_RUN" -eq 1 ] && INSTALL_ARGS+=(--dry-run)
    INSTALL_ARGS+=(aftereffects)

    if [ "$DRY_RUN" -eq 1 ]; then
        echo "  (dry-run) mudhut ${INSTALL_ARGS[*]}"
        mudhut "${INSTALL_ARGS[@]}" || die "dry-run 失败" 1
        exit 0
    fi
    mudhut "${INSTALL_ARGS[@]}" || die "安装失败；看上面的输出与 docs/05-troubleshooting.md" 1
else
    say "跳过安装（--fonts-only / --no-install）"
fi

# ---------------------------------------------------------------- 字体
say "补 Adobe Clean 字体"
AE_DIR="$PREFIX/drive_c/Program Files/Adobe/Adobe After Effects 2027"
[ -d "$AE_DIR" ] || die "找不到 $AE_DIR：AE 没装上？" 1
FONT_SRC="$(find "$AE_DIR/Support Files" -type d -iname 'assets' 2>/dev/null | while IFS= read -r d; do
    if ls "$d"/AdobeClean-*.otf >/dev/null 2>&1; then printf '%s\n' "$d"; fi
done | head -1)"

FONT_DST="$PREFIX/drive_c/windows/Fonts"
mkdir -p "$FONT_DST" || die "无法创建 $FONT_DST" 1

if [ -n "$FONT_SRC" ]; then
    copied=0
    for f in "$FONT_SRC"/AdobeClean-*.otf; do
        [ -f "$f" ] || continue
        b="$(basename "$f")"
        clean="$(printf '%s' "$b" | sed -E 's/-[0-9a-f]{32}\.otf$/.otf/')"
        if [ -f "$FONT_DST/$clean" ]; then
            continue
        fi
        cp "$f" "$FONT_DST/$clean" || die "复制 $b 失败" 1
        ok "copied $clean"
        copied=$((copied + 1))
    done
    [ "$copied" -eq 0 ] && ok "Adobe Clean 已存在，跳过复制"
else
    warn "没找到 AE 自带的 AdobeClean-*.otf；如果 doctor 仍报字体错误，手动 locate："
    warn "  find \"$AE_DIR\" -iname '*AdobeClean*'"
fi

say "注册字体"
if [ "$DRY_RUN" -eq 1 ]; then
    echo "  (dry-run) neutron fonts repair --prefix \"$PREFIX\""
else
    neutron fonts repair --prefix "$PREFIX" || die "字体注册失败" 1
    neutron doctor --prefix "$PREFIX" | tail -5
fi

# ---------------------------------------------------------------- 启动器
say "生成启动器与桌面入口"
BIN="$HOME/.local/bin/after-effects-2027"
DESKTOP="$HOME/.local/share/applications/neutron-aftereffects-ae2027.desktop"
APP_ID="neutron-aftereffects-ae2027"

if [ "$YES" -eq 0 ]; then
    warn "未给 --yes：不写启动器/.desktop。将生成："
    echo "    $BIN"
    echo "    $DESKTOP"
    exit 0
fi

mkdir -p "$(dirname "$BIN")" || die "无法创建 ~/.local/bin" 1
cat > "$BIN" <<EOF
#!/usr/bin/env bash
set -uo pipefail
NEUTRON_ROOT="$NEUTRON_ROOT"
PREFIX="$PREFIX"
if [ ! -f "\$NEUTRON_ROOT/env.sh" ]; then
    echo "找不到 Neutron 部署：\$NEUTRON_ROOT/env.sh（数据盘未挂载？）" >&2
    exit 3
fi
. "\$NEUTRON_ROOT/env.sh" >/dev/null 2>&1 || { echo "source env.sh 失败" >&2; exit 3; }
[ -d "\$PREFIX" ] || { echo "找不到 prefix：\$PREFIX" >&2; exit 3; }
exec neutron launch --prefix "\$PREFIX" --log aftereffects "\$@"
EOF
chmod +x "$BIN" || die "chmod 失败" 1
ok "启动器: $BIN"

mkdir -p "$(dirname "$DESKTOP")" || die "无法创建 applications 目录" 1
cat > "$DESKTOP" <<EOF
[Desktop Entry]
Type=Application
Name=After Effects 2027
Name[zh_CN]=After Effects 2027
Comment=After Effects 2027 via Wine
Exec="$BIN" %f
Icon=wine
Terminal=false
Categories=Graphics;
StartupWMClass=$APP_ID
StartupNotify=false
EOF
ok ".desktop: $DESKTOP"

if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$HOME/.local/share/applications" >/dev/null 2>&1 || true
fi

say "完成"
cat <<EOF

下一步：
  1) 启动：$BIN
  2) 首次启动会弹内存提示（点「继续处理已知问题」）和 Adobe 登录（用你自己的账号）。
  3) 验收：见 docs/04-verification.md

prefix: $PREFIX
EOF
