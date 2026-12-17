const $ = selector => document.querySelector(selector)
const action = $("#action")
const slider = $("#frame")
const original = $("#original")
const play = $("#play")
const stage = $("section canvas")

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

async function start() {
  const [atlas, outfits, body, idle] = await Promise.all([
    fetch("./cape/best_friend_6x25.json").then(r => r.json()),
    fetch("./outfits.json").then(r => r.json()),
    load("./cape/best_friend_6x25.png"),
    fetch("./idle/layers.json").then(r => r.json()),
  ])
  const [base, face, reference] = await Promise.all(
    [idle.body, idle.face, idle.original].map(file => load("./idle/" + file))
  )
  const parts = {}
  for (const layer of idle.layers) {
    const label = document.createElement("label")
    const input = document.createElement("input")
    input.type = "checkbox"
    input.checked = layer.visible
    input.onchange = () => { original.checked = false; render() }
    const icon = document.createElement("canvas")
    icon.width = icon.height = 128
    label.append(icon, input, layer.name)
    $("#parts").append(label)
    parts[layer.id] = { input, icon, image: await load("./idle/" + layer.file) }
  }
  const idleGroup = document.createElement("optgroup")
  idleGroup.label = "五向待机 · 分层试穿"
  for (const data of idle.actions) {
    const id = "idle/" + data.id
    atlas.actions[id] = { ...data, source: "idle", sourceFrames: data.frames }
    idleGroup.append(new Option(data.label, id))
  }
  action.append(idleGroup)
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
    action.append(group)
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

  function drawIdle(frame) {
    const { hair, outfit } = parts
    for (const part of Object.values(parts)) paint(part.icon, part.image, frame, idle.columns)
    if (original.checked) return paint(stage, reference, frame, idle.columns)
    const dressed = outfit.input.checked
    const styled = hair.input.checked
    // 64px 素体的头部到第 38 行，穿甲时隐藏下方的引导色块。
    if (styled) paint(stage, face, frame, idle.columns)
    else paint(stage, base, frame, idle.columns, false, 0, dressed ? 39 / 64 : 1)
    if (dressed) paint(stage, outfit.image, frame, idle.columns, true)
    else if (styled) paint(stage, base, frame, idle.columns, true, 38 / 64)
    if (styled) paint(stage, hair.image, frame, idle.columns, true)
  }

  function render() {
    const offset = slider.valueAsNumber
    $("output").value = (offset + 1) + " / " + clip.sourceFrames.length
    if (clip.source === "idle") return drawIdle(clip.frames[offset])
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
    $("#layers").hidden = clip.source !== "idle"
    $("#suits").hidden = clip.source === "idle"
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
