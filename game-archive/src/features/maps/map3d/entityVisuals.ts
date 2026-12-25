import * as THREE from "three"
import { disposeModel } from "./amberTown"
import type { LoadedSpriteSheet, SceneAssetRenderMeta, SpriteSheetLayoutInput } from "../sceneBillboard.mjs"
import { configureTerrainAtlasTexture } from "../terrainMaterial"
import type { UnitView } from "../types"
import { unitSideColor } from "../unitPortraits"
import type { BuildingView, SceneBundle, SpriteVisual } from "./types"

const SPRITE_ALPHA_TEST = 0.1
export const portraitUvCenter = new THREE.Vector2(0.5, 0.5)

/** 加载完成的 sprite 图 → 场景资源（纹理 Nearest/无 mipmap，alphaTest 对齐 Godot 0.1 裁剪）。 */
export function createSpriteVisual(
  assetId: string,
  sheet: LoadedSpriteSheet,
  render: SceneAssetRenderMeta | null,
  normal: LoadedSpriteSheet | null,
): SpriteVisual {
  const texture = new THREE.Texture(sheet.image)
  configureTerrainAtlasTexture(texture)
  texture.needsUpdate = true
  const options = { map: texture, alphaTest: SPRITE_ALPHA_TEST, side: THREE.DoubleSide } as const
  let material: SpriteVisual["material"]
  if (normal && normal.widthPx === sheet.widthPx && normal.heightPx === sheet.heightPx) {
    const normalMap = new THREE.Texture(normal.image)
    configureTerrainAtlasTexture(normalMap)
    normalMap.colorSpace = THREE.NoColorSpace
    material = new THREE.MeshLambertMaterial({ ...options, normalMap })
  } else {
    material = new THREE.MeshBasicMaterial(options)
  }
  if (normal) URL.revokeObjectURL(normal.objectUrl)
  const geometries: THREE.PlaneGeometry[] = []
  for (let frame = 0; frame < sheet.frames; frame += 1) {
    const geometry = new THREE.PlaneGeometry(1, 1)
    const uv = geometry.attributes.uv as THREE.BufferAttribute
    for (let vertex = 0; vertex < uv.count; vertex += 1) {
      uv.setX(vertex, (frame + uv.getX(vertex)) / sheet.frames)
    }
    geometries.push(geometry)
  }
  return {
    assetId,
    frames: sheet.frames,
    widthPx: sheet.widthPx,
    heightPx: sheet.heightPx,
    frameBounds: sheet.frameBounds,
    alpha: sheet.alpha,
    render,
    texture,
    material,
    geometries,
    objectUrl: sheet.objectUrl,
  }
}

export function disposeSpriteVisual(visual: SpriteVisual): void {
  if (visual.model) disposeModel(visual.model)
  if (visual.material instanceof THREE.MeshLambertMaterial) visual.material.normalMap?.dispose()
  visual.material.dispose()
  visual.texture.dispose()
  for (const geometry of visual.geometries) geometry.dispose()
  URL.revokeObjectURL(visual.objectUrl)
}

export function toLayoutInput(visual: SpriteVisual, frameIndex: number): SpriteSheetLayoutInput {
  return {
    widthPx: visual.widthPx,
    heightPx: visual.heightPx,
    frames: visual.frames,
    frameIndex,
    frameBounds: visual.frameBounds,
    render: visual.render,
  }
}

/** 建筑 displayScale 的源宽回退：帧 0 不透明内容宽（ground_width_px 缺失时）。 */
export function contentWidthPxOf(visual: SpriteVisual): number {
  const bounds = visual.frameBounds[0]
  if (bounds && bounds.maxX > bounds.minX) return bounds.maxX - bounds.minX
  return visual.widthPx / Math.max(1, visual.frames)
}

export function visibleSceneryHit(hit: THREE.Intersection): boolean {
  const visual = hit.object.userData.visual as SpriteVisual | undefined
  if (!visual || !hit.uv) return true
  const x = Math.min(visual.widthPx - 1, Math.floor(hit.uv.x * visual.widthPx))
  const y = Math.min(visual.heightPx - 1, Math.floor((1 - hit.uv.y) * visual.heightPx))
  return visual.alpha[y * visual.widthPx + x] / 255 >= SPRITE_ALPHA_TEST
}

/** 相同帧、相同材质合并提交。原网格仍供射线拾取、焦点跟随、选区裁切使用。 */
export function batchScenery(world: THREE.Group, group: THREE.Group) {
  const groups = new Map<string, THREE.Mesh[]>()
  for (const node of group.children) {
    if (!(node instanceof THREE.Mesh) || Array.isArray(node.material) || node.material.transparent) continue
    const key = `${node.geometry.id}:${node.material.id}`
    const members = groups.get(key)
    if (members) members.push(node)
    else groups.set(key, [node])
  }
  const batches: THREE.InstancedMesh[] = []
  for (const members of groups.values()) {
    if (members.length < 2) continue
    const { geometry, material } = members[0]
    const batch = new THREE.InstancedMesh(geometry, material, members.length)
    for (let i = 0; i < members.length; i++) {
      const source = members[i]
      source.updateMatrix()
      source.matrixAutoUpdate = false
      source.visible = false
      batch.setMatrixAt(i, source.matrix)
    }
    world.add(batch)
    batches.push(batch)
  }
  return () => {
    for (const batch of batches) {
      batch.removeFromParent()
      batch.dispose()
    }
  }
}

function disposeBuildingHighlight(highlight: THREE.Object3D) {
  highlight.traverse((node) => {
    if (!(node instanceof THREE.Mesh)) return
    const materials = Array.isArray(node.material) ? node.material : [node.material]
    for (const material of materials) material.dispose()
  })
}

export function clearBuildingHighlights(bundle: SceneBundle) {
  for (const highlight of bundle.buildingHighlights.values()) disposeBuildingHighlight(highlight)
  bundle.buildingHighlights.clear()
  bundle.buildingHighlightGroup.clear()
  bundle.hoveredBuilding = null
}

export function updateBuildingHover(bundle: SceneBundle, building: BuildingView | null) {
  if (bundle.hoveredBuilding === building) return
  bundle.needsRender = true
  bundle.hoveredBuilding = building
  syncBuildingHighlights(bundle)
}

export function syncBuildingHighlights(bundle: SceneBundle) {
  const sources = new Set(bundle.buildingsGroup.children.filter((source) => {
    const building = source.userData.cell as BuildingView | undefined
    return building === bundle.hoveredBuilding ||
      (building?.instanceId !== undefined && bundle.selectedBuildingIds?.has(building.instanceId))
  }))
  for (const [source, highlight] of bundle.buildingHighlights) {
    if (sources.has(source)) continue
    bundle.buildingHighlightGroup.remove(highlight)
    bundle.buildingHighlights.delete(source)
    disposeBuildingHighlight(highlight)
  }
  function tintMaterial(material: THREE.Material) {
    const copy = material.clone()
    const color = (copy as THREE.Material & { color?: THREE.Color }).color
    if (color instanceof THREE.Color) color.lerp(new THREE.Color("#8bdcff"), 0.58)
    copy.transparent = true
    copy.opacity = 0.86
    copy.depthWrite = false
    copy.polygonOffset = true
    copy.polygonOffsetFactor = -1
    copy.polygonOffsetUnits = -1
    return copy
  }
  for (const source of sources) {
    if (bundle.buildingHighlights.has(source) || !(source instanceof THREE.Mesh)) continue
    // Object3D.clone 会 JSON 深拷贝 userData，包括整张图集的逐像素 alpha。
    const material = Array.isArray(source.material) ? source.material.map(tintMaterial) : tintMaterial(source.material)
    const highlight = new THREE.Mesh(source.geometry, material)
    highlight.position.copy(source.position)
    highlight.quaternion.copy(source.quaternion)
    highlight.scale.copy(source.scale)
    highlight.renderOrder = 10
    bundle.buildingHighlights.set(source, highlight)
    bundle.buildingHighlightGroup.add(highlight)
  }
}

export function createPortraitMaterial(unit: UnitView, image?: HTMLImageElement): THREE.SpriteMaterial {
  const canvas = document.createElement("canvas")
  canvas.width = canvas.height = 128
  const ctx = canvas.getContext("2d")!
  ctx.beginPath()
  ctx.arc(64, 64, 59, 0, Math.PI * 2)
  ctx.save()
  ctx.clip()
  ctx.fillStyle = "#172033"
  ctx.fillRect(0, 0, 128, 128)
  if (image) {
    const size = Math.min(image.naturalWidth, image.naturalHeight)
    ctx.drawImage(image, (image.naturalWidth - size) / 2, 0, size, size, 5, 5, 118, 118)
  } else {
    ctx.fillStyle = "#fff"
    ctx.font = "bold 52px sans-serif"
    ctx.textAlign = "center"
    ctx.textBaseline = "middle"
    ctx.fillText(unit.side === "npcUnits" ? "民" : unit.side === "playerUnits" ? "我" : "敌", 64, 64)
  }
  ctx.restore()
  ctx.lineWidth = 8
  ctx.strokeStyle = unitSideColor[unit.side]
  ctx.stroke()
  if (unit.isBoss) {
    ctx.beginPath()
    ctx.arc(105, 23, 21, 0, Math.PI * 2)
    ctx.fillStyle = "#45270a"
    ctx.fill()
    ctx.fillStyle = "#ffe089"
    ctx.font = "bold 30px sans-serif"
    ctx.textAlign = "center"
    ctx.textBaseline = "middle"
    ctx.fillText("★", 105, 24)
  }
  const texture = new THREE.CanvasTexture(canvas)
  texture.colorSpace = THREE.SRGBColorSpace
  return new THREE.SpriteMaterial({ map: texture, alphaTest: 0.5 })
}

export function disposePortraitMaterial(material: THREE.SpriteMaterial) {
  material.map?.dispose()
  material.dispose()
}
