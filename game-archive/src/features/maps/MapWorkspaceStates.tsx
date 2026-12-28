// MapWorkspaceStates.tsx — 地图工作区的非编辑态视图：
// MapListStateView = 列表态（标题 + 打开/刷新/导入/新建/发布动作 + 地图列表 + 新建/
// 导入/发布对话框）；MapErrorStateView = 文档解析失败态（错误详情 + 返回列表/总览）。
// 编辑态（页头 + 画布 + 工具栏 + 右栏 Tabs）见 MapWorkspace。
// 「一个地图就是一个关卡」：关卡发布标记与战役发布入口从 CampaignWorkspace 移入此处。
import { useCallback, useEffect, useMemo, useState } from "react"
import { Button } from "@/components/ui/button"
import { studioFetch } from "../../studioFetch.mjs"
import { EditMapDialog, MapBundleDialog, NewMapDialog } from "./dialogs"
import type { MapBundle } from "./mapBundle.mjs"
import { MapListPanel } from "./MapListPanel"
import type { MapMeta, SharedFailure } from "./types"
import type { NewMapInput } from "./useMapEditor"
import {
  CampaignApiError,
  createCampaignsClient,
  type LevelSummary,
} from "../campaigns/api"
import { PublishLevelsDialog } from "./PublishLevelsDialog"

export interface MapListStateViewProps {
  projectName: string
  projectId: string
  mapsCountLabel: string
  maps: MapMeta[] | null
  mapsError: string
  onRefresh: () => void
  onOpen: (mapId: string) => void
  onNew: () => void
  onImport: () => void
  showNew: boolean
  onCloseNew: () => void
  onCreateNewMap: (input: NewMapInput) => Promise<boolean>
  onImportBundle: (bundle: MapBundle) => Promise<void>
  onUpdateMapName: (mapId: string, name: string) => Promise<boolean>
  onDeleteMap: (mapId: string) => Promise<boolean>
}

export function MapListStateView({
  projectName,
  projectId,
  mapsCountLabel,
  maps,
  mapsError,
  onRefresh,
  onOpen,
  onNew,
  onImport,
  showNew,
  onCloseNew,
  onCreateNewMap,
  onImportBundle,
  onUpdateMapName,
  onDeleteMap,
}: MapListStateViewProps) {
  const [showBundleImport, setShowBundleImport] = useState(false)
  // 编辑基础属性对话框的目标地图快照；renameMap 内部会重新 GET 最新修订（乐观锁），
  // 列表刷新产生的旧快照不影响保存。
  const [editingMap, setEditingMap] = useState<MapMeta | null>(null)
  const [showPublish, setShowPublish] = useState(false)
  const [levels, setLevels] = useState<LevelSummary[] | null>(null)
  const [levelsError, setLevelsError] = useState<string | null>(null)
  const levelClient = useMemo(() => createCampaignsClient({ fetchImpl: studioFetch }), [])

  const refreshLevels = useCallback(() => {
    levelClient
      .listLevels(projectId)
      .then((payload) => {
        setLevels(payload.levels)
        setLevelsError(null)
      })
      .catch((error) => {
        setLevels(null)
        setLevelsError(error instanceof CampaignApiError ? error.message : "加载关卡列表失败。")
      })
  }, [levelClient, projectId])

  useEffect(() => {
    refreshLevels()
  }, [refreshLevels])

  const publishedCount = levels?.filter((level) => level.published).length ?? 0
  // 关卡按 updatedAt 倒序；同一地图取最新一个（一个地图就是一个关卡）。
  const latestLevelByMapId = useMemo(() => {
    const byMapId = new Map<string, LevelSummary>()
    for (const level of levels ?? []) {
      if (!byMapId.has(level.mapId)) byMapId.set(level.mapId, level)
    }
    return byMapId
  }, [levels])

  // 章节位次：关卡列表顺序即发布成章顺序（PublishLevelsDialog「按列表顺序成章」）。
  // 一张地图取其在列表中最先出现的关卡位次（列表按 updatedAt 倒序，首个即该地图
  // 最新关卡）；levels 未加载时返回 undefined，面板章节序回退按修改时间呈现。
  const chapterOrderOfMap = useMemo(() => {
    if (!levels) return undefined
    const rankByMapId = new Map<string, number>()
    for (const [index, level] of levels.entries()) {
      if (!rankByMapId.has(level.mapId)) rankByMapId.set(level.mapId, index)
    }
    return (mapId: string) => rankByMapId.get(mapId)
  }, [levels])

  return (
    <div className="flex min-h-0 flex-1 flex-col">
      <div className="shrink-0 px-5 pb-4 pt-6 sm:px-9 lg:pt-7">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div>
            <h1 className="text-2xl font-semibold tracking-tight">地图工作区</h1>
            <p className="mt-1 text-sm text-muted-foreground">
              {projectName} · 网页战场地图编辑{mapsCountLabel}
            </p>
          </div>
          <div className="flex flex-wrap gap-2">
            <Button variant="outline" onClick={onRefresh}>刷新</Button>
            <Button variant="outline" onClick={onImport}>导入 JSON</Button>
            <Button variant="outline" onClick={() => setShowBundleImport(true)}>导入地图包</Button>
            <Button variant="outline" disabled={!levels || levels.length === 0} title={levelsError ?? undefined} onClick={() => setShowPublish(true)}>
              发布战役{levels && levels.length > 0 ? `（${publishedCount}）` : ""}
            </Button>
            <Button onClick={onNew}>新建地图</Button>
          </div>
        </div>
      </div>
      <div className="scroll-area min-h-0 flex-1 px-5 pb-16 sm:px-9">
        <MapListPanel
          projectId={projectId}
          maps={maps}
          mapsError={mapsError}
          onRefresh={onRefresh}
          onOpen={onOpen}
          onNew={onNew}
          onImport={onImport}
          onEditMap={setEditingMap}
          levelOfMap={(mapId) => (levels ? latestLevelByMapId.get(mapId) ?? null : undefined)}
          chapterOrderOfMap={chapterOrderOfMap}
        />
        {showNew && <NewMapDialog onClose={onCloseNew} onCreate={onCreateNewMap} />}
        {showBundleImport && <MapBundleDialog onClose={() => setShowBundleImport(false)} onImport={onImportBundle} />}
        {showPublish && levels && (
          <PublishLevelsDialog
            projectId={projectId}
            levels={levels}
            maps={maps}
            onClose={() => {
              setShowPublish(false)
              onRefresh()
              refreshLevels()
            }}
          />
        )}
        {editingMap && (
          <EditMapDialog
            projectId={projectId}
            map={editingMap}
            level={latestLevelByMapId.get(editingMap.id) ?? null}
            onClose={() => {
              setEditingMap(null)
              refreshLevels()
            }}
            onSave={(name) => onUpdateMapName(editingMap.id, name)}
            onDelete={() => onDeleteMap(editingMap.id)}
          />
        )}
      </div>
    </div>
  )
}

export interface MapErrorStateViewProps {
  failure: SharedFailure
  goToList: () => void
  exitToOverview: () => void
}

export function MapErrorStateView({ failure, goToList, exitToOverview }: MapErrorStateViewProps) {
  return (
    <div className="flex min-h-0 flex-1 flex-col">
      <div className="shrink-0 px-5 pb-4 pt-6 sm:px-9 lg:pt-7">
        <div className="flex items-center justify-between gap-3">
          <div>
            <h1 className="text-2xl font-semibold tracking-tight">地图工作区</h1>
            <p className="mt-1 text-sm text-muted-foreground">无法解析地图文档</p>
          </div>
          <div className="flex gap-2">
            <Button variant="outline" onClick={goToList}>返回列表</Button>
            <Button variant="outline" onClick={exitToOverview}>返回总览</Button>
          </div>
        </div>
      </div>
      <div className="scroll-area min-h-0 flex-1 px-5 pb-16 sm:px-9">
        <div className="rounded-md border border-destructive/40 bg-destructive/5 p-4" role="alert">
          <p className="text-sm text-destructive">{failure.message}</p>
          {failure.path && (
            <p className="mt-1 font-mono text-xs text-muted-foreground">{failure.path}</p>
          )}
          <p className="mt-2 text-xs text-muted-foreground">
            可以返回列表重新打开，或导入修正后的 JSON。
          </p>
        </div>
      </div>
    </div>
  )
}
