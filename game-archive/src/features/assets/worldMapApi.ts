import { validWorldPoints, type WorldPoint } from "../../../shared/worldMap.mjs"
import { requestJson } from "./api"
import { previewHeaders } from "../../studioFetch.mjs"
import { fetchResourceDirListing, resourceFileUrl } from "./resourceApi.mjs"

export const imagePath = "world_map/map.png"
export const pointsPath = "world_map/points.json"

export async function getWorldMap(projectId: string) {
  const dir = await fetchResourceDirListing(projectId, "world_map")
  const file = dir?.files.find(f => f.path === pointsPath)
  const data = file ? await requestJson<WorldPoint[]>(resourceFileUrl(projectId, pointsPath, file.sha256)) : []
  if (!validWorldPoints(data)) throw new Error("地图标注或路线格式错误")
  return {
    points: data,
    pointsVersion: file?.sha256,
    image: dir?.files.find(f => f.path === imagePath)?.sha256 ?? "",
  }
}

export function previewWorldMapInGodot(projectId: string, points: WorldPoint[], startKey?: string, captureId?: string) {
  return requestJson<void>(`/api/v1/projects/${encodeURIComponent(projectId)}/world-map/godot-preview`, {
    method: "POST",
    headers: previewHeaders(captureId),
    body: JSON.stringify({ points, startKey }),
  })
}
