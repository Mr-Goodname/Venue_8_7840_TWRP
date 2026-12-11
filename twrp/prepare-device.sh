#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 3 ]]; then
    echo "Usage: bash prepare-device.sh ANDROID_SOURCE STOCK_RECOVERY_UNPACKED STOCK_RECOVERY_IMG" >&2
    exit 2
fi

source_tree="$(realpath "$1")"
stock_tree="$(realpath "$2")"
stock_image="$(realpath "$3")"
device_dir="$(dirname "$(realpath "$0")")/device/dell/BB"
target="$source_tree/device/dell/BB"
expected=10fd0ba29d22729d2d066e328ebcc6e879072068
actual="$(sha1sum "$stock_image" | cut -d' ' -f1)"
[[ "$actual" == "$expected" ]]

mkdir -p "$target/prebuilt"
cp -a "$device_dir/." "$target/"
install -m644 "$stock_tree/kernel" "$target/prebuilt/kernel"
install -m644 "$stock_tree/ramdisk/lib/modules/tngdisp.ko" "$target/prebuilt/tngdisp.ko"
install -m644 "$stock_tree/ramdisk/lib/modules/rmi4.ko" "$target/prebuilt/rmi4.ko"
install -m755 "$stock_tree/ramdisk/sbin/thermald" "$target/prebuilt/thermald"
