# XMF UI 设计系统审计（0.5）

## 1. Token

### 圆角

旧 Theme 的 `r22/r20/r18...` 实际值是 `4/3/2px`，命名和视觉不一致；菜单因此看起来是直角。

现在统一为：

```text
r22 / r20  12px
r18 / r16  10px
r14 / r12   8px
r10         6px
r8 / r6     4px
pill       999px
```

菜单单独使用 12px，菜单项 8px。

### 字号

`Theme.fs()` 的下限从 8px 提高到 10px。

保留：

```text
正文 10–12
标题 13–16
页面标题 20–24
```

QML 中残留的直接 `font.pixelSize: N` 已替换为 `Theme.fs(N)`，避免窗口缩放时字号不跟。

### 间距

新增 4px 基础间距 token：

```text
s2 / s4 / s6 / s8 / s12 / s16 / s20 / s24
```

新页面优先使用 token，不再随手写 7、9、13。

## 2. 菜单

旧的 `Menu` 是 Qt Basic 默认白色，和暗色界面冲突。

现在统一使用：

- `AppMenu`
- `AppMenuItem`
- `AppMenuSeparator`

样式：

- 暗色面板
- 12px 圆角
- 1px 边框
- 琥珀色悬停
- 淡入
- 暗色分隔线

## 3. 工具库 / 安卓工具

从表格改为：

- 左侧分类栏
- 右侧卡片网格
- 卡片图标 / 名称 / 说明 / 状态
- 悬停高亮
- 搜索 + 可运行过滤

## 4. 9008 引导选择器

- 顶部独立“本地引导文件”入口
- 左侧厂商
- 中间系列 / 机型
- 右侧资源包信息
- 资源包机型锁定存储 / 授权
- 本地文件可编辑存储 / 授权
- 精简包无资源库时给出明确提示

## 5. 审计结果

已检查：

- 11 个页面 × 3 种窗口尺寸
- 0 回归失败
- 菜单暗色 / 圆角
- 工具库卡片
- 9008 页面在 980×620 下仍可用

## 6. 本轮继续修复

- 专业工作台不再固定高度，改为跟随页面高度
- 引导选择器右侧改为两列配置，降低纵向密度
- 全部 `FileDialog` / `FolderDialog` 替换为 `AppFileDialog` / `AppFolderDialog`
  - 暗色文件浏览器
  - 支持文件 / 文件夹模式
  - 覆盖在窗口 Overlay 上，不再受字段父级尺寸影响
- 页面切换统一为 220ms + 18px 位移 + 淡入淡出
- 精简包无资源库时引导选择器显示明确提示

仍需继续处理：

- 专业工作台部分 Tab 内容仍偏少，大窗口内部留白
- 引导选择器信息密度还可以继续简化
- 原生系统对话框已不再使用；路径栏仍只读

## 2026-12 tool-workspace direction (v0.8)

Purpose: an operator console for flashing and device repair. The screen should read as a
workbench: dense, flat, predictable, and quiet around the actual task. The one memorable
thing is the live console/status strip; everything else steps back.

Rules:
- Flat panels with 1px borders and one 4px panel radius; controls 3-4px; no pill cards.
- Amber is the only accent and is reserved for primary actions, selection, focus and progress.
- No hover scale, bounce, glow, glass blur or decorative gradients.
- The work surface is the largest area. Page headings are 18-20px, one line; section headers
  are 11-12px with a 1px divider.
- Use thin dividers and open rows instead of wrapping every group in an equal card.
- The tool library is a dense list with a category rail, not a grid of web cards.
- Logs, paths and IDs use monospace; long paths elide in the middle.
