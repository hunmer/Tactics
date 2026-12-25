import { useEffect, useRef, useState, type MouseEvent } from "react"
import { Button } from "@/components/ui/button"
import { terrainMeta } from "./terrain"
import { landingAt, type Cell, type landingMap } from "./portalLanding"

type Props = { map: ReturnType<typeof landingMap>; value: Cell; onPick: (cell: Cell) => void }

export function PortalLandingPicker({ map, value, onPick }: Props) {
  const canvas = useRef<HTMLCanvasElement>(null)
  const [hover, setHover] = useState<Cell>()
  const [zoom, setZoom] = useState(false)
  const { width, height, grid, doors, spawn, reason } = map
  const size = Math.max(1, Math.min(32, Math.floor(4096 / Math.max(width, height))))
  useEffect(() => {
    const ctx = canvas.current?.getContext("2d")
    if (!ctx) return
    ctx.setTransform(size, 0, 0, size, 0, 0)
    ctx.lineWidth = 1 / size
    ctx.strokeStyle = "#0f172a35"
    for (const [y, row] of grid.entries()) {
      for (const [x, tile] of row.entries()) {
        const blocked = reason({ x, y })
        ctx.fillStyle = blocked ? "#475569" : terrainMeta(tile)?.color ?? "#ddd"
        ctx.fillRect(x, y, 1, 1)
        ctx.strokeRect(x, y, 1, 1)
        if (doors.has(x + "," + y)) {
          ctx.fillStyle = "#0369a1"
          ctx.fillRect(x + .15, y + .1, .7, .8)
        }
        if (spawn?.x === x && spawn.y === y) {
          ctx.fillStyle = "#15803d"
          ctx.beginPath()
          ctx.arc(x + .5, y + .5, .3, 0, Math.PI * 2)
          ctx.fill()
        }
      }
    }
  }, [map, size, grid, doors, spawn, reason])
  function cell(event: MouseEvent<HTMLCanvasElement>) {
    return landingAt(event.clientX, event.clientY, event.currentTarget.getBoundingClientRect(), map)
  }
  function marker(point: Cell, color: string) {
    return <span aria-hidden className="pointer-events-none absolute" style={{
      left: point.x * 100 / width + "%", top: point.y * 100 / height + "%",
      width: 100 / width + "%", height: 100 / height + "%",
      boxShadow: "inset 0 0 0 2px " + color + ", 0 0 0 1px #111827",
      backgroundColor: color + "55",
    }} />
  }
  const current = hover ?? value
  const issue = reason(current)
  return <div className="grid min-w-0 gap-2 text-xs">
    <div className="flex items-center justify-between">
      <span>点击选择落点 · {width} × {height}</span>
      <Button type="button" variant="outline" size="sm" onClick={() => setZoom(!zoom)}>{zoom ? "缩小" : "放大"}</Button>
    </div>
    <div className="max-h-80 overflow-auto rounded-md border bg-muted">
      <div className="relative mx-auto overflow-hidden" style={{ minWidth: width * (zoom ? 32 : 10), maxWidth: width * (zoom ? 48 : 28) }}>
        <canvas ref={canvas} width={width * size} height={height * size}
          aria-label="目标地图，点击选择落点，也可使用下方坐标输入"
          className="block h-auto w-full" style={{ cursor: hover && issue ? "not-allowed" : "crosshair" }}
          onMouseMove={e => setHover(cell(e))} onMouseLeave={() => setHover(undefined)}
          onClick={e => { const point = cell(e); setHover(point); if (!reason(point)) onPick(point) }} />
        {marker(value, reason(value) ? "#ef4444" : "#f97316")}
        {hover && (hover.x !== value.x || hover.y !== value.y) && marker(hover, issue ? "#ef4444" : "#ffffff")}
      </div>
    </div>
    <div className="flex flex-wrap gap-x-3 gap-y-1">
      <span><b className="text-orange-500">▣</b> 落点</span><span><b className="text-sky-700">■</b> 入口</span>
      <span><b className="text-green-700">●</b> 出生点</span><span><b className="text-slate-600">■</b> 不可选</span>
    </div>
    <span className={issue ? "text-destructive" : "text-muted-foreground"}>
      ({current.x}, {current.y}) · {issue ? issue + "，不可选" : doors.get(current.x + "," + current.y) ?? terrainMeta(grid[current.y][current.x])?.label}
    </span>
  </div>
}
