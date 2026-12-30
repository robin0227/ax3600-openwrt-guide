# Xiaomi AX3600 → OpenWrt 25.12.6 保姆级刷机指南

[![OpenWrt](https://img.shields.io/badge/OpenWrt-25.12.6-00B5E2?style=flat-square)](https://downloads.openwrt.org/releases/25.12.6/targets/qualcommax/ipq807x/)
[![Device](https://img.shields.io/badge/Device-Xiaomi%20AX3600%20(R3600)-FF6900?style=flat-square)](https://openwrt.org/toh/xiaomi/ax3600)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg?style=flat-square)](LICENSE)

> 一份 **2026 年实机实测跑通、源码级交叉审计** 的小米 AX3600 刷入官方 OpenWrt 25.12.6 完整教程。
>
> **核心理念**：全程**保留小米原厂 Bootloader（不刷第三方“不死 U-Boot”、不魔改分区表）**——既支持后续 OpenWrt 官方网页一键升级，又保留通过小米官方修复工具救砖的兜底能力。

---

## 🌐 在线交互版指南（推荐，带一键复制命令 + 进度勾选）

* **在线打开（GitHub Pages）**：[https://robin0227.github.io/ax3600-openwrt-guide/](https://robin0227.github.io/ax3600-openwrt-guide/)
* **离线使用**：直接下载本仓库的 [`index.html`](index.html)（纯本地单文件、零外部依赖），刷机断网时用 Windows Edge / Chrome 双击即可打开。

---

## ✨ 相比网上老教程，这份指南解决了哪些 2026 真实大坑？

1. **源码证实第 5 步单系统事实**：解包 OpenWrt 25.12.6 的 `/lib/upgrade/platform.sh` 证实，正式版升级会格式化两个系统分区改为单系统（35.75 MiB `ubi_kernel` + 210.25 MiB `rootfs`，刷完 `/overlay` 实测可用 **169 MB**），原厂小米系统会被覆盖，此后回原厂只能走小米官方修复工具（TFTP）。
2. **新版 `xmir-patcher` 三大坑**：主菜单选 `2` 注释掉了 AX3600 `1.0.17` 入口（需直接跑 `.\run.bat connect2.py`）；SSH 密码会被统一重置为 `root`；菜单 `4` 全备份哪怕单分区失败也会输出 `Completed!`（必须逐项核对字节数）。
3. **Windows 10 / 11 OpenSSH 差异**：Win11 必须用 `scp -O`，Win10 加 `-O` 反而报错；兼容旧版 Dropbear 需带 `-o HostKeyAlgorithms=+ssh-rsa`（Win11 遇密钥交换报错补 `-o KexAlgorithms=+diffie-hellman-group14-sha1`）。
4. **严格防误操作门禁**：所有“只读校验命令”与“写入/重启命令”彻底分框；第 4 步采用 `flag_boot_rootfs` + `/proc/cmdline` + `/sys/class/ubi/ubi0/mtd_num` 三方一致核对；小米 1.0.17 用 `md5sum` 替代缺失的 `sha256sum`。
5. **OpenWrt 25.12 新变化与经典坑**：25.12 已全面改用 **`apk`** 替代 `opkg`；5G Wi-Fi 固定非 DFS 信道 `36`/`149` 避免搜不到信号；改 LAN IP 避开光猫 `192.168.1.1` 冲突必须点 **`Apply unchecked`** 防止 90 秒自动回滚。
6. **附带 AI Agent 交接手册**：如果你习惯在 Windows 上用 **Codex / Claude Code** 辅助体检环境与审核终端输出，直接把 [`docs/AGENT_HANDOFF_WINDOWS.md`](docs/AGENT_HANDOFF_WINDOWS.md) 里的开场提示词发给它即可。

---

## 📁 仓库结构

```text
ax3600-openwrt-guide/
├── README.md                          # 项目说明（本文件）
├── index.html                         # 保姆级离线/在线交互网页版指南（带一键复制与进度勾选）
├── docs/
│   ├── AX3600_OpenWrt_Guide.md        # 保姆级 Markdown 完整教程
│   └── AGENT_HANDOFF_WINDOWS.md       # 给 Windows 端 Codex / Claude 接手的安全规范与提示词模板
├── scripts/
│   └── download_and_verify.ps1        # Windows 一键从官方源下载固件/工具并校验 SHA256
├── checksums/
│   └── SHA256SUMS.txt                 # 官方固件 SHA256 校验清单
└── LICENSE                            # MIT License
```

> **为什么仓库不包含固件与 `.exe` 二进制文件？**
> 1. 尊重版权，不再分发小米闭源固件与官方修复工具；
> 2. 安全可信：所有固件与工具均应直接从小米官方 CDN、`downloads.openwrt.org` 及上游 GitHub 仓库拉取并本地校验 SHA256。

---

## 🚀 Windows 一键准备固件与工具

克隆或下载本仓库 ZIP 解压后，在仓库目录打开 PowerShell 运行：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\download_and_verify.ps1
```

脚本会自动创建 `C:\ax3600\` 目录，从**官方源**下载全部必备文件并逐一校验核心固件的 SHA256：

- **小米官方 1.0.17 固件**（[官方 CDN](https://cdn.cnbj1.fds.api.mi-img.com/xiaoqiang/rom/r3600/miwifi_r3600_firmware_5da25_1.0.17.bin)）
  - 精确大小：`28312508` 字节
  - SHA256：`dfbe347339903f2ae348be2e4b6434cc77dfd2247d970d7be7b3eac76731dd40`
- **OpenWrt 25.12.6 过渡固件**（[OpenWrt 官网](https://downloads.openwrt.org/releases/25.12.6/targets/qualcommax/ipq807x/openwrt-25.12.6-qualcommax-ipq807x-xiaomi_ax3600-initramfs-factory.ubi)）
  - 精确大小：`14942208` 字节
  - SHA256：`994f415609a058ee44ab4fa92712c0cdb4e754aabb0abb0a70a0d0d9652ec357`
  - MD5：`d0dff5c0f466e80e29e2f9eb8075d098`
- **OpenWrt 25.12.6 正式固件**（[OpenWrt 官网](https://downloads.openwrt.org/releases/25.12.6/targets/qualcommax/ipq807x/openwrt-25.12.6-qualcommax-ipq807x-xiaomi_ax3600-squashfs-sysupgrade.bin)）
  - 精确大小：`13568268` 字节
  - SHA256：`b4d26d71e913a12e9f35a362cc360d8de9e513563b8bbe1e7c8dc43796726729`
- **开 SSH / 备份工具**：[openwrt-xiaomi/xmir-patcher](https://github.com/openwrt-xiaomi/xmir-patcher)
- **官方救砖工具（Windows）**：[MIWIFIRepairTool.x86.zip](https://cdn.cnbj1.fds.api.mi-img.com/xiaoqiang/tools/MIWIFIRepairTool.x86.zip)

---

## 📊 实机刷机验收数据参考

* **设备**：Xiaomi AX3600（`xiaomi,ax3600`，国行）
* **系统**：OpenWrt `25.12.6 r33311-981c978eff`（Linux `6.12.112`，纯净官方无污点）
* **闪存**：`/overlay` 可用 `169.1 MB / 174.0 MB`，`ubi0` 坏块数 `0`
* **内存**：开机后剩余可用内存约 `203 MB`（禁用第 3 颗 AIoT 天线 `radio0` 后）
* **汉化**：通过 `apk` 安装 `luci-i18n-base-zh-cn`、`luci-i18n-firewall-zh-cn`、`luci-i18n-package-manager-zh-cn`、`luci-i18n-attendedsysupgrade-zh-cn`

---

## ⚠️ 免责声明

刷机操作存在固有风险，请在操作前仔细阅读教程中的每一条停止红线与备份验收要求。本文档与脚本按“现状（AS IS）”提供，使用前请自行核对设备型号、固件哈希与当地无线电法规。

## 📄 License

本项目文档与脚本基于 [MIT License](LICENSE) 开源。上游固件、OpenWrt 及 `xmir-patcher` 归各自原作者与组织所有。
