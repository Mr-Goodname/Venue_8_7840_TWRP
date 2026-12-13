#!/usr/bin/env python3
"""Rebuild Venue7840-r2 from the verified FDE release and the patched TeamWin tree."""

import argparse
import gzip
import hashlib
from pathlib import Path
import runpy
import stat
import subprocess
import sys
import tempfile


HERE = Path(__file__).resolve().parent
VERIFY = runpy.run_path(str(HERE / "verify-recovery.py"))
FDE_SHA256 = runpy.run_path(str(HERE / "pack-recovery.py"))["FDE_SHA256"]


def sha(data):
    return hashlib.sha256(data).hexdigest()


def build_payloads(work, android, entries, jobs):
    (work / "source").symlink_to(HERE.parent, target_is_directory=True)
    (work / "android").symlink_to(android, target_is_directory=True)
    for folder in ("base/sbin", "bin", "obj/gui", "obj/mtp/legacy"):
        (work / folder).mkdir(parents=True)
    # The link libraries are already in the verified FDE image.
    for name, (_, data) in entries.items():
        if Path(name).parent == Path("sbin") and name.endswith(".so"):
            (work / "base" / name).write_bytes(data)
    subprocess.run(["make", "-s", "-f", HERE / "r2.mk", f"-j{jobs}", "all"], cwd=work, check=True)
    payloads = {
        "init.rc": (HERE / "init.venue-twrp.rc").read_bytes(),
        "etc/recovery.fstab": (HERE / "device/dell/BB/recovery/recovery.fstab").read_bytes(),
    }
    for name in ("recovery", "twrp", "libtwrpmtp-legacy.so"):
        payloads["sbin/" + name] = (work / "bin" / name).read_bytes()
    return payloads


def repack(entries, payloads):
    trailer, _ = entries.pop("TRAILER!!!")
    # The only new entry inherits the ownership and mode of another shared library.
    library = "sbin/libtwrpmtp-legacy.so"
    header = entries["sbin/libutils.so"][0].copy()
    header[0] = max(h[0] for h, _ in entries.values()) + 1
    entries[library] = header, payloads[library]
    for name, data in payloads.items():
        entries[name] = entries[name][0], data

    listing = "ramdisk-files.txt"
    checksums = "ramdisk-files.sha256sum"
    entries[listing] = entries[listing][0], (".\n" + "\n".join(sorted(entries)) + "\n").encode()
    digests = (f"{sha(data)}  ./{name}\n" for name, (h, data) in sorted(entries.items())
               if stat.S_ISREG(h[1]) and name != checksums)
    entries[checksums] = entries[checksums][0], "".join(digests).encode()
    trailer[0] = header[0] + 1
    entries["TRAILER!!!"] = trailer, b""

    archive = bytearray()
    for name, (fields, data) in entries.items():
        filename = name.encode() + b"\0"
        fields[6], fields[11] = len(data), len(filename)
        archive += b"070701" + "".join(f"{field:08x}" for field in fields).encode() + filename
        archive += bytes(-len(archive) % 4)
        archive += data
        archive += bytes(-len(archive) % 4)
    archive += bytes(-len(archive) % 512)
    return subprocess.check_output(["gzip", "-9n"], input=archive)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("android", type=Path, help="checkout matching r2-inputs.xml")
    parser.add_argument("fde", type=Path, help="twrp-3.7.0_9-Venue7840-fde.img")
    parser.add_argument("output", type=Path)
    parser.add_argument("-j", "--jobs", type=int, default=6)
    args = parser.parse_args()
    checksum = args.output.with_name(args.output.name + ".sha256")
    if args.jobs < 1 or not args.android.is_dir():
        parser.error("Provide an Android checkout and a positive job count")
    if args.output.exists() or checksum.exists():
        parser.error("Choose an unused output filename")
    base = args.fde.read_bytes()
    if sha(base) != FDE_SHA256:
        parser.error("Unexpected FDE image checksum")
    _, ramdisk, _ = VERIFY["unpack_boot"](base)
    entries = {name: (h, data) for name, h, data in VERIFY["newc_entries"](gzip.decompress(ramdisk))}
    with tempfile.TemporaryDirectory(prefix="venue7840-") as tmp:
        work = Path(tmp).resolve()
        payloads = build_payloads(work, args.android.resolve(), entries, args.jobs)
        packed = work / "ramdisk.gz"
        packed.write_bytes(repack(entries, payloads))
        image = work / "recovery.img"
        subprocess.run([sys.executable, HERE / "pack-recovery.py", "--fde-base", args.fde, packed, image],
                       check=True)
        subprocess.run([sys.executable, HERE / "verify-recovery.py", "--cwm-base", args.fde, image],
                       check=True)
        data = image.read_bytes()
        with args.output.open("xb") as out:
            out.write(data)
        with checksum.open("x") as out:
            out.write(f"{sha(data)}  {args.output.name}\n")


if __name__ == "__main__":
    main()
