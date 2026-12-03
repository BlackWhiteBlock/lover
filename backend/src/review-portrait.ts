import { deflateSync } from 'node:zlib';

type RGB = [number, number, number];

const BLUSH: RGB = [255, 233, 230];
const PEACH: RGB = [255, 220, 200];
const ROSE: RGB = [232, 137, 152];
const DEEP: RGB = [184, 79, 102];
const PAPER: RGB = [255, 252, 251];

/** 审核时光用的色块图，不使用真人照片。 */
export function reviewPortrait(index: number): Buffer {
  const paint = SCENES[index % SCENES.length]!;
  return encodePng(480, 640, paint);
}

const SCENES: Array<(x: number, y: number, w: number, h: number) => RGB> = [
  (x, y, w, h) => mix(gradient(y, h, BLUSH, PEACH), ROSE, disc(x, y, w * 0.38, h * 0.42, w * 0.22)),
  (x, y, w, h) => mix(gradient(y, h, PEACH, BLUSH), DEEP, disc(x, y, w * 0.62, h * 0.38, w * 0.18)),
  (x, y, w, h) => mix(gradient(y, h, PAPER, PEACH), ROSE, disc(x, y, w * 0.5, h * 0.58, w * 0.28)),
  (x, y, w, h) => mix(gradient(y, h, BLUSH, PAPER), DEEP, disc(x, y, w * 0.46, h * 0.3, w * 0.12) + disc(x, y, w * 0.58, h * 0.34, w * 0.1)),
];

function gradient(y: number, height: number, top: RGB, bottom: RGB): RGB {
  const t = y / Math.max(1, height - 1);
  return [
    Math.round(top[0] + (bottom[0] - top[0]) * t),
    Math.round(top[1] + (bottom[1] - top[1]) * t),
    Math.round(top[2] + (bottom[2] - top[2]) * t),
  ];
}

function disc(x: number, y: number, cx: number, cy: number, radius: number) {
  const dx = x - cx;
  const dy = y - cy;
  const distance = Math.sqrt(dx * dx + dy * dy);
  if (distance >= radius) return 0;
  return 1 - distance / radius;
}

function mix(base: RGB, ink: RGB, amount: number): RGB {
  const t = Math.max(0, Math.min(1, amount)) * 0.85;
  return [
    Math.round(base[0] + (ink[0] - base[0]) * t),
    Math.round(base[1] + (ink[1] - base[1]) * t),
    Math.round(base[2] + (ink[2] - base[2]) * t),
  ];
}

function encodePng(width: number, height: number, pixel: (x: number, y: number, w: number, h: number) => RGB) {
  const raw = Buffer.alloc((width * 3 + 1) * height);
  for (let y = 0; y < height; y += 1) {
    const row = y * (width * 3 + 1);
    raw[row] = 0;
    for (let x = 0; x < width; x += 1) {
      const [r, g, b] = pixel(x, y, width, height);
      const offset = row + 1 + x * 3;
      raw[offset] = r;
      raw[offset + 1] = g;
      raw[offset + 2] = b;
    }
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8;
  ihdr[9] = 2;
  return Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    chunk('IHDR', ihdr),
    chunk('IDAT', deflateSync(raw)),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}

const CRC_TABLE = new Uint32Array(256);
for (let n = 0; n < 256; n += 1) {
  let c = n;
  for (let k = 0; k < 8; k += 1) c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
  CRC_TABLE[n] = c >>> 0;
}

function crc32(buf: Buffer) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i += 1) c = CRC_TABLE[(c ^ buf[i]!) & 0xff]! ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

function chunk(type: string, data: Buffer) {
  const length = Buffer.alloc(4);
  length.writeUInt32BE(data.length);
  const body = Buffer.concat([Buffer.from(type), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(body));
  return Buffer.concat([length, body, crc]);
}
