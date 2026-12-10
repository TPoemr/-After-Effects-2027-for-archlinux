# 排障手册

按症状查，不要逐层盲试。每条都给出“先看什么 / 怎么修 / 为什么”。

---

## 症状速查

| 症状 | 最可能的原因 | 处置 |
|---|---|---|
| `neutron`/`mudhut` command not found | 没 `source env.sh`，或数据盘未挂载 | 见 §1 |
| `mudhut doctor` 不是 READY | prefix 在 ntfs3 / 缺 ntsync / 缺 32 位库 | 见 §2 |
| 安装卡在 `prereqs: prefix init` | 文件系统 / env / ntsync | 见 §2 |
| `font-replacements` PROBLEM | Adobe Clean 未注册 | 见 §3 / `02-fonts.md` |
| 启动后进程消失、无窗口 | 被 dialogs 阻塞、GPU、或误杀 | 见 §4 |
| 自动采样说“进程未存活” | `neutron launch` detach | 见 §5 |
| 窗口没有三按钮 | 自绘标题栏 / vdesk 冲突 | 见 §6 |
| 任务栏图标分裂 / 空白 | app_id 三处不一致 | 见 §7 |
| 界面英文 / 中文方框 | locale / CJK 字体 | 见 §8 |
| 内存警告对话框 | 13 GiB < AE 最低要求 16 GiB | 见 §9 |
| 登录窗口白屏 | WebView2 / mshtml 未就绪 | 见 §10 |
| GPU 跑在核显 | Vulkan 默认设备 | 见 §11 |

---

## 1. `neutron` / `mudhut` 找不到

Neutron 部署在非默认路径时，所有命令前都要：

```bash
source /mnt/data/winer/neutron-deploy/env.sh
```

验证：

```bash
command -v neutron mudhut
neutron --version
```

如果 `~/.local/bin/mudhut` 是坏符号链接：

```bash
ls -l ~/.local/bin/mudhut
# 指向旧的 /run/media/... 挂载点时，source env.sh 会优先用部署目录里的二进制
```

数据盘没挂载时，先挂载再重试。`df -h /mnt/data` 应能看到容量。

---

## 2. `mudhut doctor` 不是 READY

按输出逐项处理：

| 项 | 失败含义 | 修复 |
|---|---|---|
| `disk` | 目标盘空间不足 | 至少留 20 GB |
| `lib32` | 缺 32 位 C 库 | Arch：确认 `lib32-glibc` 等；不要手动补 syswow64 |
| `vulkan` | 缺 loader | 安装 `vulkan-icd-loader` + 驱动 |
| `accc` | Adobe 运行时组件不完整 | 重新部署 Neutron / 检查部署目录权限 |
| `wine` | 找不到 neutron-wine | 检查 `<NR>/xdg/data/neutron/runtimes/` |

### 卡在 `prereqs: prefix init`

排查顺序：

1. **prefix 是否在 ntfs3 / exFAT / 外挂盘**——这是最常见原因。换到 ext4 的 `$HOME` 下。
2. **是否忘了 `source env.sh`**——缺 `LD_LIBRARY_PATH` 时 32 位 helper 起不来。
3. **`/dev/ntsync` 是否存在**——`ls -l /dev/ntsync`；内核太旧时升级或换非 NTsync 运行时。

---

## 3. 字体替换报错

见 `02-fonts.md`。快速检查：

```bash
P="$HOME/.local/share/neutron/prefixes/ae2027"
ls "$P/drive_c/windows/Fonts" | grep -i adobeclean
neutron doctor --prefix "$P" | grep -i font
```

如果文件在但 doctor 仍报错，跑：

```bash
neutron fonts repair --prefix "$P"
```

仍不行就检查 `system.reg` 里是否有 `AdobeClean` 的注册项。

---

## 4. 启动后进程消失

先区分“应用自己退出”和“被外部杀掉”。

### 看 session log

```bash
ls -t /mnt/data/winer/neutron-deploy/xdg/data/neutron/logs/aftereffects-ae2027-*.log | head -1
tail -80 <那个文件>
```

关注：

- `Unhandled exception` / `winedbg`：Wine 层崩溃；
- `surface has no xdg role yet` + 某 hwnd 一直 HOLDING：Wayland 角色问题；
- 最后一行是 #32770 对话框：应用在等你点按钮。

### 看 AE 自己的日志

```text
<P>/drive_c/users/<你>/AppData/Roaming/Adobe/After Effects/Logs/UXPLogs_*.log
<P>/drive_c/users/<你>/AppData/Roaming/Adobe/After Effects/27.0/Plugin Loading.log
<P>/drive_c/users/<你>/AppData/Local/Temp/CEP12-AEFT.log
```

### 看是否 OOM

```bash
journalctl --since '10 min ago' | grep -i -E 'oom|killed process'
free -h
```

AE 空项目约 4.5 GiB；复杂合成会更高。13 GiB 机器要留意。

---

## 5. 自动采样误判“进程未存活”

原因：`neutron launch` 把 wine 放到另一个进程组后父进程退出。

修复：用 `04-verification.md` 里的直接 wine 命令，或者看 session log 确认进程实际在跑：

```bash
pgrep -af AfterFX
ps -eo pid,rss,args | grep -i afterfx
```

---

## 6. 窗口没有三按钮 / 点了没反应

先确认有没有套虚拟桌面：

- 启动器里不应出现 `wine explorer /desktop=...`；
- 如果有，去掉，重新用 `neutron launch`。

如果仍有问题：

```bash
# 看窗口角色与焦点日志
grep -E 'neutron-(rolegate|ownerhint|wlsetfg|wlkillfg)' <session log> | tail -40
```

AE 的登录窗口是独立 toplevel（`neutron-ownerhint: stays a toplevel ... taskbar rule`），
这是预期行为。

---

## 7. 任务栏图标分裂 / 空白

三处必须一致：

```bash
grep -E 'StartupWMClass|Icon|Name=' ~/.local/share/applications/neutron-aftereffects-ae2027.desktop
cat ~/.local/bin/after-effects-2027 | grep NEUTRON_WAYLAND_APP_ID
```

期望：

```text
StartupWMClass=neutron-aftereffects-ae2027
Icon=neutron-aftereffects-ae2027   # 有图标后
NEUTRON_WAYLAND_APP_ID=neutron-aftereffects-ae2027
```

刷新：

```bash
update-desktop-database ~/.local/share/applications
gtk-update-icon-cache -f -t ~/.local/share/icons/hicolor || true
```

---

## 8. 界面英文 / 中文方框

- 语言在安装时由 `--lang` 决定。默认跟随桌面语言；本机是 `zh_CN`。
- 已装好再改语言，最稳的是重建 prefix 重装。
- 中文方框检查 Mud Hut 的字体步骤：

```bash
mudhut inventory --prefix "$P"
# 看 provision 日志里的 cjk_fonts / font_register / ms_core_fonts
neutron doctor --prefix "$P" | grep -i font
```

`cjk_fonts` 应为 20，`font_register` 应为 328 左右，`ms-core-fonts` 应 6/6。

---

## 9. 内存警告

对话框：

```text
系统兼容性报告
属性: memory
您的系统 RAM 未达到最低要求...
```

这是 AE 自己的检测，不是 Wine 错误。点「继续处理已知问题」。

如果 Wayland 下点不到，用键盘 Tab 切换焦点 + Enter，或用 ydotool 绝对坐标点击。

想限制内存可以加 systemd scope，但不要把上限设得比实测峰值低：

```bash
systemd-run --user --scope -p MemoryHigh=8G -p MemoryMax=10G -p MemorySwapMax=0 \
  ~/.local/bin/after-effects-2027
```

（数值只是示例；本机空项目约 4.5 GiB。）

---

## 10. 登录窗口白屏

AE 的登录页依赖 WebView2 / mshtml。检查：

```bash
neutron doctor --prefix "$P" | grep -E 'webview2|browser-engine|mshtml'
```

期望：

```text
ok webview2 154.0.4258.62
ok browser-engine Wine's browser engine registered
```

如果是白框：

1. 确认 prefix 的 `webview2` 目录存在；
2. 重跑 `neutron prefix provision`（不要手工 `wineboot -u`）；
3. 仍不行时用宿主浏览器打开登录页只能查看，**不能完成**需要自定义协议（如 `clic://`）的
   授权流程；AE 2027 的登录窗口本身是可输入的 WebView2，优先在应用内完成。

---

## 11. GPU：核显还是独显

```bash
neutron doctor --prefix "$P" | grep gpu
vulkaninfo --summary | head -30
```

Neutron 默认可能把核显列为 Vulkan 默认设备。AE 的 DComp 合成日志里能看到实际设备：

```text
bridge device ... on adapter L"NVIDIA GeForce GTX 1650"
```

想强制独显（更耗电）：

```bash
export VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/nvidia_icd.json
export __NV_PRIME_RENDER_OFFLOAD=1
export __GLX_VENDOR_LIBRARY_NAME=nvidia
```

不要设置 `MESA_LOADER_DRIVER_OVERRIDE`，让 Mesa 自己选驱动。

---

## 12. 虚拟桌面黑屏

如果你按旧教程加了 `wine explorer /desktop=AE,1792x1120`：

- 去掉；
- 新 Neutron 的 Wayland 驱动已经能给出真实标题栏；
- 同类应用（AutoCAD 2026）实测虚拟桌面黑屏、无 Ribbon。

---

## 13. 数据盘未挂载

启动器会直接报错退出（exit 3）。手动检查：

```bash
mount | grep /mnt/data
ls /mnt/data/winer/neutron-deploy/env.sh
```

挂载后重新启动即可。prefix 在 `$HOME`，不依赖数据盘；依赖数据盘的是 Neutron 运行时。

---

## 14. 收集诊断信息

反馈问题前，至少附上：

```bash
neutron --version
mudhut --version
neutron doctor --prefix "$P"
mudhut inventory --prefix "$P"
ls -t <NR>/xdg/data/neutron/logs/aftereffects-ae2027-*.log | head -1
tail -100 <session log>
free -h
```

以及 `04-verification.md` 的自动项结果。
