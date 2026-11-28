const CHUNK = 65536;

/** OpenSubtitles movie hash: file size + sum of the 64-bit little-endian words of the first and last 64 KiB, modulo 2^64. */
export function movieHashFromChunks(first: Uint8Array, last: Uint8Array, size: number): string {
  let h = BigInt(size);
  const add = (b: Uint8Array) => {
    const v = new DataView(b.buffer, b.byteOffset, b.byteLength - (b.byteLength % 8));
    for (let i = 0; i < v.byteLength; i += 8) h += v.getBigUint64(i, true);
  };
  add(first);
  add(last);
  return (h & 0xffffffffffffffffn).toString(16).padStart(16, "0");
}

/** Compute the hash of a local video without reading all of it. Returns null if the file is under 128 KiB. */
export async function movieHash(file: Blob): Promise<string | null> {
  if (file.size < CHUNK * 2) return null;
  const read = async (b: Blob) => new Uint8Array(await b.arrayBuffer());
  return movieHashFromChunks(await read(file.slice(0, CHUNK)), await read(file.slice(file.size - CHUNK)), file.size);
}
