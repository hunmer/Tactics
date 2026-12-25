import { useCallback, useEffect, useMemo, useRef, useState, type RefObject } from "react"
import * as THREE from "three"
import { studioFetch } from "../../../studioFetch.mjs"
import { canvasCells } from "../workspaceTools"
import { scaledBuildingFootprint } from "../../../../shared/battlefield.mjs"
import { CAMERA_PITCH_3D as PITCH, LEVEL_HEIGHT_3D } from "../isoProjection.mjs"
import { billboardPlacement, depthLift, frameForDirection, loadSpriteSheet } from "../sceneBillboard.mjs"
import { loadAmberModel } from "./amberTown"
import { unitKey } from "../unitPortraits"
import {
  batchScenery,
  clearBuildingHighlights,
  contentWidthPxOf,
  createPortraitMaterial,
  createSpriteVisual,
  disposePortraitMaterial,
  syncBuildingHighlights,
  disposeSpriteVisual,
  portraitUvCenter,
  toLayoutInput,
  visibleSceneryHit,
} from "./entityVisuals"
import { PITCH_COS, PITCH_SIN, UP_AXIS, YAW } from "./geometry"
import type { BuildingView, Cell, GridDimensions, InteractionState, Map3DViewProps, SceneBundle, SceneRef } from "./types"

// billboard 世界向量（相机固定正交：视线 / 屏幕右方向为常量；象限只旋转 world 组）。
const DECK_RISE = LEVEL_HEIGHT_3D * 0.5
const WORLD_VIEW = new THREE.Vector3(
  Math.sin(YAW) * Math.cos(PITCH),
  Math.sin(PITCH),
  Math.cos(YAW) * Math.cos(PITCH),
)
const WORLD_RIGHT = new THREE.Vector3(Math.cos(YAW), 0, -Math.sin(YAW))

/** 纯色块对比模式下的建筑语义色与盒高。 */
function flatBuildingStyle(assetId: string | undefined): { color: string; height: number } {
  const aid = (assetId ?? "").toLowerCase()
  if (aid.includes("bridge") || aid.includes("causeway")) return { color: "#F97316", height: 0.72 }
  if (aid.includes("wagon") || aid.includes("cart") || aid.includes("cage")) return { color: "#A855F7", height: 0.85 }
  if (aid.includes("crate") || aid.includes("barricade") || aid.includes("prop")) return { color: "#EC4899", height: 0.55 }
  if (aid.includes("wall") || aid.includes("gate") || aid.includes("palisade")) return { color: "#14B8A6", height: 0.65 }
  return { color: "#EF4444", height: 1.45 }
}

type SpriteOptions = Pick<Map3DViewProps, "assetSources" | "propsList" | "buildings" | "buildingBrush"> & GridDimensions & { lazy: boolean; topListRef: RefObject<ArrayLike<number>> }

export function useMap3DSpriteAssets(
  bundleRef: SceneRef,
  { assetSources, propsList, buildings, buildingBrush, hasGrid, cols, rows, lazy, topListRef }: SpriteOptions,
) {
  // 素材贴图装配完成时自增，驱动实体 effect 用真图重建 billboard。
  const [spriteTick, setSpriteTick] = useState(0)
  const placements = useRef({ propsList, buildings, buildingBrush })
  placements.current = { propsList, buildings, buildingBrush }
  const refreshFrame = useRef(0)
  useEffect(() => () => {
    cancelAnimationFrame(refreshFrame.current)
    refreshFrame.current = 0
  }, [])

  // —— 素材贴图装配（assetId → 纹理/材质/逐帧几何；失败静默回退几何色块）——
  const neededSpriteIds = useMemo(() => {
    const ids = new Set<string>()
    for (const prop of propsList) if (prop.assetId) ids.add(prop.assetId)
    for (const building of buildings) if (building.assetId) ids.add(building.assetId)
    if (buildingBrush?.assetId) ids.add(buildingBrush.assetId)
    return [...ids].sort().join("|")
  }, [propsList, buildings, buildingBrush?.assetId])
  useEffect(() => {
    const bundle = bundleRef.current
    if (!bundle) return
    const wanted = new Set(neededSpriteIds === "" ? [] : neededSpriteIds.split("|"))
    let changed = false
    for (const [assetId, visual] of [...bundle.sprites]) {
      if (wanted.has(assetId) && visual.sourceUrl === assetSources?.get(assetId)?.url &&
          visual.normalUrl === assetSources?.get(assetId)?.normalUrl) continue
      bundle.sprites.delete(assetId)
      disposeSpriteVisual(visual)
      changed = true
    }
    let cancelled = false
    // 同一帧内到达的素材只触发一次植物和建筑重建。
    function refreshSprites() {
      if (refreshFrame.current) return
      refreshFrame.current = requestAnimationFrame(() => {
        refreshFrame.current = 0
        setSpriteTick((tick) => tick + 1)
      })
    }
    const waiting = new Set([...wanted].filter(id => !bundle.sprites.has(id) && assetSources?.has(id)))
    // 同一素材可能出现在多处。每次释放下载名额时按最新相机选择离视窗中心最近的实例。
    const loadNext = () => {
      if (!waiting.size || cancelled) return
      let assetId = waiting.values().next().value!
      if (lazy) {
        const { camera, world } = bundle
        camera.updateWorldMatrix(true, false)
        world.updateWorldMatrix(true, false)
        const project = new THREE.Matrix4().multiplyMatrices(camera.projectionMatrix, camera.matrixWorldInverse)
          .multiply(world.matrixWorld)
        const point = new THREE.Vector3()
        let best = Infinity
        const consider = (id: string | undefined, x: number, y: number, w = 1, h = 1) => {
          if (!id || !waiting.has(id)) return
          point.set(x + w / 2 - cols / 2, topListRef.current[y * cols + x] ?? 0, y + h / 2 - rows / 2)
            .applyMatrix4(project)
          const distance = Math.max(Math.abs(point.x), Math.abs(point.y))
          if (distance < best) {
            assetId = id
            best = distance
          }
        }
        const current = placements.current
        for (const b of current.buildings) consider(b.assetId, b.x, b.y, b.w, b.h)
        for (const p of current.propsList) consider(p.assetId, p.x, p.y)
        const brushId = current.buildingBrush?.assetId
        if (brushId && waiting.has(brushId)) assetId = brushId
      }
      waiting.delete(assetId)
      const source = assetSources!.get(assetId)!
      // 四朝向素材按 1×4 横排切片；单帧素材整图一帧。
      const frames = source.render?.directionMode === "four_directions" ? 4 : 1
      loadSpriteSheet(source.url, studioFetch, frames)
        .then(async (sheet) => {
          const normal = source.normalUrl
            ? await loadSpriteSheet(source.normalUrl, studioFetch, frames).catch((error) => {
                console.warn(`[Map3DView] 法线贴图加载失败：${assetId}`, error)
                return null
              })
            : null
          const visual = createSpriteVisual(assetId, sheet, source.render ?? null, normal)
          visual.normalUrl = source.normalUrl
          visual.sourceUrl = source.url
          if (frames === 4 && assetId.startsWith("amber_")) {
            visual.model = await loadAmberModel(assetId, source.sha256).catch((error) => {
              console.warn("[Map3DView] 模型加载失败，回退四向图", assetId, error)
              return undefined
            })
          }
          if (cancelled || bundleRef.current !== bundle || bundle.sprites.has(assetId)) {
            disposeSpriteVisual(visual)
            return
          }
          bundle.sprites.set(assetId, visual)
          refreshSprites()
        })
        .catch((error) => {
          console.warn(`[Map3DView] 素材贴图加载失败（回退几何色块）：${assetId}`, error)
        })
        .finally(loadNext)
    }
    const concurrency = lazy ? Math.min(8, waiting.size) : waiting.size
    for (let i = 0; i < concurrency; i++) loadNext()
    if (changed) refreshSprites()
    return () => {
      cancelled = true
    }
  }, [hasGrid, assetSources, neededSpriteIds, rows, cols, lazy, topListRef])

  return { neededSpriteIds, spriteTick }
}

type EntityOptions = GridDimensions & Pick<Map3DViewProps, "grid" | "blockLayout" | "quadrant" |
  "propsList" | "buildings" | "buildingBrush" | "assetSources" | "units" | "portraits" | "selection" | "targetCell" | "selectedBuildingIds"> & {
  columnTop: (x: number, y: number) => number
  flatColor: boolean
  spriteTick: number
  interactive: boolean
  preserveRotationCenter: boolean
  hovered: Cell | null
  buildingDragPreview: readonly BuildingView[] | undefined
}

export function useMap3DEntities(
  bundleRef: SceneRef,
  interactionRef: RefObject<InteractionState>,
  {
    grid, blockLayout, quadrant, propsList, buildings, buildingBrush, assetSources, units, portraits, selection, targetCell, selectedBuildingIds,
    rows, cols, hasGrid, columnTop, flatColor, spriteTick, interactive, preserveRotationCenter, hovered, buildingDragPreview,
  }: EntityOptions,
) {
  const rotationFocus = useRef<{
    point: THREE.Vector3
    subject?: { group: THREE.Object3D; index: number; cell: unknown }
  } | null>(null)

  // 在植物和建筑按新角度重建前，读取旧画面中央的可见物体。
  useEffect(() => {
    const bundle = bundleRef.current
    rotationFocus.current = null
    if (!bundle || !preserveRotationCenter || bundle.world.rotation.y === quadrant * Math.PI / 2) return
    const { world, camera, terrain, raycaster, trees, buildingsGroup, unitsGroup, panOffset } = bundle
    world.updateMatrixWorld(true)
    camera.updateMatrixWorld(true)
    raycaster.setFromCamera(new THREE.Vector2(), camera)
    const ground = terrain ? raycaster.intersectObject(terrain, true)[0] : undefined
    const subject = raycaster.intersectObjects([...unitsGroup.children, ...trees.children, ...buildingsGroup.children], false)
      .find((hit) => (!ground || hit.distance <= ground.distance) && (
        hit.object instanceof THREE.Sprite
          ? !hit.uv || hit.uv.distanceToSquared(portraitUvCenter) <= 0.25
          : visibleSceneryHit(hit)
      ))
    const object = subject?.object
    const group = object?.parent
    rotationFocus.current = object && group
      ? {
          point: object.getWorldPosition(new THREE.Vector3()),
          subject: { group, index: group.children.indexOf(object), cell: object.userData.cell },
        }
      : { point: ground?.point ?? panOffset.clone() }
  }, [quadrant, hasGrid, preserveRotationCenter])

  // —— 场景实体：植物/建筑（素材贴图 billboard，缺贴图回退树锥/色块体块）——
  useEffect(() => {
    const bundle = bundleRef.current
    if (!bundle || !hasGrid) return
    bundle.trees.clear()
    // billboard 世界向量随象限补偿（world 组旋转 quadrant*π/2，面片在组内反向对齐相机）。
    const worldYaw = (quadrant * Math.PI) / 2
    const rightLocal = WORLD_RIGHT.clone().applyAxisAngle(UP_AXIS, -worldYaw)
    const spriteYaw = Math.PI / 4 - worldYaw
    const placements = new Map<string, ReturnType<typeof billboardPlacement>>()
    for (const prop of propsList) {
      if (prop.x < 0 || prop.x >= cols || prop.y < 0 || prop.y >= rows) continue
      const top = columnTop(prop.x, prop.y)
      const visual = prop.assetId ? bundle.sprites.get(prop.assetId) : undefined
      if (visual) {
        let placement = placements.get(visual.assetId)
        if (!placement) {
          placement = billboardPlacement(toLayoutInput(visual, 0), PITCH_COS, contentWidthPxOf(visual))
          placements.set(visual.assetId, placement)
        }
        const sprite = new THREE.Mesh(visual.geometries[0], visual.material)
        sprite.userData = { cell: prop, visual }
        sprite.scale.set(placement.worldW, placement.worldH, 1)
        sprite.rotation.y = spriteYaw
        sprite.position
          .set(prop.x + 0.5 - cols / 2, top + 0.01, prop.y + 0.5 - rows / 2)
          .addScaledVector(rightLocal, placement.rightDx)
          .addScaledVector(UP_AXIS, placement.upDy)
        bundle.trees.add(sprite)
        continue
      }
      const tree = new THREE.Mesh(bundle.treeGeo, bundle.materials[2])
      tree.userData.cell = prop
      tree.position.set(prop.x + 0.5 - cols / 2, top + 0.02, prop.y + 0.5 - rows / 2)
      bundle.trees.add(tree)
    }
    // 离屏导出沿用独立网格，保持原有裁切和像素取样。
    if (interactive) return batchScenery(bundle.world, bundle.trees)
  }, [propsList, grid, blockLayout, hasGrid, rows, cols, columnTop, quadrant, spriteTick, assetSources, interactive])

  const drawBuilding = useCallback((
    bundle: SceneBundle,
    group: THREE.Group,
    building: BuildingView,
    materialFor: (material: THREE.Material) => THREE.Material = (material) => material,
  ) => {
    const width = Math.max(1, building.w)
    const depth = Math.max(1, building.h)
    let base = Infinity
    for (const [x, y] of canvasCells(building)) base = Math.min(base, columnTop(x, y))
    if (!Number.isFinite(base)) base = 0
    if (flatColor) {
      const style = flatBuildingStyle(building.assetId)
      const mat = materialFor(new THREE.MeshBasicMaterial({ color: style.color, vertexColors: true }))
      const box = new THREE.Mesh(bundle.bakedBox, mat)
      box.userData = { cell: building, flatBlock: true }
      box.scale.set(width - 0.06, style.height, depth - 0.06)
      box.position.set(building.x + width / 2 - cols / 2, base, building.y + depth / 2 - rows / 2)
      group.add(box)
      return
    }
    const visual = building.assetId ? bundle.sprites.get(building.assetId) : undefined
    if (visual?.model && building.instanceId === visual.assetId.replace(/^amber_/, "steps_") &&
        canvasCells(building).every(([x, y]) => columnTop(x, y) === base)) {
      const rotation = building.rotation ?? 0
      const [w, d] = visual.model.size
      const scale = rotation % 2 ? Math.min(width / d, depth / w) : Math.min(width / w, depth / d)
      for (const part of visual.model.parts) {
        const mesh = new THREE.Mesh(part.geometry, materialFor(part.material))
        mesh.userData = { cell: building, modelPart: true }
        mesh.rotation.y = -rotation * Math.PI / 2
        mesh.scale.setScalar(scale)
        mesh.position.set(building.x + width / 2 - cols / 2, base, building.y + depth / 2 - rows / 2)
        group.add(mesh)
      }
      return
    }
    if (visual && visual.frames === 4) {
      // 四朝向帧：quadrant 补偿旋转（对齐 Godot frame_for_direction）。
      const frame = frameForDirection(quadrant, building.rotation ?? 0)
      const buildingScale = building.scale ?? 1
      const render = {
        ...visual.render,
        scale: (visual.render?.scale ?? 1) * buildingScale,
        footprint: scaledBuildingFootprint(visual.render?.footprint ?? undefined, buildingScale),
      }
      const placement = billboardPlacement(toLayoutInput({ ...visual, render }, frame), PITCH_COS, contentWidthPxOf(visual))
      const anchor = new THREE.Vector3(
        building.x + width / 2 - cols / 2,
        base,
        building.y + depth / 2 - rows / 2,
      )
      const worldYaw = (quadrant * Math.PI) / 2
      const rightLocal = WORLD_RIGHT.clone().applyAxisAngle(UP_AXIS, -worldYaw)
      const viewLocal = WORLD_VIEW.clone().applyAxisAngle(UP_AXIS, -worldYaw)
      const center = anchor
        .clone()
        .addScaledVector(rightLocal, placement.rightDx)
        .addScaledVector(UP_AXIS, placement.upDy)
      // 船和桥水平投影到不同高度，避免直立船图穿过桥面。
      const horizontal = render.bridgeDeck || render.waterSurface
      const surfaceOffset = render.bridgeDeck ? DECK_RISE - 0.005 : 0.01
      const lift = horizontal ? (surfaceOffset - placement.upDy) / PITCH_SIN
        : depthLift(placement, visual.heightPx, anchor.y, center.y, PITCH_SIN)
      center.addScaledVector(viewLocal, lift)
      const sprite = new THREE.Mesh(visual.geometries[frame], materialFor(visual.material))
      sprite.userData = { cell: building, visual }
      sprite.scale.set(placement.worldW, placement.worldH, 1)
      sprite.rotation.y = Math.PI / 4 - worldYaw
      if (horizontal) {
        sprite.rotateX(-Math.PI / 2)
        sprite.scale.y *= PITCH_COS / PITCH_SIN
      }
      sprite.position.copy(center)
      group.add(sprite)
      return
    }
    const walls = new THREE.Mesh(bundle.bakedBox, materialFor(bundle.materials[3]))
    walls.userData.cell = building
    walls.scale.set(width - 0.08, 0.55, depth - 0.08)
    walls.position.set(building.x + width / 2 - cols / 2, base, building.y + depth / 2 - rows / 2)
    group.add(walls)
    const roof = new THREE.Mesh(bundle.roofGeo, materialFor(bundle.materials[4]))
    roof.userData.cell = building
    roof.scale.set((width / 2) * 1.12, 0.4, (depth / 2) * 1.12)
    roof.position.set(walls.position.x, base + 0.55, walls.position.z)
    group.add(roof)
  }, [cols, rows, columnTop, quadrant, flatColor])

  useEffect(() => {
    const bundle = bundleRef.current
    if (!bundle || !hasGrid) return
    clearBuildingHighlights(bundle)
    bundle.buildingsGroup.clear()
    for (const building of buildings) drawBuilding(bundle, bundle.buildingsGroup, building)
    syncBuildingHighlights(bundle)
    if (interactive) return batchScenery(bundle.world, bundle.buildingsGroup)
  }, [buildings, grid, blockLayout, hasGrid, drawBuilding, spriteTick, interactive])

  useEffect(() => {
    const bundle = bundleRef.current
    if (!bundle || !hasGrid) return
    bundle.selectedBuildingIds = selectedBuildingIds
    syncBuildingHighlights(bundle)
  }, [selectedBuildingIds, hasGrid])

  useEffect(() => {
    const bundle = bundleRef.current
    if (!bundle || !hasGrid) return
    const previewBuildings = buildingDragPreview ?? (buildingBrush && hovered ? [{ ...buildingBrush, ...hovered }] : [])
    if (!previewBuildings.length) return
    const preview = new THREE.Group()
    const materials: THREE.Material[] = []
    function ghostMaterial(material: THREE.Material) {
      const ghost = material.clone()
      ghost.transparent = true
      ghost.opacity = 0.45
      ghost.alphaTest *= ghost.opacity
      ghost.depthWrite = false
      materials.push(ghost)
      return ghost
    }
    for (const building of previewBuildings) {
      if (building.x + building.w <= cols && building.y + building.h <= rows) {
        drawBuilding(bundle, preview, building, ghostMaterial)
      }
    }
    if (!preview.children.length) return
    bundle.world.add(preview)
    return () => {
      bundle.world.remove(preview)
      for (const material of materials) material.dispose()
    }
  }, [buildingDragPreview, buildingBrush, hovered, grid, blockLayout, hasGrid, cols, rows, drawBuilding, spriteTick])

  // —— 单位头像 / 选中环 / 目标点标记 ——
  useEffect(() => {
    const bundle = bundleRef.current
    if (!bundle || !hasGrid) return
    bundle.unitsGroup.clear()
    const activeMaterials = new Set<string>()
    let ringPlaced = false
    for (const unit of units) {
      if (unit.x < 0 || unit.x >= cols || unit.y < 0 || unit.y >= rows) continue
      const image = portraits.get(unitKey(unit))
      const key = `${unit.side}:${unit.isBoss}:${image?.src ?? ""}`
      activeMaterials.add(key)
      let material = bundle.portraitMaterials.get(key)
      if (!material) {
        material = createPortraitMaterial(unit, image)
        bundle.portraitMaterials.set(key, material)
      }
      const portrait = new THREE.Sprite(material)
      portrait.center.set(0.5, 0)
      portrait.scale.setScalar(unit.isBoss ? 0.9 : 0.78)
      portrait.userData.cell = unit
      const onDeck = buildings.some(b => b.assetId && assetSources?.get(b.assetId)?.render?.bridgeDeck &&
        canvasCells(b).some(([x, y]) => x === unit.x && y === unit.y))
      const top = columnTop(unit.x, unit.y) + (onDeck ? DECK_RISE : 0)
      portrait.position.set(unit.x + 0.5 - cols / 2, top + 0.06, unit.y + 0.5 - rows / 2)
      bundle.unitsGroup.add(portrait)
      if (selection && selection.side === unit.side && selection.index === unit.index) {
        bundle.ring.position.set(portrait.position.x, top + 0.04, portrait.position.z)
        bundle.ring.scale.setScalar(unit.isBoss ? 1.25 : 1)
        bundle.ring.visible = true
        ringPlaced = true
      }
    }
    for (const [key, material] of bundle.portraitMaterials) {
      if (activeMaterials.has(key)) continue
      disposePortraitMaterial(material)
      bundle.portraitMaterials.delete(key)
    }
    if (!ringPlaced) bundle.ring.visible = false
    if (targetCell && targetCell[0] >= 0 && targetCell[0] < cols && targetCell[1] >= 0 && targetCell[1] < rows) {
      bundle.marker.position.set(
        targetCell[0] + 0.5 - cols / 2,
        columnTop(targetCell[0], targetCell[1]) + 0.6,
        targetCell[1] + 0.5 - rows / 2,
      )
      bundle.marker.visible = true
    } else {
      bundle.marker.visible = false
    }
  }, [units, portraits, selection, targetCell, buildings, assetSources, grid, blockLayout, hasGrid, rows, cols, columnTop])

  // 跟随物体重建后的实际位置，补偿不同朝向贴图的轴心和位置偏移。
  useEffect(() => {
    const bundle = bundleRef.current
    if (!bundle) return
    const { world, camera, panOffset, basePosition } = bundle
    const yaw = (quadrant * Math.PI) / 2
    const delta = yaw - world.rotation.y
    if (delta === 0) return
    const focus = rotationFocus.current
    rotationFocus.current = null
    world.rotation.y = yaw
    world.updateMatrixWorld(true)
    if (focus) {
      const subject = focus.subject
      const updatedSubject = subject?.group.children[subject.index]
      const destination = updatedSubject && updatedSubject.userData.cell === subject.cell
        ? updatedSubject.getWorldPosition(new THREE.Vector3())
        : focus.point.clone().applyAxisAngle(UP_AXIS, delta)
      const shift = destination.sub(focus.point)
      panOffset.add(shift)
      interactionRef.current.pan?.offset.add(shift)
      camera.position.copy(basePosition).add(panOffset)
      camera.lookAt(panOffset)
      camera.updateMatrixWorld(true)
    }
  }, [quadrant, hasGrid, preserveRotationCenter])
}
