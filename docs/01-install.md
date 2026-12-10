# 安装步骤与日志

本文是 `README.md` 的展开版：从零开始，把 After Effects 2027 装进 Neutron prefix 的完整过程。
所有路径用 `<P>` 代指 prefix，用 `<NR>` 代指 Neutron 部署根目录。

---

## 1. 前置条件

| 条件 | 要求 | 检查 |
|---|---|---|
| 64 位 Linux | x86_64 | `uname -m` |
| glibc | ≥ 2.39（Neutron 要求） | `ldd --version` |
| 会话 | Wayland（Neutron 推荐） | `echo $XDG_SESSION_TYPE` |
| 文件系统 | **ext4**（不要 ntfs3） | `df -T "$HOME"` |
| 磁盘 | 至少 20 GB 空闲（prefix 约 12 GB + 缓存） | `df -h` |
| 网络 | 能访问 Adobe CDN（国内可能需要代理） | `curl -I https://cdn-ffc.oobesaas.adobe.com` |
| Vulkan | loader 存在；NVIDIA/AMD 驱动正常 | `vulkaninfo --summary` |
| NTsync | `/dev/ntsync`（内核 6.14+ 通常自带） | `ls -l /dev/ntsync` |

不需要 root，不需要安装 Creative Cloud 桌面端。

---

## 2. 部署 Neutron（如果还没有）

Neutron 的部署目录可以放在任意位置。本文假设在数据盘：

```text
<NR> = /mnt/data/winer/neutron-deploy
```

只要满足：

```bash
test -f <NR>/env.sh
<NR>/xdg/data/neutron/bin/neutron --version
```

输出类似：

```text
neutron CLI    1.0.0-beta.45
neutron-wine   11.10-240
Mud Hut        0.3.13 build 0bbda35
```

### 先 source，再执行

```bash
source <NR>/env.sh
```

`env.sh` 会设置 `PATH`、`LD_LIBRARY_PATH`、`NEUTRON_ROOT` 等。**自定义部署路径下这一步不能省**，
否则 `mudhut` 可能解析到旧的挂载点（坏符号链接），或者 32 位 helper 起不来。

---

## 3. 选择安装方式

| 方式 | 适用 | 命令 |
|---|---|---|
| `download` | 没有离线包，直接走 Adobe CDN | `mudhut install --method download --version 27 ...` |
| `offline` | 有 ESD 离线包/ISO | `mudhut install --method offline --source <目录或 iso> ...` |
| `windows` | 双系统里有现成安装 | `mudhut install --method windows --source <C:> ...` |

本文用 `download`。它仍然走 Adobe 官方的 HDPIM 安装引擎，只是把包先下载到本地再装。

### 版本选择

```bash
--version 27          # 装 27.x 里 Neutron 已测试的最新 build
--allow-unverified    # 装 Adobe 最新（可能未测试），需要自己承担风险
```

实测时：

- Neutron 测试过的最新：**27.0.0.78**
- Adobe 当时最新：27.0.1.10（未测试）

默认装 27.0.0.78。

---

## 4. 体检

```bash
PREFIX="$HOME/.local/share/neutron/prefixes/ae2027"
mudhut doctor --prefix "$PREFIX"
```

必须看到 `Host readiness: READY`。逐项含义：

```text
✓ neutron   Neutron CLI 可执行
✓ wine      neutron-wine-11.10-240
✓ tools     mudhut-tools（HDPIM host、ACCC runtime 提取器）
✓ vulkan    Vulkan loader
✓ lib32     32 位 C 库（安装引擎的 helper 需要）
✓ disk      按目标盘计算剩余空间
✓ accc      Adobe Creative Cloud 运行时组件（6.11.0.478.6）
```

常见不 READY 的原因见 `05-troubleshooting.md`。

---

## 5. 安装

先做零风险的 dry-run：

```bash
mudhut install --method download --version 27 \
  --prefix "$PREFIX" aftereffects --dry-run
```

输出会告诉你：

```text
installing 27.0.0.78, the newest build Neutron has tested
install language: zh_CN (the desktop language)
6 dependencies: COMP, CORG, ACR, CCXP, VC14win64, UAM
(dry run) would download 4 package(s) (2.86 GiB) + deps
```

确认无误后正式安装：

```bash
mudhut install --method download --version 27 \
  --prefix "$PREFIX" aftereffects
```

### 阶段说明

| 阶段 | 内容 | 实测耗时 |
|---|---|---|
| resolve | 产品 feed、manifest、依赖 feed | 约 30 秒 |
| download | 4 个包 + 6 个依赖，边下边校验 | 约 4 分钟 |
| prereqs | prefix 初始化、Win11 spoof、VC++/UCRT/GDI+/字体 | 约 2 分钟 |
| seed | ACC 运行时（HDBox/HDPIM + ESD 引擎） | 约 30 秒 |
| install | HDPIM 解密安装（20 个 task） | 约 2.5 分钟 |
| verify | 校验解密后的二进制 | 数秒 |
| provision | Neutron 写 override、字体、WebView2、桌面条目 | 1–2 分钟 |

总计约 7 分钟（100 Mbps 左右网络）。

### provision 做了什么

这一步等价于手工跑一长串 winetricks + 注册表 + 文件复制，但由 Mud Hut 的账本统一管理：

```text
microsoft   VC++/UCRT：12 个 override、18 个 DLL，
            restored_wine_builtins: msvcp140_2.dll / vcruntime140_1.dll
natives     d3d8~d3d12、dxgi、nvapi/nvcuda/nvencode/nvoptix、ucrtbase，共 23 个 override
fonts       16 个 + 20 个 CJK，328 条字体注册
webview2    154.0.4258.62
mono_gecko  Mono 11.1.0 + Gecko 2.47.4（32/64 位）
mshtml      注册 Wine 浏览器引擎
theme       26 个键（ClearType、UI 字体）
dxvk_conf   全局 + 按应用的 DXVK 配置
desktop     图标、MIME（aep/aepx/aet）
programs    Start Menu 里的程序（含 AE 自带的 Maxon Cinema 4D 2026）
```

> **不要再叠加** `install-ucrt-fwd.sh`、`fix-dll-case.sh` 之类的手工补丁。
> Mud Hut 已经写了自己的账本，重复操作会让两边冲突。

---

## 6. 安装结果

```bash
mudhut inventory --prefix "$PREFIX"
```

```text
prefix: /home/<你>/.local/share/neutron/prefixes/ae2027
aftereffects     Adobe After Effects 2027     27.0.0.78     installed by Adobe's installer
```

可执行文件：

```text
<P>/drive_c/Program Files/Adobe/Adobe After Effects 2027/Support Files/AfterFX.exe
```

prefix 大小约 12 GB。下载缓存默认在成功后删除；想保留加 `--keep-download`。

---

## 7. 装完立即做

1. **补 Adobe Clean 字体**（见 `02-fonts.md`）。不做的话 `neutron doctor` 会一直报
   `font-replacements`，Adobe 系应用有启动死锁风险。
2. 跑 `neutron doctor --prefix "$PREFIX"`，确认全部 ok。
3. 生成启动器与 `.desktop`（见 `03-launch.md`），或直接用仓库脚本。
4. 跑自动验收（见 `04-verification.md`）。

---

## 8. 卸载与回滚

### 只删应用

```bash
mudhut uninstall --prefix "$PREFIX" aftereffects
```

### 整个 prefix

确认没有 AE 进程后：

```bash
neutron teardown --prefix "$PREFIX"
rm -rf "$PREFIX"      # 这是你自己建的 prefix，确认路径后再删
```

> 不要用 `wineboot -u` 回滚 Neutron prefix——它会把 patched natives 还原，图形栈退回原状。

### 快照

Mud Hut 在 `update` 前会自动快照：

```bash
mudhut snapshots --prefix "$PREFIX"
mudhut rollback --prefix "$PREFIX" [--app aftereffects]
```

---

## 9. 升级

```bash
mudhut check-updates --prefix "$PREFIX"
mudhut update --prefix "$PREFIX" aftereffects --dry-run
mudhut update --prefix "$PREFIX" aftereffects
```

同一 prefix 里的 Adobe 应用必须先全部关闭。升级后重跑 `neutron doctor` 与
`04-verification.md` 的验收，字体扫描行为可能随版本变化。
