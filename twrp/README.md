# Dell Venue 8 7840 的 TWRP 3.7.0_9

[下载 r2 镜像和校验文件](https://github.com/Mr-Goodname/Venue_8_7840_TWRP/releases/tag/v3.7.0_9-venue7840-r2) · [旧版 FDE](https://github.com/Mr-Goodname/Venue_8_7840_TWRP/releases/tag/v3.7.0_9-venue7840-fde)

本项目适用于 Dell Venue 8 7840（`BB`、Intel Moorefield、32 位 x86 用户空间），沿用原厂非 A/B 分区布局。恢复程序基于 TeamWin 的 `android-9.0` 分支，使用经过实机验证的 Dell/CWM 内核、第二阶段加载器、`init`、`adbd` 和 SELinux 策略。早期测试中，使用新版 `init` 的 LZMA 和 gzip 镜像都会停在解锁警告页。

## r2 功能与实测

- **电量和充电状态**均从 `max17047_battery` 读取。实机触控操作正常，充电时状态栏显示百分比和充电标记。
- **系统只读提示**的选择会立即写入 `/data/media/0/TWRP/.twrps`。勾选“不再显示”后重启到 TWRP，实测不再弹出提示。首次启动、清除设置或无法读取内部存储时仍可能显示。
- **MTP 和 ADB 可以同时使用**。Windows 的“此电脑”可以打开内部存储和 `Download`。实测从电脑传入再传回一个 8,388,731 字节的文件，电脑原件、平板文件和回传副本的 SHA-256 一致。多台平板同时连接时，ADB 可按真实 USB 序列号区分目标机。恢复环境提供 root ADB，请只连接可信电脑。
- **解密后的 `/data` 和 `/sdcard` 可读写**。原厂 Android 5.1 的默认凭据自动解密已在实机通过。选择保持 `/system` 只读不会把内部存储也设为只读。需要只读访问 `/data` 时可回用旧版 FDE 镜像。

原厂全盘加密使用 Scrypt 和 Intel Keymaster，解密依赖已安装的原厂 `/system` 中的 HAL 和库。`/factory` 和 Keymaster 验证挂载保留 `ro,noload`。以只读方式探测 ext4 系统分区时跳过日志重放，选择只读后不会改名原厂 recovery 恢复文件。

`twrp/init.venue-twrp.rc` 与制作原 CWM 的 `tools/init.venue-recovery.rc` 分开。前者从 `ro.serialno` 读取序列号。普通 ADB 使用 Dell `413C:B149`，MTP + ADB 使用 `413C:B14B`。Intel 内核分别为 ADB 和 MTP 提供 FunctionFS 和 `/dev/mtp_usb`。

初版实机验证过 ADB sideload 传输和执行测试 ZIP。r2 未重测完整 sideload 流程。自设 PIN、图案、密码、Android 10 FBE 及第三方 ROM 的安装、启动和解密仍待实测。

## 安装

确认平板已解锁并已备份原厂 recovery。下载 r2 的 `.img` 和 `.sha256`，在同一目录执行 `sha256sum -c twrp-3.7.0_9-Venue7840-r2.img.sha256`。Windows PowerShell 也可用 `Get-FileHash .\twrp-3.7.0_9-Venue7840-r2.img -Algorithm SHA256` 与校验文件核对。

校验通过后进入 Droidboot。用 `fastboot devices` 确认目标平板，把下面两处 `SERIAL` 都替换为它的 fastboot 序列号。刷入后直接进入 recovery，避免原厂系统在正常启动时恢复原版 recovery。

```sh
fastboot -s SERIAL flash recovery twrp-3.7.0_9-Venue7840-r2.img
fastboot -s SERIAL oem reboot recovery
```

r2 镜像为 15,929,344 字节，低于本项目采用的 16,384,000 字节上限。实机刷入后，按镜像长度回读 recovery 分区，SHA-256 与发布文件一致。

<a id="r2-build"></a>
## 从初版 FDE 镜像增量构建 r2

发布版沿用旧版 FDE 的内核、启动环境和依赖库。直接使用本仓库中已打补丁的 `bootable/recovery`，交叉编译 `recovery`、`twrp` 和 `libtwrpmtp-legacy.so`，替换 `init.rc` 和 `recovery.fstab`，更新 ramdisk 清单和校验值。保留实测镜像编译时的 `a1e8a0f2-local` 日志后缀，界面版本为 `3.7.0_9-Venue7840-r2`。

在 Linux x86_64 上准备 Python 3.9 以上、GNU Make、gzip 和 `libtinfo.so.5`。用 [r2-inputs.xml](r2-inputs.xml) 在独立目录准备编译工具和头文件。这个清单固定了 Android 9 的 bionic、system/core、Clang r353983d、NDK r18 以及所需的其他头文件。`R2_ANDROID` 指向包含 `bionic/`、`system/core/`、`prebuilts/` 等目录的输入树。下载旧版 FDE 镜像后，在仓库根目录执行以下命令。输出文件及其校验文件需使用未占用的路径。

```sh
python3 twrp/build-r2.py "$R2_ANDROID" twrp-3.7.0_9-Venue7840-fde.img twrp-3.7.0_9-Venue7840-r2.img
sha256sum -c twrp-3.7.0_9-Venue7840-r2.img.sha256
```

脚本校验初版镜像的哈希，在临时目录编译并验证打包结果。本次使用本地已有的工具链和头文件，从独立源码目录重新运行上述增量构建，与实机测试镜像逐字节一致。r2 的 SHA-256 为 `5f8e67d2addadbdc094faa61074be08d3aaf864d0864f5c0679b80175ddbc1b0`。

## Android 9 全量构建

下列流程保留原项目的完整构建方法，已更新 r2 的设备树、补丁和打包步骤。本次未重新同步和验证完整的 Android 9 全量构建。

使用 Linux，准备 Python 2、Python 3.9 以上、GNU binutils、`cpio` 和 Android 9 工具链。Ubuntu 24.04 下把提供 `libtinfo.so.5` 的目录加到 `LD_LIBRARY_PATH`。用以下版本同步源码。

| 路径 | 固定版本 |
| --- | --- |
| `minimal-manifest-twrp/platform_manifest_twrp_omni` 的 `twrp-9.0` | `f3f57994a2aa2c92303df24bb01caff6850f7463` |
| `bootable/recovery` | `90e5d9559065cfa8b2b9a5dbb1c5cb7a88f034fa` |
| `system/core` | `53782f5cc24fed4e332a0ac89b628f9ab17db0b4` |
| `prebuilts/sdk`，AOSP `android-9.0.0_r47` | `b917fe165bdb7d9260b3fa67d28aeb4efde1a942` |

在专用 Linux 工作目录同步根目录的 `manifest.xml`，然后回到项目仓库根目录执行下列命令。`ANDROID_SOURCE` 指向该 Android checkout，`PYTHON2_BIN_DIR` 指向包含 `python`（2.7）的目录。仓库中的 `bootable/recovery` 已包含补丁，可供查看源码。以下命令将同样的补丁应用到 manifest 同步出的 TeamWin checkout。

编译还需要以下机型相关输入。原始机主可在本机救砖包中找到两份输入。

- `STOCK_IMAGE` 是 `BBP803A173615DEL` 原厂签名 recovery，SHA-1 `10fd0ba29d22729d2d066e328ebcc6e879072068`。`STOCK_UNPACKED` 指其解包目录，包含 `kernel`、`ramdisk/lib/modules/tngdisp.ko`、`ramdisk/lib/modules/rmi4.ko`、`ramdisk/sbin/thermald`。可用 `node tools/inspect.mjs image "$STOCK_IMAGE" "$STOCK_UNPACKED"`（Node.js 22）。
- `CWM_IMAGE` 是构建用的 `cwm-venue7840.img`，SHA-256 `532caf5f92ecbf3b8bafc03b5b71bf70f8223fba5cd164aeb2510f98ab5120ae`。`tools/build-cwm.mjs --stock-recovery` 保留了原始组装方法，输入来自 Delleted 的旧版 Dell 镜像和 CWM ZIP。
- `OUTPUT_IMAGE` 指向输出文件。先创建其父目录。

~~~bash
patches="$PWD/twrp/patches"
git -C "$ANDROID_SOURCE/build/soong" apply "$patches/soong-noble-locale.patch"
git -C "$ANDROID_SOURCE/prebuilts/gcc/linux-x86/x86/x86_64-linux-android-4.9" apply "$patches/gcc-python-path.patch"
git -C "$ANDROID_SOURCE/system/sepolicy" apply "$patches/sepolicy-recovery-v28.patch"
git -C "$ANDROID_SOURCE/system/core" apply "$patches/pixelflinger-x86-gui.patch" "$patches/adb-intel-functionfs.patch"
git -C "$ANDROID_SOURCE/bootable/recovery" apply "$patches/twrp-gui-latency.patch" \
    "$patches/twrp-fbdev-changed-pixels.patch" "$patches/twrp-legacy-sideload-usb.patch" \
    "$patches/twrp-venue-stock-fde.patch" "$patches/twrp-venue-usb-settings.patch"
bash twrp/prepare-device.sh "$ANDROID_SOURCE" "$STOCK_UNPACKED" "$STOCK_IMAGE"
bash twrp/build.sh "$ANDROID_SOURCE" "$PYTHON2_BIN_DIR" "$CWM_IMAGE" "$OUTPUT_IMAGE"
~~~

`prepare-device.sh` 从解包后的签名原厂 recovery 复制编译所需的内核、显示与触屏模块及温控守护进程。`pack-legacy.sh` 核对 CWM 基础镜像的哈希，换入已编译的 TWRP，生成 gzip ramdisk。去掉 Android 9 充电界面的程序和 UBSan 库的调试段，以适应 16,384,000 字节的 recovery 分区。`verify-recovery.py` 校验镜像架构、关键文件、原始启动组件和大小。

## 渲染、USB 和解密补丁

`pixelflinger-x86-gui.patch` 给 x86 上常见的纯色填充、半透明遮罩、32 位贴图和平滑字体增加软件绘制路径。`twrp-fbdev-changed-pixels.patch` 在单缓冲和 32 位 BGRA 下比较相邻帧，只向 framebuffer 写入变化的像素块。分辨率仍为 1600 × 2560。`twrp-gui-latency.patch` 同时缩短界面循环的输入等待。

`adb-intel-functionfs.patch` 让 sideload 使用原厂 Intel 内核要求的 FunctionFS 描述符。`twrp-legacy-sideload-usb.patch` 处理旧 USB gadget 的切换，并等待电脑收到传输完成消息再退出 sideload。

`twrp-venue-usb-settings.patch` 适配 Intel 的 legacy MTP 驱动和 ADB 切换，修复设置保存和只读系统挂载。

`twrp-venue-stock-fde.patch` 启用全盘解密，并通过单独的 32 位进程调用原厂 Keymaster HAL。该进程以只读方式访问原厂 `system`，让 HAL 使用 Android 5.1 自带的库。TWRP 在启动时从只读挂载的 `factory` 读取加密元数据。

上游项目 [TeamWin Android 9 分支](https://github.com/TeamWin/android_bootable_recovery/tree/android-9.0) 和 [构建清单](https://github.com/minimal-manifest-twrp/platform_manifest_twrp_omni/tree/twrp-9.0)。
