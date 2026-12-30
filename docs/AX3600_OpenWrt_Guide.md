# 小米 AX3600 刷入 OpenWrt 25.12.6 保姆级离线实战指南

> **写给第一次刷路由器的新手**：本教程已把每一步拆解成“点哪里、敲什么、屏幕出现什么算正常、出现什么立刻停”，**完全不需要懂 Linux**，只要严格按顺序核对就能稳稳完成。

---

## 一、1 分钟看懂全流程（为什么要分这几步？）

整个刷机大约需要 **20~35 分钟**，一共 6 步，每一步的目的非常简单：

```text
[准备] 记下家里宽带信息、拷贝文件到 C:\ax3600\、只用一根网线直连电脑和路由器 LAN 口
   │
   ▼
[第 1 步] 降级到小米官方 1.0.17（约 5 分钟）
          └─ 目的：新版本小米系统锁死了后台权限，只有 1.0.17 能打开 SSH 调试通道
   │
   ▼
[第 2 步] 用 xmir-patcher 开 SSH + 备份原厂数据（约 5 分钟）
          └─ 目的：拿到路由器最高管理权限，并把路由器原厂校准数据备份存好（万一以后恢复用）
   │
   ▼
[第 3 步] 登录路由器 SSH 做体检 + 设保护开关（约 3 分钟）
          └─ 目的：确认连的是 AX3600 本尊、核对备份有没有漏、顺手开启启动保护开关
   │
   ▼
[第 4 步] 刷入 OpenWrt“过渡系统” initramfs（约 5 分钟）
          └─ 目的：小米原厂系统不能直接刷正式版 OpenWrt，必须先刷一个跑在内存里的临时 OpenWrt 当跳板
   │
   ▼
[第 5 步] 在临时 OpenWrt 网页里刷入“正式版” OpenWrt 25.12.6（约 4 分钟）
          └─ 目的：把正式版 OpenWrt 永久写入闪存（注意：这一步会清空覆盖原来的小米系统）
   │
   ▼
[第 6 步] 开 Wi-Fi、设密码、接宽带、装中文、重启验收（约 5~10 分钟）
          └─ 目的：OpenWrt 首次开机默认关闭 Wi-Fi，在 Windows 上把 Wi-Fi 打开后就能换回 Mac 愉快使用了！
```

### ⚠️ 开刷前必须知道的 3 个事实（已在 25.12.6 官方镜像源码证实）
1. **关于原厂系统是否保留**：
   - 第 4 步刷完过渡系统时，另一半闪存里的小米原厂系统暂时还在。
   - **第 5 步刷入正式版时，OpenWrt 官方升级程序会自动格式化两个系统分区并改为单系统**（约 35.75 MiB 放内核 + 约 210.25 MiB 放系统与插件空间），**小米原厂系统会被彻底覆盖**，不能靠改设置切回小米系统。
   - 以后如果还想变回小米原厂系统，**只能用第 8 步的小米官方修复工具（Windows 有线直连）重刷**。因为全程没有动原厂底层引导（U-Boot），常规软砖都可以用它救回，但严重闪存硬件损坏或无线校准区丢失超出工具能力，所以**第 2 步备份非常重要**。
2. **关于 Wi-Fi 默认关闭**：刚刷完 OpenWrt 时路由器**没有 Wi-Fi 信号**，必须用带网口的 Windows 电脑插网线打开 Wi-Fi。
3. **关于性能预期**：OpenWrt 官方主线固件不含高通闭源 NSS 硬件加速，转发全靠 AX3600 的四核 CPU（普通家庭千兆宽带跑满没问题，重度同时跑 VPN/SQM 时 CPU 占用会偏高）。

---

## 二、新手必看：4 个 Windows 基础操作技巧（看懂不迷路）

刷机过程中会反复用到下面 4 个最基础操作，先花 30 秒看懂：

### 技巧 1：怎么分辨你正在给“电脑”敲命令，还是给“路由器”敲命令？
后面教程会开黑框框（终端 / PowerShell）。**千万不要把路由器的命令敲到电脑里，也不要把电脑的命令敲到路由器里！**看每行最左边的提示符一眼就能分辨：
* **`PS C:\ax3600\...>`** → 这是 **【💻 Windows 电脑终端】**（用来运行 `.\run.bat`、`ssh`、`scp`、`ipconfig`、`Get-ChildItem`）
* **`root@XiaoQiang:~#`** → 这是 **【📡 小米路由器 SSH 窗口】**（用来运行 `cat /proc/mtd`、`md5sum`、`ubiformat`、`nvram`）
* **`root@OpenWrt:~#`** → 这是 **【📡 OpenWrt 路由器 SSH 窗口】**（用来运行 `sha256sum`、`sysupgrade`、`apk`）

### 技巧 2：怎么在 Windows 任意文件夹里打开终端？（Win10 / Win11 通用！）
Win11 可以右键点「在终端中打开」，但 Win10 右键可能没有这个选项。**最通用的万能打开方式**：
1. 双击打开目标文件夹（比如 `C:\ax3600\xmir-patcher-main`）。
2. 用鼠标**点一下窗口顶部显示路径的白色地址栏**（让路径变蓝选中）。
3. 直接打字输入 **`powershell`**，按一下 **回车键（Enter）**，就会直接弹出位于当前文件夹的黑框框终端！

### 技巧 3：在黑框框终端里怎么粘贴命令、怎么输密码？
* **粘贴**：在网页或文档里复制命令后，切到黑框框里**点一下鼠标右键**（或者按 `Ctrl + Shift + V`）就会把命令粘进去，确认没错再按回车执行。
* **输密码**：登录 SSH 时看到 `password:`，**键盘打字屏幕上不会显示任何字符或星号，光标也不会动**——这不是卡死也不是键盘坏了！直接盲打完密码（比如 `root`）按回车就行。

### 技巧 4：怎么一键打开 Windows 网卡设置？（改自动获取 IP / 改静态 IP 用）
按键盘上的 **`Win + R`**（Windows 徽标键 + R 键）弹出运行框 → 输入 **`ncpa.cpl`** → 按回车，就能直接看到电脑所有的“以太网（有线网卡）”和“WLAN（Wi-Fi）”图标！

---

## 三、必备文件清单与官方下载校验表（SHA256 / MD5）

> **Windows 一键下载与校验**：克隆或下载本仓库后，在仓库目录运行 `powershell -ExecutionPolicy Bypass -File .\scripts\download_and_verify.ps1`，即可自动从官方源下载全部文件到 `C:\ax3600\` 并校验 SHA256。

- 小米官方 1.0.17：[官方 CDN 直链](https://cdn.cnbj1.fds.api.mi-img.com/xiaoqiang/rom/r3600/miwifi_r3600_firmware_5da25_1.0.17.bin)
- OpenWrt 25.12.6 过渡固件：[OpenWrt 官方直链](https://downloads.openwrt.org/releases/25.12.6/targets/qualcommax/ipq807x/openwrt-25.12.6-qualcommax-ipq807x-xiaomi_ax3600-initramfs-factory.ubi)
- OpenWrt 25.12.6 正式固件：[OpenWrt 官方直链](https://downloads.openwrt.org/releases/25.12.6/targets/qualcommax/ipq807x/openwrt-25.12.6-qualcommax-ipq807x-xiaomi_ax3600-squashfs-sysupgrade.bin)
- 开 SSH 工具：[openwrt-xiaomi/xmir-patcher](https://github.com/openwrt-xiaomi/xmir-patcher/archive/refs/heads/main.zip)
- 小米官方修复工具：[官方 CDN 直链](https://cdn.cnbj1.fds.api.mi-img.com/xiaoqiang/tools/MIWIFIRepairTool.x86.zip)

| 目录 / 文件 | 用途 | 精确字节数 | SHA256 / MD5 |
| --- | --- | ---: | --- |
| `01_stock_1.0.17/miwifi_r3600_firmware_5da25_1.0.17.bin` | 小米官方 1.0.17 降级与救砖固件 | `28312508` | SHA256: `dfbe347339903f2ae348be2e4b6434cc77dfd2247d970d7be7b3eac76731dd40`<br>MD5: `c8c2bca2b2faac5e6a75d2bce8a5da25` |
| `02_openwrt_25.12.6/openwrt-25.12.6-qualcommax-ipq807x-xiaomi_ax3600-initramfs-factory.ubi` | OpenWrt **过渡引导固件**（第 4 步用） | `14942208` | SHA256: `994f415609a058ee44ab4fa92712c0cdb4e754aabb0abb0a70a0d0d9652ec357`<br>MD5: `d0dff5c0f466e80e29e2f9eb8075d098` |
| `02_openwrt_25.12.6/openwrt-25.12.6-qualcommax-ipq807x-xiaomi_ax3600-squashfs-sysupgrade.bin` | OpenWrt **正式系统固件**（第 5 步用） | `13568268` | SHA256: `b4d26d71e913a12e9f35a362cc360d8de9e513563b8bbe1e7c8dc43796726729`<br>MD5: `402c2672edc9fbbc7d99544155bb231f` |
| `03_ssh_tool/xmir-patcher-main.zip` | 开 SSH 与全分区备份工具（内置便携 Python） | `10647839` | SHA256: `236a01abe8bf229625e09bbb43f1b2342bf3998ba37f09dc9703949b9ddbbb04` |
| `04_recovery_tool_windows/MIWIFIRepairTool.x86.zip` | 小米官方 Windows 救砖修复工具 | `979690` | SHA256: `436e57a5e2daf1c5b4ece8851a7b7517c1fbc9e69acba8fac3806aa160f251b5` |

---

## 四、动手前的 5 项准备工作（逐条打钩，避免中途抓瞎）

1. **记下你家原本的网络信息**（降级后路由器里的设置会被清空）：
   - 机身底部的地区（国行还是国际版）和当前固件版本号。
   - 家里宽带的 **PPPoE 账号和密码**（如果是光猫拨号、路由器动态 IP 上网则不需要）、IPTV/VLAN、端口转发或静态 IP 绑定记录。
2. **把全部必备文件准备好在 Windows 本地纯英文目录 `C:\ax3600\`**：
   - 推荐直接运行本仓库的 `powershell -ExecutionPolicy Bypass -File .\scripts\download_and_verify.ps1` 自动下载并校验到 `C:\ax3600\`（或手动按上表目录结构下载放入 `C:\ax3600\`，切勿放在中文路径或桌面）。
   - 顺手把 `C:\ax3600\04_recovery_tool_windows\MIWIFIRepairTool.x86.zip` 右键「全部解压缩」到 `C:\ax3600\repair\` 放着备用。
3. **按正确方式插好网线（非常关键！）**：
   - 看 AX3600 路由器背面：最靠近电源圆孔的第一个网口（标着 **WAN**）→ **拔掉网线，留空不插！**
   - 旁边另外三个标着 **LAN** 的网口，任选一个（建议选 **LAN1**）插上网线，网线另一头插到 **Windows 电脑的网线接口**。
   - *为什么要拔掉 WAN 口？* 防止你家光猫/主路由也是 `192.168.1.1` 或 `192.168.31.1`，跟 AX3600 抢地址导致连错路由器！
4. **把 Windows 电脑调整到“纯净直连状态”**：
   - **关闭电脑上的 Wi-Fi**（点任务栏右下角网络图标把 Wi-Fi 关掉；*除非你一边刷机一边要用 Windows 上的 AI 助手，那请让电脑 Wi-Fi 连**手机热点**，不要连家里主路由 Wi-Fi*）。
   - **退出所有代理软件 / VPN / 游戏加速器**（如 Clash、v2ray、公司 VPN）。
   - **确认有线网卡是“自动获取 IP”**：按 `Win + R` 输入 `ncpa.cpl` 回车 → 右键「以太网」→「属性」→ 双击「Internet 协议版本 4 (TCP/IPv4)」→ 确认勾选了 **「自动获得 IP 地址」** 和 **「自动获得 DNS 服务器地址」** → 点确定。
   - **防止电脑刷到一半睡着**：Windows「设置 → 系统 → 电源和睡眠」，把“睡眠”临时改成「从不」。
5. **认识 AX3600 正面指示灯（刷写与重启期间严禁拔电！）**：
   - **黄/橙灯常亮**：开机启动中（正常，耐心等 1~2 分钟）。
   - **橙灯闪烁**：正在刷写固件或处于恢复刷机模式（**绝对不要断电**）。
   - **蓝灯闪烁**：官方修复工具刷机完成（等电脑工具界面也提示成功再断电重启）。
   - **蓝灯常亮**：小米原厂系统正常开机完成。

---

## 第一步：降级到小米官方 1.0.17 固件

> **这一步在干嘛？** 把小米路由器退回到官方早期版本 `1.0.17`，这样第二步才能解锁 SSH 调试权限。如果后台已经显示 `1.0.17`，直接跳到第二步。

1. 打开 Windows 浏览器（Edge / Chrome），在地址栏输入 **`http://192.168.31.1`** 回车，输入密码登录小米路由器后台。
   - *如果打不开 `192.168.31.1`*：检查电脑 Wi-Fi 和代理是否已关；按技巧 2 打开一个 Windows 终端，输入 `ipconfig` 回车，看「以太网」下面「默认网关」是不是 `192.168.31.1`（如果连 IP 都没拿到，拔插一下网线再试）。
2. 在小米网页后台：点击顶部 **「常用设置」** → 点击左侧 **「系统状态」** → 在右侧找到 **「手动升级」** 按钮点一下。
3. 弹出选择文件框后，选中 **`C:\ax3600\01_stock_1.0.17\miwifi_r3600_firmware_5da25_1.0.17.bin`**，点击 **「开始升级」**。
4. 页面会出现进度条，路由器指示灯会变橙灯闪烁然后重启，**期间绝对不要碰电源线！** 耐心等待约 **3~5 分钟**，直到指示灯重新变为 **蓝灯常亮**。
5. 重新在浏览器打开 **`http://192.168.31.1`**：
   - 如果页面变成了全新初始向导，并提示「未检测到网线接入 WAN 口」，不要慌，点页面上的 **「跳过」** 或 **「继续配置」**，随便设一个临时 Wi-Fi 名称，并设一个简单好记的 **小米网页管理密码**（比如 `admin1234`，**记住它，第二步要输**）。
   - 进后台后再次点「常用设置 → 系统状态」，**亲眼确认页面上的系统版本号已经显示 `1.0.17`**！

> **❌ 异常停止条件**：如果你的机器是国际版（例如 `3.0.22`），网页手动升级可能会弹窗报错“固件不匹配 / 校验失败”。此时**先停下来**，确认机身底部型号确为 `R3600 / AX3600`，先了解国际版跨区降级说明并确认备好对应固件后，再决定是否按第 8 步官方修复工具刷入 `1.0.17`。

---

## 第二步：用 xmir-patcher 开启 SSH 并备份原厂全分区

> **这一步在干嘛？** ① 打开路由器隐藏的 SSH 调试开关，把 SSH 密码设为 `root`；② 把路由器出厂自带的所有重要底层数据（特别是无线射频校准参数 `0:ART` 和设备信息 `bdata`）完整备份到电脑。

### 2.1 解压并开启 SSH

1. 打开 `C:\ax3600\03_ssh_tool\`，右键 **`xmir-patcher-main.zip`** →「全部解压缩」→ 解压到 **`C:\ax3600\xmir-patcher-main\`**。
   - **核对目录层级**：点进 `C:\ax3600\xmir-patcher-main\` 后，应该直接能看到 `run.bat`、`!START.bat`、`connect2.py` 这些文件（如果里面多套了一层 `xmir-patcher-main` 文件夹，就再点进里面那一层）。
2. 在能直接看到 `run.bat` 的文件夹地址栏输入 **`powershell`** 按回车，打开 **【💻 电脑终端】**（提示符形如 `PS C:\ax3600\xmir-patcher-main>`）。
3. 在 **【💻 电脑终端】** 中复制运行下面这条命令（*注意：新版主菜单按 `2` 注释掉了 `1.0.17` 入口，所以不要按菜单 `2`，直接跑这条专用命令！*）：
   ```powershell
   .\run.bat connect2.py
   ```
   - 如果 Windows 防火墙弹出安全警报，勾选「专用网络」点 **允许访问**。
   - 终端会提示 `Enter device password:`（输入路由器管理密码）→ 输入你在第一步设置的 **小米网页管理密码**，按回车。
   - 接下来屏幕会停住 **20~30 秒**（路由器在生成加密密钥，很正常，不要关窗口！）。
4. **✅ 看到什么算成功？** 屏幕最后出现这一行字就代表 SSH 已成功打开：
   ```text
   #### Connection to device R3600 is OK ####
   ```

> **⚠️ 极其重要的两条提醒**：
> 1. **`xmir-patcher` 已经把路由器的 SSH 密码统一改成了 `root`**（用户名 `root`，密码 `root`），后面登录 SSH 时不要再输小米网页密码！
> 2. **从现在开始，直到第四步刷完过渡系统之前，不要手动重启或给路由器断电**！因为 `1.0.17` 上开的这个 SSH 重启后可能失效（如果真不小心重启连不上了，再重跑一遍 `.\run.bat connect2.py` 就好）。

### 2.2 一键备份原厂全部分区

1. 就在刚刚同一个 **【💻 电脑终端】** 窗口里，输入并回车打开主菜单：
   ```powershell
   .\run.bat
   ```
2. 看菜单第 1 行是不是 `1 - Set IP-address (current value: 192.168.31.1)`（如果不是，先输 `1` 回车，再输入 `192.168.31.1` 回车）。
3. 在 `Select:` 后面输入 **`4`** 按回车（对应 `4 - Create full backup`）。
4. 终端会逐个下载十几个分区（大约需要 1~2 分钟），**留心看滚动的文字里有没有出现 `ERROR`**。
5. 等最后出现 `Completed!` 后，在 `Select:` 后面输入 **`0`** 按回车退出程序。

> **🚨 绝对不能点的菜单（防手滑变砖！）**：
> - **不要点 `6`（Install permanent SSH）**：会改写底层 `bdata` 分区，刷 OpenWrt 完全不需要。
> - **不要点 `7`（Install firmware）**：走下面手动官方步骤更安全透明。
> - **绝对不要点 `8 → 7`（Install Breed）**：AX3600 不支持 Breed，点了直接变硬砖！

### 2.3 检查备份文件大小（不能只看 `Completed!`！）

*为什么必须查这一步？* 因为 `xmir-patcher` 备份脚本遇到某个分区失败时会悄悄跳过、留下 0 字节或残缺文件，最后却依然打印 `Completed!`。

在 **【💻 电脑终端】** 运行：
```powershell
Get-ChildItem C:\ax3600\xmir-patcher-main\backups\*.bin | Select Name, Length
```
* **✅ 正常输出示例**（应该能看到十多个 `.bin` 文件，且 **`Length` 全都大于 0**，特别要能看到含 **`bdata`**、**`0ART`**、**`MIBIB`**、**`APPSBL`**、**`rootfs`**、**`rootfs1`** 的文件）：
  ```text
  Name                   Length
  ----                   ------
  ...
  mtd7_0ART.bin          262144
  mtd9_bdata.bin         524288
  mtd12_rootfs.bin     37486592
  mtd13_rootfs1.bin    37486592
  ...
  ```
  *(注：不同批次分区序号可能略有差异，下一步连进路由器看 `cat /proc/mtd` 后，我们要把每个文件的 `Length` 和路由器真实分区大小再精确对一遍，确认无误后把整个 `backups` 文件夹复制到 U 盘或网盘另存一份！)*

---

## 第三步：SSH 登录路由器、做实机体检、开启保护开关

> **这一步在干嘛？** 正式连进路由器的命令行后台，确认它确实是 AX3600、核对分区表和备份大小、记下原厂原始参数，再打开启动保护开关。

### 3.1 登录路由器 SSH

在 **【💻 电脑终端】** 运行：
```powershell
ssh -o HostKeyAlgorithms=+ssh-rsa root@192.168.31.1
```
* 第一次连接会问：`Are you sure you want to continue connecting (yes/no/[fingerprint])?` → 输入 **`yes`** 按回车。
* 接着提示：`root@192.168.31.1's password:` → **盲打 `root` 按回车**（屏幕不会显示任何字或星号，输完直接回车！）。
* **✅ 成功标志**：行首提示符变成 **`root@XiaoQiang:~#`** —— 恭喜，你现在已经在 **【📡 小米路由器窗口】** 里了！
* *常见小报错处理*：
  - 若报 `no matching key exchange method` → 改成：`ssh -o HostKeyAlgorithms=+ssh-rsa -o KexAlgorithms=+diffie-hellman-group14-sha1 root@192.168.31.1`
  - 若报红字 `REMOTE HOST IDENTIFICATION HAS CHANGED!` → 确认你确实连的是 AX3600（且已拔掉 WAN、关了家里 Wi-Fi），先运行 `ssh-keygen -R 192.168.31.1` 清除旧记录再重连。

### 3.2 全面只读体检 + 精确核对备份字节数

把下面这一整段复制粘进 **【📡 小米路由器窗口 `root@XiaoQiang:~#`】** 执行（全都是只读查看命令，不会改动任何东西）：
```sh
nvram get model
cat /proc/mtd
cat /proc/cmdline
cat /proc/mounts
nvram get flag_boot_rootfs
nvram get flag_last_success
nvram get flag_boot_success
nvram get flag_try_sys1_failed
nvram get flag_try_sys2_failed
nvram get flag_ota_reboot
ubinfo -a
df -h /tmp
free
```

**怎么看懂这一大段输出？（只需重点盯这 4 处，建议把整段输出复制保存进记事本备查！）**：
1. **`nvram get model`**：必须输出 **`R3600`**（如果不是，说明你连错设备了，立刻停止！）。
2. **`cat /proc/mtd`**：重点看最后几行，正常应类似下面这样：
   ```text
   mtd12: 023c0000 00020000 "rootfs"
   mtd13: 023c0000 00020000 "rootfs_1"
   ```
   - **✅ 核对**：`mtd12` 引号里必须是 `"rootfs"`，`mtd13` 引号里必须是 `"rootfs_1"`，第二列大小都是 `023c0000`。
   - **❌ 止损红线**：如果编号或名字对不上，**立刻停止**，不要照抄第四步的 `/dev/mtd12` 或 `/dev/mtd13`！
3. **顺手核对第二步的备份文件有没有少字节**：
   - `cat /proc/mtd` 第二列是十六进制（比如 `00080000`、`023c0000`）。**怎么秒换算成字节数？** 在任意一个 **【💻 电脑 PowerShell 终端】** 里直接输入 `0x` 加上那串数字按回车就行！例如输入 `0x023c0000` 回车，PowerShell 直接告诉你等于 `37486592`！
   - 常用几个大小速查：`00040000` = `262144`、`00080000` = `524288`、`00100000` = `1048576`、`023c0000` = `37486592`。
   - 确认关键分区（`bdata`、`0ART`、`MIBIB`、`APPSBL`、`rootfs`、`rootfs_1`）在 `backups\` 里大小**完全对得上**后，现在就把 `C:\ax3600\xmir-patcher-main\backups\` 整个文件夹复制到 U 盘或移动硬盘留一份异地备份！
4. **`df -h /tmp`**：看 `Available`（可用空间）应明显大于 `20M`（通常有 200M 左右，足够放 14.2M 固件）。

### 3.3 开启 U-Boot 启动等待与串口保护

继续在 **【📡 小米路由器窗口 `root@XiaoQiang:~#`】** 执行：
```sh
nvram set boot_wait=on
nvram set uart_en=1
nvram set bootdelay=3
nvram commit
```
再单独运行核对命令：
```sh
nvram get boot_wait
nvram get uart_en
```
* **✅ 正常输出**：第一行输出 `on`，第二行输出 `1`。
* **保持这个【📡 小米路由器窗口】不要关闭**，马上进入第四步！

---

## 第四步：上传并刷入 OpenWrt 过渡固件（initramfs-factory.ubi）

> **这一步在干嘛？** 把 OpenWrt 过渡固件传到路由器的临时内存目录 `/tmp/`，核对没传坏之后，把它刷进路由器里**当前没在用的另一半系统分区**，再切换启动开关重启进入临时 OpenWrt。

### 4.1 把过渡固件传到路由器（注意：在【💻 新开的电脑终端】里操作！）

1. 保持原来的路由器黑框框开着不动！
2. 用 Windows 文件管理器打开 **`C:\ax3600\02_openwrt_25.12.6\`**，点顶部地址栏输入 **`powershell`** 回车，**新开第二个【💻 电脑终端】窗口**（确认提示符是 `PS C:\ax3600\02_openwrt_25.12.6>`）。
3. 在这个 **【💻 新开的电脑终端】** 执行上传命令（提示输密码时盲打 **`root`** 回车）：
   - **Windows 11 用户（优先执行这条）**：
     ```powershell
     scp -O -o HostKeyAlgorithms=+ssh-rsa openwrt-25.12.6-qualcommax-ipq807x-xiaomi_ax3600-initramfs-factory.ubi root@192.168.31.1:/tmp/initramfs-factory.ubi
     ```
   - **Windows 10 用户（如果上面那条报错 `unknown option -- O`，删掉 `-O` 改用这条）**：
     ```powershell
     scp -o HostKeyAlgorithms=+ssh-rsa openwrt-25.12.6-qualcommax-ipq807x-xiaomi_ax3600-initramfs-factory.ubi root@192.168.31.1:/tmp/initramfs-factory.ubi
     ```
   - **✅ 正常表现**：几秒钟进度条跑到 `100%   14MB` 自动结束返回提示符。
   - *(若报 `No such file or directory`，检查你的提示符路径是不是 `C:\ax3600\02_openwrt_25.12.6`；若报 `no matching key exchange method`，追加 `-o KexAlgorithms=+diffie-hellman-group14-sha1`。)*

### 4.2 在路由器上检查文件有没有传坏（切回【📡 小米路由器窗口】！）

鼠标点回**第一个窗口（提示符是 `root@XiaoQiang:~#`）**，运行：
```sh
md5sum /tmp/initramfs-factory.ubi
ls -l /tmp/initramfs-factory.ubi
```
* **✅ 必须看到这两项一字不差**：
  - 第一行开头的 MD5 必须严格等于：**`d0dff5c0f466e80e29e2f9eb8075d098`**
  - 第二行中间的数字（字节大小）必须严格等于：**`14942208`**
* **❌ 只要差一个字符**：运行 `rm /tmp/initramfs-factory.ubi` 删掉，回到 4.1 重新上传！

### 4.3 确定现在在用哪一半分区（三方核对，照着样例对号入座！）

继续在 **【📡 小米路由器窗口 `root@XiaoQiang:~#`】** 执行下面这段只读检查：
```sh
nvram get flag_boot_rootfs
tr ' ' '\n' < /proc/cmdline | grep ubi
cat /sys/class/ubi/ubi0/mtd_num
for f in /sys/class/ubi/ubi[0-9]*/mtd_num; do [ -r "$f" ] && echo "$f = $(cat "$f")"; done
```

**怎么看懂输出？直接对照下面两个真实样例：**

* **👉 如果你的屏幕输出长这样（属于【情况 A】）**：
  ```text
  0
  ubi.mtd=rootfs
  12
  /sys/class/ubi/ubi0/mtd_num = 12
  ```
  *(解读：三个证据全指向 `0 / rootfs / mtd12`，而且 `13` 没有出现在 `ubi*/mtd_num` 里说明 `mtd13` 空闲没被占用 → **下面只执行【情况 A】的命令，刷入 `mtd13`**！)*

* **👉 如果你的屏幕输出长这样（属于【情况 B】）**：
  ```text
  1
  ubi.mtd=rootfs_1
  13
  /sys/class/ubi/ubi0/mtd_num = 13
  ```
  *(解读：三个证据全指向 `1 / rootfs_1 / mtd13`，而且 `12` 没有出现在 `ubi*/mtd_num` 里说明 `mtd12` 空闲没被占用 → **下面只执行【情况 B】的命令，刷入 `mtd12`**！)*

* **❌ 什么时候必须立刻停止？**
  - 如果第一行是空的（没输出 `0` 也没输出 `1`）；
  - 或者三个数字/名字互相打架（比如第一行是 `0`，第三行却是 `13`）；
  - 或者 `mtd_num` 列表里同时出现了 `12` 和 `13`（说明目标分区正在被使用）；
  → **立刻停下不要刷**，把整段屏幕输出发给 AI 或查明原因再动手！

### 4.4 刷入过渡固件（二选一！只复制与你上面对应的那一条！）

在 **【📡 小米路由器窗口 `root@XiaoQiang:~#`】** 中，**严格二选一执行**：

* **【情况 A 专用】当前在 `mtd12` → 刷入非活动的 `mtd13`**：
  ```sh
  ubiformat /dev/mtd13 -y -f /tmp/initramfs-factory.ubi -s 2048 -O 2048 && nvram set flag_boot_rootfs=1 && nvram set flag_last_success=1 && nvram set flag_try_sys1_failed=0 && nvram set flag_try_sys2_failed=0 && nvram set flag_ota_reboot=0 && nvram commit
  ```

* **【情况 B 专用】当前在 `mtd13` → 刷入非活动的 `mtd12`**：
  ```sh
  ubiformat /dev/mtd12 -y -f /tmp/initramfs-factory.ubi -s 2048 -O 2048 && nvram set flag_boot_rootfs=0 && nvram set flag_last_success=0 && nvram set flag_try_sys1_failed=0 && nvram set flag_try_sys2_failed=0 && nvram set flag_ota_reboot=0 && nvram commit
  ```

* **✅ 正常刷写输出长什么样？**（大概 10~20 秒跑完，全程不能有 `error:` 或 `failed`）：
  ```text
  ubiformat: mtd13 (nand), size 37486592 bytes (35.8 MiB), 286 eraseblocks of 131072 bytes (128.0 KiB), min. I/O size 2048 bytes
  ubiformat: flashing eraseblock 113 -- 100% complete
  ubiformat: formatting eraseblock 285 -- 100% complete
  ```
* **❌ 如果出现 `error` / `failed`**：不要慌、不要关窗口、不要重试、也**千万不要 `reboot`**，保留屏幕全部日志排查！

### 4.5 先核对启动开关，确认无错后再单独重启

1. 在 **【📡 小米路由器窗口】** 先运行只读核对（不会重启）：
   ```sh
   nvram get flag_boot_rootfs
   nvram get flag_last_success
   nvram get flag_try_sys1_failed
   nvram get flag_try_sys2_failed
   nvram get flag_ota_reboot
   ```
   - **✅ 核对**：情况 A 应依次输出 `1`、`1`、`0`、`0`、`0`；情况 B 应依次输出 `0`、`0`、`0`、`0`、`0`。
2. **确认上面刷写零报错且 5 个数字全对后，再单独执行重启**：
   ```sh
   reboot
   ```
3. **耐心等待 1~2 分钟**（期间绝对不要断电）。
4. 在 **【💻 电脑终端】** 输入 `ipconfig` 回车，看「以太网」下的 IPv4 地址是不是已经变成 **`192.168.1.xxx`**、默认网关变成 **`192.168.1.1`**！
   - *如果还是 `192.168.31.xxx` 或显示“媒体已断开”*：把电脑这头的网线拔出来等 3 秒再插回去，或在 **【💻 电脑终端】** 依次运行 `ipconfig /release` 和 `ipconfig /renew` 刷新一次。

---

## 第五步：刷入正式版 OpenWrt 25.12.6（最关键的一步！）

> **这一步在干嘛？** 第四步进来的只是临时过渡系统（存在内存里，重启就会清空）。这一步我们要把正式版 OpenWrt 永久写进路由器闪存。
> **⚠️ 再次提醒**：这一步执行后，**原来的小米双系统会被清空覆盖成 OpenWrt 单系统**。开刷前确认：① 第 2 步的 `backups` 已核对字节数并另存 U 盘/硬盘；② `C:\ax3600\repair\` 救砖工具和 `1.0.17` 固件就在硬盘里；③ 供电稳定。

### 5.1 先核验设备身份与临时系统状态（强烈推荐，30 秒搞定）

在 **【💻 电脑终端】** 登录 OpenWrt 临时系统（**密码为空，直接回车**；如提示 `yes/no` 输 `yes`）：
```powershell
ssh root@192.168.1.1
```
看到提示符变成 **`root@OpenWrt:~#`** 后，在 **【📡 OpenWrt 路由器窗口】** 运行：
```sh
cat /tmp/sysinfo/board_name
cat /etc/openwrt_release
cat /proc/mtd
cat /proc/mounts
grep -n -A20 'xiaomi,ax3600' /lib/upgrade/platform.sh
```
* **✅ 正常核对**：
  - 第一行必须输出 **`xiaomi,ax3600`**；
  - `DISTRIB_RELEASE` 应为 **`'25.12.6'`**；
  - `/proc/mounts` 里的根挂载 `/` 应为 **`tmpfs`**（说明当前确实在过渡系统里）。

### 5.2 用网页端刷入正式版（最推荐！点几下鼠标，零命令行风险）

1. 打开 Windows 浏览器（建议按 `Ctrl + Shift + N` 开无痕窗口，防止浏览器记着旧页面缓存），地址栏输入 **`http://192.168.1.1`** 回车。
2. 看到蓝色的 OpenWrt 登录界面：`Username` 默认是 `root`，`Password` **留空不填**，直接点蓝色的 **Login** 按钮。
3. 进入首页（`Status → Overview`）先扫一眼确认：`Model` 显示 **`Xiaomi Mi AIoT Router AX3600`**，`Firmware Version` 显示 **`OpenWrt 25.12.6`**。
4. 点击页面最顶部菜单栏的 **`System`**（系统）→ 在下拉里点 **`Backup / Flash Firmware`**（备份/刷写固件）。
5. 鼠标往下滚，找到 **`Flash new firmware image`**（刷写新固件），点蓝色按钮 **`Flash image...`** → 弹窗里点 **`Browse...`**（浏览）→ 选中本地文件：
   **`C:\ax3600\02_openwrt_25.12.6\openwrt-25.12.6-qualcommax-ipq807x-xiaomi_ax3600-squashfs-sysupgrade.bin`**
   → 点 **`Upload`**（上传）。
6. 几秒后弹出校验确认框，**这一页最关键，必须盯紧两处**：
   - **第一处**：找到 **`Keep settings and retain the current configuration`**（保留当前配置），**把前面的勾取消掉（不要打勾！）**。
   - **第二处**：看页面上列出的 **`SHA256`**，核对前几位和后几位必须严格等于：
     **`b4d26d71e913a12e9f35a362cc360d8de9e513563b8bbe1e7c8dc43796726729`**
   - *(如果页面弹出红字兼容性警告，不要强行勾选 Force 绕过，停下来检查是不是选错文件了！)*
7. 两处确认无误后，点 **`Continue`**（继续）开始正式刷写！
8. **严禁断电！** 页面会显示正在写入并转圈等待重连，中间可能断开或报错，完全正常，**耐心等满 2~3 分钟**，直到浏览器自动刷新回登录页（或手动刷新 `http://192.168.1.1` 能重新登录，且页面顶部不再有临时系统 `initramfs` 的提示横幅），恭喜——**正式版 OpenWrt 25.12.6 已经彻底刷好了！**

### 5.3 备选：SSH 命令行刷入（仅在网页打不开时才用）

1. 在 **`C:\ax3600\02_openwrt_25.12.6\`** 打开的 **【💻 电脑终端】** 上传正式固件（密码留空直接回车；Win10 若报 `unknown option -- O` 删掉 `-O`）：
   ```powershell
   scp -O openwrt-25.12.6-qualcommax-ipq807x-xiaomi_ax3600-squashfs-sysupgrade.bin root@192.168.1.1:/tmp/sysupgrade.bin
   ```
2. 切回 **【📡 OpenWrt 路由器窗口 `root@OpenWrt:~#`】**，**先只跑校验和干跑测试（不会开始刷写）**：
   ```sh
   sha256sum /tmp/sysupgrade.bin
   wc -c < /tmp/sysupgrade.bin
   sysupgrade -T /tmp/sysupgrade.bin
   echo "test exit code: $?"
   ```
   - **✅ 必须三项全对**：SHA256 = `b4d26d71e913a12e9f35a362cc360d8de9e513563b8bbe1e7c8dc43796726729`、字节数 = `13568268`、`test exit code: 0` 且无警告。
3. **三项全对后，再单独执行写入命令（严禁断电，等 2~3 分钟重启）**：
   ```sh
   sysupgrade -n /tmp/sysupgrade.bin
   ```

---

## 第六步：新手初始化（设密码 → 开 Wi-Fi → 接宽带 → 装中文 → 重启验收）

> **这一步在干嘛？** 把空壳 OpenWrt 配成一台真正能上网、有 Wi-Fi、带中文界面的好用路由器。**完成 6.1 和 6.2 开启 Wi-Fi 后，就可以切回 Mac 连 Wi-Fi 操作了！**

### 6.1 设置路由器管理员密码
1. 浏览器访问 `http://192.168.1.1`（用户名 `root`，密码留空直接 Login）。
2. 点顶部 **`System`** → **`Administration`**（管理权）。
3. 在 `Password` 和 `Confirmation` 两栏输入你的新管理密码（记住它！以后登录网页和 SSH 都用这个密码），滚到底部点 **`Save`**。

### 6.2 开启 2.4G 和 5G Wi-Fi（教你怎么认 3 张无线卡！）
1. 点顶部 **`Network`**（网络）→ **`Wireless`**（无线）。
2. 你会看到 **3 组无线设备**（因为 AX3600 硬件有 3 颗无线芯片）：
   - 看每组标题里的协议与频段：
     * 写着 **`802.11ax` + `5 GHz`**（或 `ac/ax` 且信道是 36/149）→ 这是 **5G 主无线**（主力高速 Wi-Fi）。
     * 写着 **`802.11ax` + `2.4 GHz`**（或 `b/g/n/ax`）→ 这是 **2.4G 主无线**（穿墙/智能家居用）。
     * 第三张比较低配的（通常 `QCA9889` / `802.11nac` 单流小天线）→ 这是小米原本的 **AIoT 扫描天线**，**不用管它，保持禁用即可**，省电又省内存！
3. 先点 **5G 主无线** 下方那一行右侧的 **`Edit`**（编辑）按钮：
   - 在上方 `Device Configuration`（设备配置）区域：
     * `General Setup` 标签页：`Mode` 选 `AX`、`Width`（频宽）选 **`80 MHz`**、**`Channel`（信道）务必固定选 `36` 或 `149`**（*千万别选 `auto` 或 `52~144`，那些是 DFS 雷达信道，开机要等好几分钟手机才搜得到！*）。
     * `Advanced Settings` 标签页：`Country Code`（国家代码）选 **`CN - China`**（或按当地法规选）。
   - 在下方 `Interface Configuration`（接口配置）区域：
     * `General Setup` 标签页：`ESSID` 填你想起的 5G Wi-Fi 名字（例如 `Home_5G`）。
     * `Wireless Security` 标签页：`Encryption`（加密）选 **`WPA2-PSK/WPA3-SAE Mixed Mode`**（兼容性最好；如果个别老设备连不上就改纯 `WPA2-PSK (CCMP)`），`Key` 填 Wi-Fi 密码（至少 8 位）。
   - 点右下角 **`Save`** 返回列表。
4. 用同样的方法点 **2.4G 主无线** 的 **`Edit`** 按钮：
   - `Channel` 选 **`1` / `6` / `11`** 任一个，`Width` 选 **`20 MHz`**，`Country Code` 选 **`CN - China`**。
   - `ESSID` 填 2.4G Wi-Fi 名字（例如 `Home_2.4G`），加密方式与密码同上，点 **`Save`** 返回列表。
5. 回到 `Wireless` 列表页面：分别点 5G 和 2.4G 那一行的 **`Enable`**（启用）按钮，最后点页面最右下角的蓝色 **`Save & Apply`**（保存并应用）！
6. 等约 15 秒，拿出手机或 Mac 搜一下 Wi-Fi，应该就能看到刚才起的名字并连上了！

### 6.3 接入家里宽带（⚠️ 插 WAN 口前先看你家光猫是不是 `192.168.1.1`！）

* **情况 1：你家是光猫自动拨号（原本路由器直接插网线就能上网），且光猫地址也是 `192.168.1.1`（绝大多数电信/联通/移动光猫都是！）**
  - **必须先改 OpenWrt 的管理 IP，再插 WAN 口网线**（否则两台 `192.168.1.1` 撞车会断网且打不开后台！）：
    1. 点顶部 **`Network`** → **`Interfaces`**（接口）→ 找到 **`lan`** 那一行点右侧 **`Edit`**。
    2. 把 **`IPv4 address`** 从 `192.168.1.1` 改成 **`192.168.10.1`**，点右下角 **`Save`** 返回列表。
    3. **最容易踩的坑！** 回到列表后，**不要直接点 `Save & Apply`**（直接点的话，因为地址变了浏览器 90 秒连不上，OpenWrt 会以为改坏了自动撤销回 `192.168.1.1`！）。必须点击 **`Save & Apply` 按钮最右边的白色小三角下拉箭头 `▾` → 在弹出的小菜单里点 `Apply unchecked`**（强制应用不回滚）！
    4. 等 10 秒，在 **【💻 电脑终端】** 依次运行 `ipconfig /release` 和 `ipconfig /renew`（或拔插一次网线），浏览器改打开 **`http://192.168.10.1`** 登录！
    5. 确认新地址能正常登录后，**把光猫过来的宽带网线插进 AX3600 的 WAN 口**，马上就能上网了！

* **情况 2：你家光猫改了桥接，需要路由器填宽带账号密码拨号**
  1. 把光猫网线插进 AX3600 的 **WAN 口**。
  2. 点顶部 **`Network`** → **`Interfaces`** → 找到 **`wan`** 点右侧 **`Edit`**。
  3. 把 **`Protocol`**（协议）从 `DHCP client` 改成 **`PPPoE`** → 点 **`Switch protocol`** 确认切换。
  4. 在 `PAP/CHAP username` 填宽带账号，`PAP/CHAP password` 填宽带密码 → 点 `Save` → 点 **`Save & Apply`**，稍等 10 秒即可拨号上网！

### 6.4 把界面变成简体中文（连上外网后操作，30 秒搞定！）
* **网页点几下就行（最推荐，不用敲命令）**：
  1. 点顶部 **`System`** → **`Software`**（软件包）。
  2. 点击顶部蓝色按钮 **`Update lists...`**（更新软件列表），等弹窗跑完点 `Dismiss` 关掉。
  3. 在 `Filter:` 搜索框输入 **`luci-i18n-base-zh-cn`**，下面列表出现后点右侧的 **`Install...`** → 弹窗里点 **`Install`**，等安装完成点 `Dismiss`。
  4. 刷新浏览器页面，整个后台就变成简体中文了！（如果没自动变，去 `System → System → Language and Style` 把 `Language` 改成简体中文保存即可。）
* *(如果喜欢用 SSH 装：OpenWrt 25.12 已改用 `apk` 包管理器，联网后在 OpenWrt SSH 运行 `apk update && apk add luci-i18n-base-zh-cn`。)*

### 6.5 最后 3 件收尾验收（确保万无一失！）
1. **对准中国时区**：`系统 → 系统 → 常规设置` → 时区选 **`Asia/Shanghai`** → 点「同步浏览器时间」→ 保存并应用。
2. **重启持久化验收（非常必要！）**：点 `系统 → 重启 → 执行重启`，等 1~2 分钟重新打开后台登录。确认你设的密码、Wi-Fi、中文界面、时区**全部还在**——这就 100% 证明路由器已经稳稳跑在正式版系统里，不是临时内存系统！
3. **测试网速与导出配置备份**：
   - 先测一下有线和 Wi-Fi 测速是否正常；如果不打算玩 SQM 流控，可以进 `网络 → 防火墙 → 常规设置` 勾选 **「软件流量分载（Software flow offloading）」** 降低高网速下的 CPU 占用。
   - 去 `系统 → 备份与升级 → 生成备份`，下载一份干净的 OpenWrt 配置压缩包留作日后还原用（与第二步的原厂分区备份分开放）。

---

## 第七步：常见报错与现象速查表（遇到任何异常先查这里！）

| 遇到的现象 / 报错 | 原因（大白话） | 怎么解决 |
| --- | --- | --- |
| Win10 右键文件夹没有「在终端中打开」 | Win10 默认没装新版终端右键菜单 | 点文件夹顶部白色地址栏 → 输入 **`powershell`** → 按回车 |
| `xmir-patcher` 主菜单按 `2` 失败 | 新版作者注释掉了 `1.0.17` 入口 | 在 `xmir-patcher-main` 目录终端直接运行 `.\run.bat connect2.py` |
| 第 2~4 步之间不小心重启了，SSH 连不上 | `connect2.py` 开的 SSH 重启后会关掉 | 再运行一次 `.\run.bat connect2.py` 即可重新打开 |
| SSH 输密码一直提示 `Permission denied` | 输成了小米网页管理密码 | `xmir-patcher` 把 SSH 密码改成了 **`root`**，盲打 `root` 回车 |
| SSH 报错 `no matching host key type found` | 新版电脑嫌弃老路由器算法太旧 | 命令加上 `-o HostKeyAlgorithms=+ssh-rsa` |
| SSH 报错 `no matching key exchange method` | Win11 禁用老密钥交换算法 | 命令再追加 `-o KexAlgorithms=+diffie-hellman-group14-sha1` |
| SSH 报错 `Bad configuration option: pubkeyacceptedalgorithms` | 老版 Win10 不认识多余的公钥参数 | 删掉那个参数，只保留 `-o HostKeyAlgorithms=+ssh-rsa` |
| `scp` 报错 `sftp-server: not found` | Win11 的 `scp` 默认用新协议，老路由器不支持 | 加上 **`-O`**（大写字母 O）参数：`scp -O ...` |
| `scp` 报错 `unknown option -- O` | 老版 Win10 默认就是旧协议，不认识 `-O` | 删掉 `-O` 参数直接执行即可 |
| SSH 报大段红字 `REMOTE HOST IDENTIFICATION HAS CHANGED!` | 同一个 IP 换了新系统，电脑以为被人冒充了 | 确认连的确实是 AX3600 后，在电脑终端跑 `ssh-keygen -R 192.168.1.1`（或 `192.168.31.1`）清掉旧指纹再连 |
| 小米原厂 SSH 敲 `sha256sum` 报 `not found` | 小米 1.0.17 精简系统里没装这个命令 | 改用 `md5sum /tmp/initramfs-factory.ubi` 核对 MD5 `d0dff5c0f466e80e29e2f9eb8075d098` |
| 改完 LAN IP（如 `192.168.10.1`）过一分钟又变回 `192.168.1.1` | 点了普通「保存并应用」，90 秒连不上触发防失联自动回滚 | 点 `Save & Apply` 右边小三角 `▾` 选 **`Apply unchecked`**，再在电脑跑 `ipconfig /release` 和 `ipconfig /renew` |
| 第 4 步重启后打不开 `192.168.1.1` | 电脑 Wi-Fi 没关、网卡还记着旧 IP、或 WAN 口没拔 | 关电脑 Wi-Fi、拔掉 WAN 口、拔插 LAN 网线，或在电脑终端依次执行 `ipconfig /release` 和 `ipconfig /renew` |
| 5G Wi-Fi 明明开了，手机/Mac 死活搜不到 | 信道选了自动或 DFS 雷达信道（52~144），在等雷达扫描 | 把 5G 信道固定改成 **`36`** 或 **`149`**，保存并应用 |
| 一插上 WAN 口就上不了网、后台也打不开 | 上游光猫也是 `192.168.1.1`，跟路由器撞车了 | 先拔掉 WAN 口，按 6.3 节用 **`Apply unchecked`** 把 OpenWrt 改成 `192.168.10.1` 再插 WAN 口 |

---

## 第八步：小米官方修复工具救砖 / 刷回原厂（仅 Windows）

> **什么时候用这一步？** ① 刷完第 5 步正式版 OpenWrt 后想回到小米原厂系统（**这是刷完正式版后回原厂的唯一常规途径**）；② 刷机异常导致红/黄灯常亮或无限重启。

1. 打开准备好的 **`C:\ax3600\repair\`** 文件夹（由 `04_recovery_tool_windows/MIWIFIRepairTool.x86.zip` 解压而来）。
2. **只留一根有线网卡（避免发错广播包）**：
   - 按 `Win + R` 输入 **`ncpa.cpl`** 回车打开「网络连接」。
   - 右键 **WLAN（Wi-Fi）** 选「禁用」；如果还有 VMware、WSL、VPN 等虚拟网卡也全部右键「禁用」，**只留直连路由器的那张「以太网」**。
   - 在 Windows 防火墙放行 `MIWIFIRepairTool.x86.exe`（若工具一直传不出去，可仅在救砖这 5 分钟临时关闭防火墙，**救完立刻重新打开**）。
3. **把有线网卡改成固定 IP `192.168.31.100`**：
   - 在「网络连接」里右键「以太网」→「属性」→ 双击「Internet 协议版本 4 (TCP/IPv4)」→ 选「使用下面的 IP 地址」：
     * IP 地址填：**`192.168.31.100`**
     * 子网掩码填：**`255.255.255.0`**
     * 默认网关、DNS 全留空 → 点确定保存。
4. 网线直连电脑与 AX3600 的 **LAN1 口**，把 AX3600 **电源线拔掉**。
5. 右键 **`MIWIFIRepairTool.x86.exe`** → **「以管理员身份运行」**：
   - 点击「选择本地刷机包」，选中适配本机的原厂固件（国行选 `C:\ax3600\01_stock_1.0.17\miwifi_r3600_firmware_5da25_1.0.17.bin`）。
   - 点下一步，在列表里选中刚设为 `192.168.31.100` 的那张有线网卡，再点下一步，窗口会停在等待推送界面。
6. **让路由器进入恢复刷机模式（关键动作！）**：
   - 找一根手机取卡针或牙签，捅进路由器背面标着 **Reset** 的小孔里 **一直按住不要松手**。
   - 保持按住的同时，另一只手把路由器**电源线插上**。
   - 盯紧路由器正面指示灯，大概等 5~10 秒，看到指示灯开始**橙灯闪烁**，立刻**松开取卡针**！
7. 电脑工具界面会开始走进度条，**耐心等待，绝对不要断电！**
   - 直到 **电脑界面明确提示“刷机成功”** 且 **路由器指示灯变成蓝灯闪烁** 后，再把路由器**拔掉电源再重新插电重启一次**。
8. **收尾恢复电脑网络**：
   - 再按 `Win + R` 输入 `ncpa.cpl` 回车 → 把「以太网」IPv4 改回 **「自动获得 IP 地址」**，把刚才禁用的 Wi-Fi / 虚拟网卡重新「启用」，并**重新开启 Windows 防火墙**。
   - 等路由器变为蓝灯常亮后，打开 `http://192.168.31.1` 即可看到完美恢复的小米原厂 1.0.17 系统！
