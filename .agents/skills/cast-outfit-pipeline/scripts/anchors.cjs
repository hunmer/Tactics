// 从已完成的图层标定颈部坐标。只读 PNG，不重做拆层。
const fs = require('node:fs')
const path = require('node:path')
const assert = require('node:assert/strict')
const { PNG } = require('pngjs')
const { guide } = require('./pixels.cjs')
const read = (file) => PNG.sync.read(fs.readFileSync(file))
const json = (file) => JSON.parse(fs.readFileSync(file, 'utf8'))
const median = (values) => values.sort((a, b) => a - b)[Math.floor(values.length / 2)]
const root = process.argv[2]
assert(root, 'node anchors.cjs <outfit-preview 目录> [角色 ID] [批次目录]')
const ids = ['best_friend', ...json(path.join(root, 'cast.json')).map((a) => a.id)]
const folders = fs.readdirSync(root).filter((f) => fs.existsSync(path.join(root, f, 'layers.json')))
if (process.argv[3]) assert(ids.includes(process.argv[3]))
if (process.argv[4]) assert(folders.includes(process.argv[4]))

// 在帧内按 256px 坐标采样，素体图层每个像素对应 4 个单位。
function opaque(img, columns, f, x, y) {
  if (x < 0 || x >= 256 || y < 0 || y >= 256) return false
  const size = img.width / columns
  const px = (f % columns) * size + Math.floor((x * size) / 256)
  const py = Math.floor(f / columns) * size + Math.floor((y * size) / 256)
  return img.data[(py * img.width + px) * 4 + 3] >= 128
}
function measure(center, flat, head, suit) {
  const [cx, cy] = center
  const point = (d, u = 0) => (flat ? [cx + d, cy + u] : [cx + u, cy + d])
  const bottoms = [],
    tops = []
  // 采样中间的多条扫描线，避免发梢、围巾和举臂的孤立像素干扰。
  for (let u = -9; u <= 9; u++) {
    for (let d = 34; d >= 12; d--) {
      if (head(...point(d, u)) && head(...point(d - 1, u))) {
        bottoms.push(d + 1)
        break
      }
    }
    for (let d = 7; d <= 44; d++) {
      if (suit(...point(d, u)) && suit(...point(d + 1, u)) && suit(...point(d + 2, u))) {
        tops.push(d)
        break
      }
    }
  }
  const end = median(bottoms) ?? 25
  // 长发可能一直垂到背部，接点只取颈根。高领已覆盖的区域不再往上挪头。
  const neck = Math.min(30, Math.max(17, end))
  const edge = median(tops)
  const collar = edge === undefined ? neck : Math.max(neck, Math.min(neck + 12, edge + 2))
  return { head: point(neck), outfit: point(collar) }
}
let count = 0
for (const folder of folders) {
  if (process.argv[4] && folder !== process.argv[4]) continue
  const base = path.join(root, folder)
  const model = read(path.join(base, 'head.png'))
  for (const id of ids) {
    if (process.argv[3] && id !== process.argv[3]) continue
    const dir = id === 'best_friend' ? base : path.join(root, 'cast', id, folder)
    const file = path.join(dir, 'layers.json'),
      meta = json(file),
      C = meta.columns
    const layer = (name) => read(path.join(dir, meta.layers.find((l) => l.id === name).file))
    const hair = layer('hair'),
      face = read(path.join(dir, meta.face)),
      suit = layer('outfit')
    const anchors = {}
    for (const f of meta.actions.flatMap((a) => a.frames)) {
      const ref = guide(model, C, f)
      const offset = meta.offsets?.[f] ?? [0, 0]
      const flat =
        folder === 'batch_03_downed_pose' &&
        ([3, 4, 5, 6, 10, 11, 12, 13].includes(f) || !!meta.poses?.[f])
      const center = ref.map((v, i) => v + offset[i])
      const has = (img) => (x, y) => opaque(img, C, f, x, y)
      const h = has(hair),
        a = has(face)
      const entry = measure(center, flat, (x, y) => h(x, y) || a(x, y), has(suit))
      // 倒地时给精灵、圣座和商店店主的长发留出底边一像素。
      if (flat && { best_friend: [4, 5, 6, 13], pegasus: [4, 5, 6], veteran_shieldbearer: [13] }[id]?.includes(f))
        entry.outfit[1]--
      if (id === 'best_friend') entry.body = measure(ref, flat, has(model), () => false).head
      for (const pos of Object.values(entry))
        assert(
          pos.every((x) => Number.isInteger(x) && x >= 0 && x < 256),
          file + ' ' + f,
        )
      anchors[f] = entry
      count++
    }
    // 仅刷新指定角色的整批标定，保留动作、姿势映射和旧版偏移。
    delete meta.anchors
    const rows = Object.entries(anchors).map(
      ([f, anchor]) => '    "' + f + '": ' + JSON.stringify(anchor),
    )
    fs.writeFileSync(
      file,
      JSON.stringify(meta, null, 2).slice(0, -2) +
        ',\n  "anchors": {\n' +
        rows.join(',\n') +
        '\n  }\n}\n',
    )
  }
}
console.log(count, 'anchors')
