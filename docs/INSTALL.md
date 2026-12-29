# 安装 / 刷写教程

本固件是 **x86/64 (generic)** 平台镜像，含 OpenClash 与 3 个第三方 LuCI 主题（Argon / Aurora / Vantage，默认 Argon）。

## 1. 下载哪个文件

到 Releases 页取最新一版，附件里 **`*.img.gz` 就是安装包**，按引导方式和根文件系统选一个即可：

| 附件 | 用途 |
| --- | --- |
| `*-ext4-combined.img.gz` | **BIOS / 传统引导，最常用**（整盘镜像，含引导 + 内核 + 根分区） |
| `*-ext4-combined-efi.img.gz` | **UEFI 引导**（OVMF / 主板 UEFI） |
| `*-squashfs-combined.img.gz` | BIOS 引导 + squashfs 根文件系统（支持 `firstboot` 一键恢复出厂） |
| `*-squashfs-combined-efi.img.gz` | UEFI 引导 + squashfs 根文件系统 |
| `*-ext4-rootfs.img.gz` / `*-squashfs-rootfs.img.gz` | 只有根文件系统分区（给已有 OpenWrt 升级、或单独写分区用） |
| `sha256sums` | 随附文件的 sha256（只列上面的镜像与 manifest，`sha256sum -c` 不会报缺文件） |
| `*.manifest` | 实际进镜像的完整包清单（含版本） |
| `packages.txt` | 本次构建的包清单输入 |

OpenClash 与 3 个主题（Argon / Aurora / Vantage）**已内置在镜像里**，不需要另装包。

不在 Release 里随附、但可在该次 Actions 运行的 **Artifacts**（保留 30 天）拿到：`*.bom.cdx.json`（SBOM）、`kernel.bin`、`rootfs.tar.gz`、`profiles.json`。需要单独重装 OpenClash 或主题时，用仓库 `config/build.env` / `config/theme-apks.txt` 里记录的版本号和下载地址（附 sha256）。

解压后镜像约 1.1 GB（根分区 1024 MB），所以目标磁盘 / 虚拟磁盘 **≥ 2 GB**。

## 2. 先校验

```bash
# 把 sha256sums 和要用的 img.gz 放同一目录
sha256sum -c sha256sums 2>&1 | grep -v ': OK$'   # 没输出即全部匹配
```

## 3. 刷写

### 3.1 物理机 / 裸盘（Linux）

```bash
gunzip openwrt-25.12.7-oc-x86-64-generic-ext4-combined.img.gz
lsblk                                   # 确认目标盘，别写错
sudo dd if=openwrt-25.12.7-oc-x86-64-generic-ext4-combined.img \
        of=/dev/sdX bs=4M status=progress conv=fsync
```

写完后主板 BIOS 里选传统引导（UEFI 机器用 `-efi` 镜像 + UEFI 引导）。

### 3.2 Proxmox VE

```bash
# 传到 PVE 宿主机后
gunzip openwrt-25.12.7-oc-x86-64-generic-ext4-combined.img.gz
qm disk import <vmid> openwrt-25.12.7-oc-x86-64-generic-ext4-combined.img <存储名>
```

然后在 VM 硬件里：把导入的磁盘设为启动盘，总线选 **SATA / SCSI / virtio 均可**（x86 内核里相关驱动是内建的），BIOS 选 SeaBIOS（或 OVMF + 用 `-efi` 镜像），网卡模型 **virtio**，内存 ≥ 512 MB，磁盘 ≥ 2 GB。

### 3.3 QEMU / KVM 直接跑

```bash
gunzip -c openwrt-25.12.7-oc-x86-64-generic-ext4-combined.img.gz > owrt.img
qemu-system-x86_64 -m 512 -smp 2 -drive file=owrt.img,format=raw,if=virtio \
  -netdev user,id=n0,net=192.168.1.0/24,hostfwd=tcp:127.0.0.1:8080-192.168.1.1:80,\
hostfwd=tcp:127.0.0.1:2222-192.168.1.1:22 \
  -device virtio-net-pci,netdev=n0 -nographic
```

`hostfwd` 的落地地址必须写 guest 的 LAN 地址 `192.168.1.1`（转发到 `:80` 会一直不通）。

### 3.4 VMware / ESXi

```bash
qemu-img convert -f raw -O vmdk \
  openwrt-25.12.7-oc-x86-64-generic-ext4-combined.img openwrt.vmdk
```

上传 vmdk 作为新虚拟磁盘启动，网卡类型选 VMXNET3（或 virtio 需额外配置）。

### 3.5 升级已有 OpenWrt（保留配置）

在同一平台（x86/64）的现有 OpenWrt 上，用 squashfs 版做 sysupgrade：

```bash
sysupgrade -v openwrt-25.12.7-oc-x86-64-generic-squashfs-combined.img.gz
```

ext4 镜像不支持 sysupgrade 保留配置，等价操作是整盘重刷后手工恢复配置。

## 4. 首次启动

| 项 | 默认值 |
| --- | --- |
| LAN 地址 | `192.168.1.1`（第一个网口 = LAN） |
| LuCI | `http://192.168.1.1/` |
| root 口令 | **空**（首次无口令） |
| 主机名 | `owrt-gw` |
| 时区 | HKT-8 / Asia/Hong_Kong |
| 主题 | Argon |

**第一件事**：SSH 或 LuCI 登录后立刻设口令 ——

```bash
ssh root@192.168.1.1
passwd
```

不要让 WAN 口暴露 SSH / LuCI。

## 5. 启动后的常用配置

1. **改主机名 / 时区**：系统 → 系统 → 主机名、时区
2. **配 WAN**：网络 → 接口 → WAN（DHCP / PPPoE / 静态 IP）
3. **换主题**：系统 → 系统 → 语言和界面 → **设计**，下拉里可选
   Argon / Aurora / Vantage 以及官方 bootstrap 系列，选完点「保存并应用」
4. **OpenClash**：服务 → OpenClash → 配置文件管理（订阅或本地 yaml）→ 启动
   内核首次启动会按需下载，需先能上网

## 6. 常见问题

| 现象 | 原因 / 处理 |
| --- | --- |
| 浏览器打不开 `192.168.1.1` | 网线插的网口不是 LAN；或本机没拿到地址，把电脑改静态 `192.168.1.2/24` |
| UEFI 机器起不来 | 用了 BIOS 版镜像，换 `*-ext4-combined-efi.img.gz` |
| 虚拟机开不了机 / 磁盘报错 | 虚拟磁盘 < 2 GB，或 `dd` 写到了错误的盘 |
| dd 之后校验失败 | 重新 `sha256sum -c sha256sums` 并重做写入，确认用的是解压后的文件 |
| 刷完发现配置全丢 | 正常，这是整盘镜像；升级请走 3.5 的 sysupgrade |
| LuCI 登录提示要 root 口令 | 镜像首次启动 root 口令为空；若已被设过又忘了，squashfs 版可 `firstboot` 重置 |

## 7. 恢复出厂

- **squashfs 版**：SSH 执行 `firstboot -y && reboot`，配置清空、回到镜像初始状态
- **ext4 版**：不支持 `firstboot`，重新刷写镜像（刷回前先备份 `/etc/config/`）
