// picture-size.js — the width and height of a picture, read from the file, so that nobody has to type them in.
// PNG, JPEG, WebP and SVG.

import fs from 'node:fs';

export function pictureSize(file) {
  const b = fs.readFileSync(file);
  if (b.toString('latin1', 1, 4) === 'PNG') return { width: b.readUInt32BE(16), height: b.readUInt32BE(20) };
  if (b.toString('latin1', 8, 12) === 'WEBP') {
    const kind = b.toString('latin1', 12, 16);
    if (kind === 'VP8 ') return { width: b.readUInt16LE(26) & 0x3fff, height: b.readUInt16LE(28) & 0x3fff };
    if (kind === 'VP8L') { const n = b.readUInt32LE(21); return { width: (n & 0x3fff) + 1, height: ((n >> 14) & 0x3fff) + 1 }; }
    if (kind === 'VP8X') return { width: b.readUIntLE(24, 3) + 1, height: b.readUIntLE(27, 3) + 1 };
  }
  if (b.readUInt16BE(0) === 0xffd8) {
    for (let at = 2; at < b.length - 9; at += 2 + b.readUInt16BE(at + 2)) {
      const marker = b[at + 1]; // a start of frame: C0 to CF, but not C4, C8 and CC
      if (marker >= 0xc0 && marker <= 0xcf && ![0xc4, 0xc8, 0xcc].includes(marker)) return { width: b.readUInt16BE(at + 7), height: b.readUInt16BE(at + 5) };
    }
  }
  const box = b.toString('utf8', 0, 4096).match(/<svg[^>]*\sviewBox="[\d.-]+[ ,]+[\d.-]+[ ,]+([\d.]+)[ ,]+([\d.]+)"/);
  if (box) return { width: Math.round(box[1]), height: Math.round(box[2]) };
  throw new Error('not a PNG, JPEG, WebP or SVG picture');
}
