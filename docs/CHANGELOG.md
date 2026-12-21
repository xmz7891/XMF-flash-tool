## v0.8.4

### 修复
- **所有「浏览 / 选择」打不开 Windows 文件夹**：文件/文件夹选择改为 C++ 原生 `IFileOpenDialog`（父窗口绑定当前 XMF 窗口），不再依赖 `QtQuick.Dialogs` / QML 弹窗生命周期；刷机台、MiFlash、固件库、工具表单、设置等所有路径统一生效；若用户取消返回空
- 工具库分类补上「晶晨 Amlogic」：`amlogic.image.info/extract/pack/update` 从“固件 & 镜像”移入，共 7 个工具

### 晶晨 Amlogic
- 烧录 SoC 选择改为「代号 — 型号」：`gxl — S905X / S905D / S905L / S905W`、`axg — A113X / A113D`、`txlx — T962 / T968`、`g12a — S905X2 / S905Y2 / S905D2`、`m8 — S802 / S812`；传给 `update.exe` 的仍是代号
- 新增 **晶晨三码读取 / 修改（ADB）**：通过 `/sys/class/unifykeys` 读取/写入 `usid`(STBID)、`mac`、`deviceid`(SN)；写入要求勾选确认、校验 MAC/字符集，失败时尝试 `su -c` 并回读
- 新增 **Amlogic 分区备份**：调用 `update.exe mread store <分区> normal <大小> <文件>`，用于 Loader / WorldCup 模式备份分区
- 说明：`update.exe` 不同版本命令差异大；本版保留原来 `--img/--soc/--parts` 烧写参数，备份用经典 `mread store`，失败时日志会带退出码

### 瑞芯微 / 海思 / 其它厂商（外部工具入口）
- 「官方工具」页新增外部厂商工具入口（不随包分发，需自行从官方渠道获取）：
  - 瑞芯微：`RKDevInfoWriteTool / SN_Write_Tool`、`SDDiskTool`、`DDR_UserTool`、`rkDumper`
  - 海思：`HiTool`
  - 其它：`balenaEtcher`、`MStarBinTool-GUI`、`NeoProgrammer`、`WinHex`、`PuTTY`、`ESP32 Flash Download Tool`
- 每个入口显示「需自行准备 / 已就绪」：放到 `data/thirdparty/<目录>/` 对应 exe 后点「重新扫描」即可「启动」；有官方下载页的提供「下载」按钮，目录内附 `README.txt` 说明
- 瑞芯微 Loader 模式分区/分区表备份仍可用内置 RK 工作台；`rkDumper` 作为外部补充

### 晨星 MStar（本版新增内置）
- 工具库新增「晨星 MStar」分类：
  - **MStar 固件解析**：读取 16 KiB 头部脚本，列出 `mmc write.p / write.boot / unlzo / sparse_write` 等数据块
  - **MStar bin 解包**：按脚本偏移导出分区 `img`（`unlzo` 用内置 lzop 解压；`sparse_write` 分块保留；保存 `~header_script.sh`）
  - **MStar bin 打包**：用原始 `.bin` 布局模板 + 解包目录里修改后的 `img` 重建固件；自动重排偏移、改写 `filepartload`/`mmc` 参数，`unlzo` 分区用内置 lzop 重新压缩
- 说明：只重建脚本偏移与数据块，**不实现签名/CRC 算法**；`sparse_write` 需保持 sparse 分块格式；`unlzo.continue` 分块单独保存与重新压缩；脚本超过 16 KiB 会报错。用合成 MStar 脚本 bin 验证了解包、改 `boot.img` 尺寸后重打包、偏移和大小改写；未用真实 `MstarUpgrade.bin` 验证

### ADB IP 扫描 / 通用分区备份（本版新增内置）
- **ADB IP 段扫描**：`adb.scan`，并行扫描 `192.168.x.1-254` 的 5555（可改端口），列出候选 IP:端口；本机 127.0.0.1:5037 实测能扫到；扫描只探测端口，不自动连接
- **ADB 通用分区备份**：`adb.backup.partitions`，自动枚举 `/dev/block/by-name`（也可自定义 `boot,system,vendor`），逐分区 `su` + `dd` 到 `/data/local/tmp` 再 `adb pull` 到电脑；默认跳过 `userdata/cache/metadata`，可勾选包含；需要 root；未在真机上执行完整备份

### 闪存 / BIOS / ESP32（本版新增内置）
- **Hex 查看 / Hex 修改**（WinHex 常用能力替代）：按偏移查看 bin/BIOS/路由器/摄像头固件的十六进制 + ASCII；按偏移替换字节，不改文件大小；原地修改自动备份 `.bak`，也可输出新文件
- **ESP32 固件合并（整包）**：bootloader + 分区表 + app 合并为整包（ESP32/S2 bootloader @0x1000，S3/C3 @0x0，分区表 0x8000，app 0x10000，空余填 0xFF）
- 仍为外部工具：**NeoProgrammer**（CH341A 等硬件编程器读写，需要硬件协议，本版未内置）、**ESP32 串口烧录**（用 ESP32 Flash Download Tool / esptool，本版只内置整包合并）

### 暂未内置
- 国科 / 中兴：目前没有稳定通用的 USB 线刷方案，通常走 TTL；已提供 PuTTY 串口入口
- NeoProgrammer 的硬件编程器读写、ESP32 串口下载、WinHex 的完整磁盘编辑未内置（已提供外部入口或轻量替代）

## v0.8.3

- 修复 **刷机台分区列表点击后弹回顶部、双击无法选择镜像**：
  - 选中/写文件不再整体替换 `ListView` 模型；改为原地更新 + `rowsRevision`，滚动位置保持，双击不再因 delegate 重建而失效
  - 行内「选择…」增加独立点击区域；单击即可打开镜像选择器，选中文件后自动勾选该分区
  - 列表文案改为「点击『选择…』或双击」
- 修复 **点击分区左侧勾选框不亮**：行对象改为原地修改，并让勾选/文件显示按 `id` 从源 `rows` 读取；之前 `filteredRows`/`modelData` 持有旧对象，顶部计数会变但方框和文件名不刷新
- 文件/文件夹选择改为 **Windows 原生资源管理器对话框**（`QtQuick.Dialogs.FileDialog` / `FolderDialog`），不再使用自绘选择器；资源管理器能记住上次目录、支持地址栏/文件名输入
- 保留 `AppFileDialog` / `AppFolderDialog` 组件名，调用方无需改动
- 修复 **分区表行内操作被整行点击区挡住**：`ModePartitionTable` 的整行 MouseArea 移到内容行下方，QCOM/SP Flash 等页面的「选择文件 / 刷写」操作恢复可点；并暴露 `partitions` 属性
- 修复 **检查更新一直显示“无法检查更新”**：
  - 不再依赖会 403/限流的 `api.github.com`；改用 `https://github.com/xmz7891/XMF-flash-tool/releases/latest` 重定向并解析最终 tag
  - 启用系统代理（`QNetworkProxyFactory::setUseSystemConfiguration(true)`）；失败时记录原因
  - 旧逻辑在 API 403/限流/被墙时一律显示失败；现在用公开 Release 页面即可判断版本
- 测试基线仍为 44 个测试类，516 通过，0 失败，1 跳过（需联网）；另用模拟 Fastboot 设备实测了 30 行分区列表的滚动、选中、选择镜像弹窗与文件对话框
- 修正 `TestDeviceLayer` 的 ADB 环境判断：主机连接 recovery / offline 设备时不再误判为“无 ADB 设备”而失败

## v0.8.2

- 修复 **9008 工作台点击“读取 GPT”后窗口未响应/卡死**：
  - `qedl` 启动后的 `while (!waitForFinished(4000)) {}` 是无限等待；改为 120 秒硬截止并强制结束进程（保留 qedl 默认 45 秒串口读超时，避免缩短冷启动加载）
  - 没有 9008 端口时先快速失败，不再启动 qedl / Firehose 去等待；错误直接显示“未检测到 9008 端口”
  - 9008 读取从 QML/UI 线程移到后台线程：页面保持响应，状态和日志实时刷新，完成后通过信号回填分区表
  - 读取期间提供「取消读取」；其余 9008 操作按钮禁用，且 9008 工具会检查全局读取标志，避免两个任务同时占用端口
  - 取消显示为「已取消读取」而非错误；GPT 探测单次超时由 120 秒降到 20 秒，取消最多等一次探测
  - 工作线程不直接访问 QObject：日志写入互斥缓冲，由 GUI 定时刷新；退出/异常都不会回调已销毁对象
  - Firehose 读取失败的原因现在同时显示在 GPT 卡片标题和通知里，不再只藏在折叠的日志中
  - `FlowTools` / `QcomTools` 在启动 qedl 前同样检查端口；qedl 工具增加 5 分钟总超时
  - 9008 枚举对非标准 VID/PID 但描述为 QDLoader/9008 的设备做兜底，避免页面显示已连接但读取时报“未检测到 9008 端口”
- 865 引导提示：**红米 K30S 至尊纪念版 / K30 Pro 等 LPDDR5 机型应使用「865全系(DDR5)」引导**；选择 DDR4 引导时在引导选择器里给出警告，读取失败时在错误信息里提示切换 DDR5
- 避免 qedl 可执行文件写死开发机路径，支持 `XMF_QEDL_EXE` 覆盖
- 新增 Qedl 进程超时 / 缺失可执行文件测试；测试基线：44 个测试类，516 通过，0 失败，1 跳过（需联网）

## v0.8.1

- 修复 Qualcomm Firehose `<read>` 只返回 `<response value="ACK" rawmode="true" />`（不带 `<data>`）时读取卡在“未收到 ACK”的问题；同时兼容 `<data>` 包装和 ACK 与 raw payload 同包到达
- Firehose 读取不再在 raw payload 中搜索 `</data>`，避免镜像内容含 XML 结束标记时截断；支持 `<data>` 包装 ACK 跨多次读取
- gzip 支持多成员拼接并拒绝尾部垃圾；LZ4 modern frame 截断时明确报错
- 便携包 / Arch 包补发 zlib 与 LZ4 许可证文本
- 修复 Firehose 读取测试与真实协议不一致的问题：`num_partition_sectors` 属性、`drainInput` 与预置 mock 回复冲突、QCOM 双 GPT 探测（4096/512）脚本
- 重写全志 FEL 测试的 AWUS 应答脚本，按当前 AWUC 请求 + FEL_VERSION 顺序响应；修正版本包 fixture
- 修正固件工具测试的 ID 白名单（amlogic / packets / oplus 也属于 firmware 分类）
- 压缩/校验改用 GitHub 上游稳定实现：
  - zlib 1.3.1（DEFLATE / gzip / CRC32 / Adler32），替换自写 DEFLATE 解码器与校验表
  - LZ4 1.10.0（block / modern frame），替换自写 LZ4 block 编解码、modern frame 与 xxHash32；legacy frame 保留薄封装
  - LZO1X / lzop 保留自写实现（上游 LZO 为 GPL，本项目为 MIT）
- 新增 Samsung PIT 解析单元测试（此前完全无测试）
- 测试基线：43 个测试类，512 通过，0 失败，1 跳过（需联网的测试）

## v0.8.0

- UI 重构：工具库从三列卡片改为高密度列表，分类栏保留
- 安卓工具改为分组标签 + 高密度列表，移除彩色卡片和硬编码颜色
- 全局主题收紧：面板 4px / 控件 3px 圆角、单一琥珀主色、去玻璃和发光、去 hover 缩放
- 页面标题、按钮、面板头、侧栏统一到桌面工具风格
- 修复浅色模式侧栏仍为深色的问题
- 工具数量仍为 259，刷机流程、页面入口和按钮语义保持不变
- 工具库 / 安卓列表支持键盘焦点、上下选择和 Enter 打开
- 1180×760 工作台第二轮：SP Flash / MiFlash / SPD 右侧列可滚动，修复模式选项与 BROM 状态截断

## v0.7.3

- MTK Client 页面增加实时运行日志，任务不再无反馈
- 增加串口选项（COMx / DETECT），支持使用 MTK 串口驱动而不是 UsbDk
- platform-tools 替换为完整 Google Platform Tools（adb / fastboot / etc1tool / mke2fs / sqlite3 等）
- 增加 data/drivers/README，说明仅分发可再分发驱动
- 保留 0.7.2 的 MTKClient 超时与空驱动目录清理

## v0.7.2

- MTKClient 增加 120 秒无输出超时和 45 分钟总超时，避免读取分区表永久停在 0%
- 超时提示明确指向 BROM/PreLoader 模式、UsbDk 和 MTK 串口驱动
- 移除 data/drivers 下空的平台驱动占位目录
- README 明确 full 包只包含可再分发的 Google/NVIDIA/Qualcomm 驱动
- README 明确内置 platform-tools 仅 adb/fastboot

## v0.7.1

- 修复文件/文件夹选择器打开后无法关闭的问题
- 选择器改为挂到窗口 Overlay，避免被页面裁剪或遮挡
- 关闭按钮恢复为只响应自身区域，支持 Esc 关闭
- MTKClient 工作台沿用原有功能

## v0.7.0

- 新增 MTK Client 深刷工作台：BROM / DA、无需 scatter、直接读取 GPT / PMT
- 内置 MTKClient 源码与 Windows Python 依赖，支持全量备份、单分区读写擦除、整目录刷入
- 支持指定 Preloader / DA Loader，覆盖 V6 等新芯片
- SP Flash 保留为 scatter 旧流程兼容入口
- 新增 8 个 `mtk.client.*` 工具
- 工具总数 259

## v0.6.0

- 新增实验性 Linux / libusb USB 后端（枚举、bulk 读写、control transfer）
- 新增 Arch Linux PKGBUILD、desktop entry 与 udev 规则
- Linux 下补充 udev / 权限错误提示
- Windows WinUSB 路径保持不变
- 合并 PR #7；Linux 构建与真机刷机仍需验证

## v0.5.3

- 修复 SP Flash 工作台：加载 scatter 后点击「下载」误报「请先填写固件目录」
- `mtk.flow.flash` 的固件目录为空时自动使用 scatter 所在目录
- SP Flash 的「仅刷选定分区」现在会传递实际勾选的分区
- 「分区读回」「内存测试」不再误落到刷写流水线
- 新增 scatter 目录回退回归测试

## v0.5.2

- 全志 FEL：A133 的 FEL_VERSION 状态字可能为 `0xFFFF`，不再把它误判为握手失败
- 版本包仍严格校验 `AWUSBFEX`；只有状态字非零时继续并记录警告
- 新增 `0xFFFF` 状态回归测试
- 多语言安装包与英文 README 同步进入发布包

## v0.5.1

- 修复全志 FEL A133 握手：`AWUSBFEX` 版本包以 `AWUS` 开头，旧代码误判为 ACK 丢弃
- FEL_VERSION 严格按 sunxi-tools 顺序执行：write request → ACK → read(32) → data → ACK → status
- 增加 ACK 与版本数据混合包的回归测试（13B ACK / 32B AWUSBFEX / 45B 混合）
- 握手失败提示明确要求断开设备 DC 电源，而不是只拔 USB

## v0.5.0

- 新增安卓工具独立入口：左侧“安卓”，卡片式 Root / ADB / Fastboot / 应用 / 投屏 / TWRP / 备份
- 工具库改为卡片网格 + 左侧分类栏
- 9008 Loader 改为刷机匣式选择器：厂商 → 系列 → 机型，自动填入 Loader / 存储类型 / 授权方案
- 本地引导文件可自由修改存储类型与授权方案；资源包机型自动锁定
- 新增欧加刷写工作台、ROM 资源中心、EDL 维护预设、GKI / AVB、多线程下载、OEM 策略、OCDT、TWRP
- 移除左侧“引导”“模式”入口
- 顶栏菜单统一暗色圆角样式
- 修复菜单圆角被 Theme 小数值压平的问题
- 工具总数 251

## v0.4.0

- Qualcomm 9008 真机链路修复：识别 eMMC 512 / UFS 4096，自动探测 GPT 扇区并修正读写
- 内置开源 qedl 后端（baiyao105/qedl-rs），进入 9008 后自动上传 Sahara loader
- 修复 Firehose read 的 ACK/原始数据分包，分区读取不再写入 XML ACK 或全零
- 分区恢复写入改为 4096 字节分块，恢复后 SHA256 可校验通过
- 新增 9008 工作台：GPT、LUN 分组、XML 加载/生成、镜像目录匹配、备份/恢复/擦除/重启
- 新增 Amlogic 平台识别、USB Burning 工作台、镜像解析/解包/重打包、update.exe 后端与 Zadig
- 新增 qedl GPT / dump 工具
- 全局字体按窗口缩放，页面菜单动画、底部裁切和模式页自适应修复
- 版本号更新为 0.4.0

## v0.3.1

- 修复全志 FEL 在 A133 等设备上的握手超时
- 补全 32 字节 AWUC USB 请求头与 16 字节 FEL 请求
- 修正 FEL_READ / FEL_WRITE / FEL_EXEC 命令码与字段顺序
- 独立消费 13 字节 AWUS ACK 和 8 字节 FEL status
- 修正 AWUSBFEX 的 SoC ID / 协议版本解析，新增 A133
- FEL 失败后提示断电重启设备

- 新增 Qualcomm 9008 串口（COM）传输，兼容 QDLoader 串口驱动绑定

## v0.3.0

- 官方工具改为独立窗口启动，不再内嵌
- 修复免费声明期间原生子窗口覆盖/阻塞界面的问题
- 默认窗口化并修复旧的 1920x1080 全屏尺寸缓存
- Release 构建改为 Windows GUI 子系统，无控制台窗口
- 页面异步加载并缓存工具列表，降低切页延迟
- 新增 GitHub 最新版本自动检查；查询失败提供 Release 入口
- 清理并禁止打包私有 bug 扫描器/报告

## v0.21

- 新增 4 个文件解析工具：Qualcomm MBN/ELF、Oplus Digest、MTK Legacy PMT/MPT、Samsung PIT
- 新增 Samsung 工具分类
- 修复刷机台预检弹窗“继续执行”按钮引用未定义 `fastbootDevices` 导致的 QML TypeError
- 工具总数 220，全部可运行

# 更新记录

## v0.2

* 修复分区表复选框无法勾选：按行唯一 id 切换，支持表头全选。
* 新增「执行前检测」：写入/擦除前检查连接、型号、序列号、工作模式、USB 端口、驱动、分区、已选分区、镜像、引导文件与权限。
* 展锐 FDL1 → FDL2 切换增加明确日志（EXEC_DATA / 重新枚举 / FDL2 通道建立）。
* 瑞芯微 RKDevTool 模式页补齐 RockUSB 读写说明与入口文案。

## v0.1.1

* 修复 QML 运行时问题：ConsolePage 空设备 combo TypeError、PacketsPage Column 锚点警告、
  GuideFilePanel 未定义 `Theme.r8`、缺失图标（stethoscope / package-open 等 8 个）。
* 修复幽灵点击区域：列表行仅 hover 的 MouseArea 不再吞掉左键；任务卡取消按钮热区放大并加 hover 反馈。
* Fastboot 分区读取复用同一次 `getvar all` 结果，避免重复查询慢速 bootloader。
* 设置页「检查更新」改为打开真实 GitHub Release 页面。
* 最小窗口（1120×720）下刷机中心底部不再被状态栏遮挡。
* 全量审计：19 个界面视图 0 QML 警告、最近日志 0 error/warning、216 工具注册表一致。

## v0.1.0（分阶段开发汇总）

### 阶段 1：框架与界面
* C++20 + Qt 6.8 工程、工具注册表、任务引擎、日志、设置、原生窗口效果。
* 桌面工具风格界面（菜单栏/工具栏/侧栏/状态栏 + 紧凑表格），浅色/深色两套中性主题。
* 单实例运行、退出保护、任务面板、日志导出、诊断报告、环境自检。

### 阶段 1.5：命令行控制台
* 新增「控制台」页面：ADB shell / Fastboot 命令直接执行、输出实时显示、常用命令快捷按钮。
* 新增 `--adb-cmd` / `--fastboot-cmd` 无界面命令入口。

### 阶段 1.6：免责声明与安装包
* 首次启动强制展示免责声明，勾选同意后方可使用，状态持久化；支持 `--accept-disclaimer` / `--preview-disclaimer`。
* 三个压缩包正名为高通 / 联发科 / 紫光展锐深度刷机引导包（DA / Loader / FDL）。
* 新增 Inno Setup 安装包，可选桌面快捷方式，支持标准卸载。

### 阶段 1.7：刷机中心模式拆分
* Fastboot / Recovery / 9008(EDL) 在刷机中心按平台独立入口，不再混为「高通刷机」一类。
* 新增 Fastboot 通用工作台、Recovery 卡刷工作台、Qualcomm 9008 深度刷机工作台。
* 新增 `adb.sideload`（Recovery 卡刷）与 `adb.waitDevice`（等待设备上线）工具。
* 内置模式页同步增加 Fastboot / Recovery / Qualcomm 9008 三个入口。

### 阶段 1.8：自动识别模式与本地/引导包引导文件
* 刷机中心自动识别设备模式并切换到对应工作台，可关闭自动切换后手动选择。
* 深度刷机支持本地选择引导文件，或从三个引导包按机型提取免授权 Loader/DA/FDL，并自动填入工具参数。

### 阶段 2：镜像与固件工具链
* payload 信息/解包/打包/增量结构分析，boot/init_boot/vendor_boot 解包与重打包，
  cpio、ramdisk 修改、super 信息/拆分/合并/扩缩容、sparse、vbmeta、GPT、ELF、
  zip 卡刷包、压缩格式转换、zstd 解压、开机 LOGO 提取与打包、哈希/偏移计算/空白块扫描等。

### 阶段 3：设备与协议
* 高通 Sahara/Firehose、MTK BROM/DA/preloader/scatter、展锐 FDL/U2S/PAC、
  瑞芯微 RockUSB、全志 FEL；ADB/Fastboot 全套工具（含 bugreport/dmesg/应用冻结卸载/APK 导出/硬件信息报告）。
* 端口枚举与刷机端口过滤、驱动检测与安装、批量任务并发调度。

### 阶段 4：引导包与固件资源
* GeekFlashPacket 解析、机型/引导文件解析（MTK DA1/DA2、QC Loader、SPRD FDL1/FDL2、Preloader）。
* 离线机型库与官方固件入口；小米固件检索/下载/OTA、文件识别/解包/校验/分包合并。
* RKFW/RKAF、IMAGEWTY（PhoenixSuit）固件容器解析与解包。

### 阶段 5：内置模式与内嵌官方工具
* MiFlash / SP Flash / SPD Flash / RKDevTool / PhoenixSuit 五个工作台。
* MiFlash 真实 Fastboot 刷写后端（tgz 解包 → 顺序刷写 → 清数据/锁 BL/重启，低电量拒绝）。
* MiFlash、SP Flash Tool、Research Download 子窗口内嵌运行（不弹独立窗口）。

### 阶段 6：真机验证与安全加固
* 真机 `d251427e`（uke）：Fastboot 92 分区读取、210 个变量备份、分区表 CSV 导出、OEM device-info、电量检测。
* 刷写前检查（分区存在/容量/SHA256/电量）、刷写三重拒绝、重启模式归一化、单实例、退出保护。
* 修复：fastboot getvar 输出走 stderr 导致的解析失败、FAILED 行被误当变量、
  18D1:D00D 被误判为 ADB、透明窗口导致内嵌工具白屏、重启模式显示标签被直接当参数。

### 已知边界
* APatch 实际修补需在 APatch 管理器中完成；本工具提供内核检查、版本识别与 kernel/ramdisk 备份。
* 移除解锁红字未实现（需机型专属 ABL 修改）；现提供只读检测与官方恢复说明。
* 加密 OZIP/OFP 容器需厂商授权解密；本工具只解包未加密的 zip 兼容包。
* 各平台写入类操作需要对应模式真机与固件，部分流程仍待真机验证。
