<div align="center">

# XMF Flash Tool

[English](README.en.md) · 简体中文

**桌面刷机工具箱 · Windows 稳定支持 / Linux 实验性 · 259 个工具 · 6 大芯片平台**

高通 9008 / 联发科 / 紫光展锐 / 瑞芯微 / 全志 / 晶晨  
Fastboot · Recovery · EDL · Root · 镜像处理 · 固件资源

[![Release](https://img.shields.io/badge/release-v0.8.4-e8a33d?style=flat-square)](https://github.com/xmz7891/XMF-flash-tool/releases/latest)
[![Platform](https://img.shields.io/badge/platform-Windows%2010%20%2F%2011%20x64%20%7C%20Linux%20experimental-4a443b?style=flat-square)]()
[![Qt](https://img.shields.io/badge/Qt-6.8.3-41cd52?style=flat-square)](https://www.qt.io/)
[![C++](https://img.shields.io/badge/C%2B%2B-20-00599c?style=flat-square)]()
[![License](https://img.shields.io/badge/license-MIT-brightgreen?style=flat-square)](LICENSE)

[下载](https://github.com/xmz7891/XMF-flash-tool/releases/latest) ·
[问题反馈](https://github.com/xmz7891/XMF-flash-tool/issues) ·
[更新记录](docs/CHANGELOG.md) ·
[从源码构建](#从源码构建)

</div>

![XMF Flash Tool](docs/screenshots/page0-0.8.png)

---

## 0.8.4 更新

- 修复所有「浏览 / 选择」打不开 Windows 文件夹：改用 C++ 原生 `IFileOpenDialog`，绑定当前窗口
- 工具库新增「晶晨 Amlogic」分类（7 个工具）；AML 烧录 SoC 选择改为「代号 — 型号」
- 新增晶晨三码读取/修改（ADB unifykeys：STBID / MAC / SN）与 Amlogic 分区备份（update.exe mread）
- 官方工具页新增外部工具入口：瑞芯微 RKDevInfoWriteTool/SN_Write_Tool、SDDiskTool、DDR_UserTool、rkDumper；海思 HiTool；balenaEtcher、MStarBinTool-GUI、NeoProgrammer、WinHex、PuTTY、ESP32 烧录工具（需自行下载放到 `data/thirdparty/`，不随包分发）
- 工具库新增「晨星 MStar」：固件解析、bin 解包、bin 打包（脚本 + 数据块重建，不含签名/CRC）
- ADB 新增 IP 段扫描（5555 端口）与通用分区备份（root、by-name、dd + pull）
- 工具库新增「闪存 / BIOS / ESP32」：Hex 查看/修改（WinHex 轻量替代）、ESP32 整包合并
- 国科 / 中兴暂无稳定 USB 线刷方案，建议 TTL；NeoProgrammer 硬件读写、ESP32 串口烧录仍用外部工具

## 0.8.3 更新

- 修复刷机台分区列表：点击分区不再弹回顶部，双击/单击「选择…」可以选镜像，选中文件后自动勾选分区
- 修复点击分区左侧勾选框不亮、文件路径不刷新的问题
- 文件/文件夹选择改用 Windows 原生资源管理器对话框
- 修复分区表行内「选择文件 / 刷写」按钮被整行点击区挡住
- 修复“检查更新”一直失败：改用 GitHub Release 页面重定向，不再依赖会 403/限流的 API，并支持系统代理
- 测试基线：44 个测试类，516 通过，0 失败，1 跳过（需联网）

## 0.8.2 更新

- 修复 **9008 点击“读取 GPT”后程序未响应/卡死**：qedl 无限等待、无端口仍启动 qedl、Firehose 读取阻塞 UI 线程
- 9008 读取改到后台线程，状态和日志实时刷新；无端口时立即给出“未检测到 9008 端口”错误
- 修复错误被折叠日志遮住的问题：失败原因同时显示在 GPT 卡片标题和通知里
- **红米 K30S 至尊纪念版 / K30 Pro 等 LPDDR5 机型**：请选择「865全系(DDR5)」引导；DDR4 引导只用于 LPDDR4X 机型，选错会导致 9008 无响应
- 测试基线：44 个测试类，516 通过，0 失败，1 跳过（需联网）

## 0.8.1 更新

- 修复 **Qualcomm 9008 读取分区时卡在“未收到 ACK”**：Firehose `<read>` 的 ACK 通常只有 `<response value="ACK" rawmode="true" />`，不再强制要求 ACK 内出现 `<data>`
- 兼容 ACK 与 raw payload 同包到达、`<data>` 包装 ACK 两种设备行为
- 压缩/校验替换为 GitHub 上游稳定实现：zlib 1.3.1（DEFLATE / gzip / CRC32 / Adler32）与 LZ4 1.10.0（block / modern frame）
- 修正 QCOM / 全志 FEL / 固件工具的过期测试脚本，新增 Samsung PIT 解析测试
- 测试基线：43 个测试类，512 通过，0 失败，1 跳过（需联网）

## 0.8.0 更新

- 修复 **全志 A133 FEL 握手**：`AWUSBFEX` 被误判为 `AWUS` ACK 导致 32B 版本包被丢弃
- FEL_VERSION 严格按 sunxi-tools 顺序执行，并完整消费 trailing ACK / status
- 新增 FEL 45B 混合包与降级包回归测试
- Android 工具独立入口，工具库与安卓工具改为卡片式
- 9008 引导选择器支持厂商 → 系列 → 机型，自动填入 Loader / 存储类型 / 授权方案
- 新增欧加刷写、ROM 资源中心、EDL 维护、GKI/AVB、多线程下载、OCDT、TWRP 工作台

完整记录见 [docs/CHANGELOG.md](docs/CHANGELOG.md)。

## 平台支持

| 平台 | 模式 | 主要能力 |
| --- | --- | --- |
| Qualcomm | 9008 / EDL | Sahara、Firehose、自动存储检测、GPT、备份/恢复、qedl 引导 |
| MediaTek | BROM / DA | MTK Client（BROM/DA、无需 scatter、GPT/PMT）、SP Flash 兼容 |
| Unisoc | U2S / FDL | FDL1/FDL2、PAC、分区读写 |
| Rockchip | MaskROM / Loader | RockUSB、RKFW/RKAF、分区读写 |
| Allwinner | FEL | FEL 握手、内存读写、执行、A133 修复 |
| Amlogic | USB Burning | WorldCup / ADNL、`.img` 解析/解包/重打包、update.exe |
| 通用 | Fastboot / Recovery / ADB | 分区刷写、sideload、应用管理、文件传输、Root |

### 界面 0.8

0.8 对界面做了克制化重构，**刷机流程、页面入口和按钮语义不变**：

- 工具库 / 安卓工具从三列卡片改为高密度列表
- 面板圆角统一到 4px、控件 3px，单一琥珀主色，去掉玻璃和发光
- 页面标题、面板标题、按钮、侧栏统一为桌面工具风格
- 浅色模式侧栏不再固定深色
- MTK Client 页有实时日志
- 工具库 / 安卓列表支持键盘上下选择、Enter 打开，行焦点有琥珀描边
- 1180×760 工作台第二轮：SP Flash / MiFlash / SPD 右侧改为可滚动列，修复模式说明和 BROM 状态被截断
- 审计：`docs/UI_AUDIT_0.8.md`

## 主要功能

### 9008 深度刷机

- 自动检测 eMMC / UFS / SPI / NVMe 与 512 / 4096 字节 GPT
- 冷启动自动用 qedl 上传 Sahara loader
- GPT 分区表、LUN、备份 / 恢复 / 读取 / 写入 / 擦除 / 校验
- 引导库：厂商 → 系列 → 机型，自动填入 Loader、存储类型、授权方案
- 也支持本地 `.mbn / .elf / .bin / .devprg`

### MTK Client 深刷

- 外部 MTKClient 后端，BROM / DA 流程，不依赖 scatter
- 直接从设备读取 GPT / PMT，适合新式 MTK 芯片
- 备份全部、单分区读/写/擦除、整目录刷入
- 支持指定 Preloader / DA Loader，覆盖 V6 等需要手动 DA 的机型
- 需要 Python 3.9+、UsbDk 与 MTK 串口驱动；完整包内置 MTKClient 和 Python 依赖

### 安卓工具

- Root / Magisk / KernelSU / APatch
- ADB：Shell、文件、无线调试、应用冻结/卸载、APK 提取、bugreport
- Fastboot：分区、解锁、槽位、OEM 命令
- scrcpy 参数投屏：分辨率、帧率、码率、标题、虚拟按键
- TWRP：分区读取 / 备份 / 恢复 / 擦除
- 相册 / 视频 / 通讯录备份

### 欧加工作台

- OPPO / 一加 / realme 包检查
- 全量包 / 售后包 / Slot A 精简模式
- Fastboot 刷写计划与二次确认
- OTA / 降级检查
- OPLUS OCDT 分析 / 模板生成

### 镜像工具链

- payload.bin：信息 / 解包 / 打包
- boot / init_boot / vendor_boot：解包 / 重打包
- super 动态分区：拆分 / 合并 / 扩缩容
- sparse、vbmeta、GPT、ELF、cpio、RAMDISK
- GKI 解包 / 重打包
- AVB 签名（调用 avbtool）
- 固件识别 / 解包 / 校验 / 分卷合并

### 界面与体验

- 工具库、安卓工具改为卡片式布局
- 9008 引导选择器：厂商 → 系列 → 机型
- 专业工作台：欧加 / ROM / EDL / GKI / AVB / OCDT / TWRP
- 安装包与软件界面自动跟随系统语言，支持中文 / English
- 暗色圆角菜单、统一文件选择器、页面转场

### 资源与维护

- 小米 / Redmi 固件检索、下载、OTA 检查
- 通用 ROM URL 多线程分块下载
- OPPO / realme / 一加 / 魅族 / 联想官方入口
- 批量任务、多设备并行、命令控制台
- 环境自检、工具链 SHA256 校验
- 多语言：默认跟随系统，支持中文 / English，也可在设置中手动切换

## 界面

| 工具库 | 安卓工具 |
| --- | --- |
| ![tools](docs/screenshots/page2-0.8.png) | ![android](docs/screenshots/page3-0.8.png) |

| MTK Client 深刷 | 设置 |
| --- | --- |
| ![mtkclient](docs/screenshots/mtkclient-0.8.png) | ![settings](docs/screenshots/settings-0.8.png) |

## 下载

从 [Releases](https://github.com/xmz7891/XMF-flash-tool/releases/latest) 下载：

| 文件 | 说明 |
| --- | --- |
| `XMF-Flash-Tool-Setup-0.8.4.exe` | 安装包，按当前用户安装 |
| `XMF-Flash-Tool-v0.8.4-full.zip` | 完整便携版，含随包可再分发驱动、adb/fastboot、官方工具、引导包 |

> full 包含随包提供的 Google / NVIDIA / Qualcomm 驱动和官方工具；MTK / 展锐 / 瑞芯微 / 全志驱动及 UsbDk 需按厂商或 MTKClient 文档自行安装。  
> 内置 platform-tools 已替换为完整 Google Platform Tools（含 adb、fastboot、etc1tool、mke2fs 等）。  
> 安装包与软件界面默认跟随 Windows 显示语言（中文 / English）；软件内也可在设置中手动切换。  
> 首次启动需要阅读并同意免责声明。

## 驱动与依赖

- full 包只分发可再分发的驱动：Google、NVIDIA、Qualcomm；其余厂商驱动需自行准备
- MTK Client 依赖 Python 3.9+、UsbDk 和 MTK 串口驱动
- 内置 Google Platform Tools 包含 adb、fastboot、etc1tool、mke2fs、sqlite3 等；仍不是完整 Android SDK
- 厂商官方工具和引导包受各自许可限制，缺失时请使用自己的授权副本

## 快速开始

### 进入对应模式

| 模式 | 进入方式 |
| --- | --- |
| Fastboot | 关机后按住 `音量-` + `电源`（多数机型） |
| Recovery | 关机后按住 `音量+` + `电源`，或 `adb reboot recovery` |
| 9008 EDL | `adb reboot edl`、`fastboot oem edl`，或短接 / 按键进入 |
| FEL | 全志设备进入 FEL 模式后连接 USB |

### 9008 刷写

1. 打开「Qualcomm 9008」工作台
2. 点击「引导库」，选择厂商 → 系列 → 机型
3. 确认 Loader / 存储类型 / 授权方案
4. 点击「读取 GPT」
5. 勾选分区、选择镜像，执行写入或备份

本地 Loader 也可在引导选择器顶部直接选择。

## 从源码构建

### 依赖

- Windows 10 / 11 x64
- Qt 6.8.x（MinGW 13.1 64-bit）
- CMake ≥ 3.22、Ninja
- Inno Setup 6（仅安装包）

### 构建

```powershell
git clone https://github.com/xmz7891/XMF-flash-tool.git
cd XMF-flash-tool

# 按本机路径配置
$env:Qt6_DIR = "C:\Qt\6.8.3\mingw_64"
$env:PATH = "C:\Qt\6.8.3\mingw_64\bin;C:\Qt\Tools\mingw1310_64\bin;$env:PATH"

powershell -NoProfile -ExecutionPolicy Bypass -File scripts\build.ps1 -BuildType Release
```

产物：

```text
build/Release/bin/XMF.exe
```

### 测试

```powershell
# 配置 CMake 时加 -DGF_BUILD_TESTS=ON
.\build\Release\bin\xmf_tests.exe
```

### 打包

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\package.ps1 -BuildDir build\Release
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\build_installer.ps1
```

> 仓库不包含厂商驱动、官方工具和引导包；完整运行数据位于 Release 的 full 包。  
> `data/` 内的第三方文件遵循各自许可，详见 [docs/THIRD_PARTY.md](docs/THIRD_PARTY.md)。

### Arch Linux（实验性）

需要 Arch Linux 或兼容发行版，并已安装 `base-devel`。在仓库根目录执行：

```bash
cd packaging/arch
makepkg -si
```

Linux 构建使用 libusb 枚举并访问 USB bulk/control 设备，安装 udev 规则后可由当前桌面用户访问。规则覆盖已知设备 ID；其他设备型号需按其 VID/PID 补充规则。串口模式和部分厂商 Windows 工具尚不支持；此后端尚待各芯片平台真机验证。厂商工具、驱动及引导包不会随包分发。

## 命令行

```text
XMF.exe [options]

--run-tool <id>              无界面运行一个工具
--option key=value           工具参数（可重复）
--batch-tool <id>            批量运行工具
--batch-field <key>          接收文件路径的参数名
--batch-files "a;b"          分号分隔的文件列表
--batch-parallel <n>         批量并发数
--adb-cmd <command>          执行 adb shell 命令
--fastboot-cmd <args>        执行 fastboot 命令
--dump-tools                 输出全部工具 JSON
--diagnostics                导出诊断报告
--screenshot <png>           截图后退出
--screenshot-delay <ms>      截图延迟
--page <index>               打开指定页面
--flash-mode <id>            直接打开工作台
--theme dark|light           强制主题
--accept-disclaimer          同意免责声明并退出
--preview-disclaimer         强制显示免责声明
```

## 工具分类

当前共 **259 个工具**：

| 分类 | 数量 | 分类 | 数量 |
| --- | ---: | --- | ---: |
| 固件 & 镜像 | 55 | ADB / Fastboot | 39 |
| 固件资源 | 30 | 高通 9008 | 28 |
| 联发科底层 | 24 | 瑞芯微 RK | 16 |
| 全志 A 系列 | 14 | Bootloader | 11 |
| 批量 / 自动化 | 9 | 紫光展锐 | 9 |
| 账号锁 / 清除 | 9 | Root / KSU / 面具 | 7 |
| 机型旁路 / 工程 | 7 | 三星 Samsung | 1 |

## 目录结构

```text
src/
├── app/          # 主程序、控制器、工作台后端
├── core/         # 工具注册、任务、日志、设置
├── image/        # 镜像 / 固件工具链
├── qcom/ mtk/ sprd/ rk/ aw/  # 平台协议
├── device/       # ADB / Fastboot / 端口
├── flows/        # 刷写流水线
├── packets/      # 平台引导包解析
├── extras/       # Root / Bootloader / 解锁
└── firmware/     # 固件资源

qml/
├── components/   # 通用组件、菜单、文件选择器
└── pages/        # 刷机台、工具库、安卓工具、工作台

data/             # 运行数据（完整包 / 本地部署）
docs/             # 文档、截图、设计记录
installer/        # Inno Setup
scripts/          # 构建、打包、回归
```

## 验证状态

已完成：

- Release 构建
- UI 回归：11 页面 × 3 尺寸，0 失败
- FEL 单元测试：13 项全部通过
- 9008 真机：GPT 59 分区、备份 53 分区 / 1.48 GB、恢复后 SHA256 一致
- 多线程下载：与单线程 SHA256 一致

未完成真机验证：

- 欧加全量包 / 售后包实际刷写
- TWRP 分区读写
- 晶晨 USB Burning 实际烧写
- 全志 A133 修复后的硬件复测

## 安全边界

- 低电量、分区不存在、镜像超容量时拒绝刷写
- 擦除、恢复、OEM 解锁需要二次确认
- 不绕过厂商签名、账号验证或防回滚
- 不支持的分区 / 容器会明确报错，不静默跳过
- 首次启动必须同意免责声明

## 致谢

感谢 **刷机匣 GeekFlashTool** 项目组对刷机生态的整理与分享。

- 项目地址：https://gitee.com/geekflashtool
- 本项目 `data/packets` 中的高通 / 联发科（及紫光展锐）深度刷机资源包由刷机匣项目组整理发布，版权归刷机匣项目组及原作者所有
- XMF 仅对这些资源包做整合、校验和调用；如资源包内容或署名有遗漏，请通过 Issue 联系补充

## 第三方与许可

- 源码：[MIT](LICENSE)
- 第三方组件：[docs/THIRD_PARTY.md](docs/THIRD_PARTY.md)
- 参考项目：[docs/REFERENCES.md](docs/REFERENCES.md)

## 免责声明

本项目仅供学习研究与个人设备维护使用。刷机、解锁、擦除分区等操作存在数据丢失、设备损坏、保修失效风险。请确认固件与设备型号完全匹配，并在操作前备份重要数据。因使用本工具造成的损失由使用者自行承担。
