import { useEffect, useRef, useState } from "react"
import type { PointerEvent } from "react"
import {
  bake,
  validateWeapon,
  type Weapon,
  type WeaponCue,
  type Pose,
  type Track,
  type Point,
} from "../../../../shared/weapon.mjs"
import { listAssets, assetBlobUrl } from "../api"
import type { AssetDescriptor } from "../descriptor.mjs"
import { useAssetImage } from "../useAssetImage"
import type { AssetsController } from "../useAssets"
import media from "../../../../shared/weapon_media.json"
import catalog from "../../../../game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/content/weapons/catalog.json?raw"
import mountedJson from "../../../../game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/content/weapons/mounted.json?raw"
import { outfitActor, useOutfit } from "./OutfitTab"
import "./weapon-editor.css"

const stock = JSON.parse(catalog) as Record<string, { name: string; weapon: Weapon }>
const files = import.meta.glob<string>(
  "../../../../game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/content/weapons/{fx/*.png,sounds/*.wav}",
  { eager: true, import: "default", query: "?url" },
)
const urls = Object.fromEntries(Object.entries(files).map(([path, url]) => [path.split("/").pop()!, url]))
const shortAttack = [0,0,1,1,2,2,3,3,3,4,4,4,5,5,5,5]
function actorCells(a?: AssetDescriptor) {
  const actions = a?.animation?.actions as Record<string, { frames: number[] }> | undefined
  const attack = actions?.attack?.frames
  if (attack?.length === 16) return attack
  if (attack?.length === 6) return shortAttack.map(i => attack[i])
  return undefined
}

// 动作与重置均使用当前换装轨迹，避免回退到旧素体的握点。
const mountedTracks = JSON.parse(mountedJson) as Record<string, Track>
const mountedSheets = import.meta.glob<string>(
  "../../../../game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/content/characters/riding/{horse_sword,horse_lance,wyvern_lance}_{mount,rider,weapon}.webp",
  { eager: true, import: "default", query: "?url" },
)
const mountedUrls = Object.fromEntries(Object.entries(mountedSheets).map(([path, url]) => [path.split("/").pop()!.split(".")[0], url]))
const mountedNames: Record<string, string> = { horse_sword: "战马挥剑", horse_lance: "战马刺枪", wyvern_lance: "飞龙刺枪" }
const actions = Object.entries(stock)
  .filter(([wid]) => !wid.startsWith("studio_"))
  .map(([wid, {name, weapon}]) => ({wid, name, id: weapon.action, tracks: weapon.tracks, cue: weapon.cue}))

for (const [id, track] of Object.entries(mountedTracks)) {
  actions.push({ id, name: mountedNames[id], wid: id.endsWith("sword") ? "iron_sword" : "iron_lance", tracks: { [id]: track }, cue: undefined })
}

function useImage(url?: string) {
  const [img, set] = useState<HTMLImageElement>()
  useEffect(() => {
    set(undefined)
    if (!url) return
    const im = new Image()
    im.onload = () => set(im)
    im.src = url
    return () => {
      im.onload = null
    }
  }, [url])
  return img
}
function download(url: string, name: string) {
  const link = document.createElement("a")
  link.href = url
  link.download = name
  link.click()
}
const clamp = (v: number, min: number, max: number) => Math.max(min, Math.min(max, v))
const angle = (r: number) => ((r + 540) % 360) - 180
const frames = Array.from({ length: 16 }, (_, i) => i)
type Tool = "移动" | "画笔" | "橡皮"
export default function WeaponEditor({ controller: c }: { controller: AssetsController }) {
  const form = c.form!
  const wid = form.id.replace(/^weapon_/, "")
  const preset = actions.find((a) => a.wid === wid) ?? actions[0]
  const data = (form.weapon as Weapon | undefined) ?? {
    pivot: stock[wid]?.weapon.pivot ?? ([(form.width || 10) / 2, (form.height || 32) * 0.8] as Point),
    action: preset.id,
    tracks: preset.tracks,
  }
  const [id, setId] = useState(data.action)
  const fallback = actions.find((a) => a.id === id) ?? preset
  const original = stock[wid]?.weapon
  const cue = data.cue ?? original?.cue ?? { effect:"", sound:"", frame:6, soundFrame:6, volume:80, scale:100, x:0, y:0 }
  const effect = useImage(urls[cue.effect + ".png"])
  const audio = useRef<HTMLAudioElement | null>(null)
  function audition(sound = cue.sound, volume = cue.volume) {
    audio.current?.pause()
    if (!sound) return
    const clip = new Audio(urls[sound + ".wav"])
    audio.current = clip
    clip.volume = volume / 100
    void clip.play().catch(e => { if (e.name !== "AbortError") report("无法播放音效") })
  }
  const [i, seek] = useState(0)
  const [playing, play] = useState(false)
  const [fps, rate] = useState(10)
  const [tool, mode] = useState<Tool>("移动")
  const [brush, size] = useState(3)
  const [zoom, magnify] = useState(3)
  const [bg, background] = useState("深色")
  const [flags, toggle] = useState<Record<string, boolean>>({ 遮罩: true, 握点: true, 吸附: true })
  const [custom, setCustom] = useState<string>()
  const [error, report] = useState("")
  const board = useRef<HTMLCanvasElement>(null)
  const timeline = useRef<HTMLCanvasElement>(null)
  const preview = useRef<HTMLCanvasElement>(null)
  const drag = useRef<{ rotate: boolean; dx: number; dy: number; points: Point[] } | null>(null)
  const [cast, setCast] = useState<AssetDescriptor[]>([])
  const storageKey = "weapon-preview:" + c.projectId
  const [actorId, selectActor] = useState(() => sessionStorage.getItem(storageKey) ?? "char_hero")
  useEffect(() => {
    let active = true
    listAssets(c.projectId, "character")
      .then(({ assets }) => {
        if (!active) return
        const actors = assets.filter(a => a.sha256 && a.animation?.frame_width === 64 &&
          a.animation.frame_height === 64).sort((a,b) => Number(!!actorCells(b)) - Number(!!actorCells(a)))
        setCast(actors)
        if (!actors.length) report("当前项目没有 64 × 64 角色图集")
      })
      .catch(() => { if (active) report("加载项目角色失败") })
    return () => {
      active = false
    }
  }, [c.projectId])
  useEffect(
    () => () => {
      if (custom) URL.revokeObjectURL(custom)
    },
    [custom],
  )
  const actor = custom ? undefined : (cast.find((a) => a.id === actorId) ?? cast[0])
  const outfitId = outfitActor(c.projectId, actor?.id)
  const outfit = useOutfit(outfitId)
  const actorUrl = useAssetImage(actor && !outfitId ? assetBlobUrl(c.projectId, actor.id, actor.sha256) : null)
  const image = useImage(actor ? actorUrl : custom)
  const mounted = !!mountedTracks[id]
  const mount = useImage(mountedUrls[id + "_mount"])
  const mountedBody = useImage(mountedUrls[id + "_rider"])
  const reference = useImage(mountedUrls[id + "_weapon"])
  const body = mounted ? mountedBody : outfitId ? outfit?.strip?.(id) : image
  const castKey = id + "_cast"
  const trackId = outfitId && outfitId !== "hero" && fallback.tracks[castKey] ? castKey : id
  const resetTrack = original?.tracks[trackId] ?? fallback.tracks[trackId]
  const track = data.tracks[trackId] ?? resetTrack
  const cells = outfitId ? frames : actorCells(actor)
  const idle = (actor?.animation?.actions as { idle?: { frames: number[] } })?.idle?.frames?.[0] ?? 0
  const cols = outfitId ? 16 : actor ? (actor.width ?? 384) / 64 : 16
  const weapon = useImage(useAssetImage(form.sha256 ? c.blobUrl : null))
  const p = track.bakedFrames[i]
  const mask = track.masks?.[i] ?? []
  const save = (patch: Partial<Weapon>) => {
    if (!c.uploading) c.editWeapon({ weapon: { ...data, ...patch } })
  }
  const bind = (patch: Partial<WeaponCue>) => save({cue: {...cue, ...patch}})
  useEffect(() => {
    if (!playing) return
    const soundFrame = mounted ? clamp(10 + cue.soundFrame - cue.frame, 0, 15) : cue.soundFrame
    if (i === soundFrame) audition()
    else if (cue.sound === "spellpulse" && i === Math.max(0, soundFrame - 4))
      audition("manarise", cue.volume * 0.55)
  }, [playing, i])
  useEffect(() => () => { audio.current?.pause() }, [playing, cue.sound])
  const change = (patch: Partial<Track>) =>
    save({ tracks: { ...data.tracks, [trackId]: bake({ ...track, ...patch }) } })
  const pose = (patch: Partial<Pose>) => {
    const next = { ...p, ...patch }
    next.scale = clamp(next.scale, 0.05, 8)
    next.x = clamp(next.x, -128, 128)
    next.y = clamp(next.y, -128, 128)
    change({ keyframes: { ...track.keyframes, [i]: next } })
  }
  const paint = (points: Point[]) => change({ masks: { ...track.masks, [i]: points } })
  function keyframe() {
    const keys = { ...track.keyframes }
    if (keys[i] && Object.keys(keys).length > 1) delete keys[i]
    else keys[i] = p
    change({ keyframes: keys })
  }
  useEffect(() => {
    if (!playing) return
    const timer = setInterval(() => seek((n) => (n + 1) % 16), 1000 / fps)
    return () => clearInterval(timer)
  }, [playing, fps])
  useEffect(() => {
    function key(e: KeyboardEvent) {
      if (
        c.uploading ||
        e.ctrlKey ||
        e.altKey ||
        e.metaKey ||
        (e.target as HTMLElement).matches("input,select,textarea")
      )
        return
      const keys: Record<string, () => void> = {
        " ": () => play(!playing),
        arrowleft: () => seek((i + 15) % 16),
        arrowright: () => seek((i + 1) % 16),
        a: () => pose({ x: p.x - 1 }),
        d: () => pose({ x: p.x + 1 }),
        w: () => pose({ y: p.y - 1 }),
        s: () => pose({ y: p.y + 1 }),
        q: () => pose({ rot: angle(p.rot - 5) }),
        e: () => pose({ rot: angle(p.rot + 5) }),
        k: keyframe,
        z: () => pose({ zOrder: p.zOrder === "front" ? "behind" : "front" }),
        b: () => mode("画笔"),
        x: () => mode("橡皮"),
        v: () => mode("移动"),
      }
      const action = keys[e.key.toLowerCase()]
      if (action) {
        e.preventDefault()
        action()
      }
    }
    window.addEventListener("keydown", key)
    return () => window.removeEventListener("keydown", key)
  })
  const handle: Point = [
    p.x + 17 * Math.sin((p.rot * Math.PI) / 180),
    p.y - 17 * Math.cos((p.rot * Math.PI) / 180),
  ]
  useEffect(() => {
    const ctx = board.current!.getContext("2d")!,
      sheet = timeline.current!.getContext("2d")!
    const small = preview.current!.getContext("2d")!
    sheet.clearRect(0, 0, 1024, 64)
    sheet.imageSmoothingEnabled = false
    function drawWeapon(target: CanvasRenderingContext2D, t: Pose) {
      if (weapon && t.visible) {
        target.save()
        target.translate(t.x, t.y)
        target.rotate((t.rot * Math.PI) / 180)
        target.scale(t.scale * (t.flipX ? -1 : 1) * (mounted && id.endsWith("_lance") ? 0.6 : 1), t.scale * (t.flipY ? -1 : 1))
        target.drawImage(weapon, -data.pivot[0], -data.pivot[1])
        target.restore()
      }
    }
    function drawBody(target: CanvasRenderingContext2D, n: number) {
      if (mounted) {
        for (const layer of [mount, mountedBody]) {
          if (layer) target.drawImage(layer, n * 128, 0, 128, 128, 0, 0, 64, 64)
        }
      } else if (body) {
        const cell = cells?.[n] ?? (actor ? idle : n)
        target.drawImage(body, cell % cols * 64, Math.floor(cell / cols) * 64, 64, 64, 0, 0, 64, 64)
      }
    }
    for (const n of frames) {
      const t = track.bakedFrames[n]
      sheet.save()
      sheet.translate(n * 64, 0)
      sheet.beginPath()
      sheet.rect(0, 0, 64, 64)
      sheet.clip()
      const drawActor = () => drawBody(sheet, n)
      if (t.zOrder === "front") drawActor()
      drawWeapon(sheet, t)
      if (t.zOrder === "behind") drawActor()
      else if (track.masks?.[n]?.length) {
        sheet.beginPath()
        for (const [x, y] of track.masks[n]) sheet.rect(x, y, 1, 1)
        sheet.clip()
        drawActor()
      }
      sheet.restore()
    }
    small.clearRect(0, 0, 64, 64)
    small.drawImage(timeline.current!, 64 * i, 0, 64, 64, 0, 0, 64, 64)
    ctx.setTransform(zoom, 0, 0, zoom, zoom * 32, zoom * 32)
    ctx.clearRect(-32, -32, 128, 128)
    ctx.imageSmoothingEnabled = false
    ctx.globalAlpha = 0.35
    if (flags["洋葱皮"] && i) ctx.drawImage(timeline.current!, 64 * (i - 1), 0, 64, 64, 0, 0, 64, 64)
    ctx.globalAlpha = 1
    if (flags["原图"] && body) {
      drawBody(ctx, i)
      if (mounted && reference) ctx.drawImage(reference, i * 128, 0, 128, 128, 0, 0, 64, 64)
    }
    if (!flags["原图"]) ctx.drawImage(preview.current!, 0, 0)
    // 时间轴和导出仍为 64px，主画布额外显示伸出格子的武器。
    ctx.save()
    ctx.beginPath()
    ctx.rect(-32,-32,128,128)
    ctx.rect(0,0,64,64)
    ctx.clip("evenodd")
    if (!flags["原图"]) drawWeapon(ctx, p)
    ctx.restore()
    const impact = mounted ? 10 : cue.frame
    const phase = i - impact + 2
    if (!flags["原图"] && effect && phase >= 0 && phase < 6) {
      const t = track.bakedFrames[Math.min(i, impact)]
      const bow = id === "bow_shoot"
      const angle = (t.rot - (bow ? 0 : 90)) * Math.PI / 180
      const reach = bow ? 2 : (data.pivot[1] - 1) * t.scale
      const size = 128 * cue.scale / 100
      ctx.save()
      ctx.translate(t.x + Math.cos(angle)*reach + cue.x, t.y + Math.sin(angle)*reach + cue.y)
      ctx.drawImage(effect, phase*128, 0, 128, 128, -size/2, -size/2, size, size)
      ctx.restore()
    }
    if (flags["网格"]) {
      ctx.fillStyle = "#9098b033"
      for (let j = 0; j < 64; j++) {
        ctx.fillRect(j, 0, 1 / zoom, 64)
        ctx.fillRect(0, j, 64, 1 / zoom)
      }
    }
    if (flags["遮罩"] && tool !== "移动") {
      ctx.fillStyle = "#ff539977"
      for (const [x, y] of mask) ctx.fillRect(x, y, 1, 1)
    }
    if (flags["握点"] && !playing && tool === "移动") {
      ctx.strokeStyle = "#63efad"
      ctx.lineWidth = 1 / zoom
      ctx.beginPath()
      ctx.moveTo(p.x, p.y)
      ctx.lineTo(...handle)
      ctx.stroke()
      for (const [x, y] of [[p.x, p.y], handle]) {
        ctx.beginPath()
        ctx.arc(x, y, 1, 0, Math.PI * 2)
        ctx.stroke()
      }
    }
  })
  function point(e: PointerEvent<HTMLCanvasElement>): Point {
    const r = e.currentTarget.getBoundingClientRect()
    return [((e.clientX - r.left) * 128) / r.width - 32, ((e.clientY - r.top) * 128) / r.height - 32]
  }
  function move(e: PointerEvent<HTMLCanvasElement>) {
    if (c.uploading) return
    const d = drag.current
    if (!d) return
    const [x, y] = point(e)
    if (tool !== "移动") {
      const pixels = new Set(d.points.map(([x, y]) => y * 64 + x))
      for (let a = 0; a < brush; a++)
        for (let b = 0; b < brush; b++) {
          const u = Math.floor(x - brush / 2 + 0.5) + a,
            v = Math.floor(y - brush / 2 + 0.5) + b
          if (u >= 0 && v >= 0 && u < 64 && v < 64) pixels[tool === "画笔" ? "add" : "delete"](v * 64 + u)
        }
      d.points = [...pixels].map((n) => [n % 64, Math.floor(n / 64)])
      paint(d.points)
    } else if (d.rotate) pose({ rot: angle(Math.round((Math.atan2(x - p.x, p.y - y) * 180) / Math.PI)) })
    else {
      const snap = (v: number) => clamp(flags["吸附"] ? Math.round(v) : +v.toFixed(1), 0, 63)
      pose({ x: snap(x + d.dx), y: snap(y + d.dy) })
    }
  }
  const availableActions = actions.filter(a => !mountedTracks[a.id] || a.wid === wid)
  function payload() {
    const tracks = { ...data.tracks }
    for (const action of availableActions) {
      if (mountedTracks[action.id]) tracks[action.id] ??= mountedTracks[action.id]
    }
    return JSON.stringify(
      {
        schemaVersion: 1,
        frameWidth: 64,
        frameHeight: 64,
        fps,
        weapons: { [wid]: { name: form.name, width: form.width, height: form.height, pivot: data.pivot, cue } },
        tracks: Object.fromEntries(Object.entries(tracks).map(([aid, t]) => [aid + "::" + wid, t])),
      },
      null,
      2,
    )
  }
  async function importJson(file: Blob) {
    try {
      const json = JSON.parse(await file.text())
      const tracks = { ...data.tracks }
      let count = 0
      for (const key of availableActions.flatMap(a => Object.keys(a.tracks))) {
        const t = json.tracks?.[key + "::" + wid]
        if (t) {
          tracks[key] = bake({ ...t, masks: t.masks ?? {} })
          count++
        }
      }
      if (!count) throw Error("未找到当前武器的轨迹")
      const next = { ...data, cue: json.weapons?.[wid]?.cue ?? cue, pivot: json.weapons?.[wid]?.pivot ?? data.pivot, tracks }
      const err = validateWeapon(next)
      if (err) throw Error(err.error)
      save(next)
      report("")
    } catch (e) {
      report(String(e))
    }
  }
  const busy = c.uploading || (!!c.weaponStatus && c.weaponStatus !== "已保存")
  return (
    <section className="weapon-editor">
      <header>
        <input
          aria-label="武器名称"
          disabled={c.uploading}
          value={form.name}
          onChange={(e) => c.editWeapon({ name: e.target.value })}
        />
        <span>
          {form.width} × {form.height} px
        </span>
        <button disabled={!c.weaponStatus.includes("重试")} role="status" onClick={() => c.editWeapon({})}>
          {c.weaponStatus || "档案素材"}
        </button>
        <label>
          替换武器 PNG
          <input
            hidden
            type="file"
            accept="image/png"
            disabled={busy}
            onChange={(e) => {
              const f = e.target.files?.[0]
              if (f) void c.uploadImage(f, form.sha256)
            }}
          />
        </label>
      </header>
      <div className="we-row">
        <select
          aria-label="预览角色"
          value={actor?.id ?? ""}
          onChange={(e) => {
            selectActor(e.target.value)
            sessionStorage.setItem(storageKey, e.target.value)
            setCustom(undefined)
          }}
        >
          {!actor && <option value="">{custom ? "导入动作" : "项目角色"}</option>}
          {cast.map((a) => (
            <option key={a.id} value={a.id}>
              {a.name}{outfitActor(c.projectId, a.id) ? " · 换装" : actorCells(a) ? "" : " · 待机"}
            </option>
          ))}
        </select>
        <select
          aria-label="预览动作"
          value={id}
          onChange={(e) => {
            setId(e.target.value)
            setCustom(undefined)
            seek(0)
            play(false)
          }}
        >
          {availableActions.map((a) => (
            <option key={a.id} value={a.id}>
              {a.name} · {a.id}
              {a.id === data.action ? " ★" : data.tracks[a.id] ? " ✓" : mountedTracks[a.id] ? "（内置）" : ""}
            </option>
          ))}
        </select>
        <button disabled={!!data.tracks[trackId]} onClick={() => change({})}>
          {data.tracks[trackId] ? "已绑定" : "绑定动作"}
        </button>
        <button
          onClick={() => {
            const frame = fallback.cue?.frame ?? cue.frame
            save({
              action: id,
              tracks: { ...fallback.tracks, ...data.tracks, [trackId]: track },
              cue: { ...cue, frame, soundFrame: clamp(frame + cue.soundFrame - cue.frame, 0, 15) },
            })
          }}
          disabled={mounted || (data.action === id && !!form.weapon)}
        >
          设为徒步默认动作
        </button>
        <button
          onClick={() => {
            if (confirm("恢复当前动作的默认轨迹与遮罩？")) change(resetTrack)
          }}
        >
          重置本动作
        </button>
        <select aria-label="背景" value={bg} onChange={(e) => background(e.target.value)}>
          {["深色", "浅色", "透明"].map((n) => (
            <option key={n}>{n}</option>
          ))}
        </select>
        <select aria-label="缩放" value={zoom} onChange={(e) => magnify(+e.target.value)}>
          {[3, 4, 6, 8, 10, 12].map((n) => (
            <option value={n} key={n}>
              {n}×
            </option>
          ))}
        </select>
      </div>
      <div className="we-row we-cues">
        {original && !wid.startsWith("studio_") && <label>实战外观 <select value={data.appearance ?? ""}
          onChange={e => save({appearance:e.target.value})}>
          <option value="">本武器</option>
          {Object.entries(stock).filter(([k]) => k !== wid).map(([k,v]) => <option key={k} value={k}>{v.name}</option>)}
        </select></label>}
        {data.appearance && <span>实战使用{stock[data.appearance]?.name}的动作、特效和音效</span>}
        <label>特效 <select value={cue.effect} onChange={e => bind({effect:e.target.value})}>
          <option value="">无</option>
          {Object.entries(media.effects).map(([k,v]) => <option key={k} value={k}>{v}</option>)}
        </select></label>
        <label>音效 <select value={cue.sound} onChange={e => bind({sound:e.target.value})}>
          <option value="">无</option>
          {Object.entries(media.sounds).map(([k,v]) => <option key={k} value={k}>{v}</option>)}
        </select></label>
        <button disabled={!cue.sound} onClick={() => audition()}>试听</button>
        {([["frame","命中帧",1,14],["soundFrame","音效帧",0,15],["volume","音量 %",0,100],
          ["scale","特效 %",10,300],["x","偏移 X",-64,64],["y","偏移 Y",-64,64]] as const)
          .map(([k,label,min,max]) => <label key={k}>{label} <input type="number" min={min} max={max}
            value={cue[k]} onChange={e => bind({[k]:clamp(Math.round(+e.target.value), min, max)})}/></label>)}
      </div>
      <fieldset disabled={c.uploading} className="we-layout">
        <div className="we-stage" data-bg={bg}>
          <canvas
            ref={board}
            width={128 * zoom}
            height={128 * zoom}
            aria-label="逐帧编辑画布"
            onPointerDown={(e) => {
              e.currentTarget.setPointerCapture(e.pointerId)
              play(false)
              const [x, y] = point(e)
              drag.current = {
                rotate: Math.hypot(x - handle[0], y - handle[1]) < 3,
                dx: p.x - x,
                dy: p.y - y,
                points: mask,
              }
              move(e)
            }}
            onPointerMove={move}
            onLostPointerCapture={() => (drag.current = null)}
            onWheel={(e) => {
              if (e.currentTarget.matches(":focus")) pose({ rot: angle(p.rot + Math.sign(e.deltaY) * 5) })
            }}
            tabIndex={0}
          />
        </div>
        <div className="we-settings">
          <div className="we-row">
            {(["移动", "画笔", "橡皮"] as Tool[]).map((t) => (
              <button key={t} aria-pressed={tool === t} onClick={() => mode(t)}>
                {t}
              </button>
            ))}
            {tool !== "移动" && (
              <select aria-label="笔刷" value={brush} onChange={(e) => size(+e.target.value)}>
                {[1, 2, 3, 4, 5].map((n) => (
                  <option key={n} value={n}>
                    {n}px
                  </option>
                ))}
              </select>
            )}
          </div>
          <div className="we-row">
            {["原图", "洋葱皮", "网格", "握点", "遮罩", "吸附"].map((k) => (
              <button key={k} aria-pressed={!!flags[k]} onClick={() => toggle({ ...flags, [k]: !flags[k] })}>
                {k}
              </button>
            ))}
          </div>
          <div className="we-fields">
            {(["x", "y", "rot", "scale"] as const).map((k, j) => (
              <label key={k}>
                {["位置 X", "位置 Y", "角度", "比例"][j]}
                <input
                  type="number"
                  value={+p[k].toFixed(2)}
                  step={j === 3 ? 0.05 : 1}
                  onChange={(e) => pose({ [k]: +e.target.value })}
                />
              </label>
            ))}
            {data.pivot.map((v, j) => (
              <label key={j}>
                握柄 {"XY"[j]}
                <input
                  type="number"
                  step=".5"
                  value={v}
                  onChange={(e) => {
                    const pivot: Point = [...data.pivot]
                    pivot[j] = +e.target.value
                    save({ pivot })
                  }}
                />
              </label>
            ))}
          </div>
          <div className="we-row">
            <button onClick={() => pose({ zOrder: p.zOrder === "front" ? "behind" : "front" })}>
              {p.zOrder === "front" ? "人物前" : "人物后"}
            </button>
            {(["flipX", "flipY", "visible"] as const).map((k, j) => (
              <button key={k} aria-pressed={p[k]} onClick={() => pose({ [k]: !p[k] })}>
                {["水平翻转", "垂直翻转", "可见"][j]}
              </button>
            ))}
          </div>
          <div className="we-row">
            <button disabled={!i} onClick={() => paint(track.masks?.[i - 1] ?? [])}>
              复制上帧遮罩
            </button>
            <button onClick={() => paint([])}>清空遮罩</button>
            {mask.length} px
          </div>
          <div className="we-row">
            <canvas className="we-preview" ref={preview} width={64} height={64} />
            <span>
              实寸预览
              <br />
              悬停放大 2×
            </span>
          </div>
        </div>
      </fieldset>
      <div className="we-row">
        <button onClick={() => play(!playing)}>{playing ? "暂停" : "播放"}</button>
        <strong>F{i} / 15</strong>
        <input
          type="range"
          min="1"
          max="30"
          value={fps}
          aria-label="播放速度"
          onChange={(e) => rate(+e.target.value)}
        />
        {fps} fps
        <button onClick={keyframe}>{track.keyframes[i] ? "删除" : "添加"}关键帧</button>
        <select
          aria-label="插值"
          value={track.interp}
          onChange={(e) => change({ interp: e.target.value as Track["interp"] })}
        >
          <option value="linear">线性</option>
          <option value="smooth">平滑</option>
          <option value="step">阶梯</option>
        </select>
      </div>
      <div className="we-scroll">
        <div className="we-track">
          <canvas ref={timeline} width={1024} height={64} />
          {frames.map((n) => (
            <button
              key={n}
              style={{ gridColumn: n + 1 }}
              aria-pressed={i === n}
              onClick={() => {
                seek(n)
                play(false)
              }}
            >
              {track.keyframes[n] ? "◆ " : ""}
              {n}
            </button>
          ))}
        </div>
      </div>
      <p>空格播放 · ← → 切帧 · WASD 微调 · Q/E 或拖绿柄旋转 · K 关键帧 · Z 换层 · V/B/X 切换工具</p>
      <div className="we-row">
        <label>
          {custom ? "自定义预览中" : "导入预览动作"}
          <input
            hidden
            type="file"
            accept="image/png"
            onChange={async (e) => {
              const f = e.target.files?.[0]
              if (!f) return
              const im = new Image()
              im.src = URL.createObjectURL(f)
              try {
                await im.decode()
                if (im.width !== 1024 || im.height !== 64) throw Error("动作条须为 1024 × 64")
                selectActor("")
                setCustom(im.src)
                report("")
              } catch (e) {
                URL.revokeObjectURL(im.src)
                report(String(e))
              }
            }}
          />
        </label>
        <label>
          导入 JSON
          <input
            hidden
            type="file"
            accept=".json"
            onChange={(e) => {
              const f = e.target.files?.[0]
              if (f) void importJson(f)
            }}
          />
        </label>
        <button
          onClick={() =>
            void navigator.clipboard
              .readText()
              .then((text) => importJson(new Blob([text])))
              .catch(() => report("无法访问剪贴板，请导入 JSON 文件"))
          }
        >
          粘贴 JSON
        </button>
        <button
          onClick={() =>
            void navigator.clipboard.writeText(payload()).catch(() => report("无法访问剪贴板，请导出 JSON"))
          }
        >
          复制 JSON
        </button>
        <button
          onClick={() =>
            download("data:application/json;charset=utf-8," + encodeURIComponent(payload()), wid + ".json")
          }
        >
          导出 JSON
        </button>
        <button
          disabled={!body || !weapon}
          onClick={() => download(timeline.current!.toDataURL(), id + "_" + wid + ".png")}
        >
          导出融合精灵条
        </button>
      </div>
      {error && <p role="alert">{error}</p>}
    </section>
  )
}
