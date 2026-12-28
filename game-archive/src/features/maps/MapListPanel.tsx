import { useEffect, useMemo, useState } from "react"
import { FolderOpen, LayoutGrid, List, Map as MapIcon, Pencil } from "lucide-react"
import { Button } from "@/components/ui/button"
import { Badge } from "@/components/ui/badge"
import { getMapPhoto, revealMap } from "./api"
import type { LevelSummary } from "../campaigns/api"
import type { MapMeta } from "./types"

const dateFormat = new Intl.DateTimeFormat("zh-CN", { dateStyle: "medium", timeStyle: "short" })

// 展示偏好持久化；读取失败回退列表视图。
const VIEW_STORAGE_KEY = "game-archive-maps-view"

type MapViewMode = "list" | "grid"

function loadViewMode(): MapViewMode {
  try {
    return window.localStorage.getItem(VIEW_STORAGE_KEY) === "grid" ? "grid" : "list"
  } catch {
    return "list"
  }
}

// 排序偏好持久化；读取失败回退修改时间序（与服务端列表默认顺序一致）。
const SORT_STORAGE_KEY = "game-archive-maps-sort"

type MapSortMode = "chapter" | "updated"

function loadSortMode(): MapSortMode {
  try {
    return window.localStorage.getItem(SORT_STORAGE_KEY) === "chapter" ? "chapter" : "updated"
  } catch {
    return "updated"
  }
}

interface MapListPanelProps {
  projectId: string
  maps: MapMeta[] | null
  mapsError: string
  onRefresh: () => void
  onOpen: (mapId: string) => void
  onNew: () => void
  onImport: () => void
  onEditMap: (map: MapMeta) => void
  /** 按地图取最新关卡：null = 该地图还没有关卡；undefined = 关卡列表未加载（不显示状态）。 */
  levelOfMap?: (mapId: string) => LevelSummary | null | undefined
  /** 章节位次：该地图关卡在战役关卡列表中的下标（列表顺序即发布成章顺序，见
   *  MapWorkspaceStates 的 PublishLevelsDialog「按列表顺序成章」）；undefined = 未建
   *  关卡或关卡列表未加载，章节排序时排最后 / 回退时间序。 */
  chapterOrderOfMap?: (mapId: string) => number | undefined
}

const categories = ["全部", "战斗", "场景", "室内", "剧情舞台", "测试"] as const
type Category = typeof categories[number]

function mapCategory(map: MapMeta, level?: LevelSummary | null): Category {
  if (level?.testMap) return "测试"
  if (map.storyStage) return "剧情舞台"
  if (map.indoor) return "室内"
  return (level?.mapType ?? map.mapType) === "scene" ? "场景" : "战斗"
}

function missingPortals(map: MapMeta, category: Category) {
  return map.hasPortals === false && (category === "室内" || category === "场景")
}

function MapBadges({ map, level }: { map: MapMeta; level: LevelSummary | null | undefined }) {
  return (
    <>
      <PublishBadge map={map} level={level} />
      {missingPortals(map, mapCategory(map, level)) && (
        <Badge variant="warning" title="在地图编辑器的「房门」面板添加出入口">未配置出入口</Badge>
      )}
    </>
  )
}

function PublishBadge({ map, level }: { map: MapMeta; level: LevelSummary | null | undefined }) {
  if (map.released) {
    return <Badge variant="success" title="推荐版战役已包含此地图">已发布</Badge>
  }
  if (level === undefined) return null
  if (level?.published || map.storyStage) {
    return <Badge variant="outline" title="尚未进入推荐版战役">待发布</Badge>
  }
  if (!level) {
    return <Badge variant="outline" title="在地图编辑器「地图 → 关卡设置…」创建">未建关卡</Badge>
  }
  return <Badge variant="secondary" title="未勾选发布">未发布</Badge>
}

// PNG 解码完成前保留色块图，切换修订时立即回退占位。
function MapThumbnail({ projectId, map, variant }: { projectId: string; map: MapMeta; variant: "row" | "tile" }) {
  const { id, revision } = map
  const [photo, setPhoto] = useState<string>()
  useEffect(() => {
    const controller = new AbortController()
    let url: string | undefined
    void getMapPhoto(projectId, id, revision, controller.signal).then(blob => {
      if (controller.signal.aborted) return
      url = URL.createObjectURL(blob)
      setPhoto(url)
    }).catch(() => {
      // 离屏渲染不可用时继续显示色块图。
    })
    return () => {
      controller.abort()
      if (url) URL.revokeObjectURL(url)
    }
  }, [projectId, id, revision])
  const [loaded, setLoaded] = useState<string>()
  const [failed, setFailed] = useState<string>()
  const tile = variant === "tile"
  const imageClass = "col-start-1 row-start-1 max-h-full max-w-full object-contain"
  return (
    <div aria-hidden className={`grid grid-cols-1 grid-rows-1 place-items-center overflow-hidden bg-muted/30 ${
      tile ? "aspect-[4/3] w-full p-2" : "size-10 shrink-0 rounded-sm p-0.5"
    }`}>
      {(!photo || loaded !== photo) && (
        map.thumbnail && failed !== map.thumbnail
          ? <img src={map.thumbnail} alt="" className={imageClass} onError={() => setFailed(map.thumbnail ?? undefined)} />
          : <MapIcon className={`col-start-1 row-start-1 text-muted-foreground/40 ${tile ? "size-8" : "size-4"}`} />
      )}
      {photo && <img
        key={photo} src={photo} alt="" loading="lazy" decoding="async"
        onLoad={() => setLoaded(photo)}
        className={`${imageClass} ${loaded === photo ? "" : "opacity-0"} ${tile ? "transition-transform duration-200 group-hover:scale-[1.03]" : ""}`}
      />}
    </div>
  )
}

// 列表/网格切换的分段按钮样式（对齐 Tabs 组件的 active 底色风格）。
function viewToggleClass(active: boolean): string {
  return [
    "grid size-7 place-items-center rounded-[5px] transition-colors focus-visible:outline-2 focus-visible:outline-ring",
    active ? "bg-background text-foreground shadow-sm" : "text-muted-foreground hover:text-foreground",
  ].join(" ")
}

// 排序切换的分段文字按钮样式（与展示切换同一容器风格）。
function sortToggleClass(active: boolean): string {
  return [
    "flex h-7 items-center rounded-[5px] px-2.5 text-xs font-medium transition-colors focus-visible:outline-2 focus-visible:outline-ring",
    active ? "bg-background text-foreground shadow-sm" : "text-muted-foreground hover:text-foreground",
  ].join(" ")
}

// 修改时间排序：与服务端列表同口径（updatedAt 倒序，id 字典序兜底稳定）。
function compareByUpdatedDesc(a: MapMeta, b: MapMeta): number {
  return b.updatedAt.localeCompare(a.updatedAt) || (a.id < b.id ? -1 : 1)
}

// 行/卡片悬浮动作按钮：与「打开地图」的主体 button 平级（HTML 禁止 button 嵌套），
// 由 li 上的 group/item 命名组控制悬浮显隐——不与网格卡片内部缩略图的匿名 group
// （hover 放大）互相干扰。位置类由两种视图分别传入。
function mapActionClass(className: string) {
  return (
    "absolute z-10 grid size-7 place-items-center rounded-md border bg-card text-muted-foreground opacity-0 shadow-sm transition-opacity hover:bg-muted hover:text-foreground focus-visible:opacity-100 focus-visible:outline-2 focus-visible:outline-ring group-focus-visible/item:opacity-100 group-hover/item:opacity-100 " +
    className
  )
}

function EditMapButton({ map, onEditMap, className }: { map: MapMeta; onEditMap: (map: MapMeta) => void; className: string }) {
  return (
    <button
      type="button"
      aria-label={`编辑「${map.name}」的属性`}
      title="编辑属性"
      onClick={() => onEditMap(map)}
      className={mapActionClass(className)}
    >
      <Pencil className="size-4" />
    </button>
  )
}

// 在系统资源管理器中定位草稿 JSON（一次性动作，失败 alert 直报——同素材 useReveal 口径）。
function RevealMapButton({ projectId, map, className }: { projectId: string; map: MapMeta; className: string }) {
  return (
    <button
      type="button"
      aria-label={`在系统资源管理器中定位「${map.name}」`}
      title="打开地图所在文件夹"
      onClick={() => {
        revealMap(projectId, map.id).catch((caught: unknown) => {
          window.alert(`定位失败：${caught instanceof Error ? caught.message : String(caught)}`)
        })
      }}
      className={mapActionClass(className)}
    >
      <FolderOpen className="size-4" />
    </button>
  )
}

export function MapListPanel({ projectId, maps, mapsError, onRefresh, onOpen, onNew, onImport, onEditMap, levelOfMap, chapterOrderOfMap }: MapListPanelProps) {
  const [onlyMissingPortals, setOnlyMissingPortals] = useState(false)
  const [category, setCategory] = useState<Category>("全部")
  const [view, setView] = useState<MapViewMode>(loadViewMode)
  const [sort, setSort] = useState<MapSortMode>(loadSortMode)

  useEffect(() => {
    try {
      window.localStorage.setItem(VIEW_STORAGE_KEY, view)
    } catch {
      // 持久化失败静默忽略（隐私模式等），仅当次会话生效。
    }
  }, [view])

  useEffect(() => {
    try {
      window.localStorage.setItem(SORT_STORAGE_KEY, sort)
    } catch {
      // 持久化失败静默忽略（隐私模式等），仅当次会话生效。
    }
  }, [sort])

  // 排序（列表/网格两视图共用）：章节序 = 该地图关卡在战役列表中的位次，未建关卡 /
  // 位次缺失的地图排最后；时间序与服务端列表同口径。关卡列表未加载时章节序暂按
  // 时间呈现，加载完成后自动切换生效。
  const sortedMaps = useMemo(() => {
    if (maps === null) return null
    const list = maps.filter(map => {
      const kind = mapCategory(map, levelOfMap?.(map.id))
      return (category === "全部" || kind === category) && (!onlyMissingPortals || missingPortals(map, kind))
    })
    if (sort === "chapter" && chapterOrderOfMap) {
      list.sort((a, b) => {
        const rankA = chapterOrderOfMap(a.id)
        const rankB = chapterOrderOfMap(b.id)
        if (rankA === undefined && rankB === undefined) return compareByUpdatedDesc(a, b)
        if (rankA === undefined) return 1
        if (rankB === undefined) return -1
        return rankA - rankB || compareByUpdatedDesc(a, b)
      })
    } else {
      list.sort(compareByUpdatedDesc)
    }
    return list
  }, [maps, sort, chapterOrderOfMap, category, onlyMissingPortals, levelOfMap])

  // 章节号文案（含尾随「 · 」分隔）：仅章节排序且该地图在战役中有位次时非空。
  const chapterLabelOf = (map: MapMeta): string | null => {
    if (sort !== "chapter" || !chapterOrderOfMap) return null
    const index = chapterOrderOfMap(map.id)
    return index === undefined ? null : `第 ${index + 1} 章 · `
  }

  return (
    <section aria-label="战场地图列表" className="rounded-xl border bg-card">
      {maps !== null && maps.length > 0 && (
        <div className="flex flex-wrap items-center justify-end gap-2 border-b px-3 py-2">
          <div className="inline-flex flex-wrap items-center rounded-md bg-muted p-0.5" role="group" aria-label="地图分类">
            {categories.map(item => (
              <button key={item} type="button" onClick={() => setCategory(item)} aria-pressed={category === item} className={sortToggleClass(category === item)}>
                {item}
              </button>
            ))}
          </div>
          <label className="mr-auto inline-flex h-8 cursor-pointer items-center gap-1.5 rounded-md px-2 text-xs font-medium hover:bg-muted has-checked:bg-amber-100 has-checked:text-amber-900 dark:has-checked:bg-amber-950 dark:has-checked:text-amber-200">
            <input type="checkbox" className="accent-amber-600" checked={onlyMissingPortals} onChange={event => setOnlyMissingPortals(event.target.checked)} />
            未配置出入口
          </label>
          <div className="inline-flex items-center rounded-md bg-muted p-0.5" role="group" aria-label="地图排序方式">
            <button type="button" onClick={() => setSort("chapter")} aria-pressed={sort === "chapter"} title="按战役章节顺序排序（关卡列表顺序，未建关卡的地图排最后）" className={sortToggleClass(sort === "chapter")}>
              按章节
            </button>
            <button type="button" onClick={() => setSort("updated")} aria-pressed={sort === "updated"} title="按最后修改时间排序（新修改的在前）" className={sortToggleClass(sort === "updated")}>
              按修改时间
            </button>
          </div>
          <div className="inline-flex items-center rounded-md bg-muted p-0.5" role="group" aria-label="地图展示方式">
            <button type="button" onClick={() => setView("list")} aria-pressed={view === "list"} title="列表视图" className={viewToggleClass(view === "list")}>
              <List className="size-4" />
            </button>
            <button type="button" onClick={() => setView("grid")} aria-pressed={view === "grid"} title="网格视图" className={viewToggleClass(view === "grid")}>
              <LayoutGrid className="size-4" />
            </button>
          </div>
        </div>
      )}

      <div className="p-2 sm:p-3">
        {mapsError && (
          <div className="rounded-md border border-destructive/40 bg-destructive/5 p-3 text-sm" role="alert">
            <p className="text-destructive">{mapsError}</p>
            <Button className="mt-2" variant="outline" size="sm" onClick={onRefresh}>重试</Button>
          </div>
        )}
        {!mapsError && maps === null && (
          <p className="py-6 text-center text-sm text-muted-foreground" role="status">正在加载地图列表…</p>
        )}
        {!mapsError && maps !== null && maps.length === 0 && (
          <div className="grid place-items-center gap-3 rounded-lg border border-dashed px-6 py-10 text-center">
            <p className="text-sm font-medium">还没有战场地图</p>
            <p className="max-w-xs text-xs text-muted-foreground">
              从 data/battlefields 的 JSON 样例导入一张，或新建空白地图开始绘制。
            </p>
            <div className="flex gap-2">
              <Button variant="outline" size="sm" onClick={onImport}>导入 JSON</Button>
              <Button size="sm" onClick={onNew}>新建地图</Button>
            </div>
          </div>
        )}
        {!mapsError && !!maps?.length && sortedMaps?.length === 0 && (
          <p className="py-6 text-center text-sm text-muted-foreground" role="status">没有符合筛选条件的地图</p>
        )}
        {sortedMaps !== null && sortedMaps.length > 0 && view === "list" && (
          <ul className="divide-y">
            {sortedMaps.map((map) => (
              <li key={map.id} className="group/item relative">
                <button
                  type="button"
                  onClick={() => onOpen(map.id)}
                  className="flex w-full items-center gap-3 rounded-md px-2 py-2 pr-10 text-left transition-colors hover:bg-muted/40 focus-visible:outline-2 focus-visible:-outline-offset-2 focus-visible:outline-ring"
                >
                  <MapThumbnail key={`${projectId}:${map.id}:${map.revision}`} projectId={projectId} map={map} variant="row" />
                  <span className="min-w-0 flex-1">
                    <span className="flex min-w-0 flex-wrap items-center gap-x-2 gap-y-1">
                      <span className="min-w-0 truncate text-sm font-medium" title={map.name}>{map.name}</span>
                      <MapBadges map={map} level={levelOfMap?.(map.id)} />
                    </span>
                    <span className="block text-xs text-muted-foreground">{chapterLabelOf(map)}修订 {map.revision}</span>
                  </span>
                  <span className="shrink-0 text-xs text-muted-foreground">
                    {dateFormat.format(new Date(map.updatedAt))}
                  </span>
                </button>
                <RevealMapButton projectId={projectId} map={map} className="right-9 top-1/2 -translate-y-1/2" />
                <EditMapButton map={map} onEditMap={onEditMap} className="right-1.5 top-1/2 -translate-y-1/2" />
              </li>
            ))}
          </ul>
        )}
        {sortedMaps !== null && sortedMaps.length > 0 && view === "grid" && (
          <ul className="grid grid-cols-2 gap-3 sm:grid-cols-3 lg:grid-cols-4 2xl:grid-cols-5">
            {sortedMaps.map((map) => (
              <li key={map.id} className="group/item relative">
                <button
                  type="button"
                  onClick={() => onOpen(map.id)}
                  className="group flex w-full flex-col overflow-hidden rounded-lg border bg-card text-left transition-colors hover:border-ring hover:bg-muted/40 focus-visible:outline-2 focus-visible:outline-ring"
                >
                  <MapThumbnail key={`${projectId}:${map.id}:${map.revision}`} projectId={projectId} map={map} variant="tile" />
                  <span className="flex w-full min-w-0 flex-col gap-0.5 border-t p-2.5">
                    <span className="flex min-w-0 flex-wrap items-center gap-x-2 gap-y-1">
                      <span className="min-w-0 truncate text-sm font-medium" title={map.name}>{map.name}</span>
                      <MapBadges map={map} level={levelOfMap?.(map.id)} />
                    </span>
                    <span className="text-xs text-muted-foreground">
                      {chapterLabelOf(map)}修订 {map.revision} · {dateFormat.format(new Date(map.updatedAt))}
                    </span>
                  </span>
                </button>
                <RevealMapButton projectId={projectId} map={map} className="right-9 top-1.5" />
                <EditMapButton map={map} onEditMap={onEditMap} className="right-1.5 top-1.5" />
              </li>
            ))}
          </ul>
        )}
      </div>
    </section>
  )
}
