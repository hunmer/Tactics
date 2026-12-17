const fs = require('node:fs'),
  path = require('node:path'),
  assert = require('node:assert/strict')
const { PNG } = require('pngjs'),
  { normalize, split, at } = require('./pixels.cjs')
const [cmd, id, selection, ...args] = process.argv.slice(2)
assert(
  ['prepare', 'normalize', 'split', 'verify', 'install'].includes(cmd) &&
    /^[a-z][a-z0-9_]*$/.test(id || '') &&
    id !== 'best_friend' &&
    selection,
  'cast.cjs prepare|normalize|split|verify|install <id> idle,01,...|all [--key=value]',
)
const opts = {}
for (const arg of args) {
  const m = /^--(project|work|frames|views|sprite|hair|name)=(.+)$/.exec(arg)
  if (arg === '--replace') opts.replace = true
  else {
    assert(m, arg)
    opts[m[1]] = m[2]
  }
}
const join = path.join,
  exists = fs.existsSync,
  json = (p) => JSON.parse(fs.readFileSync(p, 'utf8').replace(/^\uFEFF/, '')),
  save = (p, v) => fs.writeFileSync(p, JSON.stringify(v, null, 2) + '\n'),
  read = (p) => PNG.sync.read(fs.readFileSync(p)),
  write = (p, a) => fs.writeFileSync(p, PNG.sync.write(a, { deflateLevel: 4 }))
const base = 'game-archive/game_data',
  plugins = join(base, 'plugins/.projects'),
  projects = fs
    .readdirSync(plugins)
    .filter((p) => exists(join(plugins, p, 'outfit-preview/cast.json')))
const project = opts.project || (projects.length === 1 && projects[0])
assert(project && projects.includes(project), '指定 --project=<项目目录名>')
const plugin = join(plugins, project, 'outfit-preview'),
  index = join(plugin, 'cast.json'),
  cast = json(index),
  entry = cast.find((c) => c.id === id)
const root = 'gen/mannequin',
  work = path.resolve(opts.work || join(root, 'outfit_runs'), id)
const batches = [
  'idle_5dir',
  'batch_01_walk_run',
  'batch_02_diag_combat',
  'batch_03_downed_pose',
  'batch_04_combat_story',
  'batch_05_story_rest',
  'batch_06_attack_melee',
  'batch_07_attack_ranged_spec',
]
const keys = ['idle', '01', '02', '03', '04', '05', '06', '07']
const list = selection === 'all' ? keys : selection.split(',')
assert(list.every((k) => keys.includes(k)) && new Set(list).size === list.length)
const views = join(work, id + '_views.png')
async function reference() {
  fs.mkdirSync(work, { recursive: true })
  if (opts.views) {
    fs.copyFileSync(opts.views, views)
    read(views)
    return
  }
  const { createCanvas, loadImage } = require('@napi-rs/canvas')
  const src = await loadImage(
    fs.readFileSync(
      opts.sprite || join(base, 'projects', project, 'content/characters/story_cast', id + '.webp'),
    ),
  )
  assert(
    src.width % 64 === 0 &&
      src.height % 64 === 0 &&
      (opts.frames || (src.width === 384 && [832, 1600].includes(src.height))),
    '请指定 --frames 或 --views',
  )
  const frames = (opts.frames || '60,66,72').split(',').map(Number),
    cols = src.width / 64
  assert(new Set(frames).size === 3 && frames.length === 3)
  const cv = createCanvas(1152, 384),
    ctx = cv.getContext('2d')
  ctx.imageSmoothingEnabled = false
  frames.forEach((f, i) => {
    assert(Number.isInteger(f) && f >= 0 && f < (cols * src.height) / 64)
    ctx.drawImage(src, (f % cols) * 64, Math.floor(f / cols) * 64, 64, 64, i * 384, 0, 384, 384)
    assert(
      ctx.getImageData(i * 384, 0, 384, 384).data.some((v, j) => j % 4 === 3 && v > 128),
      '空帧 ' + f,
    )
  })
  fs.writeFileSync(views, cv.toBuffer('image/png'))
}
function check(a, C, R, frames, maps) {
  for (const img of [a, ...(maps || [])])
    assert(img.width === C * 256 && img.height === R * 256, '图层尺寸错误')
  for (let f = 0; f < C * R; f++) {
    let count = 0
    for (let i = 0; i < 65536; i++) {
      const j = at(256, C, f, i),
        v = a.data[j + 3] ? a.data.readUInt32BE(j) : 0
      if (v) count++
      if (maps) {
        let found = 0
        for (const m of maps)
          if (m.data[j + 3]) {
            assert.equal(m.data.readUInt32BE(j), v, '图层像素错误 ' + f)
            found++
          }
        assert.equal(found, Number(!!v), '图层缺失或重叠 ' + f)
      }
    }
    assert(frames.includes(f) ? count > 100 : count === 0, '有效格或空格错误 ' + f)
  }
}
function batch(key) {
  const n = keys.indexOf(key),
    b = batches[n],
    folder = ['idle', 'walk_run'][n] || b,
    shared = join(plugin, folder)
  const cfg = json(join(shared, 'layers.json')),
    C = cfg.columns,
    actions = cfg.actions.map(({ id, label, frames, fps }) => ({ id, label, frames, fps })),
    valid = actions.flatMap((a) => a.frames)
  const torso = read(join(shared, 'torso.png')),
    R = torso.height / 64
  assert(
    C * 64 === torso.width &&
      new Set(valid).size === [20, 36, 39, 18, 8, 3, 80, 80][n] &&
      valid.every((f) => f >= 0 && f < C * R),
  )
  const stem = n
    ? join(root, 'export_batches', b, b.replace('batch_', 'batch'))
    : join(root, b, '64px_3h_mannequin')
  const dir = join(work, folder),
    dest = join(plugin, 'cast', id, folder),
    name = id + '_' + b + '.png',
    original = join(dir, name),
    raw = join(dir, 'raw.png'),
    meta = join(dir, 'layers.json'),
    prompt = join(dir, 'prompt.txt')
  const files = [name, 'hair.png', 'face.png', 'outfit.png', 'underlap.png', 'layers.json']
  console.log(id, key, valid.length, cmd)
  if (exists(raw) && !['prepare', 'normalize'].includes(cmd))
    assert(
      fs.statSync(original).mtimeMs >= fs.statSync(raw).mtimeMs,
      '原图已更新，请重新 normalize',
    )
  if (cmd === 'prepare') {
    fs.mkdirSync(dir, { recursive: true })
    const guide = join(dir, id + '_' + b + '_guided.png')
    fs.copyFileSync(stem + '_sheet_guided.png', guide)
    const rows = Array.from({ length: R }, (_, r) =>
      valid
        .filter((f) => Math.floor(f / C) === r)
        .map((f) => (f % C) + 1)
        .join(','),
    )
    const details = fs
      .readFileSync(stem + '_prompt.txt', 'utf8')
      .split('\n')
      .slice(1)
      .join('\n')
    const notes =
      ['第三行朝左。', '第二、五行朝左。'][n] ||
      (n >= 6 ? '每行16帧，五行均露脸，空手，保留第15、16帧收势。' : '')
    fs.writeFileSync(
      prompt,
      [
        name +
          '。图一仅决定动作，图二决定人物造型。逐帧保留发型、全套服装及参考图中已有的披风，抬手时也不能丢失。',
        C +
          '列×' +
          R +
          '行，共' +
          valid.length +
          '个有效帧，每格均为同一角色。按行有效列（从1起）为 ' +
          rows.join(' / ') +
          '。其余格透明留空。',
        details,
        notes,
      ].join('\n'),
    )
    return { key, guide, views, prompt, raw, original }
  }
  if (cmd === 'normalize' || cmd === 'split') {
    const guide = read(stem + '_sheet.png')
    assert(guide.width === torso.width && guide.height === torso.height)
    if (cmd === 'normalize') {
      const a = read(raw)
      assert(
        a.data.some((v, i) => i % 4 === 3 && !v),
        '缺少透明背景',
      )
      const { out, ...report } = normalize(a, guide, valid)
      save(join(dir, 'quality.json'), report)
      assert(!report.bad.length && !report.extra.length, '检查 quality.json，拒绝缺帧或多帧')
      if (report.edge.length) console.warn('检查裁边', report.edge)
      check(out, C, R, valid)
      write(original, out)
      return
    }
    const a = read(original)
    check(a, C, R, valid)
    const corrections = join(dir, 'corrections.json'),
      fix = exists(corrections) ? json(corrections) : {}
    const color =
      opts.hair ||
      {
        elf_companion: 'silver',
        hierarch: 'white',
        pegasus: 'gold',
        young_crusader: 'gold',
        mystery_merchant: 'purple',
      }[id] ||
      'short'
    assert(['short', 'silver', 'white', 'gold', 'purple'].includes(color))
    const { images, offsets, stats } = split(n, a, guide, torso, actions, color, fix)
    for (const [k, v] of Object.entries(images)) write(join(dir, k + '.png'), v)
    save(join(dir, 'layer_check.json'), stats)
    save(meta, {
      offsets,
      columns: C,
      original: name,
      face: 'face.png',
      actions,
      layers: [
        { id: 'outfit', name: '整套服装', file: 'outfit.png', zIndex: 1, visible: true },
        { id: 'hair', name: '头发', file: 'hair.png', zIndex: 2, visible: true },
      ],
    })
  }
  const data = json(meta)
  const fixes = join(dir, 'corrections.json')
  if (exists(fixes)) assert(fs.statSync(meta).mtimeMs >= fs.statSync(fixes).mtimeMs, '请重新 split')
  assert.equal(data.original, name)
  assert.equal(data.columns, C)
  assert.deepEqual(data.actions, actions)
  assert.deepEqual(
    data.layers.map((l) => l.file),
    ['outfit.png', 'hair.png'],
  )
  assert.equal(data.face, 'face.png')
  assert(
    valid.every((f) => data.offsets[f]?.length === 2 && data.offsets[f].every(Number.isFinite)),
  )
  const under = read(join(dir, 'underlap.png'))
  assert(under.width === torso.width && under.height === torso.height)
  check(
    read(original),
    C,
    R,
    valid,
    files.slice(1, 4).map((k) => read(join(dir, k))),
  )
  if (cmd === 'install') {
    assert(opts.replace || !exists(dest), '已有目标 ' + dest + '，替换需要 --replace')
    const old = join(dest, 'layers.json')
    if (exists(old))
      for (const field of Object.keys(json(old)))
        assert(Object.hasOwn(data, field), '先复核并迁移自定义字段 ' + field)
    return () => {
      fs.mkdirSync(dest, { recursive: true })
      for (const k of files) fs.copyFileSync(join(dir, k), join(dest, k))
    }
  }
}
async function main() {
  if (cmd === 'prepare') await reference()
  const jobs = list.map(batch)
  if (cmd === 'prepare') save(join(work, 'jobs.json'), jobs)
  if (cmd === 'install') {
    const name =
      opts.name || json('game/assets/character_art_registry.json').characters[id]?.name_cn
    if (!entry) assert(list.length === 8 && name, '新角色需完整八组和中文名')
    jobs.forEach((run) => run())
    if (!entry) save(index, [...cast, { id, name }])
  }
}
main().catch((e) => {
  console.error(e)
  process.exitCode = 1
})
