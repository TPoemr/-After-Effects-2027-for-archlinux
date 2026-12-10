# Adobe Clean 字体问题：原因与修复

这是本次安装**唯一一个必须手工处理**的问题。不修的话，`neutron doctor` 会一直红，
Adobe 系应用（Photoshop / AE）有启动死锁风险。

---

## 1. 症状

```text
$ neutron doctor --prefix ~/.local/share/neutron/prefixes/ae2027
PROBLEM  font-replacements
all 16 font replacements are present, but they point at Adobe Clean,
which is not present and registered in this prefix -- the same Photoshop
deadlock with an extra step. Repair registers what is in windows/Fonts;
no installed Adobe app in this prefix ships the family, so install one
(every Adobe app carries Adobe Clean).
```

`neutron fonts repair` 也修不好，输出：

```text
[ OK ] adobe_clean   present=False, copied=[], sources=[],
                     detail=no installed Adobe app in this prefix ships Adobe Clean yet
```

---

## 2. 背景：字体替换表是什么

Wine 的 `dwrite` / GDI 会把 Windows 常用字体映射到可用的替代字体。Neutron 的 prefix 里有一张
替换表（16 条），其中大量条目指向 **Adobe Clean**：

```text
Segoe UI        → Adobe Clean
Microsoft Sans  → Adobe Clean
...
```

Adobe 应用在启动时会向 `dwrite` 请求这些字体。如果替换目标不存在，请求返回空，
Photoshop 系会在启动阶段死锁——AE 走同一套字体栈，同样受影响。

所以问题不是“UI 不好看”，而是**启动路径上的硬依赖**。

---

## 3. 为什么 Mud Hut 没找到

AE 2027 确实自带 Adobe Clean，但位置很偏：

```text
<P>/drive_c/Program Files/Adobe/Adobe After Effects 2027/Support Files/
  com.adobe.LABOR.LearningPanel/
    panel/assets/assets/
      AdobeClean-Regular-5572ba78b2535348b51cc6ba9d9c91fd.otf
      AdobeClean-Bold-ebfd1bee21c9b58be3edc6190fe96609.otf
      AdobeClean-It-357e8747faac67cb359107b826ec8ba9.otf
      AdobeClean-Light-b94d7b86ed77076e40dab2965828141f.otf
      AdobeClean-LightIt-2ed76815b47dfcc45a01e23291e4f8bd.otf
      AdobeClean-Medium-8d951852fb1910dc003a903d20c296d9.otf
      AdobeClean-BoldIt-aca45e2ed73b49501b9a8200f08fad43.otf
```

Neutron 的扫描函数 `_adobe_clean_sources()` 有两个边界：

1. 只遍历 `Program Files/Adobe` 和 `Program Files (x86)/Adobe`；
2. **深度超过 4 层就停止**（有意跳过 CEP 扩展的网页资产）。

从 `Program Files/Adobe` 数起，AE 的字体在第 6 层：

```text
Adobe After Effects 2027       1
Support Files                  2
com.adobe.LABOR.LearningPanel  3
panel                          4   ← 扫描在这里停止
assets                         5
assets                         6   ← 字体实际位置
```

所以 `seed_adobe_clean` 返回 `present=False`。这不是安装失败，是扫描规则没覆盖 AE 的布局。

---

## 4. 字体本身是什么

用 `fc-scan` 看：

```text
AdobeClean-Regular-....otf → family: Adobe Clean | style: Regular | format: CFF
AdobeClean-Bold-....otf    → family: Adobe Clean | style: Bold    | format: CFF
```

- 家族名正确：`Adobe Clean`；
- 格式是 **CFF 轮廓的 OTF**（不是 TrueType）。

Neutron 的注册逻辑对 CFF/TrueType 都接受；部分代码路径会优先 TrueType，但只要家族
已注册，替换检查就能通过。

---

## 5. 修复步骤

```bash
P="$HOME/.local/share/neutron/prefixes/ae2027"
S="$P/drive_c/Program Files/Adobe/Adobe After Effects 2027/Support Files/com.adobe.LABOR.LearningPanel/panel/assets/assets"
F="$P/drive_c/windows/Fonts"

# 1. 复制，去掉文件名里的 32 位哈希后缀
for f in "$S"/AdobeClean-*.otf; do
    b=$(basename "$f")
    clean=$(printf '%s' "$b" | sed -E 's/-[0-9a-f]{32}\.otf$/.otf/')
    cp -n "$f" "$F/$clean"
    echo "copied $clean"
done

# 2. 注册（会扫描 windows/Fonts 下所有未注册字体）
neutron fonts repair --prefix "$P"

# 3. 复核
neutron doctor --prefix "$P"
```

### 修复后的输出

```text
fonts: GOOD -- Fonts are good: genuine Microsoft core fonts,
CoolType's default face resolves, the replacement map is intact,
all 37 font files registered

[ OK ] replacements
all 16 font replacements intact, pointing at Adobe Clean, Adobe Clean,
else Selawik, else Tahoma, Arial, ... (present and registered:
AdobeClean-Bold.otf, AdobeClean-BoldIt.otf, AdobeClean-It.otf)
```

`doctor` 的 `font-replacements` 也从 `PROBLEM` 变成 `ok`。

---

## 6. 验证清单

```bash
# 文件已就位
ls "$F" | grep -i adobeclean

# 家族名正确
fc-scan --format '%{family}\n' "$F/AdobeClean-Regular.otf"

# 注册表里有记录（Wine 的 Fonts 键）
grep -i 'AdobeClean' "$P/system.reg" | head

# doctor 全绿
neutron doctor --prefix "$P"
```

---

## 7. 边界

- 只从**你自己安装的 AE** 复制，属于本机使用，不涉及再分发。
- 如果未来 AE 版本把字体移到别处，先 `find <P>/drive_c -iname '*AdobeClean*'` 定位，
  再按同样方式复制。
- 如果 `neutron fonts repair` 后仍然报 `Adobe Clean` 缺失，检查复制后的文件名是否还带
  哈希后缀（`_is_adobe_clean_name()` 只要求名字含 `adobeclean`，但重复注册会混乱）。
- 修字体只解决启动路径；AE 的界面字体、CJK 字体由 Mud Hut 的 `cjk_fonts` /
  `font_register` 负责，不需要手工改。

---

## 8. 为什么不能只删替换表

理论上可以删掉指向 Adobe Clean 的条目，让 `dwrite` 回退到 Arial/Selawik。但：

- 这是 Neutron 运行时统一下发的替换表，删掉会和 `prefix provision` 的账本不一致；
- 下次 `neutron fonts repair` / 升级时会被写回；
- Adobe 应用的部分 UI 依赖该家族的量度，回退后界面可能错位。

补字体是更稳定、可重复的做法。
