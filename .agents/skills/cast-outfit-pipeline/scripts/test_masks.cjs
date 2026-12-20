// 在内存画布验证真实插件、图集和遮罩画笔，不启动编辑器。
process.chdir(process.argv[2])
const fs = require('fs'),
  vm = require('vm'),
  assert = require('assert/strict'),
  { createCanvas, Image } = require('@napi-rs/canvas')
class E {
  get childElementCount() {
    return this.children.length
  }
  children = []
  classList = { toggle() {} }
  replaceChildren(...xs) {
    this.children = xs
  }
  append(...xs) {
    this.children.push(...xs)
  }
  setAttribute() {}
  get valueAsNumber() {
    return +this.value
  }
  get firstElementChild() {
    return this.children[0]
  }
  value = ''
}
const stage = createCanvas(384, 384),
  nodes = { 'section canvas': stage },
  $ = (k) => (nodes[k] ??= new E()),
  json = (f) => JSON.parse(fs.readFileSync(f))
let action = $('#action'),
  ch = $('#character'),
  slider = $('#frame'),
  status = $('#status')
const selectAction = id => action.children.flatMap(group => group.children).find(button => button.value === id).onclick()
ch.value = 'best_friend'
const document = {
  querySelector: $,
  createElement(t) {
    if (t !== 'canvas') return new E()
    return Object.assign(createCanvas(128, 128), { setAttribute() {} })
  },
}
;(async () => {
  await vm.runInNewContext(fs.readFileSync('preview.js', 'utf8'), {
    document,
    IntersectionObserver: class { observe() {} },
    Image,
    fetch: async (f) => ({ ok: true, json: () => json(f) }),
    Option: class {
      constructor(label, value) {
        this.label = label
        this.value = value
      }
    },
    clearInterval() {},
    setInterval() {},
  })
  assert.equal(status.hidden, true, status.textContent)
  assert(ch.children.length >= 16)
  const os = $('#parts').children[0].children[1]
  let hash = () => require('crypto').createHash('sha256').update(stage.data()).digest('hex')

  stage.classList = { toggle() {} }
  stage.setPointerCapture = () => {}
  stage.getBoundingClientRect = () => ({ left: 0, top: 0, width: 256, height: 256 })
  ch.value = 'hero'
  await ch.onchange()
  const workshop = action.children.some(group => group.batch?.folder === 'workshop')
  await selectAction(workshop ? 'idle_front' : 'greatsword_cleave')
  const frame = (n) => {
    slider.value = n
    slider.oninput()
    return hash()
  }
  $('#edit').checked = true
  $('#edit').onchange()
  $('#highlight').checked = true
  $('#highlight').onchange()
  const index = workshop ? 1 : 6
  let adjacent = frame(index - 1),
    initial = frame(index)
  function stroke(depth, x, y) {
    $('#depth').value = depth
    $('#radius').value = 44
    let e = { button: 0, pointerId: 3, clientX: x, clientY: y }
    stage.onpointerdown(e)
    stage.onpointerup(e)
  }
  if (workshop) {
    // 新版头部和服装没有重叠，用高亮验证前景笔画和退回背景。
    stroke('front', 128, 176)
    const marked = hash()
    assert.notEqual(marked, initial)
    assert.equal(frame(index - 1), adjacent)
    assert.equal(frame(index), marked)
    stroke('back', 128, 176)
    assert.notEqual(hash(), marked)
    $('#undo').onclick()
    assert.equal(hash(), marked)
    os.value = 'best_friend'
    await os.onchange()
    assert($('#undo').disabled)
    os.value = 'hero'
    await os.onchange()
    assert.equal(hash(), marked)
    $('#reset').onclick()
    assert.equal(hash(), initial)
    console.log('PASS: workshop front/back, adjacent frame, suit isolation, undo/reset')
    return
  }
  stroke('back', 147, 115)
  let changed = hash()
  assert.notEqual(changed, initial)
  assert.equal(frame(5), adjacent)
  assert.equal(frame(6), changed)
  os.value = 'best_friend'
  await os.onchange()
  assert($('#undo').disabled)
  os.value = 'hero'
  await os.onchange()
  assert.equal(hash(), changed)
  $('#undo').onclick()
  assert.equal(hash(), initial)
  stroke('front', 150, 171)
  assert.notEqual(hash(), initial)
  $('#reset').onclick()
  assert.equal(hash(), initial)
  $('#highlight').checked = false
  $('#highlight').onchange()
  const visible = hash()
  stroke('back', 147, 115)
  assert.notEqual(hash(), visible, '应能将挡住脸的手臂移到头后')
  $('#undo').onclick()
  assert.equal(hash(), visible)
  let count = 0
  const masks = json('masks.json')
  for (const [folder, rules] of Object.entries(masks.frames)) {
    const meta = json(folder + '/layers.json')
    for (const [id, rule] of Object.entries(rules)) {
      const clip = meta.actions.find((a) => a.frames.includes(Number(id)))
      assert(clip && (rule.head == null || clip.frames.includes(rule.head)))
      assert((rule.front ?? masks.shapes[rule.shape]).length)
      await selectAction(clip.id)
      assert(status.hidden, status.textContent)
      const base = frame(clip.frames.indexOf(Number(id)))
      $('#highlight').checked = true
      $('#highlight').onchange()
      assert.notEqual(hash(), base, folder + ' ' + id)
      $('#highlight').checked = false
      $('#highlight').onchange()
      count++
    }
  }
  console.log(count, 'presets')
  console.log('PASS: front/back single dab, adjacent frame, suit isolation, undo/reset')
})()
