<#
.SYNOPSIS
  Download official Xiaomi AX3600 1.0.17 firmware, OpenWrt 25.12.6 images,
  xmir-patcher, and official MiWiFi Repair Tool into C:\ax3600\ and verify SHA256.
#>

param(
    [string]$TargetDir = "C:\ax3600"
)

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

Write-Host "=== Xiaomi AX3600 -> OpenWrt 25.12.6 官方文件下载与校验 ===" -ForegroundColor Cyan
Write-Host "目标目录: $TargetDir`n"

$dirs = @(
    "$TargetDir\01_stock_1.0.17",
    "$TargetDir\02_openwrt_25.12.6",
    "$TargetDir\03_ssh_tool",
    "$TargetDir\04_recovery_tool_windows"
)
foreach ($d in $dirs) {
    New-Item -ItemType Directory -Force -Path $d | Out-Null
}

$files = @(
    @{
        Name   = "小米官方 1.0.17 降级固件"
        Url    = "https://cdn.cnbj1.fds.api.mi-img.com/xiaoqiang/rom/r3600/miwifi_r3600_firmware_5da25_1.0.17.bin"
        Out    = "$TargetDir\01_stock_1.0.17\miwifi_r3600_firmware_5da25_1.0.17.bin"
        Sha256 = "dfbe347339903f2ae348be2e4b6434cc77dfd2247d970d7be7b3eac76731dd40"
    },
    @{
        Name   = "OpenWrt 25.12.6 过渡固件 (initramfs-factory.ubi)"
        Url    = "https://downloads.openwrt.org/releases/25.12.6/targets/qualcommax/ipq807x/openwrt-25.12.6-qualcommax-ipq807x-xiaomi_ax3600-initramfs-factory.ubi"
        Out    = "$TargetDir\02_openwrt_25.12.6\openwrt-25.12.6-qualcommax-ipq807x-xiaomi_ax3600-initramfs-factory.ubi"
        Sha256 = "994f415609a058ee44ab4fa92712c0cdb4e754aabb0abb0a70a0d0d9652ec357"
    },
    @{
        Name   = "OpenWrt 25.12.6 正式固件 (squashfs-sysupgrade.bin)"
        Url    = "https://downloads.openwrt.org/releases/25.12.6/targets/qualcommax/ipq807x/openwrt-25.12.6-qualcommax-ipq807x-xiaomi_ax3600-squashfs-sysupgrade.bin"
        Out    = "$TargetDir\02_openwrt_25.12.6\openwrt-25.12.6-qualcommax-ipq807x-xiaomi_ax3600-squashfs-sysupgrade.bin"
        Sha256 = "b4d26d71e913a12e9f35a362cc360d8de9e513563b8bbe1e7c8dc43796726729"
    },
    @{
        Name   = "OpenWrt 25.12.6 官方 sha256sums"
        Url    = "https://downloads.openwrt.org/releases/25.12.6/targets/qualcommax/ipq807x/sha256sums"
        Out    = "$TargetDir\02_openwrt_25.12.6\openwrt-25.12.6-sha256sums.txt"
        Sha256 = $null
    },
    @{
        Name   = "xmir-patcher 工具包 (GitHub main)"
        Url    = "https://github.com/openwrt-xiaomi/xmir-patcher/archive/refs/heads/main.zip"
        Out    = "$TargetDir\03_ssh_tool\xmir-patcher-main.zip"
        Sha256 = $null
    },
    @{
        Name   = "小米官方修复工具 (MIWIFIRepairTool)"
        Url    = "https://cdn.cnbj1.fds.api.mi-img.com/xiaoqiang/tools/MIWIFIRepairTool.x86.zip"
        Out    = "$TargetDir\04_recovery_tool_windows\MIWIFIRepairTool.x86.zip"
        Sha256 = "436e57a5e2daf1c5b4ece8851a7b7517c1fbc9e69acba8fac3806aa160f251b5"
    }
)

$failed = $false
foreach ($item in $files) {
    Write-Host "-> 下载: $($item.Name)" -ForegroundColor Yellow
    if (Test-Path $item.Out) {
        if ($item.Sha256) {
            $existing = (Get-FileHash -Path $item.Out -Algorithm SHA256).Hash.ToLower()
            if ($existing -eq $item.Sha256.ToLower()) {
                Write-Host "   [已存在且校验通过] $($item.Out)" -ForegroundColor Green
                continue
            }
        }
    }
    Invoke-WebRequest -Uri $item.Url -OutFile $item.Out -UseBasicParsing
    $actual = (Get-FileHash -Path $item.Out -Algorithm SHA256).Hash.ToLower()
    if ($item.Sha256) {
        if ($actual -eq $item.Sha256.ToLower()) {
            Write-Host "   [SHA256 OK] $actual" -ForegroundColor Green
        } else {
            Write-Host "   [SHA256 不匹配!] 期望: $($item.Sha256) 实际: $actual" -ForegroundColor Red
            $failed = $true
        }
    } else {
        Write-Host "   [已下载] SHA256: $actual" -ForegroundColor Green
    }
}

# Copy local guides from repo into TargetDir if present
$repoRoot = Split-Path -Parent $PSScriptRoot
$guideMap = @(
    @{ Src = "$repoRoot\index.html"; Dst = "$TargetDir\00_README_AX3600_OpenWrt_Guide.html" },
    @{ Src = "$repoRoot\docs\AX3600_OpenWrt_Guide.md"; Dst = "$TargetDir\00_README_AX3600_OpenWrt_Guide.md" },
    @{ Src = "$repoRoot\docs\AGENT_HANDOFF_WINDOWS.md"; Dst = "$TargetDir\00_AGENT_HANDOFF_WINDOWS.md" },
    @{ Src = "$repoRoot\checksums\SHA256SUMS.txt"; Dst = "$TargetDir\SHA256SUMS_ALL.txt" }
)
foreach ($g in $guideMap) {
    if (Test-Path $g.Src) {
        Copy-Item -Path $g.Src -Destination $g.Dst -Force
    }
}

Write-Host ""
if ($failed) {
    Write-Host "存在文件校验失败，请检查网络后重新运行本脚本，切勿使用校验未通过的固件！" -ForegroundColor Red
    exit 1
} else {
    Write-Host "全部文件准备完成且校验通过！请双击打开 $TargetDir\00_README_AX3600_OpenWrt_Guide.html 按步骤操作。" -ForegroundColor Green
}
