'use strict';

const MAGIC = Buffer.from('WCS1', 'ascii');
const MAX_META = 64 * 1024;
const MAX_IMAGE = 2 * 1024 * 1024;

function encodePacket(metadata, image = Buffer.alloc(0)) {
  if (!Buffer.isBuffer(image)) image = Buffer.from(image);
  const meta = Buffer.from(JSON.stringify(metadata), 'utf8');
  if (meta.length > MAX_META || image.length > MAX_IMAGE) throw new RangeError('WCS1 packet exceeds limit');
  const header = Buffer.allocUnsafe(12);
  MAGIC.copy(header, 0);
  header.writeUInt32LE(meta.length, 4);
  header.writeUInt32LE(image.length, 8);
  return Buffer.concat([header, meta, image]);
}

function decodePacket(buffer, offset = 0) {
  if (buffer.length - offset < 12) return null;
  if (!buffer.subarray(offset, offset + 4).equals(MAGIC)) throw new Error('bad WCS1 magic');
  const metaLength = buffer.readUInt32LE(offset + 4);
  const imageLength = buffer.readUInt32LE(offset + 8);
  if (metaLength > MAX_META || imageLength > MAX_IMAGE) throw new RangeError('WCS1 packet exceeds limit');
  const end = offset + 12 + metaLength + imageLength;
  if (buffer.length < end) return null;
  const metadata = JSON.parse(buffer.toString('utf8', offset + 12, offset + 12 + metaLength));
  return { metadata, image: buffer.subarray(offset + 12 + metaLength, end), next: end };
}

module.exports = { MAGIC, MAX_META, MAX_IMAGE, encodePacket, decodePacket };
