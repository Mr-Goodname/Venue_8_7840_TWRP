# Venue 8 7840 TWRP

Unofficial TWRP 3.7.0_9 for the Dell Venue 8 7840 (`BB`, Intel Moorefield, x86). This port uses the Dell kernel and the stock non-A/B partition layout. The recovery UI and tools are based on TeamWin's Android 9 branch.

[Download r2](https://github.com/Mr-Goodname/Venue_8_7840_TWRP/releases/tag/v3.7.0_9-venue7840-r2) · [中文说明与构建方法](twrp/README.md) · [Original FDE release](https://github.com/Mr-Goodname/Venue_8_7840_TWRP/releases/tag/v3.7.0_9-venue7840-fde)

## What changed in r2

- The status bar now shows the battery percentage and charging state from the MAX17047 battery gauge.
- TWRP saves the system mount preference and **Never show this screen again** as soon as you choose a mode. After a recovery reboot, the choice persists if TWRP can read the settings on internal storage.
- Windows File Explorer can access internal storage over MTP while ADB is connected. Recovery uses the tablet's own USB serial number so hosts can distinguish devices.
- **Decrypted internal storage is writable.** The system read-only option applies to `/system`. For read-only access to decrypted `/data`, use the original FDE release. Connect only to a trusted computer because recovery provides root ADB.

## Device tests and limits

On a Venue 8 7840 running stock Android 5.1, the flashed image matched the download byte for byte over the image length. The touchscreen, battery indicator, saved preference after reboot, automatic decryption with the default credential, and simultaneous MTP and ADB worked. An 8,388,731-byte file sent from Windows to `Download` and back had the same SHA-256 on the host, tablet and return copy.

Stock full-disk decryption requires the Intel Keymaster HAL and libraries from the installed stock `/system`. A custom PIN, pattern, password and custom ROM encryption (including Android 10 FBE) remain untested. ADB sideload transfer and test ZIP execution were verified on the original FDE release. The full sideload test was not repeated for r2.

## Install

Use an unlocked Venue 8 7840 and keep a verified backup of its original recovery. Download the `.img` and `.sha256` from the r2 release. The image is 15,929,344 bytes and fits the 16,384,000-byte recovery limit used by this port.

```sh
sha256sum -c twrp-3.7.0_9-Venue7840-r2.img.sha256
```

After the checksum passes, enter Droidboot. Run `fastboot devices`, identify the target tablet and replace `SERIAL` in both commands with its fastboot serial number.

```sh
fastboot -s SERIAL flash recovery twrp-3.7.0_9-Venue7840-r2.img
fastboot -s SERIAL oem reboot recovery
```

To restore stock recovery, use the original signed recovery image for your firmware in the same Droidboot flow. Stock Android may restore stock recovery on its own during a normal system boot.

## Source and build

- [`bootable/recovery`](bootable/recovery) contains the patched TeamWin source based on commit `90e5d9559065cfa8b2b9a5dbb1c5cb7a88f034fa`.
- The r2 release rebuilds `recovery`, `twrp` and the legacy MTP library and updates the original FDE ramdisk. The [incremental build](twrp/README.md#r2-build) reproduced the tested image byte for byte using the local toolchain and headers pinned in [`twrp/r2-inputs.xml`](twrp/r2-inputs.xml).
- [`manifest.xml`](manifest.xml) and the [device tree, patches and scripts](twrp) support the full Android 9 build. A fresh full-tree build has not been verified for r2.

The TeamWin source license is in [NOTICE](bootable/recovery/NOTICE). The Android projects and bundled dependencies retain their respective upstream notices. Dell's firmware and kernel source are published in its [Venue 8 7840 open source directory](https://opensource.dell.com/releases/Venue_8_7840_Moorefield/). Legacy boot compatibility uses the stock recovery and the CWM materials referenced by [Delleted](https://github.com/cavemandaveman/Delleted).
