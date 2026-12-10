#!/usr/bin/env bash
# launch-aftereffects2027.sh —— After Effects 2027 启动器（Neutron 运行时）
#
# 用法：
#   ./launch-aftereffects2027.sh [project.aep]
#
# 环境变量：
#   NEUTRON_ROOT   Neutron 部署目录（默认 /mnt/data/winer/neutron-deploy）
#   AE_PREFIX      prefix 路径（默认 ~/.local/share/neutron/prefixes/ae2027）
#
# 走 neutron launch：由 Neutron 负责显示缩放、Wayland app_id 与运行时 gates。
# 不套虚拟桌面（wine explorer /desktop）：新 Neutron 已有真标题栏，vdesk 反而可能黑屏。

set -uo pipefail

NEUTRON_ROOT="${NEUTRON_ROOT:-/mnt/data/winer/neutron-deploy}"
PREFIX="${AE_PREFIX:-$HOME/.local/share/neutron/prefixes/ae2027}"

if [ ! -f "$NEUTRON_ROOT/env.sh" ]; then
    echo "找不到 Neutron 部署：$NEUTRON_ROOT/env.sh" >&2
    echo "可能是数据盘未挂载；或用 NEUTRON_ROOT 指定部署目录。" >&2
    exit 3
fi
# shellcheck disable=SC1090,SC1091
. "$NEUTRON_ROOT/env.sh" >/dev/null 2>&1 || {
    echo "source $NEUTRON_ROOT/env.sh 失败" >&2
    exit 3
}

if ! command -v neutron >/dev/null 2>&1; then
    echo "PATH 里没有 neutron（env.sh 未生效？）" >&2
    exit 3
fi
if [ ! -d "$PREFIX" ]; then
    echo "找不到 prefix：$PREFIX" >&2
    exit 3
fi

exec neutron launch --prefix "$PREFIX" --log aftereffects "$@"
