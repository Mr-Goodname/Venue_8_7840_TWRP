#!/usr/bin/env python3
"""Pack a TWRP ramdisk using the original Dell Android boot header and second stage."""

import argparse
import hashlib
import lzma
import pathlib
import struct


FDE_SHA256 = "9918fadff2a46ab66a220a23e0127ff707aa1d7fc84010007504fc9127fcff9c"


def read_header(image):
    if not image.startswith(b"ANDROID!") or len(image) < 2048:
        raise ValueError("Expected an Android boot image with a legacy header")
    kernel, _, ramdisk, _, second, _, _, page, version = struct.unpack_from("<9I", image, 8)
    if page != 2048 or version != 0:
        raise ValueError("Expected a version 0 image with 2048-byte pages")
    return kernel, ramdisk, second, page


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("base", type=pathlib.Path)
    parser.add_argument("ramdisk", type=pathlib.Path)
    parser.add_argument("output", type=pathlib.Path)
    base = parser.add_mutually_exclusive_group()
    base.add_argument("--fde-base", action="store_true", help="Use the original Venue7840-fde release")
    base.add_argument("--cwm-base", action="store_true", help="Use the hardware-tested Dell/CWM boot image")
    args = parser.parse_args()

    stock = args.base.read_bytes()
    ramdisk = args.ramdisk.read_bytes()
    if args.fde_base:
        if hashlib.sha256(stock).hexdigest() != FDE_SHA256:
            parser.error("Use the original twrp-3.7.0_9-Venue7840-fde.img")
    elif args.cwm_base:
        if hashlib.sha256(stock).hexdigest() != "532caf5f92ecbf3b8bafc03b5b71bf70f8223fba5cd164aeb2510f98ab5120ae":
            parser.error("Use the verified cwm-venue7840.img")
    elif hashlib.sha1(stock).hexdigest() != "10fd0ba29d22729d2d066e328ebcc6e879072068":
        parser.error("Use the signed BBP803A173615DEL stock recovery extracted for this device")
    if not ramdisk.startswith(b"\x1f\x8b"):
        try:
            if not lzma.decompress(ramdisk, format=lzma.FORMAT_ALONE).startswith(b"070701"):
                parser.error("Expected a newc initramfs")
        except lzma.LZMAError:
            parser.error("Expected a gzip or LZMA-alone ramdisk")

    kernel_size, stock_ramdisk_size, second_size, page = read_header(stock)

    def round_page(length):
        return (length + page - 1) & ~(page - 1)

    kernel = stock[page:page + kernel_size]
    second_at = page + round_page(kernel_size) + round_page(stock_ramdisk_size)
    second = stock[second_at:second_at + second_size]
    header = bytearray(stock[:page])
    struct.pack_into("<I", header, 16, len(ramdisk))
    cmdline = stock[64:576].split(b"\x00", 1)[0]
    if b"androidboot.selinux=permissive" not in cmdline.split():
        cmdline += b" androidboot.selinux=permissive"
    if len(cmdline) >= 512:
        parser.error("Kernel command line exceeds the boot header")
    header[64:576] = cmdline.ljust(512, b"\x00")

    boot_id = hashlib.sha1()
    for component in (kernel, ramdisk, second):
        boot_id.update(component)
        boot_id.update(struct.pack("<I", len(component)))
    header[576:608] = boot_id.digest().ljust(32, b"\x00")
    packed = bytes(header) + b"".join(
        component.ljust(round_page(len(component)), b"\x00")
        for component in (kernel, ramdisk, second)
    )
    if len(packed) > 16_384_000:
        parser.error(f"Recovery exceeds the 16,384,000-byte partition ({len(packed)} bytes)")
    args.output.write_bytes(packed)
    print(f"{hashlib.sha256(packed).hexdigest()}  {args.output}  ({len(packed)} bytes)")


if __name__ == "__main__":
    main()
