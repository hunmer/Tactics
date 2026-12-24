import { createContext, useContext, useState } from "react"
import { Handle, Position, type Node, type NodeProps, type XYPosition } from "@xyflow/react"
import { useAssetImage } from "@/features/assets/useAssetImage"
import { builtinMediaThumbnailUrl } from "@/features/assets/mediaApi.mjs"
import { cn } from "@/lib/utils"
import { cardHeight, cardWidth, blocked, horizontal } from "../../../shared/supportLayout.mjs"
import { BUILTIN_PROJECT_ID } from "./SpeakerAvatar"

export const Portraits = createContext(new Map<string, string>())

export function Avatar({ id, name, className }: { id: string; name: string; className?: string }) {
  const path = useContext(Portraits).get(id)
  const [failed, setFailed] = useState("")
  const fallback = builtinMediaThumbnailUrl(BUILTIN_PROJECT_ID, "characters/busts/" + id + ".webp")
  const url = path && failed !== path ? path : fallback
  const src = useAssetImage(failed === fallback ? null : url)
  return <span aria-hidden className={cn("relative grid size-9 shrink-0 place-items-center overflow-hidden rounded-full bg-indigo-50 text-sm font-semibold text-indigo-600 ring-1 ring-black/5 dark:bg-slate-800 dark:text-indigo-200", className)}>
    {src ? <img className="absolute inset-0 size-full origin-top scale-125 object-cover object-top" alt="" draggable={false}
      src={src} onError={() => setFailed(url)} /> : (name.trim() || id).slice(0, 1)}
  </span>
}

export function ports(a: XYPosition, b: XYPosition, positions: Map<string, XYPosition>) {
  for (const point of positions.values()) {
    if (point === a || point === b || !blocked(a, b, point)) continue
    const port = horizontal(a, b) ? "bottom" : "left"
    return { sourceHandle: port, targetHandle: port, type: "smoothstep", pathOptions: { offset: 36, borderRadius: 16 } }
  }
  const dx = b.x - a.x, dy = b.y - a.y
  const [sourceHandle, targetHandle] = horizontal(a, b)
    ? dx > 0 ? ["right", "left"] : ["left", "right"]
    : dy > 0 ? ["bottom", "top"] : ["top", "bottom"]
  return { sourceHandle, targetHandle, type: "straight" }
}

type Card = Node<{ name: string; group: string; color: string; active: boolean; dim: boolean; count: number }>

function SupportCard({ id, data }: NodeProps<Card>) {
  return <div className={cn("relative flex items-center gap-2.5 rounded-2xl border bg-card px-3 text-card-foreground shadow-sm transition-shadow hover:shadow-md",
    data.active && "border-indigo-500 ring-4 ring-indigo-500/15", data.dim && "opacity-50 hover:opacity-100")}
    style={{ width: cardWidth, height: cardHeight }}>
    <Avatar id={id} name={data.name} className="size-12" />
    <div className="min-w-0 flex-1">
      <div className="truncate text-sm font-semibold" title={data.name}>{data.name}</div>
      <div className="mt-1 flex items-center gap-1 text-[11px] text-muted-foreground">
        {data.group && <span className="size-2 shrink-0 rounded-full" style={{ background: data.color }} />}
        <span className="truncate">{data.group || "未分组"}</span>
        <span className="shrink-0">· {data.count} 组</span>
      </div>
    </div>
    {Object.values(Position).map(position => <Handle key={position} id={position} type="source" position={position}
      className="!size-2.5 !border-2 !border-card hover:!bg-indigo-500" style={{ background: data.color }} />)}
  </div>
}

export const supportNodeTypes = { support: SupportCard }
