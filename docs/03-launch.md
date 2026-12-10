# 启动器、Wayland app_id 与桌面入口

装得上不等于点得到。Adobe 应用在 Wayland 下的坑集中在三处：

1. **启动方式**：直接 `wine AfterFX.exe` 能跑，但缺少 Neutron 的显示缩放与 app_id；
2. **任务栏分组**：`NEUTRON_WAYLAND_APP_ID`、`.desktop` 的 `StartupWMClass`、文件名必须一致；
3. **虚拟桌面**：旧教程常让加 `wine explorer /desktop=...`，AE 2027 + 新 Neutron 不需要，
   加了反而可能黑屏。

---

## 1. 推荐启动器

```bash
#!/usr/bin/env bash
# ~/.local/bin/after-effects-2027
set -uo pipefail

NEUTRON_ROOT="/mnt/data/winer/neutron-deploy"
PREFIX="$HOME/.local/share/neutron/prefixes/ae2027"

if [ ! -f "$NEUTRON_ROOT/env.sh" ]; then
    echo "找不到 Neutron 部署：$NEUTRON_ROOT/env.sh" >&2
    echo "可能是数据盘未挂载。" >&2
    exit 3
fi
. "$NEUTRON_ROOT/env.sh" >/dev/null 2>&1 || {
    echo "source $NEUTRON_ROOT/env.sh 失败" >&2
    exit 3
}

if [ ! -d "$PREFIX" ]; then
    echo "找不到 prefix：$PREFIX" >&2
    exit 3
fi

exec neutron launch --prefix "$PREFIX" --log aftereffects "$@"
```

要点：

- `set -uo pipefail`，**不要 `set -e`**：`pgrep`/`grep` 无匹配返回 1 会让脚本静默退出；
- 先检查数据盘和 prefix，失败给出明确提示；
- `exec` 让 neutron 接管进程；
- 传入的 `"$@"` 会作为 project file（`neutron launch aftereffects /path/x.aep` 会翻译成
  `Z:\path\x.aep`）。

### `neutron launch` 做了什么

```text
[neutron] display: wayland | scale=1.25 (gnome) LogPixels=120
[neutron] launching: After Effects -> .../wine .../AfterFX.exe
ok: True
launched: True
app: aftereffects
pid: 271362
gpu_mode: gpu
display: wayland
neutron_wine: True
log: .../logs/aftereffects-ae2027-20261211-030144.log
```

- 设置 `NEUTRON_WAYLAND_APP_ID=neutron-aftereffects-ae2027`；
- 按桌面缩放设置 `LogPixels`（本机 GNOME 125% → 120）；
- 走 `gpu_mode: gpu`（DXVK）；
- 写 session log 到 Neutron 部署的 `xdg/data/neutron/logs/`。

> `neutron launch` 打印 `pid:` 后立即返回，wine 在另一个进程组。做自动采样时要注意这个
> detach 行为（见 `04-verification.md`）。

---

## 2. `.desktop`

```ini
[Desktop Entry]
Type=Application
Name=After Effects 2027
Name[zh_CN]=After Effects 2027
Comment=After Effects 2027 via Wine
Exec=/home/<你>/.local/bin/after-effects-2027 %f
Icon=wine
Terminal=false
Categories=Graphics;
StartupWMClass=neutron-aftereffects-ae2027
StartupNotify=false
```

安装到：

```text
~/.local/share/applications/neutron-aftereffects-ae2027.desktop
```

刷新：

```bash
update-desktop-database ~/.local/share/applications
gtk-update-icon-cache -f -t ~/.local/share/icons/hicolor || true
```

### 三处一致性

| 位置 | 值 |
|---|---|
| 启动器环境 `NEUTRON_WAYLAND_APP_ID` | `neutron-aftereffects-ae2027` |
| `.desktop` 的 `StartupWMClass` | `neutron-aftereffects-ae2027` |
| `.desktop` 文件名 / 图标名 | `neutron-aftereffects-ae2027` |

不一致的典型症状：任务栏出现两个图标、点图标不聚焦、图标空白。

---

## 3. 图标

本机没有 `icoutils` / ImageMagick，所以桌面条目暂用 `Icon=wine`。

有 `icoutils` 后：

```bash
EXE="<P>/drive_c/Program Files/Adobe/Adobe After Effects 2027/Support Files/AfterFX.exe"
wrestool -x -t 14 -o /tmp/ae.ico "$EXE"
icotool -x -o /tmp/icons /tmp/ae.ico
# 选 256x256 的 PNG
cp /tmp/icons/ae_256x256x32.png \
   ~/.local/share/icons/hicolor/256x256/apps/neutron-aftereffects-ae2027.png
```

然后把 `.desktop` 的 `Icon=wine` 改成 `Icon=neutron-aftereffects-ae2027`，刷新缓存。

---

## 4. 文件关联

AE 的项目扩展名：`.aep`、`.aepx`、`.aet`。Mud Hut 的 provision 会注册 Neutron 的 MIME
类型（`application/x-neutron-aep` 等）。如果双击 `.aep` 没有反应：

```bash
xdg-mime query default application/x-neutron-aep
# 期望：neutron-aftereffects-ae2027.desktop
xdg-mime default neutron-aftereffects-ae2027.desktop application/x-neutron-aep
```

注意：打开项目文件需要 AE 已登录且能正常启动；首次打开大项目会比较慢。

---

## 5. 不要套虚拟桌面

旧版 Wine/Neutron 上，自绘标题栏的 Adobe 应用需要：

```bash
wine explorer /desktop=AE,1792x1120 AfterFX.exe
```

但在本环境（Neutron beta.45 + neutron-wine 11.10-240 + Wayland）实测：

- 直接启动就有真实标题栏与三按钮；
- 虚拟桌面在同类应用（AutoCAD 2026）上黑屏、无 Ribbon；
- 虚拟桌面还会破坏 app_id 与缩放。

所以**不要**在启动器里加 `wine explorer /desktop`。

---

## 6. 手动启动（排障用）

```bash
source /mnt/data/winer/neutron-deploy/env.sh
P="$HOME/.local/share/neutron/prefixes/ae2027"
NEUTRON_WAYLAND_APP_ID=neutron-aftereffects-ae2027 \
WINEPREFIX="$P" \
"<NR>/xdg/data/neutron/runtimes/neutron-wine-11.10-240/bin/wine" \
"$P/drive_c/Program Files/Adobe/Adobe After Effects 2027/Support Files/AfterFX.exe"
```

这条路不经过 `neutron launch`，适合：

- 自动采样（进程组可见）；
- 捕获 `WINEDEBUG=+loaddll`；
- 确认问题是否来自 Neutron 的 gates。

如果手动启动正常、`neutron launch` 不正常，问题在 Neutron 的启动封装；反之在 prefix。

---

## 7. 退出

正常关闭窗口即可。若进程残留：

```bash
neutron teardown --prefix "$P"
```

不要直接 `wineserver -k`：它会杀掉该 prefix 下所有进程，可能留下陈旧 socket。
