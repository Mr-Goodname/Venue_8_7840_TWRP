# Venue 8 7840 TWRP

Unofficial TWRP 3.7.0_9 for the Dell Venue 8 7840 (`BB`, Intel Moorefield, x86). The build keeps the device's stock partition layout and uses the Dell kernel and startup components. The recovery itself is built from TeamWin's Android 9 branch.

The release was tested on the 16 GB Venue 8 7840 with stock Android 5.1 `BBP803A173615DEL`. Verified features include the native-resolution touchscreen UI, root ADB, sideload transfer and execution of a test ZIP, and automatic decryption with the stock default credential. `/data` and internal storage mount read-only. The decrypt path uses the Intel Keymaster HAL and libraries from the installed stock `/system`. PIN, pattern, password, MTP, and custom ROM encryption are unverified.

## Install

Use an unlocked Venue 8 7840 with a verified stock recovery backup. Download the `.img` and `.sha256` from Releases, verify the checksum, then enter Droidboot.

```sh
fastboot flash recovery twrp-3.7.0_9-Venue7840-fde.img
fastboot oem reboot recovery
```

The tested target has a 16,384,000-byte recovery partition. To restore stock recovery, use the original signed recovery image for your firmware in the same Droidboot flow. Stock Android may restore stock recovery on its own during a normal system boot.

## Source and build

- [`bootable/recovery`](bootable/recovery) contains the patched TeamWin source used for this release, based on commit `90e5d9559065cfa8b2b9a5dbb1c5cb7a88f034fa`.
- [`manifest.xml`](manifest.xml) pins the upstream projects. [`twrp`](twrp) contains the Dell device tree, build scripts and patches for the manifest checkout.
- [Build instructions and required firmware inputs](twrp/README.md) describe how to recreate the build. The repo and release contain the port and its final recovery image. Device-specific rescue backups are local to the owner.

The TeamWin source license is in [NOTICE](bootable/recovery/NOTICE). The Android projects and bundled dependencies retain their respective upstream notices. Dell's firmware and kernel source are published in its [Venue 8 7840 open source directory](https://opensource.dell.com/releases/Venue_8_7840_Moorefield/). Legacy boot compatibility uses the stock recovery and the CWM materials referenced by [Delleted](https://github.com/cavemandaveman/Delleted).
