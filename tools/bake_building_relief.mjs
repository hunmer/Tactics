// 从仓库根目录运行 node tools/bake_building_relief.mjs，需要 ffmpeg。
// 原始输出由 LibTV 下载，按会员状态设定 watermark。运行游戏只需要已入库的两张图集。
// libtv download -p 8f05da05e6c942508e62ce7b4fd35806 -g g-1zMFarmMsG -n <id> -o .tmp --watermark false
// i-MRVrX0GGdR 大帐-深度图，i-vUqnBnxDMq 杉木屋法线，i-clREEQvuXo 石板屋法线。
import { execFileSync } from 'node:child_process'
import { createHash } from 'node:crypto'
import { readFileSync } from 'node:fs'

const root = 'game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/content/buildings'
const houses = ['ch03_cedar_cottage', 'ch03_slate_cottage']
const rows = [...houses, ...'command tent medic tower shop forge fire stores handcart crates drill palisade'.split(' ').map(id => 'pine_' + id)]
const clamp = x => Math.min(1, Math.max(0, x))
const byte = x => Math.round(clamp(x) * 255)
const ffmpeg = (args, input) => execFileSync('ffmpeg', ['-v', 'error', ...args], { input, maxBuffer: 32 << 20 })
function read(file, size = 256) {
  return ffmpeg(['-i', file, '-vf', `scale=${4 * size}:${size}:flags=area`, '-frames:v', '1', '-pix_fmt', 'rgba', '-f', 'rawvideo', '-'])
}
function save(file, width, height, data) {
  ffmpeg(['-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', width + 'x' + height, '-i', '-', '-frames:v', '1', '-y', 'game/assets/buildings/' + file], data)
}

// 两套生成结果的切线 X 方向不同。用朝右墙的采样校正，背景还原为中性法线。
const normals = Buffer.alloc(2048 * 1024 * 3)
for (const [row, id] of houses.entries()) {
  const rgba = read(`.tmp/${id}-法线.png`, 512)
  const base = read(`${root}/${id}/sheet.webp`, 512)
  const flipX = rgba[(345 * 2048 + 250) * 4] < 128
  let overlap = 0, total = 0
  for (let i = 0; i < rgba.length; i += 4) {
    const p = (row * 2048 * 512 + i / 4) * 3
    const visible = base[i + 3] > 127
    const mapped = Math.abs(rgba[i] - 128) + Math.abs(rgba[i+1] - 128) > 16
    if (visible && mapped) overlap++
    if (visible || mapped) total++
    normals[p] = visible ? (flipX ? 255 - rgba[i] : rgba[i]) : 128
    normals[p+1] = visible ? rgba[i+1] : 128
    normals[p+2] = visible ? rgba[i+2] : 255
  }
  console.log(id, { flipX, coverage: overlap / total })
  if (overlap / total < 0.93) throw Error('法线与原图轮廓不匹配')
}
save('cottage_normals.png', 2048, 1024, normals)

// 只点亮真实窗洞和炉火。坐标基于四向原图的各 512px 方帧。
function emission(id, dir, x, y, r, g, b) {
  if (houses.includes(id) && (dir === 0 || dir === 3)) {
    const cedar = id === houses[0]
    // 杉木屋背向图的门窗交换了位置。
    const [cx, cy] = cedar ? (dir === 3 ? [277, 325] : [390, 267]) : [336, 300]
    const dx = (dir === 3 ? 512 - x : x) - cx
    const dy = y - cy + dx * 0.48
    if (Math.abs(dx) < 17 && Math.abs(dy) < 19 && r < 62 && g < 52)
      return Math.abs(dx) < 2 || Math.abs(dy) < 2 ? 0.16 : 1
    return 0.14 * clamp(1 - Math.hypot(dx, dy) / 63)
  }
  const stove = id === 'pine_forge' && (dir === 0 || dir === 3)
  if ((id === 'pine_fire' || stove) && b < 125 && r > 210 && g > 72 && g > 1.7 * b)
    return clamp((r - 210) / 35)
  return 0
}

// R 相对深度，G 环境遮蔽系数，B 夜间发光。在透明轮廓内逐渐收回视差，保护细绳和门框。
const atlas = Buffer.alloc(rows.length * 1024 * 256 * 3)
const tent = read('.tmp/大帐-深度图.png')
for (const [row, id] of rows.entries()) {
  const file = `${root}/${id}/sheet.webp`
  const src = read(file)
  const hash = createHash('sha256').update(readFileSync(file)).digest('hex').slice(0, 16)
  console.log(`"${hash}": ${row}, # ${id}`)
  let intersection = 0, union = 0
  const windows = [0, 0, 0, 0]
  for (let k = 0; k < 1024 * 256; k++) {
    const i = k * 4, p = (row * 1024 * 256 + k) * 3
    const dir = (k >> 8) & 3, x = k & 255, y = k >> 10
    const opaque = src[i+3] > 127
    if (id === 'pine_command') {
      if (opaque && tent[i] > 32) intersection++
      if (opaque || tent[i] > 32) union++
    }
    atlas[p] = 128
    atlas[p+1] = 255
    if (!opaque) continue
    // 正交预绘的屋角离镜头最近。无独立深度图时按屋角位置和高度近似。
    const corner = row < 2 ? (dir % 2 ? 149 : 107) : 128
    let depth = 0.44 + 0.62 * (y / 255) - 0.0037 * Math.abs(x - corner)
    if (id === 'pine_command' && tent[i] > 32) depth = tent[i] / 255 - 0.14
    let edge = 1, cavity = 0
    for (const distance of [2, 5, 9]) {
      for (const offset of [-1, 1, -1024, 1024]) {
        const j = i + distance * offset * 4
        if (x < distance || x + distance > 255 || !(src[j+3] > 127))
          edge = Math.min(edge, (distance - 2) / 10)
        else
          cavity += Math.max(0, src[j+1] - src[i+1]) / 255
      }
    }
    atlas[p] = byte(0.5 + edge * (depth - 0.5))
    atlas[p+1] = byte(1 - Math.min(0.34, cavity * 0.15 + 0.12 * clamp((y - 173) / 55)))
    atlas[p+2] = byte(emission(id, dir, x * 2, y * 2, src[i], src[i+1], src[i+2]))
    if (atlas[p+2] > 128) windows[dir]++
  }
  if (houses.includes(id) && (windows[0] < 180 || windows[3] < 180 || windows[1] || windows[2]))
    throw Error(id + ' 窗户遮罩错位 ' + windows)
  if (union) {
    console.log('大帐深度轮廓', intersection / union)
    if (intersection / union < 0.95) throw Error('深度与原图轮廓不匹配')
  }
}
save('building_relief.png', 1024, 256 * rows.length, atlas)
