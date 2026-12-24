import { useEffect, useMemo, useRef, type RefObject } from "react"
import * as THREE from "three"
import { LEVEL_HEIGHT_3D as LEVEL } from "../isoProjection.mjs"
import { brushRect, type Rect } from "../regionOps.mjs"
import { projectShapePreset } from "../shapePresets.mjs"
import type { Cell, GridDimensions, Map3DViewProps, SceneRef } from "./types"

export function useMap3DRegionBox(
  bundleRef: SceneRef,
  { regionRect, regionResize, cols, rows, hasGrid }: GridDimensions & Pick<Map3DViewProps, "regionRect" | "regionResize">,
) {
  const regionLow = regionResize?.low
  const regionHigh = regionResize?.high
  useEffect(() => {
    const box = bundleRef.current?.regionBox
    if (!box) return
    box.visible = Boolean(regionRect && regionLow !== undefined && regionHigh !== undefined)
    if (!regionRect || regionLow === undefined || regionHigh === undefined) return
    box.position.set(
      regionRect.x + regionRect.width / 2 - cols / 2,
      (regionLow + regionHigh) * LEVEL / 2 + 0.04,
      regionRect.y + regionRect.height / 2 - rows / 2,
    )
    box.scale.set(regionRect.width, (regionHigh - regionLow) * LEVEL, regionRect.height)
  }, [regionRect, regionLow, regionHigh, cols, rows, hasGrid])

}

export function useMap3DShapePresetPreview(
  bundleRef: SceneRef,
  topListRef: RefObject<ArrayLike<number>>,
  { hovered, shapePresetPreview, grid, blockLayout, hasGrid, cols, rows }: GridDimensions &
    Pick<Map3DViewProps, "shapePresetPreview" | "grid" | "blockLayout"> & { hovered: Cell | null },
) {
  const meshRef = useRef<THREE.InstancedMesh | null>(null)
  useEffect(() => {
    const world = bundleRef.current?.world
    if (!world || !hasGrid || !shapePresetPreview) return
    const { field, water } = shapePresetPreview
    const geometry = new THREE.BoxGeometry(0.94, 1, 0.94)
    const material = new THREE.MeshBasicMaterial({ color: water ? "#38bdf8" : "#5eead4", opacity: 0.45, transparent: true, depthWrite: false })
    const mesh = new THREE.InstancedMesh(geometry, material, field.length * field[0].length)
    mesh.count = 0
    mesh.frustumCulled = false
    mesh.renderOrder = 2
    mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage)
    world.add(mesh)
    meshRef.current = mesh
    return () => {
      meshRef.current = null
      world.remove(mesh)
      mesh.dispose()
      geometry.dispose()
      material.dispose()
    }
  }, [bundleRef, hasGrid, shapePresetPreview])

  useEffect(() => {
    const mesh = meshRef.current
    if (!mesh || !shapePresetPreview) return
    mesh.count = 0
    if (!hovered) return
    const { cells } = projectShapePreset(shapePresetPreview.field, hovered, grid, blockLayout)
    const dummy = new THREE.Object3D()
    for (const [index, { x, y, z }] of cells.entries()) {
      const surface = topListRef.current[y * cols + x]
      const target = (z - (shapePresetPreview.water ? 0.5 : 0)) * LEVEL
      // 下沉目标在原地表以下，用贴近地表的色块标记挖切范围。
      const height = Math.max(0.04, target - surface)
      dummy.position.set(x + 0.5 - cols / 2, surface + height / 2 + 0.02, y + 0.5 - rows / 2)
      dummy.scale.y = height
      dummy.updateMatrix()
      mesh.setMatrixAt(index, dummy.matrix)
    }
    mesh.count = cells.length
    mesh.instanceMatrix.needsUpdate = true
  }, [hovered, shapePresetPreview, grid, blockLayout, cols, rows, topListRef])
}

type OverlayOptions = GridDimensions & Pick<Map3DViewProps, "strokeKeys" | "selectedSceneryCells" | "bandRect" | "regionRect" |
  "pasteRect" | "buildingMoveFootprint" | "grid" | "blockLayout"> & Required<Pick<Map3DViewProps, "plantBrush" | "brushPreviewSize">> & {
  hovered: Cell | null
  buildingBrush: Map3DViewProps["buildingBrush"]
}

export function useMap3DOverlays(
  bundleRef: SceneRef,
  topListRef: RefObject<ArrayLike<number>>,
  { hovered, buildingBrush, plantBrush, brushPreviewSize, strokeKeys, selectedSceneryCells, bandRect, regionRect, pasteRect, buildingMoveFootprint, grid, blockLayout,
    hasGrid, rows, cols }: OverlayOptions,
) {
  const previewRect = useMemo(() => {
    if (!hovered || buildingBrush?.offsets || (!buildingBrush && !plantBrush)) return null
    const width = buildingBrush?.w ?? 1
    const height = buildingBrush?.h ?? 1
    if (hovered.x + width > cols || hovered.y + height > rows) return null
    return { ...hovered, width, height }
  }, [hovered, buildingBrush, plantBrush, cols, rows])
  const footprintOrigin = buildingBrush?.offsets ? hovered : null

  const brushPreview = useMemo(() => hovered && brushPreviewSize > 1
    ? brushRect(hovered.x, hovered.y, brushPreviewSize)
    : null, [hovered, brushPreviewSize])

  // —— 覆盖层（笔刷/框选/区域/粘贴/预览）——
  useEffect(() => {
    const bundle = bundleRef.current
    if (!bundle || !hasGrid) return
    const entries = new Map<number, string>()
    function add(x: number, y: number, color: string) {
      if (y < 0 || y >= rows || x < 0 || x >= cols) return
      const index = y * cols + x
      if (!entries.has(index)) entries.set(index, color)
    }
    const push = (rect: Rect | null | undefined, color: string) => {
      if (!rect) return
      for (let y = rect.y; y < rect.y + rect.height; y += 1) {
        for (let x = rect.x; x < rect.x + rect.width; x += 1) {
          add(x, y, color)
        }
      }
    }
    const pushKeys = (keys: Iterable<string> | null | undefined, color: string) => {
      for (const key of keys ?? []) {
        const [x, y] = key.split(",").map(Number)
        if (Number.isInteger(x) && Number.isInteger(y)) add(x, y, color)
      }
    }
    pushKeys(buildingMoveFootprint?.cells, buildingMoveFootprint?.valid === false ? "#a32b37" : "#057a55")
    pushKeys(selectedSceneryCells, "#0891b2")
    pushKeys(strokeKeys, "#3b5b8c")
    push(bandRect, "#3b5b8c")
    push(brushPreview, "#f5f2e8")
    push(regionRect, "#3b5b8c")
    push(pasteRect?.rect, pasteRect?.valid === false ? "#a32b37" : "#057a55")
    if (footprintOrigin && buildingBrush?.offsets) {
      for (const [x, y] of buildingBrush.offsets) add(footprintOrigin.x + x, footprintOrigin.y + y, "#10b981")
    } else push(previewRect, "#10b981")

    if (!entries.size) {
      if (bundle.overlay) bundle.overlay.visible = false
      return
    }
    // 容量按实际选区增长。大框选切回小笔刷后也只上传有效实例。
    if (!bundle.overlay || bundle.overlayCapacity < entries.size) {
      const quad = bundle.overlay?.geometry ?? new THREE.PlaneGeometry(0.92, 0.92).rotateX(-Math.PI / 2)
      bundle.overlay?.removeFromParent()
      bundle.overlay?.dispose()
      bundle.overlayCapacity = Math.min(rows * cols, Math.max(16, THREE.MathUtils.ceilPowerOfTwo(entries.size)))
      const mesh = new THREE.InstancedMesh(quad, bundle.materials[1], bundle.overlayCapacity)
      mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage)
      mesh.frustumCulled = false
      mesh.renderOrder = 1
      bundle.overlay = mesh
      bundle.world.add(mesh)
    }
    const overlay = bundle.overlay
    overlay.visible = true
    overlay.count = 0
    const matrix = new THREE.Matrix4()
    const color = new THREE.Color()
    let lastTint: string | undefined
    for (const [cell, tint] of entries) {
      if (lastTint !== tint) color.set(tint)
      lastTint = tint
      matrix.setPosition(cell % cols + 0.5 - cols / 2, topListRef.current[cell] + 0.02, Math.floor(cell / cols) + 0.5 - rows / 2)
      overlay.setMatrixAt(overlay.count, matrix)
      overlay.setColorAt(overlay.count++, color)
    }
    for (const attribute of [overlay.instanceMatrix, overlay.instanceColor!]) {
      attribute.clearUpdateRanges()
      attribute.addUpdateRange(0, overlay.count * attribute.itemSize)
      attribute.needsUpdate = true
    }
  }, [buildingBrush, footprintOrigin, strokeKeys, selectedSceneryCells, bandRect, regionRect, pasteRect, buildingMoveFootprint, previewRect, brushPreview, grid, blockLayout, hasGrid, rows, cols])
}

// 选中地基按真实柱顶投影。比建筑描边晚绘制，避免立面挡住脚下格子。
export function useSelectedFootprint(
  bundleRef: SceneRef,
  topListRef: RefObject<ArrayLike<number>>,
  cells: [number, number][],
  { cols, rows, grid, blockLayout, hasGrid }: GridDimensions & Pick<Map3DViewProps, "grid" | "blockLayout">,
) {
  useEffect(() => {
    const bundle = bundleRef.current
    if (!bundle || !hasGrid || !cells.length) return
    const tile = new THREE.PlaneGeometry(0.94, 0.94).rotateX(-Math.PI / 2)
    const material = new THREE.MeshBasicMaterial({
      color: "#06e3ce", transparent: true, opacity: 0.55, depthWrite: false, depthTest: false,
    })
    const mesh = new THREE.InstancedMesh(tile, material, cells.length)
    const matrix = new THREE.Matrix4()
    mesh.renderOrder = 12
    mesh.raycast = () => {}
    mesh.count = 0
    for (const [x, y] of cells) {
      if (x < 0 || y < 0 || x >= cols || y >= rows) continue
      mesh.setMatrixAt(mesh.count++, matrix.makeTranslation(
        x + 0.5 - cols / 2, topListRef.current[y * cols + x] + 0.025, y + 0.5 - rows / 2,
      ))
    }
    bundle.world.add(mesh)
    return () => {
      bundle.world.remove(mesh)
      mesh.dispose()
      tile.dispose()
      material.dispose()
    }
  }, [bundleRef, topListRef, cells, cols, rows, grid, blockLayout, hasGrid])
}
