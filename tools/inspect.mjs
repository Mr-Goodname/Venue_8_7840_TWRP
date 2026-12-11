import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';

const [mode, filename, arg] = process.argv.slice(2);
const buf = fs.readFileSync(filename);
if (mode === 'html') {
  const html = buf.toString('utf8');
  const match = html.match(/<script type="application\/json" data-target="react-app.embeddedData">([\s\S]*?)<\/script>/);
  console.log(match ? JSON.stringify(JSON.parse(match[1]), null, 2) : html.replace(/<script[\s\S]*?<\/script>|<style[\s\S]*?<\/style>/gi, '').replace(/<[^>]+>/g, ' ').replace(/\s+/g, ' '));
} else if (mode === 'strings') {
  const strings = buf.toString('latin1').match(/[ -~]{6,}/g) || [];
  console.log(strings.filter(s => !arg || new RegExp(arg, 'i').test(s)).join('\n'));
} else if (mode === 'image') {
  console.log('File:', filename, 'bytes:', buf.length, 'first64:', buf.subarray(0, 64).toString('hex'));
  const off = buf.indexOf(Buffer.from('ANDROID!'));
  console.log('ANDROID! offset:', off);
  if (off < 0) process.exit(0);
  const hdr = { offset: off, kernel_size: buf.readUInt32LE(off + 8), kernel_addr: buf.readUInt32LE(off + 12), ramdisk_size: buf.readUInt32LE(off + 16), ramdisk_addr: buf.readUInt32LE(off + 20), second_size: buf.readUInt32LE(off + 24), second_addr: buf.readUInt32LE(off + 28), tags_addr: buf.readUInt32LE(off + 32), page_size: buf.readUInt32LE(off + 36), field40: buf.readUInt32LE(off + 40), name: buf.subarray(off + 48, off + 64).toString().replace(/\0.*$/s, ''), cmdline: buf.subarray(off + 64, off + 576).toString().replace(/\0.*$/s, '') };
  console.log(JSON.stringify(hdr, null, 2));
  if (arg) {
    fs.mkdirSync(arg, { recursive: true });
    const align = n => Math.ceil(n / hdr.page_size) * hdr.page_size;
    const kernelOff = off + hdr.page_size;
    const ramdiskOff = kernelOff + align(hdr.kernel_size);
    const ramdisk = buf.subarray(ramdiskOff, ramdiskOff + hdr.ramdisk_size);
    fs.writeFileSync(path.join(arg, 'header.json'), JSON.stringify(hdr, null, 2));
    fs.writeFileSync(path.join(arg, 'kernel'), buf.subarray(kernelOff, kernelOff + hdr.kernel_size));
    fs.writeFileSync(path.join(arg, 'ramdisk.gz'), ramdisk);
    const cpio = zlib.gunzipSync(ramdisk);
    fs.writeFileSync(path.join(arg, 'ramdisk.cpio'), cpio);
    const entries = [];
    let p = 0;
    while (p + 110 <= cpio.length) {
      const magic = cpio.toString('ascii', p, p + 6);
      if (magic !== '070701' && magic !== '070702') throw new Error('Invalid cpio at ' + p);
      const fields = Array.from({ length: 13 }, (_, i) => parseInt(cpio.toString('ascii', p + 6 + i * 8, p + 14 + i * 8), 16));
      const name = cpio.toString('utf8', p + 110, p + 110 + fields[11] - 1);
      const dataOff = Math.ceil((p + 110 + fields[11]) / 4) * 4;
      const data = cpio.subarray(dataOff, dataOff + fields[6]);
      p = Math.ceil((dataOff + fields[6]) / 4) * 4;
      if (name === 'TRAILER!!!') break;
      entries.push({ name, fields, link: (fields[1] & 0xf000) === 0xa000 ? data.toString() : undefined });
      const resolved = path.resolve(arg, 'ramdisk', name);
      if (!resolved.startsWith(path.resolve(arg, 'ramdisk') + path.sep)) { if (name === '.') continue; throw new Error('Invalid archive path: ' + name); }
      if ((fields[1] & 0xf000) === 0x4000) fs.mkdirSync(resolved, { recursive: true });
      else if ((fields[1] & 0xf000) === 0x8000) { fs.mkdirSync(path.dirname(resolved), { recursive: true }); fs.writeFileSync(resolved, data); }
    }
    fs.writeFileSync(path.join(arg, 'cpio-entries.json'), JSON.stringify(entries, null, 2));
    console.log(entries.map(e => `${e.fields[1].toString(8)} ${e.fields[6]} ${e.name}${e.link ? ' -> ' + e.link : ''}`).join('\n'));
  }
} else {
  throw new Error('Usage: node inspect.mjs html|strings|image FILE [PATTERN|OUTPUT]');
}
