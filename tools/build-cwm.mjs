import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import crypto from 'node:crypto';

const root = path.resolve(import.meta.dirname, '..');
const backupOnly = process.argv.includes('--backup');
const useStock = process.argv.includes('--stock-recovery');
const baseDir = path.join(root, useStock ? 'downloads/delleted-stock/recovery' : 'downloads/droidboot-510-unpacked');
const payloadDir = path.join(root, 'downloads/cwm-payload');
const original = fs.readFileSync(path.join(root, useStock ? 'downloads/delleted-stock/recovery.img' : 'downloads/droidboot_510.img'));
const header = JSON.parse(fs.readFileSync(path.join(baseDir, 'header.json')));
const entries = new Map();
for (const entry of JSON.parse(fs.readFileSync(path.join(baseDir, 'cpio-entries.json')))) {
  if (entry.name.startsWith('lib/modules/') && !['tngdisp.ko', 'rmi4.ko'].includes(path.posix.basename(entry.name))) continue;
  const type = entry.fields[1] & 0xf000;
  const data = type === 0x8000 ? fs.readFileSync(path.join(baseDir, 'ramdisk', entry.name)) : type === 0xa000 ? Buffer.from(entry.link) : Buffer.alloc(0);
  entries.set(entry.name, { mode: entry.fields[1], uid: entry.fields[2], gid: entry.fields[3], data });
}
function file(name, data, mode = 0o100644) { entries.set(name, { mode, uid: 0, gid: 0, data: Buffer.isBuffer(data) ? data : Buffer.from(data) }); }
function dir(name) { entries.set(name, { mode: 0o40755, uid: 0, gid: 0, data: Buffer.alloc(0) }); }
function link(name, target) { file(name, target, 0o120777); }
function overlay(dirPath, prefix = '') {
  for (const e of fs.readdirSync(dirPath, { withFileTypes: true })) {
    const name = prefix ? `${prefix}/${e.name}` : e.name;
    if (!['sbin', 'res', 'etc'].includes(name.split('/')[0])) continue;
    if (e.isDirectory()) { if (name !== 'etc') dir(name); overlay(path.join(dirPath, e.name), name); }
    else if (!name.startsWith('etc/')) file(name, fs.readFileSync(path.join(dirPath, e.name)), name.startsWith('sbin/') ? 0o100755 : 0o100644);
  }
}
overlay(payloadDir);
const updater = fs.readFileSync(path.join(payloadDir, 'META-INF/com/google/android/updater-script'), 'utf8');
for (const match of updater.matchAll(/symlink\(([\s\S]*?)\);/g)) {
  const args = [...match[1].matchAll(/"([^"]+)"/g)].map(m => m[1]);
  for (const name of args.slice(1)) link(name.replace(/^\//, ''), args[0]);
}
for (const name of ['cache', 'factory', 'config', 'logs', 'sdcard', 'external_sd', 'system', 'system/bin', 'system/etc', 'tmp']) dir(name);
if (useStock) {
  const toolDir = path.join(root, 'downloads/droidboot-510-unpacked/ramdisk/system');
  dir('system/lib');
  for (const name of ['sh', 'linker']) file('system/bin/' + name, fs.readFileSync(path.join(toolDir, 'bin', name)), 0o100755);
  for (const name of ['libc.so', 'libdl.so', 'libm.so', 'libcutils.so', 'liblog.so']) file('system/lib/' + name, fs.readFileSync(path.join(toolDir, 'lib', name)));
}
let init = fs.readFileSync(path.join(root, 'tools/init.venue-recovery.rc'), 'utf8');
if (!backupOnly) init += '\non boot\n    insmod /lib/modules/tngdisp.ko\n    insmod /lib/modules/rmi4.ko\n    start recovery\n\nservice recovery /sbin/recovery\n    oneshot\n    seclabel u:r:recovery:s0\n';
file('init.rc', init, 0o100750);
let prop = entries.get('default.prop').data.toString();
prop = prop.replace(/^ro\.secure=.*$/m, 'ro.secure=0').replace(/^ro\.debuggable=.*$/m, 'ro.debuggable=1').replace(/^ro\.adb\.secure=.*$/m, 'ro.adb.secure=0');
prop += '\nro.recovery.port=dell-venue-7840\n';
file('default.prop', prop);
const recoveryFstab = '/boot emmc /dev/block/by-name/boot\n/recovery emmc /dev/block/by-name/recovery\n/fastboot emmc /dev/block/by-name/fastboot\n/system ext4 /dev/block/by-name/system\n/cache ext4 /dev/block/by-name/cache\n/data ext4 /dev/block/by-name/data\n/factory ext4 /dev/block/by-name/factory\n/config ext4 /dev/block/by-name/config\n/sdcard vfat /dev/block/mmcblk1p1 /dev/block/mmcblk1\n/tmp ramdisk ramdisk\n';
dir('etc');
file('etc/recovery.fstab', recoveryFstab);
file('system/etc/recovery.fstab', recoveryFstab);
const parts = [];
let inode = 1;
for (const [name, e] of [...entries].sort(([a], [b]) => a.localeCompare(b))) {
  const nameBuf = Buffer.from(name + '\0');
  const fields = [inode++, e.mode, e.uid, e.gid, (e.mode & 0xf000) === 0x4000 ? 2 : 1, 0, e.data.length, 0, 0, 0, 0, nameBuf.length, 0];
  const cpioHdr = Buffer.from('070701' + fields.map(n => n.toString(16).padStart(8, '0')).join(''));
  parts.push(cpioHdr, nameBuf, Buffer.alloc((4 - (110 + nameBuf.length) % 4) % 4), e.data, Buffer.alloc((4 - e.data.length % 4) % 4));
}
const trailerName = Buffer.from('TRAILER!!!\0');
parts.push(Buffer.from('070701' + [0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, trailerName.length, 0].map(n => n.toString(16).padStart(8, '0')).join('')), trailerName, Buffer.alloc((4 - (110 + trailerName.length) % 4) % 4));
let cpio = Buffer.concat(parts);
cpio = Buffer.concat([cpio, Buffer.alloc((512 - cpio.length % 512) % 512)]);
const ramdisk = zlib.gzipSync(cpio, { level: 9 });
const align = n => Math.ceil(n / header.page_size) * header.page_size;
const kernel = fs.readFileSync(path.join(baseDir, 'kernel'));
const secondOff = header.page_size + align(header.kernel_size) + align(header.ramdisk_size);
const second = original.subarray(secondOff, secondOff + header.second_size);
const page = Buffer.from(original.subarray(0, header.page_size));
page.writeUInt32LE(ramdisk.length, 16);
const cmdline = `${header.cmdline} androidboot.selinux=permissive`;
if (Buffer.byteLength(cmdline) >= 512) throw new Error('Command line too long');
page.fill(0, 64, 576);
page.write(cmdline, 64);
const hash = crypto.createHash('sha1');
for (const b of [kernel, ramdisk, second]) { const len = Buffer.alloc(4); len.writeUInt32LE(b.length); hash.update(b).update(len); }
page.fill(0, 576, 608);
hash.digest().copy(page, 576);
const sig = Buffer.alloc(0);
const image = Buffer.concat([page, kernel, Buffer.alloc(align(kernel.length) - kernel.length), ramdisk, Buffer.alloc(align(ramdisk.length) - ramdisk.length), second, Buffer.alloc(align(second.length) - second.length), sig]);
if (image.length > 16384000) throw new Error(`Image too large: ${image.length}`);
fs.mkdirSync(path.join(root, 'build'), { recursive: true });
const output = 'build/venue7840-' + (backupOnly ? 'backup' : 'cwm') + (useStock ? '-stock-kernel' : '-test');
fs.writeFileSync(path.join(root, output + '.img'), image);
fs.writeFileSync(path.join(root, output + '.manifest.json'), JSON.stringify({ base: useStock ? 'Delleted stock recovery.img' : 'Delleted droidboot_510.img', recovery: 'Vampirefo Venue 8 CWM 6.0.3.7', kernelBytes: kernel.length, ramdiskBytes: ramdisk.length, secondBytes: second.length, certificateBytes: sig.length, imageBytes: image.length, sha256: crypto.createHash('sha256').update(image).digest('hex'), cmdline, entries: [...entries].map(([name, e]) => ({ name, mode: e.mode.toString(8), size: e.data.length })) }, null, 2));
console.log(JSON.stringify({ imageBytes: image.length, kernelBytes: kernel.length, ramdiskBytes: ramdisk.length, secondBytes: second.length, certificateBytes: sig.length, sha256: crypto.createHash('sha256').update(image).digest('hex') }, null, 2));
