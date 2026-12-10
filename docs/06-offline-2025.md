# After Effects 2025 离线安装（25.6.0.101）

> 这是 2026-12-11 在同一台机器上的第二次实测：把 `Ae2025v25.6(64bit).zip`（4.5 GB）
> 用 Mud Hut 的 `--method offline` 装进独立 prefix。AE 2025 与 2027 的大部分步骤相同，
> 但离线包和启动方式各有一个专属坑。

---

## 目录

- [与 2027 的差异](#与-2027-的差异)
- [包结构](#包结构)
- [步骤 1：解压](#步骤-1解压)
- [步骤 2：修正 manifest 大小写](#步骤-2修正-manifest-大小写)
- [步骤 3：dry-run 与安装](#步骤-3dry-run-与安装)
- [步骤 4：补 Adobe Clean](#步骤-4补-adobe-clean)
- [步骤 5：启动器必须绕过 neutron launch](#步骤-5启动器必须绕过-neutron-launch)
- [验收数据](#验收数据)
- [边界](#边界)

---

## 与 2027 的差异

| 项 | AE 2027 | AE 2025 |
|---|---|---|
| 安装源 | `--method download`（Adobe CDN） | `--method offline`（本地 ESD 包） |
| 版本 | 27.0.0.78 | 25.6.0.101 |
| 包大小 | 2.86 GiB 下载 | 4.5 GB zip |
| manifest | 无需处理 | **必须把 `application.json` 改成 `Application.json`** |
| 启动 | `neutron launch` 正常 | **`neutron launch` 崩（c0000005），必须直接起 wine** |
| 首次启动 | 内存提示 + 登录 | 内存提示 + 登录；首轮多一条 HalideRuntime 告警 |
| prefix | 约 12 GB | 约 11 GB |
| 自动验收 | A2 155 | A2 102（最终轮），A1 0 |

---

## 包结构

解压后是 Adobe ESD 布局：

```text
Ae2025v25.6(64bit)/
├── packages/                 # ACC、AAM 等运行时组件
├── products/
│   ├── AEFT/
│   │   ├── application.json  # ← 小写，Mud Hut 不认
│   │   ├── AdobeAfterEffects25AllTrial.zip         (2.1 GB)
│   │   └── AdobeAfterEffects25AllTrial_maxon.zip   (517 MB)
│   ├── ACR/  CCXP/  COMP/  CORG/  UNPP/  VC14win64/
├── resources/
└── Set-up.exe                # 不要运行
```

`Set-up.exe` 是 Adobe 的引导器。Mud Hut 不运行它，直接解析 manifest 并调用 HDPIM；
所以 32 位引导器、Creative Cloud 桌面端都不参与。

> 如果包来自第三方 repack（常见“下载声明/管家官网”之类的附加文件），只用其中的
> Adobe payload。不要运行包内脚本、`.url` 或 `Set-up.exe`。

---

## 步骤 1：解压

解压到**新目录**，不要覆盖原 zip：

```bash
cd ~/Downloads/资料
mkdir -p "Ae2025v25.6(64bit)"
unzip -q "Ae2025v25.6(64bit).zip" -d "Ae2025v25.6(64bit)"
```

解压后约 4.5 GB。

---

## 步骤 2：修正 manifest 大小写

```bash
cd "Ae2025v25.6(64bit)"
for f in products/*/application.json; do
    [ -f "$f" ] || continue
    d=$(dirname "$f")
    mv "$f" "$d/Application.json"
    echo "renamed $d"
done
```

七个目录都会被改名：`AEFT`、`ACR`、`CCXP`、`COMP`、`CORG`、`UNPP`、`VC14win64`。

不改的话，`mudhut install --method offline` 会直接拒绝：

```text
error: /path/Ae2025v25.6(64bit) is not an offline package
       (no <SAP>/Application.json found)
```

原因：manifest 是打包工具在大小写不敏感的文件系统上生成的，而 ext4 区分大小写。

---

## 步骤 3：dry-run 与安装

```bash
source /mnt/data/winer/neutron-deploy/env.sh
PREFIX="$HOME/.local/share/neutron/prefixes/ae2025"

mudhut doctor --prefix "$PREFIX"

mudhut install --method offline \
  --source "$HOME/Downloads/资料/Ae2025v25.6(64bit)" \
  --prefix "$PREFIX" aftereffects --dry-run

mudhut install --method offline \
  --source "$HOME/Downloads/资料/Ae2025v25.6(64bit)" \
  --prefix "$PREFIX" aftereffects
```

dry-run 的预期输出：

```text
[ 30%] resolve: local manifest · AEFT 25.6.0.101 (win64)
  install language: zh_CN (the desktop language)
[100%] resolve: package verified · 5 dep(s) staged
  install After Effects 25.6.0.101 (AEFT) + 5 dep(s)
  (dry run) package complete — would HDPIM-install After Effects into ...
```

正式安装阶段与 2027 相同（prereqs → seed → HDPIM decrypt → verify → provision），
本地包不需要下载，整体更快。

---

## 步骤 4：补 Adobe Clean

与 2027 完全相同的坑：字体在 CEP 资产目录里，Neutron 扫描不到。

```bash
S="$PREFIX/drive_c/Program Files/Adobe/Adobe After Effects 2025/Support Files/com.adobe.LABOR.LearningPanel/panel/assets/assets"
F="$PREFIX/drive_c/windows/Fonts"

for f in "$S"/AdobeClean-*.otf; do
    b=$(basename "$f")
    clean=$(printf '%s' "$b" | sed -E 's/-[0-9a-f]{32}\.otf$/.otf/')
    cp -n "$f" "$F/$clean"
done

neutron fonts repair --prefix "$PREFIX"
neutron doctor --prefix "$PREFIX"
```

之后 doctor 的 `font-replacements` 会从 `PROBLEM` 变 `ok`，37 个字体文件全部注册。

---

## 步骤 5：启动器必须绕过 neutron launch

实测：`neutron launch --prefix <P> aftereffects` 启动 AE 2025 会在主窗口创建阶段崩溃：

```text
*** GPU Warning: GPU3 failed (previous) sanity test ***
0180:err:seh:NtRaiseException Unhandled exception code c0000005 flags 0 addr 0x6ffff4a9f09e
```

第二次复现会弹 Wine 的“AfterFX.exe 遇到问题需要关闭”。同样的 prefix、同样的运行时，
直接起 wine 则稳定运行——所以这是 `neutron launch` 的窗口 gates 与 AE 2025 的兼容问题，
不是依赖缺失。

启动器：

```bash
#!/usr/bin/env bash
set -uo pipefail

NEUTRON_ROOT="/mnt/data/winer/neutron-deploy"
PREFIX="$HOME/.local/share/neutron/prefixes/ae2025"
WINE="$NEUTRON_ROOT/xdg/data/neutron/runtimes/neutron-wine-11.10-240/bin/wine"
EXE="$PREFIX/drive_c/Program Files/Adobe/Adobe After Effects 2025/Support Files/AfterFX.exe"

. "$NEUTRON_ROOT/env.sh" >/dev/null 2>&1
export WINEPREFIX="$PREFIX"
export NEUTRON_WAYLAND_APP_ID="neutron-aftereffects-ae2025"

exec "$WINE" "$EXE" "$@"
```

DPI 不受影响：prefix 的 `user.reg` 里 `LogPixels` 已是 120（GNOME 125%），直接起 wine
同样按 125% 渲染。

`.desktop` 的 `StartupWMClass` 用 `neutron-aftereffects-ae2025`。

---

## 验收数据

自动项（直接起 wine，18×5s）：

```text
A1 import_dll 错误数 : 0
A2 模块数            : 102
A3 RSS 斜率          : 3.77 MiB/s
A4 进程存活          : 是
A5 窗口已映射        : skipped（Wayland）
A6 app_id            : 1
A7 退出码            : null（被脚本终止）
判决: partial
```

首次启动时 A1 曾出现 1 条：

```text
err:module:import_dll Library HalideRuntime.dll
(which is needed by ...\(AdobePSL)\extensions\HalideBottlenecks.8BX) not found
```

`HalideRuntime.dll` 不在包内任何 payload zip 里，属于 PSL/Camera Raw 扩展的可选依赖。
AE 首次加载失败后会把它标记为忽略，后续启动 A1 回到 0。

人工项：

| # | 项 | 结果 |
|---|---|---|
| M1 | 核心功能 | ✅ 脚本创建 `accept-comp`（1920×1080/25fps）+ 纯色层 + 文字层 |
| M2 | 保存/重开 | ✅ 保存 85 KB `.aep`，关闭后重开，项目面板显示 `accept-comp` |
| M3 | 三按钮 | 可见，未逐一点击 |
| M4 | 中文界面 | ✅ 文件/编辑/合成/图层/效果/动画/视图/窗口/帮助 |
| M5 | 任务栏 | 待测 |
| M6 | 长期稳定 | 待测 |
| 激活 | 登录窗口 | 可输入邮箱，需用户自己的 Adobe 账号 |

内存：空项目约 4.8→5.3 GB 后持平；13 GiB 机器低于 AE 2025 的最低 16 GiB。

---

## 边界

- **不要用 `neutron launch` 启动 AE 2025**（本环境），会 c0000005。
- 离线包来自第三方 repack 时，只使用 Adobe payload；不运行 `Set-up.exe` 或包内脚本。
- 安装完可以删除解压目录（约 4.5 GB），保留 zip 以便重装。
- 激活、导出、任务栏、长期稳定仍未验收，所以状态是 `partial`，不是 `working`。
- 结论与 Neutron / Mud Hut / neutron-wine 版本强相关，升级后重跑 `neutron doctor` 与验收。
