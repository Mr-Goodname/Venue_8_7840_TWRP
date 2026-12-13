#!/usr/bin/env python3
"""Inspect the final Venue 7840 Android boot image and required ramdisk entries."""

import argparse
import gzip
import hashlib
import lzma
import pathlib
import struct


def align(value, boundary):
    return (value + boundary - 1) & ~(boundary - 1)


def unpack_boot(image):
    if image[:8] != b"ANDROID!":
        raise ValueError("Missing Android boot image magic")
    kernel, _, ramdisk, _, second, _, _, page, version = struct.unpack_from("<9I", image, 8)
    if page != 2048 or version != 0:
        raise ValueError("Unexpected boot header")
    ramdisk_at = page + align(kernel, page)
    second_at = ramdisk_at + align(ramdisk, page)
    return (image[page:page + kernel], image[ramdisk_at:ramdisk_at + ramdisk],
            image[second_at:second_at + second])


def newc_entries(archive):
    """Preserve metadata and the trailer when rebuilding the FDE ramdisk."""
    offset = 0
    while archive[offset:offset + 6] == b"070701":
        fields = [int(archive[offset + start:offset + start + 8], 16) for start in range(6, 110, 8)]
        name_at = offset + 110
        name = archive[name_at:name_at + fields[11] - 1].decode().removeprefix("./")
        data_at = align(name_at + fields[11], 4)
        end = data_at + fields[6]
        yield name, fields, archive[data_at:end]
        if name == "TRAILER!!!":
            return
        offset = align(end, 4)
    raise ValueError("Invalid newc archive")


def newc_files(archive):
    return {name: data for name, _, data in newc_entries(archive) if name != "TRAILER!!!"}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stock", type=pathlib.Path)
    parser.add_argument("built", type=pathlib.Path)
    parser.add_argument("--cwm-base", action="store_true")
    args = parser.parse_args()
    image = args.built.read_bytes()
    if len(image) > 16_384_000:
        raise ValueError("Image exceeds the recovery partition")
    kernel, compressed, second = unpack_boot(image)
    stock_kernel, stock_ramdisk, stock_second = unpack_boot(args.stock.read_bytes())
    if (kernel, second) != (stock_kernel, stock_second) or len(second) != 8192:
        raise ValueError("Stock kernel or second stage differs")
    archive = gzip.decompress(compressed) if compressed.startswith(b"\x1f\x8b") else lzma.decompress(compressed, format=lzma.FORMAT_ALONE)
    files = newc_files(archive)
    for name in ("init", "sbin/recovery", "sbin/adbd", "sbin/linker"):
        payload = files[name]
        if payload[:6] != b"\x7fELF\x01\x01" or struct.unpack_from("<H", payload, 18)[0] != 3:
            raise ValueError(f"{name} is not 32-bit x86")
    for name in ("init.recovery.mofd_v1.rc", "lib/modules/tngdisp.ko", "lib/modules/rmi4.ko",
                 "etc/recovery.fstab", "twres/ui.xml", "sbin/venue_thermald", "sbin/watchdogd"):
        if name not in files:
            raise ValueError(f"Missing {name}")
    if args.cwm_base:
        base_files = newc_files(gzip.decompress(stock_ramdisk))
        for name in ("init", "sbin/adbd", "sepolicy", "sbin/watchdogd", "sbin/thermald"):
            if files[name] != base_files[name]:
                raise ValueError(f"CWM base {name} differs")
        properties = files["default.prop"]
        rc = files["init.rc"]
        for line in (b"iSerial ${ro.serialno}", b"functions mtp,adb", b"idProduct B14B",
                     b"idProduct B149", b"mount functionfs adb", b"sys.usb.ffs.legacy_ss 1"):
            if line not in rc:
                raise ValueError(f"Missing legacy USB setup: {line!r}")
        if b"/sys/class/power_supply/max17047_battery" not in files["sbin/recovery"]:
            raise ValueError("Wrong battery path")
        if b"libtwrpmtp-legacy.so" not in files["sbin/recovery"] or b"/dev/mtp_usb" not in files["sbin/libtwrpmtp-legacy.so"]:
            raise ValueError("Missing legacy MTP backend")
        mounts = {line.split()[0]: line for line in files["etc/recovery.fstab"].splitlines() if line.startswith(b"/")}
        if b"encryptable=/factory/userdata_footer" not in mounts[b"/data"] or b"fsflags=nosuid,nodev,noatime" not in mounts[b"/data"]:
            raise ValueError("Wrong user storage configuration")
        if b"fsflags=ro,noload" not in mounts[b"/factory"]:
            raise ValueError("Factory must be read-only during decryption")
    else:
        (_, length), = struct.iter_unpack("<II", files["sepolicy"][:8])
        if struct.unpack_from("<I", files["sepolicy"], 8 + length)[0] != 28:
            raise ValueError("SELinux policy is incompatible with the stock kernel")
        properties = files["prop.default"]
    if b"ro.build.version.sdk=28" not in properties.splitlines():
        raise ValueError("Expected Android API 28")
    print(f"Verified {len(files)} ramdisk entries, x86 userspace, API 28, base kernel/second stage.")
    print(f"Image size {len(image)} / 16384000 bytes")
    print(f"SHA-256 {hashlib.sha256(image).hexdigest()}")


if __name__ == "__main__":
    main()
