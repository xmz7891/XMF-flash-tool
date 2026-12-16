# Build the portable, double-clickable distribution.
#   dist/XMF-Flash-Tool/XMF.exe          portable folder (runs immediately)
#   dist/XMF-Flash-Tool-v<ver>-full.zip  app + official tools + packs + drivers
param(
    [string]$BuildDir = 'build\Release',
    [switch]$SkipZip,
    [switch]$SkipBuild,
    [switch]$Full
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'env.ps1')
$root = Split-Path $PSScriptRoot -Parent

$build = Join-Path $root $BuildDir
$exe = Join-Path $build 'bin\XMF.exe'
if (-not $SkipBuild) {
    # Tests are not part of the portable build: configure with GF_BUILD_TESTS=OFF
    & $env:XMF_CMAKE -S $root -B $build -G Ninja `
        "-DCMAKE_BUILD_TYPE=Release" `
        "-DCMAKE_PREFIX_PATH=$env:XMF_QT_ROOT" `
        "-DCMAKE_C_COMPILER=$env:XMF_MINGW_ROOT\bin\gcc.exe" `
        "-DCMAKE_CXX_COMPILER=$env:XMF_MINGW_ROOT\bin\g++.exe" `
        "-DCMAKE_MAKE_PROGRAM=$env:XMF_NINJA" `
        "-DGF_BUILD_TESTS=OFF"
    if ($LASTEXITCODE -ne 0) { throw 'CMake configure failed' }
    & $env:XMF_CMAKE --build $build --target XMF
    if ($LASTEXITCODE -ne 0) { throw 'Release build failed' }
}
if (-not (Test-Path $exe)) { throw "Missing executable: $exe" }

$version = (Select-String -Path (Join-Path $root 'CMakeLists.txt') -Pattern 'project\(XMF VERSION ([0-9.]+)').Matches[0].Groups[1].Value
$distRoot = Join-Path $root 'dist'
$appDir = Join-Path $distRoot 'XMF-Flash-Tool'
if (Test-Path $appDir) { Remove-Item -Recurse -Force $appDir }
New-Item -ItemType Directory -Force -Path $appDir | Out-Null
Copy-Item $exe (Join-Path $appDir 'XMF.exe')

# ---- Qt runtime -------------------------------------------------------------
$windeployqt = Join-Path $env:XMF_QT_ROOT 'bin\windeployqt.exe'
& $windeployqt --release --compiler-runtime --no-translations --no-opengl-sw `
    --qmldir (Join-Path $root 'qml') (Join-Path $appDir 'XMF.exe') | Out-Host
if ($LASTEXITCODE -ne 0) { throw 'windeployqt failed' }

# ---- Amlogic USB Burning backend (always, small) ---------------------------
$amlSrc = Join-Path $root 'data\thirdparty\amlogic'
if (Test-Path $amlSrc) {
    $amlDst = Join-Path $appDir 'data\thirdparty\amlogic'
    New-Item -ItemType Directory -Force -Path $amlDst | Out-Null
    Copy-Item -Recurse -Force (Join-Path $amlSrc '*') $amlDst
}

# ---- Qualcomm qedl backend (always) ---------------------------------------
$qedlSrc = Join-Path $root 'data\thirdparty\qedl'
if (Test-Path $qedlSrc) {
    $qedlDst = Join-Path $appDir 'data\thirdparty\qedl'
    New-Item -ItemType Directory -Force -Path $qedlDst | Out-Null
    Copy-Item -Recurse -Force (Join-Path $qedlSrc '*') $qedlDst
}

# ---- docs (always) ----------------------------------------------------------
$docsDir = Join-Path $appDir 'docs'
New-Item -ItemType Directory -Force -Path $docsDir | Out-Null
$scriptsDir = Join-Path $appDir 'scripts'
New-Item -ItemType Directory -Force -Path $scriptsDir | Out-Null
foreach ($name in @('verify_package.ps1', 'smoke_test.ps1', 'build_installer.ps1')) {
    $src = Join-Path $root ('scripts\' + $name)
    if (Test-Path $src) { Copy-Item $src $scriptsDir -Force }
}
Copy-Item (Join-Path $root 'README.md') $appDir -Force
if (Test-Path (Join-Path $root 'docs')) {
    Copy-Item (Join-Path $root 'docs\*.md') $docsDir -Force
}

$licenses = @'
XMF Flash Tool
==============
Qt 6.8.3 (LGPL v3) - https://www.qt.io
MinGW-w64 runtime
Lucide icons (MIT) - https://lucide.dev
Inter font (SIL OFL 1.1) - https://rsms.me/inter
miniz (MIT) - https://github.com/richgel999/miniz
zlib 1.3.1 (zlib License) - https://github.com/madler/zlib
LZ4 1.10.0 (BSD-2-Clause) - https://github.com/lz4/lz4

Bundled official vendor tools (optional backend, user-supplied):
  MiFlash (Xiaomi), SP Flash Tool (MediaTek), Unisoc Research Download (Unisoc)
  plus their bundled drivers. Copyright belongs to the respective vendors.
Amlogic USB Burning backend:
  update.exe / AmlLibusb / AmlUsbScanX3 / UsbRomDrv from
  https://github.com/osmc/aml-flash-tool (public Amlogic flash tool).
libusb-win32 (LGPL) - https://github.com/mcuee/libusb-win32
Zadig / libwdi (LGPL) - https://github.com/pbatard/libwdi
GeekFlashPacket resource packages are provided by the user.
MTKClient (GPLv3) - https://github.com/bkerler/mtkclient
'@
Set-Content -Path (Join-Path $appDir 'THIRD-PARTY-NOTICES.txt') -Value $licenses -Encoding UTF8

# Vendored compression libraries are statically linked; ship their licence text.
$licenseDir = Join-Path $appDir 'licenses'
New-Item -ItemType Directory -Force -Path $licenseDir | Out-Null
foreach ($item in @(
        @{ src = 'third_party\zlib\LICENSE'; dst = 'zlib-LICENSE.txt' },
        @{ src = 'third_party\lz4\LICENSE'; dst = 'lz4-LICENSE.txt' })) {
    $srcPath = Join-Path $root $item.src
    if (Test-Path $srcPath) { Copy-Item $srcPath (Join-Path $licenseDir $item.dst) -Force }
    else { throw "Missing vendored licence: $srcPath" }
}


function Remove-PrivateArtifacts([string]$dir) {
    # Never ship the private bug-mining harness/reports, even if they were left
    # in the portable staging directories by a local run.
    $names = @('XMF-ParserFuzz.exe', 'XMF-漏洞自检.bat', 'XMF_fuzz_crashes',
               'XMF_fuzz_crash_report.txt')
    foreach ($name in $names) {
        $target = Join-Path $dir $name
        if (Test-Path -LiteralPath $target) {
            Remove-Item -LiteralPath $target -Recurse -Force
        }
    }
    Get-ChildItem -LiteralPath $dir -Force -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like 'last_*.bin' -or $_.Name -like 'XMF_vulnerability_report_*.txt' } |
        Remove-Item -Force -ErrorAction SilentlyContinue
}

function New-Zip([string]$sourceDir, [string]$zipPath) {
    if (Test-Path $zipPath) { Remove-Item -Force $zipPath }
    Write-Host "Compressing $sourceDir -> $zipPath ..." -ForegroundColor Yellow
    $sevenZip = Join-Path $root '_research\tools\7zip\7z.exe'
    if (-not (Test-Path $sevenZip)) {
        $sevenZip = 'C:\Program Files\7-Zip\7z.exe'
    }
    if (Test-Path $sevenZip) {
        & $sevenZip a -tzip -mx=5 -bso0 -bsp0 $zipPath (Join-Path $sourceDir '*') | Out-Host
    } else {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [System.IO.Compression.ZipFile]::CreateFromDirectory($sourceDir, $zipPath,
            [System.IO.Compression.CompressionLevel]::Optimal, $true)
    }
    $sizeMb = [math]::Round((Get-Item $zipPath).Length / 1MB, 1)
    Write-Host "Package: $zipPath ($sizeMb MB)" -ForegroundColor Green
}

function New-ToolchainManifest([string]$dir) {
    $data = Join-Path $dir 'data'
    if (-not (Test-Path $data)) { return }
    $zipPath = Join-Path $data 'toolchain.zip'
    $sources = @()
    foreach ($sub in @('thirdparty\\qedl', 'thirdparty\\amlogic')) {
        $p = Join-Path $data $sub
        if (Test-Path $p) { $sources += (Join-Path $p '*') }
    }
    if ($sources.Count -gt 0) {
        if (Test-Path $zipPath) { Remove-Item -Force $zipPath }
        try { Compress-Archive -Path $sources -DestinationPath $zipPath -CompressionLevel Optimal -Force } catch { Write-Host "toolchain zip skipped: $($_.Exception.Message)" }
    }
    $lines = @()
    foreach ($sub in @('thirdparty\\qedl', 'thirdparty\\amlogic')) {
        $root = Join-Path $data $sub
        if (-not (Test-Path $root)) { continue }
        Get-ChildItem $root -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object {
            $rel = $_.FullName.Substring($data.Length).TrimStart('\\')
            $hash = (Get-FileHash $_.FullName -Algorithm SHA256).Hash.ToLower()
            $lines += "$hash  $rel"
        }
    }
    Set-Content -Path (Join-Path $data 'toolchain.sha256') -Value ($lines -join "`n") -Encoding ASCII
}
New-ToolchainManifest $appDir

Remove-PrivateArtifacts $appDir

if ($Full -or -not $SkipZip) {
    # ---- full package: include all runtime data ----------------------------
    $fullDir = Join-Path $distRoot 'XMF-Flash-Tool-full'
    if (Test-Path $fullDir) {
        # Vendor tools can hold DLL handles; never fail packaging on a locked
        # file. Sync app files while preserving the existing data tree.
        & robocopy $appDir $fullDir /E /XD data /R:1 /W:1 /MT:8 /NFL /NDL /NJH /NJS /NP | Out-Null
    } else {
        Copy-Item -Recurse $appDir $fullDir
    }
    $dataSrc = Join-Path $root 'data'
    if (Test-Path $dataSrc) {
        Write-Host 'Copying data (official tools + drivers + packs + platform-tools)...' -ForegroundColor Yellow
        $dataDst = Join-Path $fullDir 'data'
        New-Item -ItemType Directory -Force -Path $dataDst | Out-Null
        & robocopy $dataSrc $dataDst /E /R:1 /W:1 /MT:8 /NFL /NDL /NJH /NJS /NP | Out-Null
    }
    New-ToolchainManifest $fullDir
    Remove-PrivateArtifacts $fullDir
    New-Zip $fullDir (Join-Path $distRoot "XMF-Flash-Tool-v$version-full.zip")
}

Write-Host "Portable folder ready: $appDir" -ForegroundColor Green
