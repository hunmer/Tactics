import { createContext, useContext, useState, type CSSProperties } from "react"
import { Badge } from "@/components/ui/badge"
import { BaseEdge, EdgeLabelRenderer, Handle, Position, type EdgeProps, type Node, type NodeProps } from "@xyflow/react"
import { useAssetImage } from "@/features/assets/useAssetImage"
import { builtinMediaThumbnailUrl } from "@/features/assets/mediaApi.mjs"
import { Button } from "@/components/ui/button"
import { cn } from "@/lib/utils"
import { cardHeight, cardWidth } from "../../../shared/supportLayout.mjs"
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

function SupportEdge({ id, data, style, label }: EdgeProps) {
  const { path, x, y, points, open } = data as {
    path: string; x: number; y: number; points: number; open: () => void
  }
  return <>
    <BaseEdge id={id} path={path} style={style} interactionWidth={20} />
    <EdgeLabelRenderer>
      <Button variant="outline" size="sm" onClick={open}
        style={{ transform: "translate(-50%, -50%) translate(" + x + "px," + y + "px)" }}
        className="nodrag nopan pointer-events-auto absolute z-10 h-7 max-w-[122px] gap-1 rounded-full border-indigo-500 bg-card px-2 text-xs text-indigo-600 dark:bg-card dark:text-indigo-300"
        title={String(label) + " · 初始亲密度 " + points}>
        <span className="truncate">{label}</span><span className="shrink-0 text-rose-500">♥ {points}</span>
      </Button>
    </EdgeLabelRenderer>
  </>
}

export const supportEdgeTypes = { support: SupportEdge }

function FactionBadge({ faction }: { faction?: string }) {
  const name = faction?.trim().normalize("NFC")
  // 仅由名称决定色相，保证排序、增删角色和刷新后配色稳定。
  let hash = 0
  for (const char of name ?? "") hash = (Math.imul(hash, 239) + char.codePointAt(0)!) >>> 0
  return <Badge variant="secondary" title={name || "阵营待定"}
    style={{ "--faction-hue": hash % 360 } as CSSProperties}
    className={cn("max-w-16 rounded px-1 py-0 text-[11px]", name &&
      "bg-[oklch(94%_0.045_var(--faction-hue))] text-[oklch(37%_0.12_var(--faction-hue))] dark:bg-[oklch(30%_0.065_var(--faction-hue))] dark:text-[oklch(88%_0.09_var(--faction-hue))]")}>
    <span className="truncate">{name || "阵营待定"}</span>
  </Badge>
}

type Card = Node<{ name: string; faction?: string; title?: string; group: string; color: string; active: boolean; dim: boolean; count: number }>

function SupportCard({ id, data }: NodeProps<Card>) {
  return <div className={cn("relative flex items-center gap-2.5 rounded-2xl border bg-card px-3 text-card-foreground shadow-sm transition-shadow hover:shadow-md",
    data.active && "border-indigo-500 ring-4 ring-indigo-500/15", data.dim && "opacity-50 hover:opacity-100")}
    style={{ width: cardWidth, height: cardHeight }}>
    <Avatar id={id} name={data.name} className="size-12" />
    <div className="min-w-0 flex-1">
      <div className="truncate text-sm font-semibold" title={data.name}>{data.name}</div>
      <div className="mt-1 truncate text-xs text-muted-foreground" title={data.title}>{data.title || id}</div>
      <div className="mt-1 flex items-center gap-1 text-[11px] text-muted-foreground">
        <FactionBadge faction={data.faction} />
        {data.group && <span className="size-2 shrink-0 rounded-full" style={{ background: data.color }} />}
        <span className="truncate">{data.group}</span>
        <span className="shrink-0">{data.count} 组</span>
      </div>
    </div>
    {Object.values(Position).map(position => <Handle key={position} id={position} type="source" position={position}
      className="!size-2.5 !border-2 !border-card hover:!bg-indigo-500" style={{ background: data.color }} />)}
  </div>
}

export const supportNodeTypes = { support: SupportCard }
