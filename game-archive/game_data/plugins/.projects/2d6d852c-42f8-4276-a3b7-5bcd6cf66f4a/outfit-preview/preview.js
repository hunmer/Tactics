const $ = selector => document.querySelector(selector)
const action = $("#action")
const slider = $("#frame")
const original = $("#original")
const showAnchor = $("#anchor")
const play = $("#play")
const stage = $("section canvas")

async function load(file) {
  const image = new Image()
  image.crossOrigin = "anonymous"
  image.src = file
  try {
    await image.decode()
  } catch {
    throw new Error("无法加载 " + file)
  }
  return image
}

const character = $("#character")
const config = file => fetch(file).then(response => {
  if (!response.ok) throw new Error("无法加载 " + file)
  return response.json()
})

async function start() {
  const [masks, cast, catalog, riding, jobs] = await Promise.all([
    config("./masks.json"), config("./cast.json"), config("./workshop.json"), config("./riding.json"), config("./jobs/catalog.json"),
  ])
  const sheets = [{
    folder: "workshop", label: "工坊动作", columns: 16, actions: catalog.actions.filter(item => !item.id.endsWith("_sw")),
    layers: [{ id: "outfit", visible: true }, { id: "hair", visible: true }],
  }]
  const showMount = $("#show-mount")
  const directions = ["正面", "右前", "右侧", "右后", "背面"]
  const motions = ["骑马步行", "骑马奔跑", "骑龙待机", "骑龙飞行"]
  sheets.push({
    folder: "riding", label: "骑乘动作", columns: riding.columns,
    actions: riding.rows.flatMap((motion, gait) => riding.directions.slice(0, directions.length).map((dir, facing) => ({
      id: motion + "_" + dir, label: motions[gait] + " · " + directions[facing],
      fps: [12, 20, 6, 14][gait],
      frames: Array.from({ length: riding.columns }, (_, i) =>
        (gait * riding.directions.length + facing) * riding.columns + i),
    }))),
  })
  const special = await config("./riding_special.json")
  sheets.push(special)
  const actors = cast.filter(actor => catalog.actors.includes(actor.id))
  $("#roster").textContent = "工坊动作 · " + actors.length + " 人"
  for (const actor of actors) character.append(new Option(actor.name, actor.id))
  const clips = []
  const selected = new Set()
  let selecting = false, hoverTimer
  let frameButtons = []
  const parts = {}
  for (const layer of sheets[0].layers) {
    const label = document.createElement("label")
    const input = document.createElement("input")
    input.type = "checkbox"
    input.checked = layer.visible
    input.onchange = () => { original.checked = false; render(); updateThumbnails() }
    const icon = document.createElement("canvas")
    icon.width = icon.height = 128
    const name = layer.id === "hair" ? "头部" : "整套服装"
    label.append(icon, input, name)
    const isSuit = layer.id === "outfit"
    const source = isSuit ? $("#suit") : document.createElement("select")
    source.setAttribute("aria-label", name + "来源")
    source.append(new Option(isSuit ? "角色原装" : "跟随角色", ""))
    if (isSuit) {
      const group = document.createElement("optgroup")
      group.label = "职业套装"
      for (const [id, title] of Object.entries(jobs)) group.append(new Option(title, id))
      source.append(group)
    }
    const roster = document.createElement("optgroup")
    roster.label = isSuit ? "角色套装" : "角色头部"
    for (const actor of actors) roster.append(new Option(actor.name, actor.id))
    source.append(roster)
    source.onchange = () => {
      input.checked = true
      original.checked = false
      return refresh()
    }
    const card = document.createElement("div")
    card.append(label)
    if (!isSuit) card.append(source)
    $("#parts").append(card)
    parts[layer.id] = { input, icon, source }
  }
  const visible = new Set()
  const observer = new IntersectionObserver(entries => {
    for (const entry of entries) {
      const batch = entry.target.batch
      if (entry.isIntersecting) visible.add(batch)
      else visible.delete(batch)
    }
    drawVisible()
  }, { root: action, rootMargin: "120px 0px" })
  for (const batch of sheets) {
    const group = document.createElement("div")
    group.batch = batch
    batch.group = group
    const title = document.createElement("h3")
    title.textContent = batch.label
    group.append(title)
    batch.clips = batch.actions.map(data => {
      const button = document.createElement("button")
      const thumb = document.createElement("canvas")
      thumb.width = thumb.height = 64
      thumb.setAttribute("aria-hidden", "true")
      const count = document.createElement("span")
      count.textContent = data.frames.length + " 帧"
      // 仅有左向原图的动作也统一按右向预览和导出，保留原图集帧索引。
      const sourceLeft = data.label.includes("左")
      const label = data.label.replace("左", "右")
      const id = data.id.replace(/_left$/, "_right").replace(/_w$/, "_e")
      button.append(thumb, label, count)
      const item = { ...data, id, label, sourceLeft, batch, button, thumb }
      button.value = id
      button.onmouseenter = () => {
        if (item.frames.length === 1) return
        let offset = 0
        const next = () => {
          if (!item.previews) return
          showThumb(item, offset)
          offset = (offset + 1) % item.frames.length
        }
        next()
        hoverTimer = setInterval(next, 1000 / item.fps)
      }
      button.onmouseleave = () => {
        clearInterval(hoverTimer)
        if (item.previews) showThumb(item)
      }
      button.onclick = () => {
        if (selecting) {
          if (selected.has(item)) selected.delete(item)
          else selected.add(item)
          syncSelection()
          return
        }
        if (clip === item && images) return
        clip = item
        return refresh(true)
      }
      group.append(button)
      clips.push(item)
      return item
    })
    action.append(group)
    observer.observe(group)
  }
  $("#count").textContent = clips.length + " 个动作"
  let clip = clips[0], timer, images, request = 0
  let cache = new Map()
  let playing = true

  const flip = $("#flip")
  let reversed = false
  function updateFacing(value) {
    reversed = value
    flip.hidden = !clip.label.includes("右")
    flip.setAttribute("aria-pressed", String(reversed))
    $("section").classList.toggle("reversed", reversed)
    $("#current-action").textContent = reversed ? clip.label.replace("右", "左") : clip.label
  }
  flip.onclick = () => updateFacing(!reversed)

  const formats = $("#formats")
  function frameCount(items) {
    return items.reduce((sum, item) => sum + item.frames.length, 0)
  }
  function available(batch) {
    return batch !== special || [character.value, parts.hair.source.value, outfitBase()]
      .every(id => !id || special.actors.includes(id))
  }
  const activeClips = () => clips.filter(item => available(item.batch))
  function syncSelection() {
    action.classList.toggle("selecting", selecting)
    $("#select").hidden = selecting
    $("#exit").hidden = $("#download").hidden = $("#all").hidden = !selecting
    $("#all").textContent = selected.size === activeClips().length ? "取消全选" : "全选"
    $("#download").disabled = !selected.size
    $("#summary").textContent = selecting
      ? "已选 " + selected.size + " 个动作 · " + frameCount([...selected]) + " 帧" : "仅试穿 · 离开后复原"
    for (const item of clips) {
      item.button.setAttribute("aria-current", String(item === clip))
      item.button.setAttribute("aria-pressed", String(selecting ? selected.has(item) : item === clip))
    }
  }
  $("#select").onclick = () => {
    selecting = true
    syncSelection()
  }
  $("#exit").onclick = () => {
    selecting = false
    selected.clear()
    syncSelection()
  }
  $("#all").onclick = () => {
    if (selected.size === activeClips().length) selected.clear()
    else for (const item of activeClips()) selected.add(item)
    syncSelection()
  }
  $("#cancel").onclick = () => formats.close()
  formats.oncancel = event => {
    if ($("#cancel").disabled) event.preventDefault()
  }
  $("#download").onclick = () => chooseFormat(clips.filter(item => selected.has(item)))
  $("#download-current").onclick = () => chooseFormat([clip])
  function chooseFormat(items) {
    const total = frameCount(items)
    const label = items.length === 1 ? items[0].label : items.length + " 个动作"
    const columns = Math.ceil(Math.sqrt(total))
    const size = items.some(item => item.batch === special || item.batch.folder === "riding") ? 128 : 64
    $("#details").textContent = label + " · " + total + " 帧 · 每帧 " + size + " × " + size + " 透明 PNG"
    $("#layout").textContent = columns + " 列 × " + Math.ceil(total / columns) + " 行，按动作列表顺序从左到右逐行排列"
    $("#progress").textContent = ""
    formats.showModal()
    $("#separate").onclick = () => save(false)
    $("#merged").onclick = () => save(true)
    async function save(merged) {
      $("#separate").disabled = $("#merged").disabled = $("#cancel").disabled = true
      $("#progress").textContent = "正在加载图层…"
      try {
        const { download } = await import("./download.js")
        await download({
          items, columns, total, merged, size, character: character.value,
          load: previewLayers, draw: drawLayers, progress: $("#progress"),
        })
        formats.close()
      } catch (error) {
        $("#progress").textContent = "下载失败 · " + error.message
      } finally {
        $("#separate").disabled = $("#merged").disabled = $("#cancel").disabled = false
      }
    }
  }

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
  function splitOutfit(images, frame, columns, target, polygons, strokes, mark) {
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
      if (layer === front && mark) {
        part.globalCompositeOperation = "source-atop"
        part.fillStyle = "rgba(255,90,105,.75)"
        part.fillRect(0, 0, layer.width, layer.height)
      }
      part.restore()
    }
  }

  function drawLayers(offset, canvas, clip, images) {
    // 下载时多种动作共用画布，每帧重置变换。
    canvas.getContext("2d").setTransform(clip.sourceLeft ? -1 : 1, 0, 0, 1, clip.sourceLeft ? canvas.width : 0, 0)
    const preview = canvas === stage
    const { columns } = clip.batch
    const frame = clip.frames[offset]
    const dressed = parts.outfit.input.checked
    const styled = parts.hair.input.checked
    const key = [images.outfitId, clip.batch.folder, frame].join("/")
    const rule = masks.overrides[key] ?? masks.frames[clip.batch.folder]?.[frame]
    const strokes = masks.edits[key] ?? []
    if (preview) {
      currentKey = dressed && !original.checked && images.outfitAnchors?.[frame] ? key : null
      $("#undo").disabled = $("#reset").disabled = !currentKey || !strokes.length
      $("#mask-info").textContent = currentKey
        ? "图集帧 " + frame + " · " + (rule ? "预设遮罩" : "无预设") + " · " + strokes.length + " 笔"
        : "请穿上服装并关闭原皮对照"
    }
    // 原图可能已为手臂挖空头部，借用同方向完整帧，再按当前衣领定位。
    const headFrame = styled && dressed && rule?.head != null ? rule.head : frame
    if (preview) {
      paint(parts.outfit.icon, images.outfit, frame, columns)
      paint(parts.hair.icon, images.hair, headFrame, columns)
    }
    if (images.mounts && showMount.checked) {
      const ctx = canvas.getContext("2d")
      ctx.save()
      ctx.clearRect(0, 0, canvas.width, canvas.height)
      if (original.checked) paint(canvas, images.original, frame, columns)
      else {
        if (dressed) paint(canvas, images.outfit, frame, columns, true)
        if (styled) paint(canvas, images.hair, frame, columns, true)
      }
      const row = Math.floor(frame / columns)
      if (clip.batch === special) {
        // 游戏专属图集每种坐骑四行，骑手直接覆盖，不使用素体遮挡层。
        ctx.globalCompositeOperation = "destination-over"
        paint(canvas, images.mounts[Math.floor(row / 4)], frame % (4 * columns), columns, true)
        ctx.restore()
        return
      }
      const atlas = images.mounts[Math.floor(row / 16)]
      const base = row % 16 * columns * 3 + frame % columns
      ctx.globalCompositeOperation = "destination-out"
      paint(canvas, atlas, base + columns, columns, true)
      paint(canvas, atlas, base + columns * 2, columns, true)
      ctx.globalCompositeOperation = "destination-over"
      paint(canvas, atlas, base, columns, true)
      ctx.restore()
      return
    }
    if (original.checked) return paint(canvas, images.original, frame, columns)
    const source = styled && images.hairAnchors[headFrame]?.head
    const target = dressed && images.outfitAnchors[frame]?.outfit
    const [dx, dy] = source && target ? [target[0] - source[0], target[1] - source[1]] : [0, 0]
    const masked = dressed && target && (rule || strokes.length)
    const context = canvas.getContext("2d")
    context.clearRect(0, 0, canvas.width, canvas.height)
    if (dressed && styled && images.underlap) paint(canvas, images.underlap, frame, columns, true)
    if (masked) {
      splitOutfit(images, frame, columns, target, rule?.front ?? masks.shapes[rule?.shape] ?? [], strokes, preview && highlight.checked)
      context.drawImage(back, 0, 0, canvas.width, canvas.height)
    } else if (dressed) paint(canvas, images.outfit, frame, columns, true)
    if (styled) paint(canvas, images.hair, headFrame, columns, true, 0, 1, dx, dy)
    if (dressed && styled && images.foreground) paint(canvas, images.foreground, frame, columns, true)
    if (masked) context.drawImage(front, 0, 0, canvas.width, canvas.height)
    if (preview && showAnchor.checked && target && source) {
      const ctx = canvas.getContext("2d")
      const px = Math.round(target[0] * canvas.width / 256)
      const py = Math.round(target[1] * canvas.height / 256)
      ctx.save()
      for (const [color, width] of [["#101622", 5], ["#76ffde", 2]]) {
        ctx.fillStyle = color
        ctx.fillRect(px - 10, py - Math.floor(width / 2), 21, width)
        ctx.fillRect(px - Math.floor(width / 2), py - 10, width, 21)
      }
      ctx.restore()
    }
  }

  function render() {
    if (!images) return
    const offset = slider.valueAsNumber
    $("output").value = (offset + 1) + " / " + clip.frames.length
    frameButtons.forEach((button, i) => button.setAttribute("aria-current", String(i === offset)))
    drawLayers(offset, stage, clip, images)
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

  // 职业套装共用主角的衣领锚点和骑乘帧序。
  function outfitBase() {
    const suit = parts.outfit.source.value
    return jobs[suit] ? "hero" : suit || character.value
  }

  async function loadBatch(batch, resource) {
    const { folder } = batch
    const id = character.value
    const hair = parts.hair.source.value || id
    const outfit = parts.outfit.source.value || id
    const base = outfitBase()
    const job = jobs[outfit]
    const path = actor => "./cast/" + actor + "/" + folder + "/"
    const suitPath = job ? "./jobs/" + outfit + "_" + (folder === "workshop" ? "outfit" : folder) + ".webp"
      : path(outfit) + "outfit.png"
    if (batch === special || folder === "riding") {
      const actors = batch === special ? special.actors : riding.actors
      const prefix = batch === special ? "./mounts/special_" : "./mounts/"
      if (![id, hair, base].every(actor => actors.includes(actor))) {
        throw new Error("所选角色的骑乘动作尚未入库")
      }
      const [original, head, suit, horse, wyvern] = await Promise.all([
        resource(path(id) + "original.png", load),
        resource(path(hair) + "head.png", load),
        resource(suitPath, load),
        resource(prefix + "horse.webp", load), resource(prefix + "wyvern.webp", load),
      ])
      return { original, hair: head, outfit: suit, hairAnchors: [], outfitAnchors: [],
        outfitId: outfit, mounts: [horse, wyvern] }
    }
    const [original, head, suit, hairAnchors, outfitAnchors, foreground] = await Promise.all([
      resource(path(id) + "original.png", load),
      resource(path(hair) + "head.png", load),
      resource(suitPath, load),
      resource(path(hair) + "anchors.json", config),
      resource(path(base) + "anchors.json", config),
      job ? resource("./jobs/" + outfit + "_front.webp", load) : null,
    ])
    const mixed = !job && hair !== outfit
    const underlap = mixed ? await resource(path(outfit) + "underlap.png", load) : null
    return { original, hair: head, outfit: suit, hairAnchors, outfitAnchors, outfitId: outfit, underlap, foreground }
  }

  // 同屏各组依次解码，画完只保留小画布，避免长期持有整套高分辨率图层。
  let revision = 0, drawing = false
  function updateThumbnails() {
    revision++
    for (const item of clips) {
      item.previews = null
      item.thumb.getContext("2d").clearRect(0, 0, 64, 64)
    }
    if (images) {
      drawBatch(clip.batch, images)
      drawVisible()
    }
  }

  function showThumb(item, offset = item.id === "idle_front" ? 0 : Math.floor(item.frames.length / 2)) {
    const ctx = item.thumb.getContext("2d")
    ctx.clearRect(0, 0, 64, 64)
    ctx.drawImage(item.previews[offset], 0, 0)
  }

  function drawBatch(batch, layers) {
    for (const item of batch.clips) {
      item.previews = item.frames.map((_, offset) => {
        const tile = document.createElement("canvas")
        tile.width = tile.height = 64
        drawLayers(offset, tile, item, layers)
        return tile
      })
      showThumb(item)
    }
    if (batch === clip.batch && images) {
      frameButtons = clip.previews.map((tile, i) => {
        const button = document.createElement("button")
        button.setAttribute("aria-label", "第 " + (i + 1) + " 帧")
        button.setAttribute("aria-current", String(i === slider.valueAsNumber))
        button.append(tile, String(i + 1).padStart(2, "0"))
        button.onclick = () => {
          slider.value = i
          slider.oninput()
        }
        return button
      })
      $("#frames").replaceChildren(...frameButtons)
    }
    batch.revision = revision
  }

  function previewLayers(batch) {
    return batch === clip.batch && images ? images : loadBatch(batch, (path, loader) => loader(path))
  }

  async function drawVisible() {
    if (drawing || !images) return
    drawing = true
    try {
      for (const batch of visible) {
        if (batch.revision === revision) continue
        const version = revision
        try {
          const layers = await previewLayers(batch)
          if (version !== revision) break
          drawBatch(batch, layers)
        } catch (error) {
          console.warn(batch.label + "缩略图加载失败", error)
          batch.revision = version
        }
      }
    } finally {
      drawing = false
      if ([...visible].some(batch => batch.revision !== revision)) drawVisible()
    }
  }

  async function refresh(reset = false) {
    special.group.hidden = !available(special)
    $("#count").textContent = activeClips().length + " 个动作"
    for (const item of selected) if (!available(item.batch)) selected.delete(item)
    if (!available(clip.batch)) {
      clip = clips[0]
      slider.value = 0
    }
    currentKey = stroke = null
    const token = ++request
    syncSelection()
    frameButtons = []
    $("#frames").replaceChildren()
    updateFacing(reset || !clip.label.includes("右") ? false : reversed)
    slider.max = clip.frames.length - 1
    if (reset) slider.value = 0
    clearInterval(timer)
    images = null
    play.disabled = slider.disabled = $("#download-current").disabled = true
    $("#status").hidden = !$("main").hidden
    $("#status").textContent = "正在加载分层动作…"
    const prev = cache
    const current = cache = new Map()
    function resource(path, loader) {
      if (!current.has(path)) current.set(path, prev.get(path) ?? loader(path))
      return current.get(path)
    }
    if (!reset) updateThumbnails()
    try {
      const layers = await loadBatch(clip.batch, resource)
      if (request !== token) return
      images = layers
      drawBatch(clip.batch, images)
      drawVisible()
      slider.disabled = $("#download-current").disabled = false
      render()
      schedule()
      $("#status").hidden = true
    } catch (error) {
      if (request !== token) return
      cache.clear()
      stage.getContext("2d").clearRect(0, 0, stage.width, stage.height)
      $("#status").hidden = false
      $("#status").textContent = "预览加载失败 · " + error.message
    }
  }
  character.onchange = $("#restore").onclick = () => {
    for (const { source, input } of Object.values(parts)) {
      source.value = ""
      input.checked = true
    }
    original.checked = false
    return refresh()
  }
  showMount.onchange = original.onchange = () => { render(); updateThumbnails() }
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
    const localX = clip.sourceLeft !== reversed ? rect.right - event.clientX : event.clientX - rect.left
    const point = [Math.round(localX * 256 / rect.width) - x,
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
    if (event.pointerId === stroke?.id) { stroke = null; drawBatch(clip.batch, images) }
  }
  $("#undo").onclick = () => {
    if (currentKey) masks.edits[currentKey]?.pop()
    render()
    if (images) drawBatch(clip.batch, images)
  }
  $("#reset").onclick = () => {
    if (currentKey) delete masks.edits[currentKey]
    render()
    if (images) drawBatch(clip.batch, images)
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
  const selection = new URLSearchParams(location.hash.slice(1))
  const actor = selection.get("actor")
  if (actors.some(item => item.id === actor)) character.value = actor
  const motion = selection.get("motion")?.replace(/_left$/, "_right").replace(/_w$/, "_e")
  clip = clips.find(item => item.id === motion) ?? clip
  await refresh(true)
  $("#selection").hidden = false
  $("main").hidden = false
}

start().catch(error => { $("#status").textContent = "预览加载失败 · " + error.message })
