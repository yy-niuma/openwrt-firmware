# openwrt-firmware

用 GitHub Actions 云编译 OpenWrt 固件，产物自动发布到 Release。

## 用法

- **手动构建**：Actions → `build-firmware` → Run workflow（OpenWrt / OpenClash 版本可留空，默认用 `config/build.env` 里的版本；填 `latest` 取上游最新）
- **自动触发**：改动 `config/`、`files/`、`scripts/` 后 push 到 `main`
- **定时检查**：每周自动看上游是否有新版本，有才构建

## 安装

1. 到 [Releases](https://github.com/yy-niuma/openwrt-firmware/releases) 下载 `*-ext4-combined.img.gz`（BIOS 引导）或 `*-ext4-combined-efi.img.gz`（UEFI 引导）—— 这就是固件安装包
2. `sha256sum -c sha256sums` 校验
3. 解压后整盘写入：`gunzip xxx.img.gz && sudo dd if=xxx.img of=/dev/sdX bs=4M conv=fsync`（Proxmox / QEMU / ESXi 的导入命令见下方详细文档）
4. 首次启动：LAN 为 `192.168.1.1`、root 无口令，登录后立刻 `passwd`

详细流程（各虚拟化平台导入、升级、换主题、恢复出厂、常见问题）见 [docs/INSTALL.md](docs/INSTALL.md)。

## 目录

| 路径 | 作用 |
| --- | --- |
| `config/build.env` | 目标平台与版本号 |
| `config/packages.txt` | 打进固件的包清单（可选包池见 `packages.optional.txt`） |
| `config/theme-apks.txt` | 第三方主题 apk 的下载地址与 sha256（Argon / Aurora / Vantage） |
| `files/` | 注入镜像的文件，按镜像内路径摆放 |
| `docs/INSTALL.md` | 安装 / 刷写详细教程 |
| `scripts/` | prepare / build / verify / smoke-qemu / release-notes |
| `.github/workflows/build-firmware.yml` | 工作流本体 |

## 产物

每次成功构建发一个不可覆盖的 Release（tag 形如 `v<openwrt版本>-oc<openclash版本>`），附件只有固件镜像（`*.img.gz`）、`*.manifest`、`sha256sums` 和 `packages.txt` —— OpenClash 与主题已内置在镜像里，不再单独附 apk；SBOM、kernel.bin、rootfs.tar.gz 等中间产物放在该次 Actions 的 Artifacts（保留 30 天）。刷写前请先 `sha256sum -c sha256sums`；首次启动没有 root 口令，登录后先 `passwd`。

## 本地复现

```bash
bash scripts/prepare.sh      # 下载并校验 ImageBuilder 与 OpenClash 包
bash scripts/build.sh        # 组装镜像 → work/out/
bash scripts/verify.sh       # 断言包集合 / 注入文件 / 校验和
bash scripts/smoke-qemu.sh   # 可选：QEMU 启动冒烟
```

依赖：`gawk unzip zstd make gcc rsync`（冒烟另需 `qemu-system-x86`）。
