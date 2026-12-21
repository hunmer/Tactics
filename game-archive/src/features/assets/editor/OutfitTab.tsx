import { useEffect, useRef, useState } from "react"
import frames from "../../../../../game/data/outfit_frames.json?raw"
import workshop from "../../../../game_data/plugins/.projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/outfit-preview/workshop.json"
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

// 与 Godot OutfitFrames._compose 同序叠加服装、头部、前景。每个动作只合成一次。
export function useOutfit(actor: string) {
  const outfit = useLayer(actor, "outfit")
  const head = useLayer(actor, "head")
  const front = useLayer(actor, "front")
  const [loaded, setLoaded] = useState<{ actor: string; strip?: (id: string) => HTMLCanvasElement }>()
  useEffect(() => {
    if (!actor || !outfit || !head || !front) return
    let active = true
    const images = [outfit, head, front].map(src => {
      const image = new Image()
      image.src = src
      return image
    })
    Promise.all(images.map(im => im.decode())).then(() => {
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

export function OutfitTab({ actor }: { actor: string }) {
  const outfit = useOutfit(actor)
  const grid = useRef<HTMLDivElement>(null)
  useEffect(() => {
    if (!grid.current || !outfit?.strip) return
    const strip = outfit.strip
    const tiles = Array.from(grid.current.querySelectorAll("canvas"), (canvas, i) => {
      const motion = motions[i]
      const ctx = canvas.getContext("2d")!
      if (motion.label.includes("左")) ctx.setTransform(-1, 0, 0, 1, 64, 0)
      return {ctx, motion, sheet: strip(motion.id), last: -1}
    })
    const start = performance.now()
    function draw() {
      const seconds = (performance.now() - start) / 1000
      for (const tile of tiles) {
        const {ctx, motion, sheet} = tile
        const frame = Math.floor(seconds * motion.fps) % motion.frames.length
        if (frame === tile.last) continue
        tile.last = frame
        ctx.clearRect(0, 0, 64, 64)
        ctx.drawImage(sheet, frame * 64, 0, 64, 64, 0, 0, 64, 64)
      }
    }
    draw()
    const timer = setInterval(draw, 40)
    return () => clearInterval(timer)
  }, [outfit])
  if (!actor) return <p className="text-sm text-muted-foreground">该角色尚无换装图层，可在「动画」中查看角色图集。</p>
  return <>
    <div className="flex items-center justify-between gap-3">
      <span className="text-sm text-muted-foreground">{motions.length} 个动作 · 点击动作试穿</span>
      <a className="text-sm font-medium text-primary underline" href={preview + "#actor=" + actor}>角色换装预览 ↗</a>
    </div>
    {!outfit?.strip ? <p>{outfit ? "换装图层加载失败" : "正在加载换装图层…"}</p> :
      <div ref={grid} className="grid gap-3 [grid-template-columns:repeat(auto-fill,minmax(138px,1fr))]">
        {motions.map(m => <a key={m.id} href={preview + "#actor=" + actor + "&motion=" + m.id}
          className="rounded-lg border bg-background p-2 text-center hover:border-primary">
          <canvas width={64} height={64} className="mx-auto w-full max-w-36 rounded bg-slate-900 [image-rendering:pixelated]" />
          <div className="mt-2 text-xs font-medium">{m.label.replace("左","右")}</div>
          <span className="text-xs text-muted-foreground">{m.frames.length} 帧</span>
        </a>)}
      </div>}
  </>
}
