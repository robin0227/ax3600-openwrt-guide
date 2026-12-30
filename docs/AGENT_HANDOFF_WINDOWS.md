# AGENT HANDOFF: Xiaomi AX3600 (R3600) Stock -> OpenWrt 25.12.6 (Windows Execution, Revised)

> **Audience**: AI coding / terminal agents (e.g., Codex, Claude Code) assisting the user on a **Windows 10/11** host with an Ethernet port.
> **Language**: Reply to the user in **Chinese (中文)**.
> **Goal**: Safely migrate a **Xiaomi Mi AIoT Router AX3600 (`R3600`, `qualcommax/ipq807x`)** from stock MiWiFi firmware to official **OpenWrt 25.12.6** while preserving stock U-Boot (zero bootloader modification).

---

## 0. 开场提示词模板（给用户直接复制发给 Windows 上的 Codex / Claude）

### 模板 A：从零开始刷机（最常用，直接整段复制发送）
```text
请先完整阅读 C:\ax3600\00_AGENT_HANDOFF_WINDOWS.md，全程用中文回复，并严格遵守里面的所有红线约束与阶段验收门禁。

我们的分工规则：
1. 你负责做 Windows 本地环境体检（检查 ipconfig、route print 192.168.*、ssh -V、校验 C:\ax3600\ 内全部固件 SHA256）、审阅我在路由器 SSH 中贴给你的输出、判断是否存在风险，并每次只给我当前单一步骤的精确命令。
2. 严禁把“校验命令”与“写入/重启命令”合并在同一个代码块里。
3. 严禁自行执行任何写入路由器闪存、重启路由器或修改 Windows 网卡配置的破坏性操作；任何关键操作前必须先等我确认。

现在先帮我做 Stage 0 体检：检查本地目录文件哈希、Windows 网卡路由是否与 192.168.31.0/24 或 192.168.1.0/24 冲突，以及当前 OpenSSH 版本决定 scp 要不要加 -O。
```

### 模板 B：中途交接（你自己已完成前几步，从某一步让 Agent 接手审输出）
```text
请先完整阅读 C:\ax3600\00_AGENT_HANDOFF_WINDOWS.md，全程用中文回复并严格遵守里面的安全红线与门禁。
我现在已经完成到第【填数字，例如 3】步，下面是我在路由器 SSH / Windows 终端跑出来的实际输出，请你逐项核对（设备型号、分区表、备份字节数/校验值、三方活动分区是否一致），确认完全无误后再给我下一步的精确命令，不要跳步：

【在这里粘贴终端输出】
```

### 模板 C：已刷完正式版 OpenWrt 25.12.6，需要配置网络/中文/插件或排错
```text
请先阅读 C:\ax3600\00_AGENT_HANDOFF_WINDOWS.md（注意：这是 OpenWrt 25.12.6，包管理器是 apk 不是 opkg；改 LAN IP 必须提示我用 LuCI 的 Apply unchecked 防止 90 秒回滚）。
我已经刷完正式版 OpenWrt 25.12.6，接下来请协助我完成：【例如：开启 2.4G/5G Wi-Fi、修改 LAN IP 避开光猫冲突、安装中文语言包并验证重启配置持久化】。
```

---

## 1. Non-Negotiable Safety Rules (HARD RED LINES)

Read these before executing ANY command. Violating any rule risks bricking the router or flashing the wrong device on the network.

1. **NEVER modify or flash the bootloader / U-Boot / `APPSBL` / `mibib` / `bdata` / `0:ART` partitions.**
   - Do **NOT** use `xmir-patcher` menu `6` (Install permanent SSH — loads a kmod and writes `bdata`), menu `7` (Install firmware), or menu `8 -> 7` (Install Breed bootloader — **hard-bricks AX3600**).
   - Do **NOT** manually alter MIBIB partition tables or install third-party "不死 U-Boot".
2. **Understand and communicate the Step-5 layout change (Source-Verified on OpenWrt 25.12.6).**
   - Unpacked `/lib/upgrade/platform.sh` and DTS from `openwrt-25.12.6-qualcommax-ipq807x-xiaomi_ax3600-squashfs-sysupgrade.bin` confirm:
     - `xiaomi_initramfs_prepare` detaches & `ubiformat`s BOTH `ubi_kernel` (`0x00A00000`, 35.75 MiB — old `rootfs` slot) AND `rootfs` (`0x02DC0000`, 210.25 MiB — old `rootfs_1` + remaining NAND).
     - `platform_do_upgrade` enforces single-partition boot (`flag_boot_rootfs=0`, `flag_last_success=0`, `flag_boot_success=1`, `flag_try_sys1_failed=8`, `flag_try_sys2_failed=8`).
   - **Consequence**: After Step 4 (`initramfs`), the alternate stock slot still exists; **after Step 5 (`sysupgrade`), BOTH slots belong to OpenWrt and the stock MiWiFi OS is overwritten**. Returning to stock afterwards is ONLY possible via Xiaomi's official TFTP recovery tool (`MIWIFIRepairTool.x86.exe`), never by toggling nvram flags.
3. **NEVER trust `Completed!` from `xmir-patcher` backup (`create_backup.py`).**
   - `create_backup.py` lines 139–143 run with `die_on_error=False`: failed partitions are skipped (possibly leaving 0-byte or truncated files) while still printing `Completed!`.
   - **Mandatory backup gate**: Verify EVERY `.bin` file in `backups\` with `Get-ChildItem ... | Select Name, Length`, confirm zero errors in logs, match byte sizes against `/proc/mtd` hex sizes (especially `bdata`, `0ART`, `MIBIB`, `APPSBL`, `nvram`, `rootfs`, `rootfs_1`), and confirm the user copied `backups\` off-machine before Step 4.
4. **NEVER flash without verifying target device identity first.**
   - Windows may have **both Wi-Fi (internet for you, the Agent) and Ethernet (AX3600)** active, risking IP collision (`192.168.1.1` / `192.168.31.1`) with the user's home router.
   - On stock SSH: ALWAYS verify `nvram get model` == `R3600` and `cat /proc/mtd` (`mtd12` = `"rootfs"`, `mtd13` = `"rootfs_1"`, both `023c0000`).
   - On OpenWrt initramfs SSH: ALWAYS verify `cat /tmp/sysinfo/board_name` == `xiaomi,ax3600` and root mount is `tmpfs` (initramfs).
5. **NEVER guess or infer the active partition from empty values or substring matching.**
   - `ubi.mtd=rootfs` is a substring of `ubi.mtd=rootfs_1`. ALWAYS split `/proc/cmdline` with `tr ' ' '\n' < /proc/cmdline | grep ubi`.
   - ALWAYS check live UBI bindings: `cat /sys/class/ubi/ubi0/mtd_num` and every `/sys/class/ubi/ubi[0-9]*/mtd_num` (plus `ubinfo -a`).
   - **Hard 3-way agreement gate**: `nvram get flag_boot_rootfs`, `/proc/cmdline` (`ubi.mtd=...`), and `/sys/class/ubi/ubi0/mtd_num` MUST all unambiguously point to the same partition (`0` + `rootfs` + `12` -> flash `mtd13`; OR `1` + `rootfs_1` + `13` -> flash `mtd12`), AND the target `mtd` must NOT appear in any `ubi*/mtd_num`.
   - If `flag_boot_rootfs` is empty, any of the 3 disagree, `mtd12`/`mtd13` names differ, or target is attached to UBI -> **STOP immediately**, do NOT guess or force-detach.
6. **NEVER combine verification commands and destructive write/reboot commands in a single copy-paste block.**
   - Keep `md5sum`/`sha256sum`/`wc -c`/`sysupgrade -T` in **separate read-only blocks** from `ubiformat`, `reboot`, and `sysupgrade -n`.
   - On stock 1.0.17 (`/tmp/initramfs-factory.ubi`): verify `md5sum` == `d0dff5c0f466e80e29e2f9eb8075d098` AND size == `14942208`.
   - On OpenWrt initramfs (`/tmp/sysupgrade.bin`): verify `sha256sum` == `b4d26d71e913a12e9f35a362cc360d8de9e513563b8bbe1e7c8dc43796726729`, `wc -c` == `13568268`, AND `sysupgrade -T /tmp/sysupgrade.bin` exits `0` before running `sysupgrade -n /tmp/sysupgrade.bin` (never pass `-F` / force).
7. **NEVER instruct the user to cut power during flashing or rebooting, and NEVER auto-retry on flash errors.**
   - If `ubiformat` or `nvram commit` reports any error, preserve the live session and logs; do NOT retry on another slot or reboot blindly.
8. **Ask the user for explicit confirmation before every destructive flash write (`ubiformat`, `sysupgrade`, `reboot`) or Windows NIC change.**

---

## 2. Pre-Verified Local Package Inventory

All files were downloaded from official sources (Xiaomi CDN `cdn.cnbj1.fds.api.mi-img.com`, `downloads.openwrt.org/releases/25.12.6`, GitHub `openwrt-xiaomi/xmir-patcher`) and verified against official OpenWrt 25.12.6 `sha256sums`. Re-verify locally on Windows after copying to a pure-ASCII path (e.g. `C:\ax3600\`).

| Relative Path | Role | Exact Bytes | SHA256 | MD5 |
| --- | --- | ---: | --- | --- |
| `01_stock_1.0.17/miwifi_r3600_firmware_5da25_1.0.17.bin` | Stock Xiaomi 1.0.17 (`R3600`, release, 2020-02-19) | `28312508` | `dfbe347339903f2ae348be2e4b6434cc77dfd2247d970d7be7b3eac76731dd40` | `c8c2bca2b2faac5e6a75d2bce8a5da25` |
| `02_openwrt_25.12.6/openwrt-25.12.6-qualcommax-ipq807x-xiaomi_ax3600-initramfs-factory.ubi` | Stage-1 intermediate initramfs UBI (`VID offset 2048`) | `14942208` | `994f415609a058ee44ab4fa92712c0cdb4e754aabb0abb0a70a0d0d9652ec357` | `d0dff5c0f466e80e29e2f9eb8075d098` |
| `02_openwrt_25.12.6/openwrt-25.12.6-qualcommax-ipq807x-xiaomi_ax3600-squashfs-sysupgrade.bin` | Stage-2 permanent OpenWrt 25.12.6 (`r33311-981c978eff`, `xiaomi,ax3600`) | `13568268` | `b4d26d71e913a12e9f35a362cc360d8de9e513563b8bbe1e7c8dc43796726729` | `402c2672edc9fbbc7d99544155bb231f` |
| `02_openwrt_25.12.6/openwrt-25.12.6-sha256sums.txt` | Official OpenWrt 25.12.6 target checksums | `203992` | — | — |
| `03_ssh_tool/xmir-patcher-main.zip` | SSH unlock + backup toolkit (bundles portable Windows Python) | `10647839` | `236a01abe8bf229625e09bbb43f1b2342bf3998ba37f09dc9703949b9ddbbb04` | — |
| `04_recovery_tool_windows/MIWIFIRepairTool.x86.zip` | Official Xiaomi Windows TFTP recovery tool (note: no embedded Authenticode signature — normal for this vintage Xiaomi tool) | `979690` | `436e57a5e2daf1c5b4ece8851a7b7517c1fbc9e69acba8fac3806aa160f251b5` | — |

---

## 3. Critical Windows & Agent-Specific Gotchas

### 3.1 Dual-NIC Routing Trap (CRITICAL for Online Agents)
- Check `ipconfig` and `route print 192.168.*` FIRST.
- AX3600 uses `192.168.31.1/24` (stock) and `192.168.1.1/24` (OpenWrt). If Windows Wi-Fi is ALSO on `192.168.1.0/24` or `192.168.31.0/24`, Windows can route SSH/HTTP traffic to the **home router** instead of AX3600!
- **Best practice**: Keep AX3600 WAN unplugged; connect Windows Wi-Fi to a non-overlapping subnet (e.g. a phone hotspot — still verify with `ipconfig` that it does not overlap `192.168.31.x` or `192.168.1.x`), or guide the user offline using `00_README_AX3600_OpenWrt_Guide.html` during any conflicting phase.

### 3.2 Windows OpenSSH Version Differences (`ssh -V`)
- **OpenSSH >= 9.0 (Windows 11)**:
  - `ssh -o HostKeyAlgorithms=+ssh-rsa root@192.168.31.1`
  - `scp -O -o HostKeyAlgorithms=+ssh-rsa <file> root@192.168.31.1:/tmp/initramfs-factory.ubi` (`-O` required: stock 1.0.17 Dropbear has no `sftp-server`).
  - If `no matching key exchange method` occurs on Win11: append `-o KexAlgorithms=+diffie-hellman-group14-sha1`.
- **OpenSSH 8.1 – 8.9 (Windows 10)**:
  - Omit `-O` on `scp` (throws `unknown option -- O`).
  - NEVER pass `-o PubkeyAcceptedAlgorithms=+ssh-rsa` (throws `Bad configuration option` on OpenSSH < 8.5, and password auth does not need it).

### 3.3 PowerShell 5.1 & Non-Interactive PTY Caveats
- Windows PowerShell 5.1 does **NOT** support `&&` locally (use `;` or separate statements locally; `&&` is valid inside remote router BusyBox `sh`).
- Agent shells often lack an interactive PTY, causing password-based `ssh`/`scp` to hang. Prefer giving the user single-purpose copyable commands to run in Windows Terminal and auditing their pasted output at every gate.

### 3.4 Source-Verified Quirks in `xmir-patcher-main.zip`
1. `connect.py` (menu `2`) commented out `R3600 1.0.17` (`connect2`). On `1.0.17`, run `.\run.bat connect2.py`.
2. `connect2.py` (line 57) sets SSH `root` password to **`root`** (NOT the MiWiFi web password).
3. `connect2.py` (line 52) has a minor upstream typo (`set boot_wait=on` missing `nvram` prefix -> becomes harmless shell builtin `set`), so Step 3 explicitly runs `nvram set boot_wait=on`, `uart_en=1`, `bootdelay=3`, `nvram commit`.
4. `connect2.py`'s SSH unlock is NOT guaranteed to survive a stock reboot — **do NOT reboot between Step 2 and Step 4** (if rebooted, re-run `.\run.bat connect2.py`).
5. `create_backup.py` (menu `4`) uses `die_on_error=False` — ALWAYS verify every `.bin` file size against `/proc/mtd`.

### 3.5 Stock 1.0.17 vs OpenWrt 25.12.6 Specifics
- **Stock 1.0.17 BusyBox**: use `md5sum` (`d0dff5c0f466e80e29e2f9eb8075d098`), NOT `sha256sum`.
- **OpenWrt 25.12.6 package manager**: uses **`apk`** (`apk update && apk add luci-i18n-base-zh-cn`), NOT `opkg`.
- **Changing LAN IP in LuCI (`192.168.1.1` -> `192.168.10.1`)**: Plain `Save & Apply` triggers LuCI's 90-second auto-rollback when the browser loses `192.168.1.1`. MUST instruct the user to select **`Apply unchecked`** from the `Save & Apply` dropdown, then run `ipconfig /release` and `ipconfig /renew`.
- **5GHz Wi-Fi DFS trap**: Pin 5GHz (`802.11ax`) to channel **`36`** or **`149`** (80 MHz, Country Code per local regulation e.g. `CN`) to avoid DFS radar delays; leave the 3rd QCA9889 AIoT radio disabled.
- **Host key change**: After `sysupgrade -n`, `192.168.1.1` generates a new SSH host key. Verify target identity before running `ssh-keygen -R 192.168.1.1` (do not blindly wipe unrelated router entries).

---

## 4. State Machine & Verification Gates

Ask the user which stage they are at and enforce every exit gate before advancing:

| Stage | Entry Check | Action | Mandatory Exit Verification Gate |
| --- | --- | --- | --- |
| **0. Pre-flight** | User recorded stock region, version, PPPoE/VLAN/IPTV/DHCP leases & exported stock config; files copied to `C:\ax3600\`; AX3600 WAN unplugged; PC Ethernet -> AX3600 LAN | Check `ipconfig`, `route print 192.168.*`, `ssh -V`, local SHA256s; disable PC auto-sleep; unpack `MIWIFIRepairTool.x86.zip` to `C:\ax3600\repair\` | Zero subnet overlap on Ethernet; local file hashes verified |
| **1. Stock 1.0.17** | MiWiFi UI at `http://192.168.31.1` | Manual upgrade to `01_stock_1.0.17/miwifi_r3600_firmware_5da25_1.0.17.bin` (if rejected on INT variant, STOP and verify model/region before using recovery tool) | MiWiFi UI shows `1.0.17`; user knows Web admin password |
| **2. Unlock SSH & Backup** | Stock `1.0.17` at `192.168.31.1` | Extract `xmir-patcher-main.zip` to `C:\ax3600\xmir-patcher-main\`; run `.\run.bat connect2.py`; run `.\run.bat` -> `4` (full backup). **Do NOT reboot after this step.** | `Connection to device R3600 is OK`; backup logs clean; every `backups\*.bin` size matches `/proc/mtd` (verified in Stage 3); `backups\` copied off-machine |
| **3. Inspect & Protect** | SSH `root@192.168.31.1` (password `root`) | Run full read-only inspection (`nvram get model`, `cat /proc/mtd`, `cat /proc/cmdline`, `cat /proc/mounts`, all `flag_*` nvram vars, `ubinfo -a`, `df -h /tmp`, `free`); verify `backups\*.bin` byte lengths against `/proc/mtd`; set `boot_wait=on`, `uart_en=1`, `bootdelay=3`, `nvram commit` | `model` == `R3600`; `mtd12="rootfs"`, `mtd13="rootfs_1"`; backup sizes 100% matched; `boot_wait=on`, `uart_en=1` confirmed; original nvram values saved |
| **4. Flash Initramfs** | Stage 3 passed & user confirmed | Upload `initramfs-factory.ubi` to `/tmp/initramfs-factory.ubi`; verify `md5sum` == `d0dff5c0f466e80e29e2f9eb8075d098` & size == `14942208`; verify 3-way partition agreement (`flag_boot_rootfs`, `tr ' ' '\n' < /proc/cmdline \| grep ubi`, `cat /sys/class/ubi/ubi0/mtd_num`) + target mtd NOT in `ubi*/mtd_num`; flash INACTIVE slot via `ubiformat` + update nvram flags; verify new `nvram get` values in a **separate step** before running `reboot` | Zero errors in `ubiformat`/`nvram`; Ethernet gets `192.168.1.x`; OpenWrt initramfs reachable at `192.168.1.1` |
| **5. Flash Permanent** | Running OpenWrt initramfs on `192.168.1.1`; user explicitly accepts stock OS will be overwritten | Verify `cat /tmp/sysinfo/board_name` == `xiaomi,ax3600`, `cat /etc/openwrt_release` (`25.12.6`), `cat /proc/mounts` (`tmpfs`), and inspect `/lib/upgrade/platform.sh`.<br>**Web (preferred)**: LuCI `System -> Backup / Flash Firmware` -> upload `squashfs-sysupgrade.bin`, UNCHECK `Keep settings`, verify SHA256 `b4d26d71...`, Continue.<br>**CLI**: upload `/tmp/sysupgrade.bin`, run separate verification block (`sha256sum`, `wc -c` == `13568268`, `sysupgrade -T` exit `0`), then separate `sysupgrade -n /tmp/sysupgrade.bin` | Reboots cleanly; `192.168.1.1` loads permanent OpenWrt 25.12.6 WITHOUT initramfs banner; `df -h` shows writable overlay |
| **6. Init & Persistence Check** | Permanent OpenWrt 25.12.6 running | Set root password; enable 5GHz (`36`/`149`, 80MHz) & 2.4GHz (`1`/`6`/`11`, 20MHz); disable AIoT radio; if upstream is `192.168.1.1`, change LAN IP to `192.168.10.1` via **`Apply unchecked`** + `ipconfig /release` & `/renew` BEFORE plugging WAN; plug WAN & configure internet; install `luci-i18n-base-zh-cn` (LuCI Software or `apk`); set timezone `Asia/Shanghai`; perform one clean reboot to verify config persistence; test baseline throughput before enabling Software flow offloading; export OpenWrt config backup | Config survives clean reboot; Mac connects over Wi-Fi; internet & Chinese LuCI work |

---

## 5. Exact Stage-4 Commands Reference (Strictly Separated Blocks)

### 5.1 Read-Only 3-Way Partition Check
```sh
nvram get flag_boot_rootfs
tr ' ' '\n' < /proc/cmdline | grep ubi
cat /sys/class/ubi/ubi0/mtd_num
for f in /sys/class/ubi/ubi[0-9]*/mtd_num; do [ -r "$f" ] && echo "$f = $(cat "$f")"; done
```

### 5.2 Flash Inactive Slot (Execute ONLY After 3-Way Match + User Confirmation)
- **Case A (`flag_boot_rootfs=0` AND `ubi.mtd=rootfs` AND `ubi0/mtd_num=12` AND `13` unused -> flash `mtd13`)**:
  ```sh
  ubiformat /dev/mtd13 -y -f /tmp/initramfs-factory.ubi -s 2048 -O 2048 && nvram set flag_boot_rootfs=1 && nvram set flag_last_success=1 && nvram set flag_try_sys1_failed=0 && nvram set flag_try_sys2_failed=0 && nvram set flag_ota_reboot=0 && nvram commit
  ```
- **Case B (`flag_boot_rootfs=1` AND `ubi.mtd=rootfs_1` AND `ubi0/mtd_num=13` AND `12` unused -> flash `mtd12`)**:
  ```sh
  ubiformat /dev/mtd12 -y -f /tmp/initramfs-factory.ubi -s 2048 -O 2048 && nvram set flag_boot_rootfs=0 && nvram set flag_last_success=0 && nvram set flag_try_sys1_failed=0 && nvram set flag_try_sys2_failed=0 && nvram set flag_ota_reboot=0 && nvram commit
  ```

### 5.3 Separate Post-Write Verification (Before Reboot!)
```sh
nvram get flag_boot_rootfs
nvram get flag_last_success
nvram get flag_try_sys1_failed
nvram get flag_try_sys2_failed
nvram get flag_ota_reboot
```

### 5.4 Separate Reboot (ONLY If 5.2 Had Zero Errors AND 5.3 Matches Expected Target)
```sh
reboot
```

---

## 6. Emergency Recovery Protocol (Only Way Back to Stock After Step 5)

If soft-bricked or reverting to stock after Step 5 (requires intact stock U-Boot):
1. Extract `04_recovery_tool_windows/MIWIFIRepairTool.x86.zip` to `C:\ax3600\repair\`.
2. Disable Wi-Fi and virtual NICs (VMware/WSL/VPN), keeping ONLY the physical Ethernet NIC wired to AX3600 **LAN1**. Allow `MIWIFIRepairTool.x86.exe` through Windows Firewall for that isolated NIC (re-enable all security immediately after recovery).
3. Set that Ethernet NIC IPv4 to static `192.168.31.100` / mask `255.255.255.0` (blank gateway/DNS).
4. Run `MIWIFIRepairTool.x86.exe` **as Administrator**, select region-appropriate stock firmware (`01_stock_1.0.17/miwifi_r3600_firmware_5da25_1.0.17.bin` for CN) and the isolated Ethernet NIC.
5. Unplug AX3600 power -> hold Reset pin -> plug power -> release Reset when front LED blinks **orange**.
6. Wait until the tool reports completion **AND** the LED blinks **blue** -> power-cycle AX3600 -> restore Windows Ethernet IPv4 to DHCP and re-enable firewall/Wi-Fi.
