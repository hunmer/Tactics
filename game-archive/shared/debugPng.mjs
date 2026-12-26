import { strToU8 } from "fflate"

const MAX_BYTES = 8 * 1024 * 1024
const PREFIX = "data:image/png;base64,"
const SIGNATURE = [137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82]
const DEPTHS = { 0: [1, 2, 4, 8, 16], 2: [8, 16], 3: [1, 2, 4, 8], 4: [8, 16], 6: [8, 16] }
const crcTable = Uint32Array.from({ length: 256 }, (_, n) => {
  for (let bit = 0; bit < 8; bit++) n = (n >>> 1) ^ (n & 1 ? 0xedb88320 : 0)
  return n
})

// 截图只查 PNG 结构和各块 CRC，不在工作台解压像素。
export function isDebugPng(bytes) {
  if (!(bytes instanceof Uint8Array) || bytes.length < 57 || bytes.length > MAX_BYTES) return false
  if (!SIGNATURE.every((value, i) => bytes[i] === value)) return false
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength)
  const width = view.getUint32(16), height = view.getUint32(20)
  if (!width || !height || width > 8192 || height > 8192) return false
  if (!DEPTHS[bytes[25]]?.includes(bytes[24]) || bytes[26] || bytes[27] || bytes[28] > 1) return false
  let pixels = 0
  for (let pos = 8; pos + 12 <= bytes.length;) {
    const size = view.getUint32(pos)
    const end = pos + 8 + size
    if (end + 4 > bytes.length) return false
    let crc = -1
    for (let i = pos + 4; i < end; i++) crc = (crc >>> 8) ^ crcTable[(crc ^ bytes[i]) & 255]
    if ((~crc >>> 0) !== view.getUint32(end)) return false
    const type = String.fromCharCode(...bytes.subarray(pos + 4, pos + 8))
    if (!/^[A-Za-z]{4}$/.test(type) || (type === "IHDR" && pos !== 8)) return false
    if (type === "IDAT") pixels += size
    if (type === "IEND") return pixels > 6 && size === 0 && end + 4 === bytes.length
    pos = end + 4
  }
  return false
}

export function isDebugPngDataUrl(value) {
  if (typeof value !== "string" || !value.startsWith(PREFIX)) return false
  const encoded = value.slice(PREFIX.length)
  if (encoded.length > Math.ceil(MAX_BYTES / 3) * 4) return false
  try {
    const raw = atob(encoded)
    return btoa(raw) === encoded && isDebugPng(strToU8(raw, true))
  } catch {
    return false
  }
}
