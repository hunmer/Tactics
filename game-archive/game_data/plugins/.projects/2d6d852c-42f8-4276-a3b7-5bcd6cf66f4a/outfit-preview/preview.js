const $ = selector => document.querySelector(selector)
const action = $("#action")
const slider = $("#frame")
const original = $("#original")
const play = $("#play")
const stage = $("section canvas")
const batches = [
  ["idle", "五向待机"],
  ["walk_run", "步行与奔跑"],
  ["batch_02_diag_combat", "斜向战斗与连招"],
  ["batch_03_downed_pose", "倒地与防御"],
  ["batch_04_combat_story", "战斗姿态与剧情"],
  ["batch_05_story_rest", "日常动作"],
  ["batch_06_attack_melee", "近战攻击"],
  ["batch_07_attack_ranged_spec", "远程与特殊攻击"],
]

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

async function loadBatch([folder, label]) {
  const batch = await fetch("./" + folder + "/layers.json").then(r => r.json())
  const files = { face: batch.face, original: batch.original }
  if (batch.body) files.body = batch.body
  else Object.assign(files, { head: batch.head, torso: batch.torso })
  for (const layer of batch.layers) files[layer.id] = layer.file
  batch.images = {}
  await Promise.all(Object.entries(files).map(async ([id, file]) => {
    batch.images[id] = await load("./" + folder + "/" + file)
  }))
  return { ...batch, label, folder }
}

async function start() {
  const [atlas, outfits, body, sheets] = await Promise.all([
    fetch("./cape/best_friend_6x25.json").then(r => r.json()),
    fetch("./outfits.json").then(r => r.json()),
    load("./cape/best_friend_6x25.png"),
    Promise.all(batches.map(loadBatch)),
  ])
  const parts = {}
  for (const layer of sheets[0].layers) {
    const label = document.createElement("label")
    const input = document.createElement("input")
    input.type = "checkbox"
    input.checked = layer.visible
    input.onchange = () => { original.checked = false; render() }
    const icon = document.createElement("canvas")
    icon.width = icon.height = 128
    label.append(icon, input, layer.name)
    $("#parts").append(label)
    parts[layer.id] = { input, icon }
  }
  for (const batch of sheets) {
    const group = document.createElement("optgroup")
    group.label = batch.label + " · 分层试穿"
    for (const data of batch.actions) {
      const id = batch.folder === "idle" ? "idle/" + data.id : data.id
      atlas.actions[id] = { ...data, batch, sourceFrames: data.frames }
      group.append(new Option(data.label, id))
    }
    if (group.childElementCount) action.append(group)
  }
  const choices = [...outfits, { name: "素体" }]
  let selected = choices[0]
  await Promise.all(outfits.map(async outfit => {
    outfit.images = {}
    await Promise.all(Object.entries(outfit.sheets).map(async ([key, file]) => {
      outfit.images[key] = await load(file)
    }))
  }))
  for (const choice of choices) {
    const button = document.createElement("button")
    choice.icon = document.createElement("canvas")
    choice.icon.width = choice.icon.height = 128
    button.append(choice.icon, choice.name)
    choice.button = button
    button.onclick = () => {
      selected = choice
      original.checked = false
      render()
    }
    $("#outfits").append(button)
  }
  for (const [source, label] of [["editor15", "基础动作"], ["best_friend_74", "补充动作"]]) {
    const group = document.createElement("optgroup")
    group.label = label
    for (const [id, data] of Object.entries(atlas.actions)) {
      if (data.source === source) group.append(new Option(data.label, id))
    }
    if (group.childElementCount) action.append(group)
  }
  let clip, timer
  let playing = true

  function draw(canvas, choice, offset) {
    const image = choice.images ? choice.images[clip.sheet ?? clip.source] : body
    const frame = choice.images ? clip.sourceFrames[offset] : clip.frames[offset]
    const columns = choice.images ? 8 : atlas.columns
    paint(canvas, image, frame, columns)
  }

  function paint(canvas, image, frame, columns, overlay = false, top = 0, bottom = 1) {
    const size = image.width / columns
    const ctx = canvas.getContext("2d")
    ctx.imageSmoothingEnabled = false
    if (!overlay) ctx.clearRect(0, 0, canvas.width, canvas.height)
    ctx.drawImage(image, frame % columns * size, (Math.floor(frame / columns) + top) * size,
      size, size * (bottom - top), 0, top * canvas.height, canvas.width, canvas.height * (bottom - top))
  }

  function drawLayers(offset) {
    const { images, columns } = clip.batch
    const frame = clip.frames[offset]
    for (const [id, part] of Object.entries(parts)) paint(part.icon, images[id], frame, columns)
    if (original.checked) return paint(stage, images.original, frame, columns)
    const dressed = parts.outfit.input.checked
    const styled = parts.hair.input.checked
    // 倒地和手臂越过头部时，按逐帧轮廓替换素体，避免水平裁切。
    if (images.head) {
      paint(stage, styled ? images.face : images.head, frame, columns)
      if (styled) paint(stage, images.hair, frame, columns, true)
      paint(stage, dressed ? images.outfit : images.torso, frame, columns, true)
      return
    }
    // 待机和步跑使用原来的 64px 素体颈线。
    const neck = clip.neck?.[offset] ?? 39
    if (styled) paint(stage, images.face, frame, columns)
    else paint(stage, images.body, frame, columns, false, 0, dressed ? neck / 64 : 1)
    if (dressed) paint(stage, images.outfit, frame, columns, true)
    else if (styled) paint(stage, images.body, frame, columns, true, (neck - 1) / 64)
    if (styled) paint(stage, images.hair, frame, columns, true)
  }

  function render() {
    const offset = slider.valueAsNumber
    $("output").value = (offset + 1) + " / " + clip.sourceFrames.length
    if (clip.batch) return drawLayers(offset)
    for (const choice of choices) {
      choice.button.setAttribute("aria-pressed", String(choice === selected))
      draw(choice.icon, choice, offset)
    }
    draw(stage, original.checked ? outfits[0] : selected, offset)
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
    $("#layers").hidden = !clip.batch
    $("#suits").hidden = !!clip.batch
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
  changeAction()
  $("#status").hidden = true
  $("main").hidden = false
}

start().catch(error => { $("#status").textContent = "预览加载失败 · " + error.message })
