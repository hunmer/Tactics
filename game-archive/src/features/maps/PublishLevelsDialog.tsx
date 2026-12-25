import { useMemo, useState } from "react"
import { Button } from "@/components/ui/button"
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog"
import { studioFetch } from "../../studioFetch.mjs"
import type { MapMeta } from "./types"
import {
  CampaignApiError,
  createCampaignsClient,
  type CampaignPublishResult,
  type LevelSummary,
} from "../campaigns/api"
import { SkillSnapshotEditor, type SkillSnapshot } from "../campaigns/SkillSnapshotEditor"

// 战役发布对话框：从 CampaignWorkspace 的「发布战役」面板移入（一个地图就是一个关卡）。
// 勾选要纳入的关卡（按列表顺序成章，默认勾选带发布标记的），可选技能快照，发布生成
// Godot 可读取的战役清单 manifest。
export function PublishLevelsDialog({
  projectId,
  levels,
  maps,
  onClose,
}: {
  projectId: string
  levels: LevelSummary[]
  maps: MapMeta[] | null
  onClose: () => void
}) {
  const client = useMemo(() => createCampaignsClient({ fetchImpl: studioFetch }), [])
  const [skillSnapshot, setSkillSnapshot] = useState<SkillSnapshot | null>(null)
  const [publishSelected, setPublishSelected] = useState<Set<string>>(
    () => new Set(levels.filter((level) => level.published).map((level) => level.id)),
  )
  const [publishing, setPublishing] = useState(false)
  const [publishResult, setPublishResult] = useState<CampaignPublishResult | null>(null)
  const [publishError, setPublishError] = useState<string | null>(null)

  function describeMap(mapId: string) {
    const map = maps?.find((entry) => entry.id === mapId)
    return map?.name || "未命名地图"
  }

  function togglePublish(id: string) {
    setPublishSelected((current) => {
      const next = new Set(current)
      if (next.has(id)) next.delete(id)
      else next.add(id)
      return next
    })
  }

  async function publish() {
    const levelIds = levels.map((level) => level.id).filter((id) => publishSelected.has(id))
    if (levelIds.length === 0) {
      setPublishError("请先勾选要发布的关卡。")
      return
    }
    setPublishing(true)
    setPublishError(null)
    setPublishResult(null)
    try {
      const result = await client.publishCampaign(projectId, levelIds, skillSnapshot ? { skills: skillSnapshot } : undefined)
      setPublishResult(result)
    } catch (error) {
      setPublishError(error instanceof CampaignApiError ? error.message : "发布失败。")
    } finally {
      setPublishing(false)
    }
  }

  return (
    <Dialog open onOpenChange={(open) => !open && onClose()}>
      <DialogContent
        showCloseButton={!publishing}
        className="max-h-[calc(100dvh-2rem)] w-[calc(100%-2rem)] grid-rows-[auto_minmax(0,1fr)_auto] overflow-y-auto sm:max-w-3xl lg:max-w-6xl"
      >
        <DialogHeader>
          <DialogTitle>发布战役</DialogTitle>
          <DialogDescription>
            勾选要纳入的关卡（按列表顺序成章），发布后生成 Godot 可读取的战役清单。
          </DialogDescription>
        </DialogHeader>
        <div className="min-w-0 space-y-4 overflow-y-auto p-1">
          <ul className="grid gap-x-5 gap-y-2 sm:grid-cols-2 lg:grid-cols-3">
            {levels.map((level, index) => (
              <li key={level.id} className="min-w-0">
                <label className="flex items-center gap-2 text-sm">
                  <input
                    type="checkbox"
                    className="size-4 shrink-0 accent-primary"
                    checked={publishSelected.has(level.id)}
                    onChange={() => togglePublish(level.id)}
                  />
                  <span className="break-all">
                    {index + 1}. {describeMap(level.mapId)} · {level.name || "未命名关卡"}
                  </span>
                </label>
              </li>
            ))}
          </ul>
          <SkillSnapshotEditor projectId={projectId} value={skillSnapshot} onChange={setSkillSnapshot} />
          {publishError && (
            <p className="rounded-md border border-destructive/30 bg-destructive/10 px-3 py-2 text-xs text-destructive" role="alert">
              {publishError}
            </p>
          )}
          {publishResult && (
            <div className="rounded-md border border-emerald-300 bg-emerald-50 px-3 py-2 text-xs text-emerald-900 dark:border-emerald-900 dark:bg-emerald-950 dark:text-emerald-200">
              <p className="font-medium">已发布 {publishResult.version}</p>
              <p className="mt-1">{publishResult.release.levels.length} 个关卡已固化。</p>
              <a className="mt-1 block break-all underline underline-offset-2" href={publishResult.release.manifest}>
                查看战役清单 manifest
              </a>
            </div>
          )}
        </div>
        <DialogFooter>
          <Button variant="outline" disabled={publishing} onClick={onClose}>关闭</Button>
          <Button disabled={publishing || publishSelected.size === 0} onClick={() => void publish()}>
            {publishing ? "发布中…" : `发布所选关卡（${publishSelected.size}）`}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  )
}
