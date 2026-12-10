# 验收：自动项与人工项

验收分两层：脚本能判定的（依赖加载、模块数、内存、进程、窗口、app_id、退出码）和
必须人来看的（核心功能、保存导出、三按钮、语言、任务栏、长期稳定）。

**skipped ≠ pass。** Wayland 下窗口检查必然 skipped，所以最终状态通常是 `partial`。

---

## 1. 自动验收

> 本文使用配套 skill 仓库里的 `scripts/verify-app.sh`：
> <https://github.com/TPoemr/wine-pro-app-adapter>。
> 它负责启动应用、采样 RSS、统计 `import_dll` 错误与模块数、写 `baseline.json`。

### 命令

```bash
P="$HOME/.local/share/neutron/prefixes/ae2027"
NR="/mnt/data/winer/neutron-deploy"

NEUTRON_WAYLAND_APP_ID=neutron-aftereffects-ae2027 \
scripts/verify-app.sh \
  --prefix "$P" \
  --exe "$P/drive_c/Program Files/Adobe/Adobe After Effects 2027/Support Files/AfterFX.exe" \
  --env-file "$NR/env.sh" \
  --wine "$NR/xdg/data/neutron/runtimes/neutron-wine-11.10-240/bin/wine" \
  --app-id neutron-aftereffects-ae2027 \
  --samples 18 --interval 5
```

### 为什么不用 `neutron launch`

`neutron launch` 是 detach 启动：它打印 `pid:` 后父进程退出，wine 在另一个进程组。
采样脚本按启动进程组统计，会得到：

```text
A4 进程存活 : 否
A2 模块数   : 0
```

这是假阴性。直接起 wine（上面命令）才能让采样看到 AfterFX。

### 实测结果

```text
A1 import_dll 错误数 : 0
A2 模块数            : 155（90s 窗口）
A3 RSS 斜率          : 22.35 MiB/s（启动爬坡，判为无法判定）
A4 进程存活          : 是
A5 窗口已映射        : skipped（Wayland / 无 xdotool）
A6 app_id            : 1（neutron-aftereffects-ae2027）
A7 退出码            : null（被脚本终止）
判决: partial
```

### 内存曲线

采样间隔 5 秒，单位 MiB：

```text
#1   558.6
#2  2480.1
#3  3874.6
#4  4565.6
#5  4567.9
...
#14 4567.9
#15 4564.0
#16 4563.9
#17 4563.9
#18 4563.9
```

- 前 20 秒：加载 DLL、初始化 GPU、WebView2/CEX 组件，RSS 快速上升；
- 第 20–90 秒：稳定在 4564±4 MiB，没有线性增长；
- 斜率 22.35 MiB/s 是启动段拉高的，不代表泄漏。

判读：**内存稳定**，空项目驻留约 4.5 GiB。

### 已知假阴性

| 项 | 现象 | 原因 |
|---|---|---|
| A2 模块数偏低 | 20s 窗口约 99，90s 约 155 | AE 加载慢，采样窗口太短 |
| A4/A2 为 0 | 用 `neutron launch` 启动时 | detach 到另一进程组 |
| A5 skipped | Wayland | 没有 xdotool 的窗口判定 |
| A7 null | 脚本主动终止 | 不是自然退出 |

---

## 2. 人工验收清单

| # | 项 | 判据 | 本次结果 |
|---|---|---|---|
| M1 | 核心功能 | 新建合成、加图层/关键帧、预览 | 登录后待测 |
| M2 | 保存/导出 | 保存 `.aep` → 关闭 → 重开；导出媒体 | 登录后待测 |
| M3 | 窗口行为 | 三按钮可点；最大化 ↔ 还原一次生效 | 窗口可见，待点击 |
| M4 | 语言 | 中文界面，无方框 | ✅ 通过 |
| M5 | 任务栏 | 图标正确、不与其它窗口混组 | 待测 |
| M6 | 长期稳定 | 最小化恢复、多窗口、休眠唤醒 | 待测 |

M4 实测截图中的菜单：

```text
文件 编辑 合成 图层 效果 动画 视图 窗口 帮助
```

窗口标题：

```text
Adobe After Effects 2027 - 无标题项目.aep
```

### 首次启动的两个对话框

1. **系统兼容性报告**

   ```text
   属性: memory
   您的系统 RAM 未达到最低要求，性能可能会降低，
   未来版本可能要求满足此最低要求才能运行。
   ```

   本机 13 GiB，AE 2027 最低要求 16 GiB（推荐 32 GiB）。点「继续处理已知问题」。

2. **Adobe 登录**

   内嵌浏览器，可输入邮箱。激活需要用户自己的 Adobe 账号；未做任何绕过。

---

## 3. M1/M2 的建议测法

登录后，最省事的做法是用 AE 自带的脚本引擎跑一段 JSX：

```javascript
// /tmp/ae-accept.jsx
app.beginUndoGroup("accept");
var comp = app.project.items.addComp("accept-comp", 1920, 1080, 1, 5, 25);
var solid = comp.layers.addSolid([0.1, 0.2, 0.9], "bg", 1920, 1080, 1);
var text = comp.layers.addText("After Effects 2027 on Arch Linux");
text.property("Position").setValue([960, 540]);
app.endUndoGroup();
app.project.save(new File("C:/users/<你>/Documents/ae-accept.aep"));
```

运行方式：在 AE 里选 **文件 → 脚本 → 运行脚本文件**，选上面的 `.jsx`。

> AE 的 `AfterFX.exe -r script.jsx` 在 Windows 上可用，但经 `neutron launch` 传参时
> 行为不稳定；桌面自动化更稳的是在应用内运行脚本。M2 的“关闭再重开”仍建议手工确认，
> 因为项目文件里可能包含未保存的自动恢复状态。

---

## 4. 记录模板

每次升级 Neutron / Mud Hut / neutron-wine 后，重新跑一遍并记录：

```text
日期：
Neutron / MudHut / neutron-wine：
AE build：
A1 / A2 / A3 / A4 / A6：
RSS 平台值：
M1 / M2 / M3 / M4 / M5 / M6：
结论：working / partial / broken / blocked
```

只有自动项没有 fail、且人工项全部确认，才能写 `working`。本机当前是 `partial`。
