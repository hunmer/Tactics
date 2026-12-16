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
  const [atlas, outfits, body] = await Promise.all([
    fetch("./cape/best_friend_6x25.json").then(r => r.json()),
    fetch("./outfits.json").then(r => r.json()),
    load("./cape/best_friend_6x25.png"),
  ])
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
    const size = image.width / columns
    const ctx = canvas.getContext("2d")
    ctx.imageSmoothingEnabled = false
    ctx.clearRect(0, 0, canvas.width, canvas.height)
    ctx.drawImage(image, frame % columns * size, Math.floor(frame / columns) * size,
      size, size, 0, 0, canvas.width, canvas.height)
  }

  function render() {
    const offset = slider.valueAsNumber
    $("output").value = (offset + 1) + " / " + clip.sourceFrames.length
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
