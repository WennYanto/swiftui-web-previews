// A small zip reader: enough for the archives preview.py writes, with no dependencies.
// The browser does the decompression (DecompressionStream).

const END_OF_DIRECTORY = 0x06054b50;
const DIRECTORY_ENTRY = 0x02014b50;
const STORED = 0, DEFLATED = 8;

/** Reads a zip's file list. Returns `[{ name, size, bytes() }]`. */
export function readZip(buffer) {
  const view = new DataView(buffer);
  const end = findEndOfDirectory(view);
  const count = view.getUint16(end + 10, true);
  let at = view.getUint32(end + 16, true);
  const decoder = new TextDecoder();
  const entries = [];

  for (let i = 0; i < count; i++) {
    if (at + 46 > view.byteLength || view.getUint32(at, true) !== DIRECTORY_ENTRY) {
      throw new Error("The zip file is damaged.");
    }
    const method = view.getUint16(at + 10, true);
    const packedSize = view.getUint32(at + 20, true);
    const size = view.getUint32(at + 24, true);
    const nameLength = view.getUint16(at + 28, true);
    const extraLength = view.getUint16(at + 30, true);
    const commentLength = view.getUint16(at + 32, true);
    const header = view.getUint32(at + 42, true);
    const name = decoder.decode(new Uint8Array(buffer, at + 46, nameLength));
    at += 46 + nameLength + extraLength + commentLength;

    if (name.endsWith("/")) continue;
    if (!isSafePath(name)) throw new Error(`Unsafe file name in the zip: ${name}`);
    entries.push({ name, size, bytes: () => extract(buffer, view, { header, method, packedSize, size, name }) });
  }
  return entries;
}

/** A relative path that stays inside its folder. */
export function isSafePath(name) {
  return name.length > 0 && !/[\\\0?#%]/.test(name)
    && name.split("/").every((part) => part !== "" && part !== "." && part !== "..");
}

function findEndOfDirectory(view) {
  // The record is 22 bytes, followed by a comment of up to 64 KB.
  const lowest = Math.max(0, view.byteLength - 22 - 0xffff);
  for (let at = view.byteLength - 22; at >= lowest; at--) {
    if (view.getUint32(at, true) === END_OF_DIRECTORY) return at;
  }
  throw new Error("That isn't a zip file.");
}

async function extract(buffer, view, { header, method, packedSize, size, name }) {
  const start = header + 30 + view.getUint16(header + 26, true) + view.getUint16(header + 28, true);
  const packed = new Uint8Array(buffer, start, packedSize);
  if (method === STORED) return packed;
  if (method !== DEFLATED) throw new Error(`${name} uses an unsupported compression method.`);

  const stream = new Blob([packed]).stream().pipeThrough(new DecompressionStream("deflate-raw"));
  const bytes = new Uint8Array(await new Response(stream).arrayBuffer());
  if (bytes.length !== size) throw new Error(`${name} is damaged.`);
  return bytes;
}
