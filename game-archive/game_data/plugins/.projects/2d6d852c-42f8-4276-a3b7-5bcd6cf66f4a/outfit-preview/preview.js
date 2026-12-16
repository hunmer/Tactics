const $ = selector => document.querySelector(selector)
const action = $("#action")
const slider = $("#frame")
const original = $("#original")
const play = $("#play")
const stage = $("canvas")

async function load(file) {
  const image = new Image()
  image.src = file
  try {
    await image.decode()
  } catch {
    throw new Error("无法加载 " + file)
  }
  return image
}

async function loadSheet(folder) {
  const root = "./" + folder + "/"
  const { grid, actions, layers, originalSheet } = await fetch(root + "layers.json").then(r => r.json())
  const base = actions[0].file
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

    return { name: layer.name, row, icon, select, initial: select.value }
  })

  const files = new Set([originalSheet, base])
  for (const { select } of parts) {
    for (const option of select.options) if (option.value) files.add(option.value)
  }
  await Promise.all([...files].map(async file => images.set(file, await load(root + file))))

  function draw(canvas, frame, files) {
    const ctx = canvas.getContext("2d")
    ctx.imageSmoothingEnabled = false
    ctx.clearRect(0, 0, canvas.width, canvas.height)
    for (const file of files) {
      const image = images.get(file)
      const w = image.width / grid.columns
      const h = image.height / grid.rows
      ctx.drawImage(image, frame % grid.columns * w, Math.floor(frame / grid.columns) * h,
        w, h, 0, 0, canvas.width, canvas.height)
    }
  }

  return { parts, draw, base, originalSheet }
}

async function start() {
  const atlas = await fetch("./cape/best_friend_6x25.json").then(r => r.json())
  const sheets = {
    editor15: await loadSheet("cape"),
    best_friend_74: await loadSheet("supplement"),
  }
  for (const [source, label] of [["editor15", "基础动作"], ["best_friend_74", "补充动作"]]) {
    const group = document.createElement("optgroup")
    group.label = label
    for (const [id, data] of Object.entries(atlas.actions)) {
      if (data.source !== source) continue
      group.append(new Option(data.label, id))
    }
    action.append(group)
  }
  let clip, timer, sheet
  let playing = true
  function render() {
    const offset = slider.valueAsNumber
    $("output").value = (offset + 1) + " / " + clip.sourceFrames.length
    const { parts, draw, originalSheet, base } = sheet
    const frame = clip.sourceFrames[offset]
    const stack = []
    // 补充包的八层已完整还原原图，只有卸下部件时才需要露出素体。
    if (clip.source === "editor15" || parts.some(p => !p.select.disabled && !p.select.value)) stack.push(base)
    for (const { icon, select } of parts) {
      if (!select.disabled) draw(icon, frame, [select.value || select.options[1].value])
      if (select.value) stack.push(select.value)
    }
    draw(stage, frame, original.checked ? [originalSheet] : stack)
  }

  function schedule() {
    clearInterval(timer)
    play.disabled = clip.sourceFrames.length === 1
    play.textContent = play.disabled ? "静帧" : playing ? "暂停" : "播放"
    if (playing && !play.disabled) {
      timer = setInterval(() => {
        slider.value = (slider.valueAsNumber + 1) % clip.sourceFrames.length
        render()
      }, 1000 / (clip.fps * Number($("#speed").value) / 8))
    }
  }

  function changeAction() {
    clip = atlas.actions[action.value]
    if (sheet !== sheets[clip.source]) {
      sheet = sheets[clip.source]
      $("#layers").replaceChildren(...sheet.parts.map(p => p.row).reverse())
    }
    slider.max = clip.sourceFrames.length - 1
    slider.value = 0
    render()
    schedule()
  }
  action.onchange = changeAction
  original.onchange = render
  $("#speed").onchange = schedule
  play.onclick = () => { playing = !playing; schedule() }
  slider.oninput = () => { playing = false; schedule(); render() }
  $("#layers").onchange = event => {
    const part = sheet.parts.find(p => p.select === event.target)
    for (const other of Object.values(sheets)) {
      if (other === sheet) continue
      const match = other.parts.find(p => p.name === part.name && !p.select.disabled)
      if (match) match.select.value = part.select.value ? match.initial : ""
    }
    original.checked = false
    render()
  }
  $("#reset").onclick = () => {
    for (const { parts } of Object.values(sheets)) {
      for (const { select, initial } of parts) select.value = initial
    }
    original.checked = false
    render()
  }
  changeAction()
  $("#status").hidden = true
  $("main").hidden = false
}

start().catch(error => { $("#status").textContent = "预览加载失败 · " + error.message })
