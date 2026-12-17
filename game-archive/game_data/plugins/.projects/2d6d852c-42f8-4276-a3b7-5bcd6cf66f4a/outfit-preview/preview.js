const $ = selector => document.querySelector(selector)
const action = $("#action")
const slider = $("#frame")
const original = $("#original")
const showAnchor = $("#anchor")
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

const character = $("#character")
const defaultId = "best_friend"
const config = file => fetch(file).then(response => {
  if (!response.ok) throw new Error("无法加载 " + file)
  return response.json()
})

async function start() {
  const [masks, cast, ...sheets] = await Promise.all([
    config("./masks.json"),
    config("./cast.json"),
    ...batches.map(async ([folder, label]) => ({
      ...await config("./" + folder + "/layers.json"), folder, label,
    })),
  ])
  const actors = [{ id: defaultId, name: "主角挚友" }, ...cast]
  for (const actor of actors) character.append(new Option(actor.name, actor.id))
  const clips = new Map()
  const parts = {}
  for (const layer of sheets[0].layers) {
    const label = document.createElement("label")
    const input = document.createElement("input")
    input.type = "checkbox"
    input.checked = layer.visible
    input.onchange = () => { original.checked = false; render() }
    const icon = document.createElement("canvas")
    icon.width = icon.height = 128
    const name = layer.id === "hair" ? "头发" : "整套服装"
    label.append(icon, input, name)
    const source = document.createElement("select")
    source.setAttribute("aria-label", name + "来源")
    source.append(new Option("跟随角色", ""))
    for (const actor of actors) source.append(new Option(actor.name, actor.id))
    source.onchange = () => {
      input.checked = true
      original.checked = false
      return refresh()
    }
    const card = document.createElement("div")
    card.append(label, source)
    $("#parts").append(card)
    parts[layer.id] = { input, icon, source }
  }
  for (const batch of sheets) {
    const group = document.createElement("optgroup")
    group.label = batch.label + " · 分层试穿"
    for (const data of batch.actions) {
      const id = batch.folder === "idle" ? "idle/" + data.id : data.id
      clips.set(id, { ...data, batch })
      group.append(new Option(data.label, id))
    }
    if (group.childElementCount) action.append(group)
  }
  let clip, timer, images, request = 0
  let cache = new Map()
  let playing = true

  function paint(canvas, image, frame, columns, overlay = false, top = 0, bottom = 1, dx = 0, dy = 0) {
    const size = image.width / columns
    const ctx = canvas.getContext("2d")
    ctx.imageSmoothingEnabled = false
    if (!overlay) ctx.clearRect(0, 0, canvas.width, canvas.height)
    ctx.drawImage(image, frame % columns * size, (Math.floor(frame / columns) + top) * size,
      size, size * (bottom - top), dx * canvas.width / 256, (top + dy / 256) * canvas.height, canvas.width, canvas.height * (bottom - top))
  }

  const edit = $("#edit"), highlight = $("#highlight")
  const [mask, back, front] = Array.from({ length: 3 }, () => {
    const canvas = document.createElement("canvas")
    canvas.width = stage.width
    canvas.height = stage.height
    return canvas
  })
  let currentKey, stroke
  function splitOutfit(frame, columns, target, polygons, strokes) {
    const ctx = mask.getContext("2d")
    ctx.clearRect(0, 0, mask.width, mask.height)
    ctx.save()
    ctx.scale(mask.width / 256, mask.height / 256)
    ctx.translate(...target)
    for (const polygon of polygons) {
      ctx.beginPath()
      ctx.moveTo(polygon[0], polygon[1])
      for (let i = 2; i < polygon.length; i += 2) ctx.lineTo(polygon[i], polygon[i + 1])
      ctx.fill()
    }
    ctx.lineCap = ctx.lineJoin = "round"
    for (const { depth, width, points } of strokes) {
      ctx.globalCompositeOperation = depth === "back" ? "destination-out" : "source-over"
      ctx.lineWidth = width
      ctx.beginPath()
      if (points.length === 1) {
        ctx.arc(...points[0], width / 2, 0, 2 * Math.PI)
        ctx.fill()
        continue
      }
      ctx.moveTo(...points[0])
      for (const point of points) ctx.lineTo(...point)
      ctx.stroke()
    }
    ctx.restore()
    // 两份互补遮罩只作用于服装自身的透明度，不切掉头发或面部。
    for (const layer of [back, front]) {
      paint(layer, images.outfit, frame, columns)
      const part = layer.getContext("2d")
      part.save()
      part.globalCompositeOperation = layer === back ? "destination-out" : "destination-in"
      part.drawImage(mask, 0, 0)
      if (layer === front && highlight.checked) {
        part.globalCompositeOperation = "source-atop"
        part.fillStyle = "rgba(255,90,105,.75)"
        part.fillRect(0, 0, layer.width, layer.height)
      }
      part.restore()
    }
  }

  function drawLayers(offset) {
    const { columns } = clip.batch
    const frame = clip.frames[offset]
    const dressed = parts.outfit.input.checked
    const styled = parts.hair.input.checked
    // 同一动作存在不同姿势时，让头部跟随实际穿戴的躯干。
    const pose = dressed && images.outfitPoses?.[frame]
    const alternate = styled && images.hairPoses?.[frame]
    const key = [images.outfitId, clip.batch.folder, frame].join("/")
    const rule = masks.overrides[key] ?? masks.frames[clip.batch.folder]?.[frame]
    currentKey = dressed && !original.checked && images.outfitAnchors?.[frame] ? key : null
    const strokes = masks.edits[key] ?? []
    $("#undo").disabled = $("#reset").disabled = !currentKey || !strokes.length
    $("#mask-info").textContent = currentKey
      ? "图集帧 " + frame + " · " + (rule ? "预设遮罩" : "无预设") + " · " + strokes.length + " 笔"
      : "请穿上服装并关闭原皮对照"
    // 原图可能已为手臂挖空头部，借用同方向完整帧，再按当前衣领定位。
    const headFrame = styled && dressed && rule?.head != null ? rule.head
      : pose && !alternate ? pose.reference : !pose && alternate ? alternate.upright : frame
    paint(parts.outfit.icon, images.outfit, frame, columns)
    paint(parts.hair.icon, images.hair, headFrame, columns)
    if (original.checked) return paint(stage, images.original, frame, columns)
    // 倒地和手臂越过头部时，按逐帧轮廓替换素体，避免水平裁切。
    if (images.head) {
      const source = styled ? images.hairAnchors?.[headFrame]?.head : images.bodyAnchors?.[headFrame]?.body
      const target = dressed ? images.outfitAnchors?.[frame]?.outfit : images.bodyAnchors?.[frame]?.body
      // 旧图集的偏移量相对素体；新图集直接对齐帧内的绝对接点，不再叠加姿势偏移。
      const [hx, hy] = images.hairOffsets?.[headFrame] ?? [0, 0]
      const [ox, oy] = dressed ? images.outfitOffsets?.[frame] ?? [0, 0] : [0, 0]
      const [x, y] = headFrame === frame ? [0, 0] : pose?.shift ?? alternate?.uprightShift ?? [0, 0]
      const [dx, dy] = source && target
        ? [target[0] - source[0], target[1] - source[1]]
        : styled ? [ox - hx + x, oy - hy + y] : pose ? [ox + x, oy + y] : [0, 0]
      const fill = dressed && images.underlap && (!styled || images.mixed)
      if (fill) paint(stage, images.underlap, frame, columns)
      const masked = dressed && target && (rule || strokes.length)
      const context = stage.getContext("2d")
      if (masked) {
        splitOutfit(frame, columns, target, rule?.front ?? masks.shapes[rule?.shape] ?? [], strokes)
        if (!fill) context.clearRect(0, 0, stage.width, stage.height)
        context.drawImage(back, 0, 0)
      } else if (dressed && styled) paint(stage, images.outfit, frame, columns, !!fill)
      if (styled) {
        paint(stage, images.face, headFrame, columns, dressed, 0, 1, dx, dy)
        paint(stage, images.hair, headFrame, columns, true, 0, 1, dx, dy)
      } else paint(stage, images.head, headFrame, columns, !!fill || !!masked, 0, 1, dx, dy)
      if (masked) context.drawImage(front, 0, 0)
      else if (!styled || !dressed) paint(stage, dressed ? images.outfit : images.torso, frame, columns, true)
      if (showAnchor.checked && target && source) {
        const ctx = stage.getContext("2d")
        const px = Math.round(target[0] * stage.width / 256)
        const py = Math.round(target[1] * stage.height / 256)
        ctx.save()
        for (const [color, width] of [["#101622", 5], ["#76ffde", 2]]) {
          ctx.fillStyle = color
          ctx.fillRect(px - 10, py - Math.floor(width / 2), 21, width)
          ctx.fillRect(px - Math.floor(width / 2), py - 10, width, 21)
        }
        ctx.restore()
      }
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
    if (!images) return
    const offset = slider.valueAsNumber
    $("output").value = (offset + 1) + " / " + clip.frames.length
    drawLayers(offset)
  }

  function schedule() {
    clearInterval(timer)
    if (!images) return
    play.disabled = clip.frames.length === 1
    play.textContent = play.disabled ? "静帧" : playing ? "暂停" : "播放"
    if (playing && !play.disabled) {
      timer = setInterval(() => {
        slider.value = (slider.valueAsNumber + 1) % clip.frames.length
        render()
      }, 1000 / (clip.fps * Number($("#speed").value) / 8))
    }
  }

  async function refresh(reset = false) {
    currentKey = stroke = null
    const token = ++request
    const id = character.value
    const hair = parts.hair.source.value || id
    const outfit = parts.outfit.source.value || id
    clip = clips.get(action.value)
    slider.max = clip.frames.length - 1
    if (reset) slider.value = 0
    clearInterval(timer)
    images = null
    play.disabled = slider.disabled = true
    $("#status").hidden = false
    $("#status").textContent = "正在加载分层动作…"
    const batch = clip.batch
    const { folder } = batch
    // 只保留当前动作涉及的资源。快速切换时丢弃较早的异步结果。
    const prev = cache
    const current = cache = new Map()
    function resource(path, loader) {
      if (!current.has(path)) current.set(path, prev.get(path) ?? loader(path))
      return current.get(path)
    }
    async function sheet(actor) {
      const path = "./" + (actor === defaultId ? "" : "cast/" + actor + "/") + folder + "/"
      const meta = actor === defaultId ? batch : await resource(path + "layers.json", config)
      return { meta, image: file => resource(path + file, load) }
    }
    try {
      const [base, style, suit, mannequin] = await Promise.all([id, hair, outfit, defaultId].map(sheet))
      const files = {
        original: base.image(base.meta.original),
        face: style.image(style.meta.face),
        hair: style.image(style.meta.layers.find(layer => layer.id === "hair").file),
        outfit: suit.image(suit.meta.layers.find(layer => layer.id === "outfit").file),
      }
      if (outfit !== defaultId) files.underlap = suit.image("underlap.png")
      if (!batch.anchors && batch.body && hair === defaultId && outfit === defaultId) files.body = mannequin.image(batch.body)
      else {
        files.head = mannequin.image(batch.head ?? "head.png")
        files.torso = mannequin.image(batch.torso ?? "torso.png")
      }
      const loaded = await Promise.all(Object.entries(files).map(async ([key, image]) => [key, await image]))
      if (request !== token) return
      images = {
        ...Object.fromEntries(loaded), mixed: hair !== outfit, outfitId: outfit,
        hairAnchors: style.meta.anchors, outfitAnchors: suit.meta.anchors, bodyAnchors: batch.anchors,
        hairOffsets: style.meta.offsets, outfitOffsets: suit.meta.offsets,
        hairPoses: style.meta.poses, outfitPoses: suit.meta.poses,
      }
      slider.disabled = false
      render()
      schedule()
      $("#status").hidden = true
    } catch (error) {
      if (request !== token) return
      cache.clear()
      stage.getContext("2d").clearRect(0, 0, stage.width, stage.height)
      $("#status").textContent = "预览加载失败 · " + error.message
    }
  }
  character.onchange = () => {
    for (const { source } of Object.values(parts)) source.value = ""
    original.checked = false
    return refresh()
  }
  action.onchange = () => refresh(true)
  original.onchange = render
  showAnchor.onchange = render
  highlight.onchange = render
  edit.onchange = () => {
    stroke = null
    if (edit.checked) {
      playing = false
      schedule()
    }
    stage.classList.toggle("editing", edit.checked)
    render()
  }
  $("#masks").ontoggle = event => {
    if (!event.target.open) {
      edit.checked = highlight.checked = false
      edit.onchange()
    }
  }
  function extend(event) {
    if (!stroke || event.pointerId !== stroke.id || stroke.key !== currentKey) return
    const rect = stage.getBoundingClientRect()
    const [x, y] = images.outfitAnchors[clip.frames[slider.valueAsNumber]].outfit
    const point = [Math.round((event.clientX - rect.left) * 256 / rect.width) - x,
      Math.round((event.clientY - rect.top) * 256 / rect.height) - y]
    const points = stroke.data.points
    const last = points.at(-1)
    if (last && last[0] === point[0] && last[1] === point[1]) return
    points.push(point)
    render()
  }
  stage.onpointerdown = event => {
    if (!edit.checked || !currentKey || event.button !== 0 || stroke) return
    playing = false
    schedule()
    stage.setPointerCapture(event.pointerId)
    const data = { depth: $("#depth").value, width: $("#radius").valueAsNumber, points: [] }
    stroke = { data, id: event.pointerId, key: currentKey }
    const strokes = masks.edits[currentKey] ??= []
    strokes.push(data)
    extend(event)
  }
  stage.onpointermove = extend
  stage.onpointerup = stage.onpointercancel = stage.onlostpointercapture = event => {
    if (event.pointerId === stroke?.id) stroke = null
  }
  $("#undo").onclick = () => {
    if (currentKey) masks.edits[currentKey]?.pop()
    render()
  }
  $("#reset").onclick = () => {
    if (currentKey) delete masks.edits[currentKey]
    render()
  }
  $("#export").onclick = () => {
    const link = document.createElement("a")
    link.download = "masks.json"
    link.href = URL.createObjectURL(new Blob([JSON.stringify(masks, null, 2)], { type: "application/json" }))
    link.click()
    setTimeout(() => URL.revokeObjectURL(link.href), 30000)
  }
  $("#speed").onchange = schedule
  play.onclick = () => {
    if (edit.checked) {
      edit.checked = false
      edit.onchange()
    }
    playing = !playing
    schedule()
  }
  slider.oninput = () => { playing = false; schedule(); render() }
  await refresh(true)
  $("main").hidden = false
}

start().catch(error => { $("#status").textContent = "预览加载失败 · " + error.message })
