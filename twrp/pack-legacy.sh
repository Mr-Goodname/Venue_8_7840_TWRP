#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 3 ]]; then
    echo "Usage: bash pack-legacy.sh ANDROID_SOURCE CWM_IMAGE OUTPUT_IMAGE" >&2
    exit 2
fi

source_tree="$(realpath "$1")"
base="$(realpath "$2")"
output="$(realpath "$3")"
repo_dir="$(dirname "$(realpath "$0")")"
product="$source_tree/out/target/product/BB"
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/cwm"

python3 - "$repo_dir/verify-recovery.py" "$base" <<'PY' | (cd "$work/cwm" && cpio -idm --quiet --no-absolute-filenames)
import gzip
import hashlib
import pathlib
import runpy
import sys

image = pathlib.Path(sys.argv[2]).read_bytes()
if hashlib.sha256(image).hexdigest() != "532caf5f92ecbf3b8bafc03b5b71bf70f8223fba5cd164aeb2510f98ab5120ae":
    raise SystemExit("Use the verified cwm-venue7840.img")
_, ramdisk, _ = runpy.run_path(sys.argv[1])["unpack_boot"](image)
sys.stdout.buffer.write(gzip.decompress(ramdisk))
PY

cp -a "$product/recovery/root" "$work/root"
root="$work/root"
rm -- "$root/default.prop" "$root/sbin/ueventd" "$root/charger" "$root/sbin/charger"
strip --strip-debug "$root/sbin/libclang_rt.ubsan_standalone-i686-android.so"

for item in init default.prop sepolicy property_contexts file_contexts ueventd.rc ueventd.mofd_v1.rc \
            sbin/{ueventd,adbd,watchdogd,thermald} lib/modules/{tngdisp.ko,rmi4.ko}; do
    cp -a "$work/cwm/$item" "$root/$item"
done
cp -a "$work/cwm/system/bin" "$work/cwm/system/lib" "$root/system/"

if [[ -f "$root/sbin/libcryptfsfde.so" ]]; then
    legacy_ndk="$source_tree/prebuilts/ndk/r16/platforms/android-21/arch-x86/usr/lib"
    clang="$source_tree/prebuilts/clang/host/linux-x86/clang-4691093/bin/clang"
    "$clang" --target=i686-linux-android -nostdlibinc -nostdlib -fuse-ld=lld -Oz -fPIE -pie \
        -isystem "$source_tree/bionic/libc/include" \
        -isystem "$source_tree/bionic/libc/kernel/uapi" \
        -isystem "$source_tree/bionic/libc/kernel/uapi/asm-x86" \
        -isystem "$source_tree/bionic/libc/kernel/android/uapi" \
        -I "$source_tree/hardware/libhardware/include" \
        -I "$source_tree/system/core/libcutils/include" \
        -I "$source_tree/system/core/libsystem/include" \
        -D__ANDROID_API__=21 -Wl,--hash-style=sysv,-dynamic-linker,/system/bin/linker,-s \
        "$legacy_ndk/crtbegin_dynamic.o" "$source_tree/device/dell/BB/recovery/venue-keymaster.c" \
        -L "$root/system/lib" -lc -ldl "$legacy_ndk/crtend_android.o" \
        -o "$root/sbin/venue-keymaster"
    install -m 0755 "$source_tree/device/dell/BB/recovery/venue-keymaster.sh" "$root/sbin/venue-keymaster.sh"
fi

cp "$repo_dir/../tools/init.venue-recovery.rc" "$root/init.rc"
cat >> "$root/init.rc" <<'INIT'

on init
    mkdir /sideload 0755 root root

on boot
    setprop sys.usb.ffs.aio_compat 1
    setprop sys.usb.ffs.legacy_ss 1
    insmod /lib/modules/tngdisp.ko
    insmod /lib/modules/rmi4.ko
    start recovery

service recovery /system/bin/sh /start-twrp.sh
    oneshot
    seclabel u:r:recovery:s0
INIT
install -m 0755 "$repo_dir/start-twrp.sh" "$root/start-twrp.sh"
sed -i 's/^ro.build.version.sdk=.*/ro.build.version.sdk=28/' "$root/default.prop"

"$source_tree/out/host/linux-x86/bin/mkbootfs" -d "$product/system" "$root" | gzip -9n > "$work/ramdisk.gz"
python3 "$repo_dir/pack-recovery.py" --cwm-base "$base" "$work/ramdisk.gz" "$output"
python3 "$repo_dir/verify-recovery.py" --cwm-base "$base" "$output"
output_dir="$(dirname "$output")"
(cd "$output_dir" && sha256sum "$(basename "$output")") > "$output.sha256"
