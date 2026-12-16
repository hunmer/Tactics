const $ = selector => document.querySelector(selector)
const action = $("#action")
const slider = $("#frame")
const original = $("#original")
const play = $("#play")
const stage = $("canvas")
const root = "./cape/"

async function load(file) {
  const image = new Image()
  image.src = root + file
  try {
    await image.decode()
  } catch {
    throw new Error("无法加载 " + file)
  }
  return image
}

async function start() {
  const { grid, actions, layers, originalSheet } = await fetch(root + "layers.json").then(r => r.json())
  const atlas = await fetch(root + "best_friend_6x25.json").then(r => r.json())
  const clips = actions.map(clip => {
    const [, row, col] = clip.range.match(/^\((\d+),(\d+)\)/)
    const first = (Number(row) - 1) * grid.columns + Number(col) - 1
    action.add(new Option(clip.label.replace(/^(待机|步行|奔跑)\//, ""), clip.id))
    const source = Object.values(atlas.actions).find(a => a.source === "editor15" && a.sourceFrames[0] === first)
    return { ...clip, first, fps: source?.fps ?? 8 }
  })
  const group = document.createElement("optgroup")
  group.label = "补充动作 · 仅素体"
  action.append(group)
  for (const [id, data] of Object.entries(atlas.actions)) {
    if (data.source !== "best_friend_74") continue
    group.append(new Option("素体 · " + data.label, id))
    clips.push({ atlasFrames: data.frames, frames: data.frames.length, fps: data.fps })
  }

  const images = new Map()
  const parts = layers.sort((a, b) => a.zIndex - b.zIndex).map(layer => {
    const row = document.createElement("label")
    const icon = document.createElement("canvas")
    icon.width = icon.height = 96
    const select = document.createElement("select")
    select.add(new Option("不穿戴", ""))
    if (layer.file) select.add(new Option("默认", layer.file, layer.visible, layer.visible))
    for (const choice of layer.variants ?? []) select.add(new Option(choice.name, choice.file))
    if (select.length === 1) {
      select.disabled = true
      select.options[0].text = "待添加"
      row.className = "empty"
    }
    row.append(icon, layer.name, select)
    $("#layers").prepend(row)
    return { icon, select, initial: select.value }
  })

  const mannequin = "best_friend_6x25.png"
  const files = new Set([originalSheet, mannequin, ...actions.map(a => a.file)])
  for (const { select } of parts) {
    for (const option of select.options) if (option.value) files.add(option.value)
  }
  await Promise.all([...files].map(async file => images.set(file, await load(file))))

  function draw(canvas, frame, files, layout = grid) {
    const ctx = canvas.getContext("2d")
    ctx.imageSmoothingEnabled = false
    ctx.clearRect(0, 0, canvas.width, canvas.height)
    for (const file of files) {
      const image = images.get(file)
      const w = image.width / layout.columns
      const h = image.height / layout.rows
      ctx.drawImage(image, frame % layout.columns * w, Math.floor(frame / layout.columns) * h,
        w, h, 0, 0, canvas.width, canvas.height)
    }
  }

  let clip, timer
  let playing = true
  function render() {
    const offset = slider.valueAsNumber
    $("output").value = (offset + 1) + " / " + clip.frames
    if (clip.atlasFrames) return draw(stage, clip.atlasFrames[offset], [mannequin], atlas)
    const frame = clip.first + offset
    const stack = [clip.file]
    for (const { icon, select } of parts) {
      if (!select.disabled) draw(icon, frame, [select.value || select.options[1].value])
      if (select.value) stack.push(select.value)
    }
    draw(stage, frame, original.checked ? [originalSheet] : stack)
  }

  function schedule() {
    clearInterval(timer)
    play.disabled = clip.frames === 1
    play.textContent = play.disabled ? "静帧" : playing ? "暂停" : "播放"
    if (playing && !play.disabled) {
      timer = setInterval(() => {
        slider.value = (slider.valueAsNumber + 1) % clip.frames
        render()
      }, 1000 / (clip.fps * Number($("#speed").value) / 8))
    }
  }

  function changeAction() {
    clip = clips[action.selectedIndex]
    original.disabled = Boolean(clip.atlasFrames)
    if (original.disabled) original.checked = false
    $("#layers").hidden = $("#reset").hidden = original.disabled
    $("aside p").textContent = original.disabled ? "当前动作只有素体，尚无分层服装。" : "可单独隐藏部件，查看搭配效果。"
    slider.max = clip.frames - 1
    slider.value = 0
    render()
    schedule()
  }
  action.onchange = changeAction
  original.onchange = render
  $("#speed").onchange = schedule
  play.onclick = () => { playing = !playing; schedule() }
  slider.oninput = () => { playing = false; schedule(); render() }
  $("#layers").onchange = () => { original.checked = false; render() }
  $("#reset").onclick = () => {
    for (const { select, initial } of parts) select.value = initial
    original.checked = false
    render()
  }
  changeAction()
  $("#status").hidden = true
  $("main").hidden = false
}

start().catch(error => { $("#status").textContent = "预览加载失败 · " + error.message })
