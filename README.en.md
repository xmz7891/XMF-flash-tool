<div align="center">

# XMF Flash Tool

[简体中文](README.md) · English

**A desktop flashing toolbox · Windows stable / Linux experimental · 259 tools · 6 chipset platforms**

Qualcomm 9008 / MediaTek / Unisoc / Rockchip / Allwinner / Amlogic  
Fastboot · Recovery · EDL · Root · Image tooling · Firmware resources

[![Release](https://img.shields.io/badge/release-v0.8.4-e8a33d?style=flat-square)](https://github.com/xmz7891/XMF-flash-tool/releases/latest)
[![Platform](https://img.shields.io/badge/platform-Windows%2010%20%2F%2011%20x64%20%7C%20Linux%20experimental-4a443b?style=flat-square)]()
[![Qt](https://img.shields.io/badge/Qt-6.8.3-41cd52?style=flat-square)](https://www.qt.io/)
[![C++](https://img.shields.io/badge/C%2B%2B-20-00599c?style=flat-square)]()
[![License](https://img.shields.io/badge/license-MIT-brightgreen?style=flat-square)](LICENSE)

[Download](https://github.com/xmz7891/XMF-flash-tool/releases/latest) ·
[Issues](https://github.com/xmz7891/XMF-flash-tool/issues) ·
[Changelog](docs/CHANGELOG.md) ·
[Build from source](#build-from-source)

</div>

![XMF Flash Tool](docs/screenshots/en-main-0.8.png)

---

## What's new in 0.8.4

- Fixed every 浏览 / Browse button not opening the Windows folder dialog: native C++ `IFileOpenDialog` owned by the XMF window
- Tool library now has an 晶晨 Amlogic category (7 tools); AML SoC picker shows codename + model name
- Added Amlogic three-code read/write over ADB unifykeys (STBID / MAC / SN) and Amlogic partition backup via `update.exe mread`
- Official Tools page adds external vendor entries: RKDevInfoWriteTool/SN_Write_Tool, SDDiskTool, DDR_UserTool, rkDumper, HiTool, balenaEtcher, MStarBinTool-GUI, NeoProgrammer, WinHex, PuTTY, ESP32 flash tool (user-supplied under `data/thirdparty/`)
- New 晨星 MStar category: firmware info, bin unpack and bin pack (script + data blocks rebuilt; no signature/CRC handling)
- New ADB subnet scan (port 5555) and generic partition backup (root, by-name, dd + pull)
- New 闪存 / BIOS / ESP32 category: hex inspect/patch (lightweight WinHex alternative) and ESP32 merged-image builder
- Goke/ZTE have no stable generic USB flasher yet (TTL only); NeoProgrammer hardware read/write and ESP32 serial download remain external tools

## What's new in 0.8.3

- Fixed the flash-console partition list: clicking a row no longer jumps to the top; the image picker opens from 选择… or double-click; choosing a file selects the row
- Fixed row checkboxes not lighting up and file paths not refreshing
- File/folder selection now uses the native Windows Explorer dialogs
- Fixed row actions (选择文件 / 刷写) being blocked by the full-row click area in the partition table
- Fixed "check for updates" always failing: use the GitHub release-page redirect instead of the rate-limited API, with system proxy support
- Test baseline: 44 test classes, 516 passed, 0 failed, 1 skipped (network-dependent)

## What's new in 0.8.2

- Fixed **the 9008 "Read GPT" freeze / Not Responding**: unbounded qedl wait, qedl started before checking for a port, and Firehose reads blocking the GUI thread
- 9008 reads now run on a worker thread; status and logs update live; a missing port fails immediately with a clear message
- Failure reasons now appear in the GPT card subtitle and toast, not only in a collapsed log
- **Redmi K30S Ultra / K30 Pro (LPDDR5)**: select the "865 (DDR5)" loader; DDR4 loaders are only for LPDDR4X models and can leave 9008 unresponsive
- Test baseline: 44 test classes, 516 passed, 0 failed, 1 skipped (network-dependent)

## What's new in 0.8.1

- Fixed **Qualcomm 9008 reads stalling at "no ACK"**: a Firehose `<read>` ACK is normally just `<response value="ACK" rawmode="true" />`; the parser no longer requires `</data>` inside the ACK
- Handles ACK + raw payload in the same transfer and `<data>`-wrapped ACKs
- Replaced custom compression/checksums with upstream libraries: zlib 1.3.1 (DEFLATE / gzip / CRC32 / Adler32) and LZ4 1.10.0 (block / modern frame)
- Updated stale QCOM, Allwinner FEL and firmware-tool test fixtures; added Samsung PIT parsing tests
- Test baseline: 43 test classes, 512 passed, 0 failed, 1 skipped (network-dependent)

## What's new in 0.8.0

- Fixed the **Allwinner A133 FEL handshake**: `AWUSBFEX` was mistaken for a 13-byte `AWUS` ACK and discarded
- FEL_VERSION now follows the sunxi-tools transaction order and consumes the trailing ACK/status
- Added FEL regression tests for 45-byte mixed packets and degraded 16-byte replies
- New Android tools entry; tool library and Android tools use a card layout
- 9008 loader picker: vendor → series → model, auto-fills loader, storage type and authorization
- Added OPLUS flashing, ROM resources, EDL maintenance, GKI/AVB, multi-thread download, OCDT and TWRP workbenches

See [docs/CHANGELOG.md](docs/CHANGELOG.md) for details.

## Platform support

| Platform | Mode | Capabilities |
| --- | --- | --- |
| Qualcomm | 9008 / EDL | Sahara, Firehose, auto storage detection, GPT, backup/restore, qedl bootstrap |
| MediaTek | BROM / DA | MTK Client (BROM/DA, no scatter, GPT/PMT) plus SP Flash compatibility |
| Unisoc | U2S / FDL | FDL1/FDL2, PAC, partition read/write |
| Rockchip | MaskROM / Loader | RockUSB, RKFW/RKAF, partition read/write |
| Allwinner | FEL | FEL handshake, memory read/write/exec, A133 fix |
| Amlogic | USB Burning | WorldCup / ADNL, `.img` parse/extract/repack, update.exe |
| Generic | Fastboot / Recovery / ADB | partition flashing, sideload, app management, file transfer, root |

### UI 0.8

A restrained desktop-tool refactor; **the flashing workflow, page entries and button meanings are unchanged**:

- Tool Library / Android tools switched from 3-column cards to dense lists
- One 4px panel radius, 3px controls, a single amber accent; no glass or glow
- Shared page headers, panel headers, buttons and sidebar restyled
- Light-mode sidebar no longer forced dark
- MTK Client page has a live run log
- Tool Library / Android lists support keyboard Up/Down and Enter to open, with an amber focus row
- 1180×760 workbench sweep: SP Flash / MiFlash / SPD right columns scroll; clipped mode descriptions and BROM status fixed
- Audit: `docs/UI_AUDIT_0.8.md`

## Highlights

### Qualcomm 9008

- Detects eMMC / UFS / SPI / NVMe and 512 / 4096-byte GPT automatically
- qedl uploads the Sahara loader on cold boot
- GPT table, LUN, backup / restore / read / write / erase / verify
- Loader library: vendor → series → model, with storage type and authorization
- Local `.mbn / .elf / .bin / .devprg` loaders are also supported

### MTK Client deep flash

- External MTKClient backend for BROM / DA, no scatter required
- Reads GPT / PMT directly from the device; suited to newer MediaTek chips
- Full backup, single-partition read/write/erase, whole-folder flash
- Optional Preloader / DA loader for V6 and other manual-DA platforms
- Requires Python 3.9+, UsbDk and the MTK serial driver; the full package bundles MTKClient and its Python dependencies

### Android tools

- Root: Magisk / KernelSU / APatch
- ADB: shell, file transfer, wireless debugging, freeze/uninstall, APK extraction, bugreport
- Fastboot: partitions, unlock, slots, OEM commands
- scrcpy parameters: resolution, FPS, bitrate, title, virtual keys
- TWRP: partition read / backup / restore / erase
- Photos, videos and contacts backup

### OPLUS workbench

- OPPO / OnePlus / realme package inspection
- Full package / after-sales package / Slot A slim mode
- Fastboot flash plan with explicit confirmation
- OTA / downgrade inspection
- OPLUS OCDT analysis and template generation

### Image toolchain

- payload.bin: info / unpack / pack
- boot / init_boot / vendor_boot: unpack / repack
- super dynamic partitions: split / merge / resize
- sparse, vbmeta, GPT, ELF, cpio, ramdisk
- GKI unpack / repack
- AVB signing via `avbtool`
- Firmware identify / unpack / hash / split-package merge

### Resources and maintenance

- Xiaomi / Redmi firmware search, download and OTA check
- Generic ROM URL download with HTTP Range multi-thread chunks
- Official entry points for OPPO / realme / OnePlus / Meizu / Lenovo
- Batch jobs, multi-device commands, command console
- Environment self-test and toolchain SHA256 verification
- Multilingual UI: follows the system language; Chinese / English; manual switch in Settings

## Screenshots

| Tool library | Android tools |
| --- | --- |
| ![tools](docs/screenshots/en-tools-0.8.png) | ![android](docs/screenshots/en-android-0.8.png) |

| MTK Client deep flash | Settings |
| --- | --- |
| ![mtkclient](docs/screenshots/mtkclient-0.8.png) | ![settings](docs/screenshots/settings-0.8.png) |

## Download

From [Releases](https://github.com/xmz7891/XMF-flash-tool/releases/latest):

| File | Description |
| --- | --- |
| `XMF-Flash-Tool-Setup-0.8.4.exe` | Installer, per-user install |
| `XMF-Flash-Tool-v0.8.4-full.zip` | Portable full build with redistributable drivers, adb/fastboot, vendor tools and packets |

> The full package includes only redistributable Google / NVIDIA / Qualcomm drivers; MediaTek / Unisoc / Rockchip / Allwinner drivers and UsbDk must be installed separately.  
> Bundled platform-tools contains only adb / fastboot, not the full Android SDK.  
> The installer and application follow the Windows UI language (Chinese / English); the UI language can also be changed in Settings.  
> The first launch shows a disclaimer that must be accepted.

## Drivers and dependencies

- The full package only redistributes Google, NVIDIA and Qualcomm drivers; other vendor drivers must be obtained separately
- MTK Client requires Python 3.9+, UsbDk and the MTK serial driver
- Bundled platform-tools uses the complete Google Platform Tools (adb, fastboot, etc1tool, mke2fs, sqlite3, etc.), not the full Android SDK
- Vendor tools and loader packets remain subject to their own licenses

## Quick start

### Enter the right mode

| Mode | How to enter |
| --- | --- |
| Fastboot | Power off, hold `Volume-` + `Power` (most devices) |
| Recovery | Power off, hold `Volume+` + `Power`, or `adb reboot recovery` |
| 9008 EDL | `adb reboot edl`, `fastboot oem edl`, short pins or key combo |
| FEL | Put the Allwinner device into FEL mode and connect USB |

### Flash with 9008

1. Open the **Qualcomm 9008** workbench
2. Click **Loader library** and choose vendor → series → model
3. Confirm loader, storage type and authorization
4. Click **Read GPT**
5. Select partitions and images, then write or back up

A local loader can be selected at the top of the loader picker.

## Build from source

### Requirements

- Windows 10 / 11 x64
- Qt 6.8.x (MinGW 13.1 64-bit)
- CMake ≥ 3.22, Ninja
- Inno Setup 6 (installer only)

### Build

```powershell
git clone https://github.com/xmz7891/XMF-flash-tool.git
cd XMF-flash-tool

$env:Qt6_DIR = "C:\Qt\6.8.3\mingw_64"
$env:PATH = "C:\Qt\6.8.3\mingw_64\bin;C:\Qt\Tools\mingw1310_64\bin;$env:PATH"

powershell -NoProfile -ExecutionPolicy Bypass -File scripts\build.ps1 -BuildType Release
```

Output:

```text
build/Release/bin/XMF.exe
```

### Tests

```powershell
# configure with -DGF_BUILD_TESTS=ON
.\build\Release\bin\xmf_tests.exe
```

### Package

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\package.ps1 -BuildDir build\Release
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\build_installer.ps1
```

> Vendor drivers, official tools and loader packets are not stored in the source repository.  
> Use the full release package, or place your own licensed files under `data/`.

### Arch Linux (experimental)

On Arch Linux or a compatible distribution, install `base-devel`, then run from the repository root:

```bash
cd packaging/arch
makepkg -si
```

The Linux build uses libusb for USB enumeration and bulk/control transfers; its udev rules grant access to the active desktop user for known device IDs. Other device models may need an additional VID/PID rule. Serial-mode devices and some vendor Windows tools are not supported yet, and the backend still needs hardware validation across chipset families. Vendor tools, drivers and loader packages are not included.

## CLI

```text
XMF.exe [options]

--run-tool <id>              Run one tool without UI
--option key=value           Tool option (repeatable)
--batch-tool <id>            Run a tool over a file list
--batch-field <key>          Option that receives each file
--batch-files "a;b"          Semicolon-separated file list
--batch-parallel <n>         Batch concurrency
--adb-cmd <command>          Run an adb shell command
--fastboot-cmd <args>        Run a fastboot command
--dump-tools                 Emit the tool registry as JSON
--diagnostics                Write a diagnostics report
--screenshot <png>           Capture a screenshot and exit
--screenshot-delay <ms>      Screenshot delay
--page <index>               Open a page
--flash-mode <id>            Open a workbench
--theme dark|light           Force theme
--language auto|zh|en        Force UI language
--accept-disclaimer          Accept the disclaimer and exit
--preview-disclaimer         Show the disclaimer
```

## Tool categories

259 tools total:

| Category | Count | Category | Count |
| --- | ---: | --- | ---: |
| Firmware & images | 55 | ADB / Fastboot | 39 |
| Firmware resources | 30 | Qualcomm 9008 | 28 |
| MediaTek | 24 | Rockchip | 16 |
| Allwinner | 14 | Bootloader | 11 |
| Batch / automation | 9 | Unisoc | 9 |
| Account / wipe | 9 | Root / KSU / Magisk | 7 |
| Bypass / engineering | 7 | Samsung | 1 |

## Verification

Completed:

- Release build
- UI regression: 11 pages × 3 window sizes, 0 failures
- FEL unit tests: 13 passed
- Real 9008 device: 59 GPT partitions, 53-partition backup (1.48 GB), SHA256 match after restore
- Multi-thread download: same SHA256 as single-thread download

Not yet verified on hardware:

- OPLUS full / after-sales package flashing
- TWRP partition read/write
- Amlogic USB Burning
- Allwinner A133 after the 0.8.0 fix

## Safety

- Refuses flashing on low battery, missing partition or oversized image
- Erase, restore and OEM unlock require confirmation
- Does not bypass vendor signatures, account checks or anti-rollback
- Unsupported containers fail with an explicit error
- Disclaimer on first launch

## Acknowledgments

Thanks to the **GeekFlashTool (刷机匣)** team for curating and sharing the flashing resource packs.

- Project: https://gitee.com/geekflashtool
- The Qualcomm / MediaTek (and Unisoc) deep-flash resource packs under `data/packets` are curated and published by the GeekFlashTool team; copyright belongs to the GeekFlashTool team and the original authors.
- XMF only integrates, verifies and invokes these packs. If any attribution or source notice is missing, please open an issue so we can correct it.

## License

- Source: [MIT](LICENSE)
- Third-party components: [docs/THIRD_PARTY.md](docs/THIRD_PARTY.md)
- References: [docs/REFERENCES.md](docs/REFERENCES.md)

## Disclaimer

This project is for learning, research and personal device maintenance. Flashing, unlocking and erasing partitions can cause data loss, device damage or warranty loss. Verify firmware/device compatibility and back up important data first.
