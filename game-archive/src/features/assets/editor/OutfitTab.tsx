import { memo, useEffect, useRef, useState } from "react"
import frames from "../../../../../game/data/outfit_frames.json?raw"
import workshop from "../../../../game_data/plugins/.projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/outfit-preview/workshop.json"
import riding from "../../../../game_data/plugins/.projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/outfit-preview/riding.json"
import special from "../../../../game_data/plugins/.projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/outfit-preview/riding_special.json"
import { builtinMediaFileUrl } from "../mediaApi.mjs"
import { useAssetImage } from "../useAssetImage"

const project = "2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a"
const data = JSON.parse(frames) as {
  actors: Record<string, { anchors: number[][]; swaps: Record<string, number> }>
  actions: Record<string, [number, number]>
}

export function outfitActor(projectId: string, assetId?: string) {
  if (projectId !== project || !assetId?.startsWith("char_")) return ""
  const actor = assetId.slice(5)
  return Object.hasOwn(data.actors, actor) ? actor : ""
}

function useLayer(actor: string, part: string) {
  return useAssetImage(actor ? builtinMediaFileUrl(project, `characters/outfits/${actor}_${part}.webp`) : null)
}

async function decodeLayers(urls: string[]) {
  return Promise.all(urls.map(async src => {
    const image = new Image()
    image.src = src
    await image.decode()
    return image
  }))
}

// 与 Godot OutfitFrames._compose 同序叠加服装、头部、前景。每个动作只合成一次。
export function useOutfit(actor: string) {
  const outfit = useLayer(actor, "outfit")
  const head = useLayer(actor, "head")
  const front = useLayer(actor, "front")
  const [loaded, setLoaded] = useState<{ actor: string; strip?: (id: string) => HTMLCanvasElement }>()
  useEffect(() => {
    if (!actor || !outfit || !head || !front) return
    let active = true
    decodeLayers([outfit, head, front]).then(images => {
      if (!active) return
      const cache = new Map<string, HTMLCanvasElement>()
      const { anchors, swaps } = data.actors[actor]
      function strip(id: string) {
        const cached = cache.get(id)
        if (cached) return cached
        const [start, count] = data.actions[id]
        const canvas = document.createElement("canvas")
        canvas.width = count * 64
        canvas.height = 64
        const ctx = canvas.getContext("2d")!
        const round = (d: number) => Math.sign(d) * Math.round(Math.abs(d) / 4)
        for (let n = 0; n < count; n++) {
          const i = start + n, source = swaps[i] ?? i
          const a = anchors[source], b = anchors[i]
          ctx.save()
          ctx.translate(n * 64, 0)
          ctx.beginPath()
          ctx.rect(0, 0, 64, 64)
          ctx.clip()
          const draw = (image: HTMLImageElement, cell: number, x = 0, y = 0) =>
            ctx.drawImage(image, cell % 16 * 64, Math.floor(cell / 16) * 64, 64, 64, x, y, 64, 64)
          draw(images[0], i)
          draw(images[1], source, round(b[2] - a[0]), round(b[3] - a[1]))
          draw(images[2], i)
          ctx.restore()
        }
        cache.set(id, canvas)
        return canvas
      }
      setLoaded({actor, strip})
    }).catch(() => { if (active) setLoaded({actor}) })
    return () => { active = false }
  }, [actor, outfit, head, front])
  return loaded?.actor === actor ? loaded : undefined
}

const motions = workshop.actions.filter(item => !item.id.endsWith("_sw"))
const preview = `?project=${project}&view=plugin&plugin=outfit-preview`

type Motion = { id: string; label: string; fps: number; frames: number[] }

// 与工坊一致，列出正面到背面的五个方向，其余方向由工坊镜像。
const directions = ["正面", "右前", "右侧", "右后", "背面"]
const gaits = ["骑马步行", "骑马奔跑", "骑龙待机", "骑龙飞行"]
const ridingMotions = riding.rows.flatMap((name, gait) =>
  directions.map((direction, facing) => ({
    id: name + "_" + riding.directions[facing],
    label: gaits[gait] + " · " + direction,
    fps: [12, 20, 6, 14][gait],
    frames: Array.from({ length: riding.columns }, (_, i) =>
      (gait * riding.directions.length + facing) * riding.columns + i),
  })))

function ridingStrip(motion: Motion, images: HTMLImageElement[], isSpecial: boolean) {
  const { size, columns } = isSpecial ? special : riding
  const row = Math.floor(motion.frames[0] / columns)
  const rowsPerMount = isSpecial ? 4 : 2 * riding.directions.length
  const [outfit, head, horse, wyvern] = images
  const mount = row < rowsPerMount ? horse : wyvern
  const base = (row % rowsPerMount) * (isSpecial ? 1 : 3)
  const canvas = document.createElement("canvas")
  canvas.width = columns * size
  canvas.height = size
  const ctx = canvas.getContext("2d")!
  const draw = (image: HTMLImageElement, y: number) =>
    ctx.drawImage(image, 0, y * size, canvas.width, size, 0, 0, canvas.width, size)
  draw(outfit, row)
  draw(head, row)
  if (!isSpecial) {
    // 普通坐骑每三行依次为底图、前景遮罩和远腿遮罩。
    ctx.globalCompositeOperation = "destination-out"
    draw(mount, base + 1)
    draw(mount, base + 2)
  }
  ctx.globalCompositeOperation = "destination-over"
  draw(mount, base)
  return canvas
}

function useRidingLayer(name: string) {
  return useAssetImage(builtinMediaFileUrl(project, `characters/riding/${name}.webp`))
}

const RidingGrid = memo(function RidingGrid({ actor, isSpecial = false }: { actor: string; isSpecial?: boolean }) {
  const prefix = isSpecial ? "special_" : ""
  const outfit = useRidingLayer(prefix + actor + "_outfit")
  const head = useRidingLayer(prefix + actor + "_head")
  const horse = useRidingLayer(prefix + "horse")
  const wyvern = useRidingLayer(prefix + "wyvern")
  const actions = isSpecial ? special.actions : ridingMotions
  const [images, setImages] = useState<HTMLImageElement[] | null>()
  useEffect(() => {
    if (!outfit || !head || !horse || !wyvern) return
    let active = true
    decodeLayers([outfit, head, horse, wyvern]).then(layers => {
      if (active) setImages(layers)
    }).catch(() => { if (active) setImages(null) })
    return () => { active = false }
  }, [outfit, head, horse, wyvern])
  return <>
    <h3 className="text-sm font-medium">{isSpecial ? special.label : "骑乘动作"} · {actions.length}</h3>
    {images ? <MotionGrid actor={actor} motions={actions} size={isSpecial ? special.size : riding.size}
      strip={motion => ridingStrip(motion, images, isSpecial)} /> :
      <p>{images === null ? "骑乘图层加载失败" : "正在加载骑乘图层…"}</p>}
  </>
})

function MotionGrid({ actor, motions, size, strip }: {
  actor: string; motions: Motion[]; size: number; strip: (motion: Motion) => HTMLCanvasElement
}) {
  const grid = useRef<HTMLDivElement>(null)
  useEffect(() => {
    if (!grid.current) return
    const tiles = Array.from(grid.current.querySelectorAll("canvas"), (canvas, i) => {
      const motion = motions[i]
      const ctx = canvas.getContext("2d")!
      if (motion.label.includes("左")) ctx.setTransform(-1, 0, 0, 1, size, 0)
      return {ctx, motion, sheet: strip(motion), last: -1}
    })
    const start = performance.now()
    function draw() {
      const seconds = (performance.now() - start) / 1000
      for (const tile of tiles) {
        const {ctx, motion, sheet} = tile
        const frame = Math.floor(seconds * motion.fps) % motion.frames.length
        if (frame === tile.last) continue
        tile.last = frame
        ctx.clearRect(0, 0, size, size)
        ctx.drawImage(sheet, frame * size, 0, size, size, 0, 0, size, size)
      }
    }
    draw()
    const timer = setInterval(draw, 40)
    return () => clearInterval(timer)
  }, [motions, size, strip])
  return (
    <div ref={grid} className="grid gap-3 [grid-template-columns:repeat(auto-fill,minmax(138px,1fr))]">
      {motions.map(m => <a key={m.id} href={preview + "#actor=" + actor + "&motion=" + m.id}
        className="rounded-lg border bg-background p-2 text-center hover:border-primary">
        <canvas width={size} height={size} className="mx-auto w-full max-w-36 rounded bg-slate-900 [image-rendering:pixelated]" />
        <div className="mt-2 text-xs font-medium">{m.label.replace("左","右")}</div>
        <span className="text-xs text-muted-foreground">{m.frames.length} 帧</span>
      </a>)}
    </div>
  )
}

export function OutfitTab({ actor }: { actor: string }) {
  const outfit = useOutfit(actor)
  const hasRiding = riding.actors.includes(actor)
  const hasSpecial = special.actors.includes(actor)
  const total = motions.length + (hasRiding ? ridingMotions.length : 0) + (hasSpecial ? special.actions.length : 0)
  if (!actor) return <p className="text-sm text-muted-foreground">该角色尚无换装图层，可在「动画」中查看角色图集。</p>
  return <>
    <div className="flex items-center justify-between gap-3">
      <span className="text-sm text-muted-foreground">{total} 个动作 · 点击动作试穿</span>
      <a className="text-sm font-medium text-primary underline" href={preview + "#actor=" + actor}>角色换装预览 ↗</a>
    </div>
    {!outfit?.strip ? <p>{outfit ? "换装图层加载失败" : "正在加载换装图层…"}</p> :
      <MotionGrid actor={actor} motions={motions} size={64} strip={motion => outfit.strip!(motion.id)} />}
    {hasRiding && <RidingGrid key={actor} actor={actor} />}
    {hasSpecial && <RidingGrid key={"special_" + actor} actor={actor} isSpecial />}
  </>
}
