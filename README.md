# 在 Arch Linux 上安装 Adobe After Effects 2027

> 基于 Neutron + Mud Hut + neutron-wine 11.10-240 的完整实测记录。
> 环境：Arch Linux 7.3.7 / GNOME Wayland / NVIDIA GTX 1650 + AMD Cezanne / 13 GiB RAM。
> 结论先行：**能装、能启动、中文界面正常；激活需要你自己的 Adobe 账号；本机内存低于 AE 2027 建议值。**
>
> 另附 **After Effects 2025（25.6.0.101）离线包安装**的实测差异：
> [docs/06-offline-2025.md](docs/06-offline-2025.md)（manifest 大小写、`neutron launch` 崩溃与绕过）。

![status](https://img.shields.io/badge/status-partial-yellow) ![wine](https://img.shields.io/badge/neutron--wine-11.10--240-blue) ![ae](https://img.shields.io/badge/After%20Effects-27.0.0.78-9999ff)

---

## 目录

- [这份文档是什么](#这份文档是什么)
- [实测结论](#实测结论)
- [环境](#环境)
- [为什么不是普通 wine + winetricks](#为什么不是普通-wine--winetricks)
- [快速开始（5 条命令）](#快速开始5-条命令)
- [安装过程详解](#安装过程详解)
- [2025 离线安装（25.6.0.101）](#2025-离线安装2560101)
- [装完必须做的一步：补 Adobe Clean 字体](#装完必须做的一步补-adobe-clean-字体)
- [启动器与桌面入口](#启动器与桌面入口)
- [验收：自动项与人工项](#验收自动项与人工项)
- [常见问题](#常见问题)
- [边界与免责声明](#边界与免责声明)
- [仓库结构](#仓库结构)

---

## 这份文档是什么

Adobe 从未发布 After Effects 的 Linux 版，也没有对 Wine 做出任何兼容承诺。这份文档记录的是
**2026-12-11 在一台 Arch Linux 机器上，把 AE 2027（27.0.0.78）装进 Wine 并跑起来的完整过程**，
包括：

- 为什么选 Neutron 而不是发行版自带的 Wine；
- 用 Mud Hut 从 Adobe 官方 CDN 直接安装（不需要 Creative Cloud 桌面端、不需要离线包）；
- 安装后必须补的 Adobe Clean 字体（否则替换链断裂）；
- 启动器、Wayland app_id、桌面入口的正确做法；
- 自动验收与人工验收的实测数据；
- 每一步踩过的坑与边界。

所有命令都在本机实际执行过。不能外推的结论会明确标注。

---

## 实测结论

| 项目 | 结果 | 说明 |
|---|---|---|
| 安装 | ✅ | AEFT 27.0.0.78，zh_CN，mudhut `--method download` |
| 启动 | ✅ | `neutron launch ... aftereffects`，中文界面 |
| 窗口 | ✅ | Wayland 下真实标题栏，最小化/最大化/关闭可见 |
| 依赖加载 | ✅ | `import_dll` 错误数 0，模块数 155（90s 采样窗口） |
| 内存 | ⚠️ | 空项目起步约 4.5 GiB，之后 70s 稳定；13 GiB 机器低于 AE 2027 的最低要求 16 GiB（推荐 32 GiB） |
| 激活 | ⏳ | 登录窗口可输入邮箱；需用户自己的 Adobe 账号，未做任何绕过 |
| 核心功能 / 保存 / 导出 | ⏳ | 登录后待测 |
| 任务栏 / 长期稳定 | ⏳ | 待测 |
| 桌面图标 | ⚠️ | 暂用 `Icon=wine` 占位（本机无 icoutils） |

> 一句话：**“装得上、开得起来、界面正确”已经达成；“完整可用”还需要登录后做功能验收。**

---

## 环境

| 组件 | 版本 / 值 |
|---|---|
| 发行版 | Arch Linux |
| 内核 | 7.3.7-arch1-1 |
| 会话 | Wayland（GNOME） |
| GPU | NVIDIA GTX 1650（DXVK）+ AMD Cezanne 核显 |
| 内存 | 13 GiB |
| Neutron CLI | 1.0.0-beta.45 |
| Mud Hut | 0.3.13 build 0bbda35 |
| neutron-wine | 11.10-240（NTsync） |
| After Effects | 27.0.0.78 win64 |
| prefix | `~/.local/share/neutron/prefixes/ae2027`（ext4，约 12 GB） |

Neutron 部署在数据盘：`/mnt/data/winer/neutron-deploy`。如果你装在默认位置，把下文所有
`NEUTRON_ROOT` 换成你的路径即可。

---

## 为什么不是普通 wine + winetricks

AE 这类 Adobe 应用的问题不是“少一个 DLL”，而是**一整套 Windows 语义**：

- DirectComposition / DWM 的合成语义（Wine 上游长期不完整）；
- WebView2、MSHTML、Mono/Gecko 的浏览器栈；
- Adobe 的字体替换依赖 `Adobe Clean` 家族；
- UCRT/VC++ 转发器、GDI+、CJK 字体注册；
- Wayland 下的窗口角色、app_id、缩放。

**Neutron** 是围绕这些点维护的 Wine 发行版 + 补丁集：

```
Neutron CLI (beta.45)
├── Collider            图形前端（可选）
├── neutron-wine        11.10-240（staging + ntsync + dcomp/dwrite/dxcore 补丁）
├── Mud Hut             0.3.13（Adobe 包管理器）
└── runtime gates       按应用开关的兼容修复
```

**Mud Hut** 直接对接 Adobe 的 HDPIM 安装引擎：

- `--method download`：从 Adobe CDN 取包，不需要 CC 桌面端；
- `--method offline`：吃本地 ESD 离线包或 ISO；
- `--method windows`：从已有 Windows 安装复制。

三种方式都不运行 `Set-up.exe`，所以不存在 Creative Cloud 安装器的 32 位引导器问题。

---

## 快速开始（5 条命令）

```bash
# 0) 载入 Neutron 环境（自定义部署路径必须）
source /mnt/data/winer/neutron-deploy/env.sh

# 1) 体检（必须 READY）
mudhut doctor --prefix "$HOME/.local/share/neutron/prefixes/ae2027"

# 2) 安装 AE 2027（默认装 Neutron 已测试的最新 build）
mudhut install --method download --version 27 \
  --prefix "$HOME/.local/share/neutron/prefixes/ae2027" aftereffects

# 3) 补 Adobe Clean 字体 + 注册（关键，见下文）
#    直接运行仓库脚本即可：
./scripts/install-aftereffects2027.sh --fonts-only

# 4) 启动
neutron launch --prefix "$HOME/.local/share/neutron/prefixes/ae2027" --log aftereffects
```

完整的一键脚本：

```bash
./scripts/install-aftereffects2027.sh --version 27
```

脚本会依次做：检查挂载/文件系统/空间 → `mudhut doctor` → 安装 → 补字体 → 注册 →
生成启动器与 `.desktop`。默认 dry-run，加 `--yes` 才写文件。

---

## 安装过程详解

### 1. 磁盘与文件系统

prefix **必须放在 ext4**（或其它大小写敏感、支持 POSIX 权限的文件系统）。不要放 ntfs3。
本机 prefix 在 `~`（ext4），下载缓存落在 Neutron 部署盘。

```bash
df -T "$HOME"        # 确认 ext4
mudhut doctor --prefix <P>   # 会按目标盘计算剩余空间
```

实测占用：

- 下载包：2.86 GiB（装完自动删除）；
- prefix：约 12 GB（AE 本体 + 自带的 Cinema 4D 组件 + WebView2 + 字体）。

### 2. 体检

```text
Host readiness: READY
  ✓ neutron   found at .../neutron
  ✓ wine      neutron-wine-11.10-240
  ✓ tools     install tools ...
  ✓ vulkan    Vulkan loader present
  ✓ lib32     32-bit C library present
  ✓ disk      32 GiB free ... (ample)
  ✓ accc      Adobe Creative Cloud package 6.11.0.478.6 ready
```

`accc` 是 Mud Hut 自带的 Creative Cloud 运行时组件（HDPIM/HDBox），不是让你登录 CC 桌面端。

### 3. 安装

```bash
mudhut install --method download --version 27 --prefix <P> aftereffects
```

解析结果：

```text
installing 27.0.0.78, the newest build Neutron has tested;
Adobe's newest is 27.0.1.10 (not yet tested; --allow-unverified installs it)
install language: zh_CN (the desktop language)
6 dependencies: COMP, CORG, ACR, CCXP, VC14win64, UAM
```

安装阶段（实测约 7 分钟，含下载）：

```text
[  5%] prereqs: prefix init + Win11 spoof + VC++ runtime
[ 15%] prereqs: Microsoft VC++ runtimes, UCRT, GDI+ and core fonts
[ 25%] seed: ACC runtime (HDBox/HDPIM + ESD engine)
[ 42%] install: 20 tasks done · 5469 MB in the app folder
[ 90%] install: writing records
[ 95%] verify: checking the decrypted binary
[100%] provision: neutron prefix provision
installed: .../Adobe After Effects 2027/Support Files/AfterFX.exe
```

`provision` 阶段会把 Mud Hut 准备好的东西一次性写进 prefix：

- 12 个 VC++/UCRT override，18 个 DLL；
- 23 个图形 override（d3d8~d3d12、dxgi、nvapi/nvcuda/nvencode/nvoptix）；
- 16 + 20 个 CJK 字体，328 条字体注册；
- WebView2 154.0.4258.62、Mono 11.1.0、Gecko 2.47.4、mshtml 注册；
- DXVK 配置、桌面条目、Start Menu 程序。

**这时不要**再手工跑 `install-ucrt-fwd.sh` 或 `fix-dll-case.sh`——会和 Mud Hut 的账本打架。

### 4. 验证安装

```bash
mudhut inventory --prefix <P>
# aftereffects  Adobe After Effects 2027  27.0.0.78  installed by Adobe's installer
```

---

## 2025 离线安装（25.6.0.101）

同一台机器上也实测了 **After Effects 2025（25.6.0.101）** 的离线包安装，与 2027 的差异如下：

| 项 | AE 2027 | AE 2025 |
|---|---|---|
| 安装源 | `--method download` | `--method offline`（4.5 GB ESD 包） |
| manifest | 无需处理 | 必须把 `products/*/application.json` 改名成 `Application.json` |
| 启动 | `neutron launch` 正常 | `neutron launch` 会 `c0000005` 崩溃，**必须直接起 wine** |
| 首次启动 | 内存提示 + 登录 | 同上，另有一次性 `HalideRuntime.dll` 缺失告警 |
| prefix | 约 12 GB | 约 11 GB |

要点：

```bash
# 1) 解压后修正大小写
cd "<解压目录>"
for f in products/*/application.json; do
    [ -f "$f" ] && mv "$f" "$(dirname "$f")/Application.json"
done

# 2) 离线安装
mudhut install --method offline --source "<解压目录>" \
  --prefix "$HOME/.local/share/neutron/prefixes/ae2025" aftereffects --dry-run
mudhut install --method offline --source "<解压目录>" \
  --prefix "$HOME/.local/share/neutron/prefixes/ae2025" aftereffects
```

启动器不要用 `neutron launch`：

```bash
export WINEPREFIX="$HOME/.local/share/neutron/prefixes/ae2025"
export NEUTRON_WAYLAND_APP_ID=neutron-aftereffects-ae2025
"<NR>/xdg/data/neutron/runtimes/neutron-wine-11.10-240/bin/wine" \
  "$WINEPREFIX/drive_c/Program Files/Adobe/Adobe After Effects 2025/Support Files/AfterFX.exe"
```

完整步骤、日志与验收数据见 **[docs/06-offline-2025.md](docs/06-offline-2025.md)**。

---

## 装完必须做的一步：补 Adobe Clean 字体

### 症状

`neutron doctor --prefix <P>` 报告：

```text
PROBLEM  font-replacements
all 16 font replacements are present, but they point at Adobe Clean,
which is not present and registered in this prefix -- the same Photoshop
deadlock with an extra step.
```

### 根因

Adobe 应用把 `Adobe Clean` 字体放在自己的安装目录，而不是 `windows/Fonts`。Wine 的
`dwrite` 字体替换表（Segoe UI 等 → Adobe Clean）一旦指向不存在的家族，Photoshop 系
应用会在启动时死锁，AE 同样受影响。

AE 2027 的字体藏得很深：

```text
Program Files/Adobe/Adobe After Effects 2027/Support Files/
  com.adobe.LABOR.LearningPanel/panel/assets/assets/AdobeClean-*.otf
```

Neutron 的 `seed_adobe_clean` 只扫描 `Program Files/Adobe` 下 **4 层**，并且有意跳过 CEP
网页资产，所以找不到这 7 个文件——这不是 Bug，是扫描边界没覆盖 AE 的布局。

### 修复

把 AE 自带的 7 个 OTF 复制到 `windows/Fonts`（去掉文件名里的哈希后缀），再注册：

```bash
P="$HOME/.local/share/neutron/prefixes/ae2027"
S="$P/drive_c/Program Files/Adobe/Adobe After Effects 2027/Support Files/com.adobe.LABOR.LearningPanel/panel/assets/assets"
F="$P/drive_c/windows/Fonts"

for f in "$S"/AdobeClean-*.otf; do
    b=$(basename "$f")
    clean=$(printf '%s' "$b" | sed -E 's/-[0-9a-f]{32}\.otf$/.otf/')
    cp -n "$f" "$F/$clean"
done

neutron fonts repair --prefix "$P"
neutron doctor --prefix "$P"
```

修复后：

```text
fonts: GOOD -- ... all 37 font files registered
replacements: all 16 font replacements intact ... (present and registered:
AdobeClean-Bold.otf, AdobeClean-BoldIt.otf, AdobeClean-It.otf)
```

> 这些字体是 AE 安装包自带的本地文件，复制只发生在你自己的 prefix 内，不涉及再分发。

---

## 启动器与桌面入口

### 不要用通用 wine 启动器 + 虚拟桌面

AE 2027 + 新 Neutron 的 Wayland 驱动已经能给出真实标题栏，不需要
`wine explorer /desktop=...`。在 AutoCAD 2026 上实测虚拟桌面会黑屏、没有 Ribbon；
AE 同理不要套。

### 推荐的启动器

```bash
#!/usr/bin/env bash
set -uo pipefail

NEUTRON_ROOT="/mnt/data/winer/neutron-deploy"
PREFIX="$HOME/.local/share/neutron/prefixes/ae2027"

[ -f "$NEUTRON_ROOT/env.sh" ] || { echo "数据盘未挂载？" >&2; exit 3; }
. "$NEUTRON_ROOT/env.sh" >/dev/null 2>&1
[ -d "$PREFIX" ] || { echo "prefix 不存在" >&2; exit 3; }

exec neutron launch --prefix "$PREFIX" --log aftereffects "$@"
```

`neutron launch` 负责：

- `NEUTRON_WAYLAND_APP_ID=neutron-aftereffects-ae2027`（任务栏分组）；
- 显示缩放（本机 GNOME 125%，LogPixels=120）；
- 运行时 gates 与 DXVK 配置；
- 打开 `.aep` 时把 Linux 路径翻译成 `Z:\...`。

### `.desktop`

```ini
[Desktop Entry]
Type=Application
Name=After Effects 2027
Comment=After Effects 2027 via Wine
Exec=/home/<你>/.local/bin/after-effects-2027 %f
Icon=wine
Terminal=false
Categories=Graphic;
StartupWMClass=neutron-aftereffects-ae2027
```

三处必须一致：`StartupWMClass`、启动器里的 `NEUTRON_WAYLAND_APP_ID`、`.desktop` 文件名。
本仓库的 `scripts/install-aftereffects2027.sh` 会自动写这三处。

图标暂用 `Icon=wine`：本机没有 `icoutils`/ImageMagick，没有从 `AfterFX.exe` 提取图标。
有 `icoutils` 后可以：

```bash
wrestool -x -t 14 -o ae.ico "…/AfterFX.exe"
icotool -x -o icons ae.ico
# 取 256x256 的 png，改成 ~/.local/share/icons/hicolor/256x256/apps/neutron-aftereffects-ae2027.png
```

---

## 验收：自动项与人工项

### 自动项（`verify-app.sh`）

> `verify-app.sh` 来自配套的 agent skill 仓库：
> <https://github.com/TPoemr/wine-pro-app-adapter>（`scripts/verify-app.sh`）。
> 本文把它当作验收工具使用，不在本仓库重复实现。

`neutron launch` 会打印 `pid:` 后立即返回，wine 在另一个进程组里。直接用启动器做自动采样
会得到“进程未存活”的假阴性。正确做法是直接起 wine：

```bash
NEUTRON_WAYLAND_APP_ID=neutron-aftereffects-ae2027 \
scripts/verify-app.sh \
  --prefix "$P" \
  --exe "$P/drive_c/Program Files/Adobe/Adobe After Effects 2027/Support Files/AfterFX.exe" \
  --env-file /mnt/data/winer/neutron-deploy/env.sh \
  --wine /mnt/data/winer/neutron-deploy/xdg/data/neutron/runtimes/neutron-wine-11.10-240/bin/wine \
  --app-id neutron-aftereffects-ae2027 --samples 18 --interval 5
```

实测：

| # | 项 | 值 | 判定 |
|---|---|---|---|
| A1 | `import_dll` 错误 | 0 | pass |
| A2 | 模块数 | 155（90s 窗口） | pass（≥80） |
| A3 | RSS 斜率 | 前 20s 爬坡，之后 70s 持平 | 无法判定（启动爬坡） |
| A4 | 进程存活 | true | pass |
| A5 | 窗口映射 | Wayland 无 xdotool | skipped |
| A6 | app_id | `neutron-aftereffects-ae2027` | pass |
| A7 | 退出码 | 被脚本终止 | null |

内存曲线（MiB）：

```text
558 → 2480 → 3875 → 4566 → 4568 → 4568 → ... → 4564 → 4564 → 4564
```

前 20 秒是加载，之后 70 秒在 4564±4 MiB 内波动——**不是泄漏**。

### 人工项

| # | 项 | 状态 |
|---|---|---|
| M1 | 核心功能（新建合成/图层/关键帧） | 登录后待测 |
| M2 | 保存 `.aep` → 关闭 → 重开 | 登录后待测 |
| M3 | 三按钮、最大化 ↔ 还原 | 窗口可见，待点击验证 |
| M4 | 中文界面 | ✅ 通过（文件/编辑/合成/图层/效果/动画/视图/窗口/帮助） |
| M5 | 任务栏图标与分组 | 待测 |
| M6 | 多窗口 / 最小化恢复 / 休眠唤醒 | 待测 |

首次启动会有两个对话框：

1. **系统兼容性报告**：`属性: memory — 您的系统 RAM 未达到最低要求`。本机 13 GiB，
   AE 2027 最低要求 16 GiB（推荐 32 GiB）。点「继续处理已知问题」继续。
2. **Adobe 登录**：内嵌浏览器，可输入邮箱。与 AutoCAD 2026 的 `clic://` 不同，这一步在
   Wine 内可操作；激活必须使用你自己的 Adobe 账号。

---

## 常见问题

### 启动后自动采样说“进程未存活”

`neutron launch` 是 detach 启动：父进程打印 `pid:` 后退出，wine 在另一进程组。用上面
`verify-app.sh --wine ...` 的直接启动方式，或看
`/mnt/data/winer/neutron-deploy/xdg/data/neutron/logs/aftereffects-ae2027-*.log`。

### `neutron` / `mudhut` 找不到

Neutron 部署在数据盘时，必须先：

```bash
source /mnt/data/winer/neutron-deploy/env.sh
```

否则 `~/.local/bin/mudhut` 可能是一个指向旧挂载点的坏符号链接。

### `mudhut doctor` 不是 READY

按顺序查：

1. prefix 是否落在 ntfs3 / 外挂盘（最常见）；
2. 是否忘了 `source env.sh`（缺 `LD_LIBRARY_PATH`，32 位 helper 起不来）；
3. `/dev/ntsync` 是否存在（NTsync 运行时需要）。

### 界面变英文 / 中文方框

语言由安装时的 `--lang` 决定（默认跟随桌面语言）。已装好的可以重建 prefix 或改注册表，
但更稳的是重装。中文方框检查 Mud Hut 的 `cjk_fonts`（20 个）与 `font_register`（328 条）是否成功。

### 卡在 “系统兼容性报告”

那是内存提示，不是错误。点「继续处理已知问题」。如果对话框在 Wayland 下点不到，可以用
键盘 Tab + Enter，或 `claude-input`/`ydotool` 绝对坐标点击。

### GPU 用的是核显还是独显

`neutron doctor` 的 `gpu` 行会列出两个设备。AE 的合成走 DComp bridge，日志里能看到
`NVIDIA GeForce GTX 1650`。如果希望 Vulkan/GL 强制走独显，可以设置：

```bash
export VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/nvidia_icd.json
export __NV_PRIME_RENDER_OFFLOAD=1
export __GLX_VENDOR_LIBRARY_NAME=nvidia
```

代价是更耗电，混合显卡机器请自行权衡。

### 能不能不用 Neutron，直接系统 Wine？

理论上可以，但你会重新遇到 dcomp 合成、WebView2、字体替换、UCRT 转发这一整串问题。
本教程的范围就是 Neutron + Mud Hut 这条已经跑通的路径；系统 Wine 的组合未在本机验证。

---

## 边界与免责声明

- **不含 Adobe 软件本体**，也不提供任何激活/破解工具。After Effects 是商业软件，请使用
  你自己的正版订阅。文档中的登录步骤走 Adobe 官方授权流程。
- 状态是 **partial**：安装、启动、中文界面已验证；核心功能、保存导出、任务栏、长期稳定
  尚未完成验收。不要把它当作“生产可用”的承诺。
- 结论与版本强相关：Neutron beta.45、Mud Hut 0.3.13、neutron-wine 11.10-240。升级后
  字体扫描、`neutron launch` 行为都可能变化，请重跑 `neutron doctor` 与本仓库的验收脚本。
- 13 GiB 内存低于 AE 2027 的建议配置；复杂合成可能触发 OOM。需要时给 prefix 加
  systemd scope 内存上限，但不要把上限设得比实测峰值还低（本机实测空项目约 4.5 GiB）。
- 与 Adobe、Neutron、Mud Hut 项目均无隶属关系。

---

## 仓库结构

```text
.
├── README.md                     # 本文
├── docs/
│   ├── 01-install.md             # 安装步骤与日志
│   ├── 02-fonts.md               # Adobe Clean 字体问题
│   ├── 03-launch.md              # 启动器 / app_id / .desktop
│   ├── 04-verification.md        # 自动与人工验收
│   ├── 05-troubleshooting.md     # 排障手册
│   └── 06-offline-2025.md        # AE 2025 离线包安装与差异
├── scripts/
│   ├── install-aftereffects2027.sh
│   └── launch-aftereffects2027.sh
└── LICENSE
```

---

## 参考

- Neutron：<https://github.com/Nico-LaFoucate/Neutron>
- Mud Hut：<https://github.com/Nico-LaFoucate/Mud-Hut>
- neutron-wine：<https://github.com/Nico-LaFoucate/neutron-wine>
- WineHQ AppDB：<https://appdb.winehq.org>
- 同作者的 AutoCAD 2026 记录：<https://github.com/TPoemr/autocad-for-linux>

---

*最后更新：2026-12-11 · 实测机器：Arch Linux 7.3.7 / GNOME Wayland / GTX 1650*
