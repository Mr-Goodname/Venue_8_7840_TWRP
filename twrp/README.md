# Dell Venue 8 7840 的 TWRP 3.7.0_9

目标设备是 Dell Venue 8 7840（BB、Intel Moorefield、32 位 x86 用户空间）。TWRP 基于 TeamWin `android-9.0` 分支。计划移植的 Android 10 ROM 使用自己的系统和内核。沿用现有非 A/B 分区布局时，可用这版 TWRP 验证 ROM 的传统 recovery 安装包。ROM 安装、启动和加密仍需实机验证。

发布镜像是 `twrp-3.7.0_9-Venue7840-fde.img`。它沿用已验证的 Dell/CWM 启动内核、第二阶段加载器、`init`、`adbd` 和 SELinux 策略。TWRP 恢复程序、界面、依赖库及安装工具来自 Android 9 分支。可以使用触控、root ADB 和原厂 GPT 中的分区。

原厂 Android 5.1 的 `/data` 使用 Scrypt + Intel Keymaster 全盘加密。TWRP 使用原厂 `system` 分区上的 Intel HAL 完成签名，实机已自动解密，并以 `ro,noload` 挂载 `/data` 和 `/sdcard`。本机使用 Android 的默认加密凭据。自设 PIN、图案和密码尚未实测。Android 10 ROM 若采用 FBE，需要按最终 ROM 的配置另行适配。

原厂内核配新版 init 的两次测试分别使用 LZMA 和 gzip，均停在解锁警告页。发布版本使用经过实机验证的 Dell/CWM 启动环境。

## 构建

使用 Linux，准备 Python 2、GNU binutils、`cpio` 和 Android 9 工具链。Ubuntu 24.04 下把提供 `libtinfo.so.5` 的目录加到 `LD_LIBRARY_PATH`。用以下版本同步源码。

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
    "$patches/twrp-venue-stock-fde.patch"
bash twrp/prepare-device.sh "$ANDROID_SOURCE" "$STOCK_UNPACKED" "$STOCK_IMAGE"
bash twrp/build.sh "$ANDROID_SOURCE" "$PYTHON2_BIN_DIR" "$CWM_IMAGE" "$OUTPUT_IMAGE"
~~~

`prepare-device.sh` 从解包后的签名原厂 recovery 复制编译所需的内核、显示与触屏模块及温控守护进程。`pack-legacy.sh` 核对 CWM 基础镜像的哈希，换入已编译的 TWRP，生成 gzip ramdisk。去掉 Android 9 充电界面的程序和 UBSan 库的调试段，以适应 16,384,000 字节的 recovery 分区。`verify-recovery.py` 校验镜像架构、关键文件、原始启动组件和大小。

## 渲染

`pixelflinger-x86-gui.patch` 给 x86 上常见的纯色填充、半透明遮罩、32 位贴图和平滑字体增加软件绘制路径。`twrp-fbdev-changed-pixels.patch` 在单缓冲和 32 位 BGRA 下比较相邻帧，只向 framebuffer 写入变化的像素块。分辨率仍为 1600 × 2560。`twrp-gui-latency.patch` 同时缩短界面循环的输入等待。

`adb-intel-functionfs.patch` 让 sideload 使用原厂 Intel 内核要求的 FunctionFS 描述符。`twrp-legacy-sideload-usb.patch` 处理旧 USB gadget 的切换，并等待电脑收到传输完成消息再退出 sideload。

`twrp-venue-stock-fde.patch` 启用全盘解密，并通过单独的 32 位进程调用原厂 Keymaster HAL。该进程以只读方式访问原厂 `system`，让 HAL 使用 Android 5.1 自带的库。TWRP 在启动时从只读挂载的 `factory` 读取加密元数据。

上游项目 [TeamWin Android 9 分支](https://github.com/TeamWin/android_bootable_recovery/tree/android-9.0) 和 [构建清单](https://github.com/minimal-manifest-twrp/platform_manifest_twrp_omni/tree/twrp-9.0)。
