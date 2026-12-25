import { useEffect, useRef, useState, type Dispatch, type RefObject, type SetStateAction } from "react"
import * as THREE from "three"
import { CAMERA_PITCH_3D as PITCH } from "../isoProjection.mjs"
import atlasLayout from "../terrain-atlas.json"
import atlasUrl from "../terrain-atlas.png"
import { configureTerrainAtlasTexture, createTerrainMaterial } from "../terrainMaterial"
import { createBakedBoxGeometry, fitMapCamera, YAW } from "./geometry"
import { canEdgePan } from "./edgePan.mjs"
import { clearBuildingHighlights, disposePortraitMaterial, disposeSpriteVisual } from "./entityVisuals"
import type { TerrainChunk } from "./terrainChunks"
import type { Map3DViewProps, SceneBundle, SceneRef } from "./types"

const EDGE_PAN_SPEED = 480

// 缩放范围（状态栏 zoomPct 百分比口径）：最小 70%，最大 1800%。
export const ZOOM_MIN = 0.7
export const ZOOM_MAX = 18

export function clampZoom(zoom: number) {
  return Math.min(ZOOM_MAX, Math.max(ZOOM_MIN, zoom))
}

interface SceneOptions {
  bundleRef: SceneRef
  containerRef: RefObject<HTMLDivElement | null>
  coordinateLayerRef: RefObject<HTMLDivElement | null>
  regionHandlesRef: RefObject<HTMLDivElement | null>
  gridRef: RefObject<Map3DViewProps["grid"]>
  topListRef: RefObject<ArrayLike<number>>
  edgePan: RefObject<THREE.Vector2>
  showCoordinates: boolean
  hasGrid: boolean
  fixedPreviewCamera: boolean
  applyMovementColors: (chunks?: TerrainChunk[]) => void
  setZoomPct: Dispatch<SetStateAction<number>>
  onPreviewCapture: Map3DViewProps["onPreviewCapture"]
  onRelease: (event: PointerEvent) => void
  onCancel: (event: PointerEvent) => void
}

export function useMap3DScene({
  bundleRef, containerRef, coordinateLayerRef, regionHandlesRef, gridRef, topListRef, edgePan,
  showCoordinates, hasGrid, fixedPreviewCamera, applyMovementColors, setZoomPct, onPreviewCapture, onRelease, onCancel,
}: SceneOptions) {
  const [webglFailed, setWebglFailed] = useState(false)
  const refit = useRef<() => void>(undefined)
  const rows = gridRef.current.length
  const cols = gridRef.current[0]?.length ?? 0
  const showCoordinatesRef = useRef(showCoordinates)
  showCoordinatesRef.current = showCoordinates

  // —— 场景装配（一次性；hasGrid 翻转时重建）——
  useEffect(() => {
    if (!hasGrid) return
    const container = containerRef.current
    if (!container) return
    const mount = container
    let renderer: THREE.WebGLRenderer
    try {
      renderer = new THREE.WebGLRenderer({ antialias: true })
    } catch (error) {
      console.error("WebGL 初始化失败", error)
      setWebglFailed(true)
      onPreviewCapture?.(new Error("无法创建 WebGL 上下文。"))
      return
    }
    renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2))

    const scene = new THREE.Scene()
    // 固定屏幕左上方的柔光，仅带法线的建筑使用受光材质。
    const keyLight = new THREE.DirectionalLight(0xffffff, 1.7)
    keyLight.position.set(-0.15, 1, 1)
    scene.add(new THREE.AmbientLight(0xffffff, 2.35), keyLight)
    scene.background = new THREE.Color("#2a2723")
    const camera = new THREE.OrthographicCamera(-20, 20, 15, -15, 1, 200)
    const pitchCos = Math.cos(PITCH)
    const basePosition = new THREE.Vector3(
      Math.sin(YAW) * pitchCos,
      Math.sin(PITCH),
      Math.cos(YAW) * pitchCos,
    )
    const panOffset = new THREE.Vector3()
    const world = new THREE.Group()
    scene.add(world)

    const bakedBox = createBakedBoxGeometry()
    const treeGeo = new THREE.ConeGeometry(0.26, 0.6, 6)
    treeGeo.translate(0, 0.3, 0)
    const roofGeo = new THREE.ConeGeometry(1, 1, 4)
    roofGeo.rotateY(Math.PI / 4)
    roofGeo.translate(0, 0.5, 0)

    const terrainOverrides = { texture: { value: null as THREE.Texture | null }, size: { value: new THREE.Vector2(1, 1) } }
    const terrainMaterial = createTerrainMaterial(atlasLayout, terrainOverrides)
    const overlayMaterial = new THREE.MeshBasicMaterial({
      color: 0xffffff,
      transparent: true,
      opacity: 0.34,
      depthWrite: false,
      side: THREE.DoubleSide,
    })
    const treeMaterial = new THREE.MeshBasicMaterial({ color: "#3f7a44" })
    const wallMaterial = new THREE.MeshBasicMaterial({ vertexColors: true, color: "#b09070" })
    const roofMaterial = new THREE.MeshBasicMaterial({ color: "#7c563f" })
    const ringMaterial = new THREE.MeshBasicMaterial({ color: "#f5f2e8" })
    const markerMaterial = new THREE.MeshBasicMaterial({ color: "#e0b13c" })
    const hoverMaterial = new THREE.LineBasicMaterial({ color: "#f5f2e8" })
    const regionMaterial = new THREE.LineBasicMaterial({ color: "#67e8f9", depthTest: false, depthWrite: false })

    const trees = new THREE.Group()
    const buildingsGroup = new THREE.Group()
    const buildingHighlightGroup = new THREE.Group()
    const unitsGroup = new THREE.Group()
    world.add(trees, buildingsGroup, buildingHighlightGroup, unitsGroup)

    const ringGeo = new THREE.TorusGeometry(0.34, 0.04, 8, 32)
    ringGeo.rotateX(Math.PI / 2)
    const ring = new THREE.Mesh(ringGeo, ringMaterial)
    ring.visible = false
    world.add(ring)

    const marker = new THREE.Mesh(new THREE.OctahedronGeometry(0.18), markerMaterial)
    marker.visible = false
    world.add(marker)

    const hoverGeo = new THREE.EdgesGeometry(new THREE.BoxGeometry(0.98, 0.18, 0.98))
    const hoverBox = new THREE.LineSegments(hoverGeo, hoverMaterial)
    hoverBox.visible = false
    world.add(hoverBox)

    const regionGeometry = new THREE.BoxGeometry(1, 1, 1)
    const regionEdges = new THREE.EdgesGeometry(regionGeometry)
    regionGeometry.dispose()
    const regionBox = new THREE.LineSegments(regionEdges, regionMaterial)
    regionBox.visible = false
    regionBox.renderOrder = 4
    world.add(regionBox)

    const bundle: SceneBundle = {
      needsRender: true,
      renderer,
      scene,
      camera,
      world,
      terrain: null,
      terrainMaterial,
      terrainOverrides,
      terrainOverrideSlots: new Map(),
      overlay: null,
      overlayCapacity: 0,
      trees,
      buildingsGroup,
      buildingHighlightGroup,
      buildingHighlights: new Map(),
      selectedBuildingIds: undefined,
      hoveredBuilding: null,
      unitsGroup,
      portraitMaterials: new Map(),
      ring,
      marker,
      hoverBox,
      regionBox,
      raycaster: new THREE.Raycaster(),
      bakedBox,
      treeGeo,
      roofGeo,
      materials: [
        terrainMaterial,
        overlayMaterial,
        treeMaterial,
        wallMaterial,
        roofMaterial,
        ringMaterial,
        markerMaterial,
        hoverMaterial,
        regionMaterial,
      ],
      basePosition,
      panOffset,
      sprites: new Map(),
    }
    bundleRef.current = bundle
    let disposed = false
    const atlasTexture = new THREE.TextureLoader().load(atlasUrl, (texture) => {
      if (disposed) return
      const image = texture.image as HTMLImageElement
      if (image.width !== atlasLayout.tileSize * atlasLayout.columns ||
          image.height !== atlasLayout.tileSize * atlasLayout.terrainIds.length) return
      configureTerrainAtlasTexture(texture)
      terrainMaterial.map = texture
      terrainMaterial.needsUpdate = true
      applyMovementColors()
    }, undefined, () => onPreviewCapture?.(new Error("无法加载内置地形图集。")))

    function applyCameraTransform() {
      bundle.needsRender = true
      camera.position.copy(basePosition).add(panOffset)
      camera.lookAt(panOffset)
      camera.updateProjectionMatrix()
    }

    function fitCamera() {
      const localGrid = gridRef.current
      const gridRows = localGrid.length
      const gridCols = gridRows > 0 ? localGrid[0].length : 0
      const width = mount.clientWidth || 640
      const height = mount.clientHeight || 420
      fitMapCamera(camera, basePosition, gridRows, gridCols, width / Math.max(height, 1), fixedPreviewCamera)
      renderer.setSize(width, height)
      lastZoom = 0
      applyCameraTransform()
    }

    refit.current = fitCamera
    const resizeObserver = new ResizeObserver(() => {
      edgePan.current.set(0, 0)
      fitCamera()
    })
    resizeObserver.observe(mount)

    renderer.domElement.style.touchAction = "none"
    renderer.domElement.style.display = "block"
    mount.appendChild(renderer.domElement)

    function onWheel(event: WheelEvent) {
      event.preventDefault()
      const factor = event.deltaY < 0 ? 1.12 : 1 / 1.12
      const zoom = clampZoom(camera.zoom * factor)
      if (zoom === camera.zoom) return
      camera.zoom = zoom
      applyCameraTransform()
      setZoomPct(Math.round(camera.zoom * 100))
    }
    mount.addEventListener("wheel", onWheel, { passive: false })
    window.addEventListener("pointerup", onRelease)
    window.addEventListener("pointercancel", onCancel)

    let frame = 0
    let lastFrameTime = performance.now()
    const lastPosition = new THREE.Vector3()
    let lastZoom = 0, lastYaw = 0
    let lastCoordinateTops: ArrayLike<number> | null = null
    const coordinatePoint = new THREE.Vector3()
    const cornerPoint = new THREE.Vector3()
    const cameraRight = new THREE.Vector3()
    const cameraUp = new THREE.Vector3()
    function loop(now: number) {
      frame = requestAnimationFrame(loop)
      const elapsed = Math.min((now - lastFrameTime) / 1000, 0.05)
      lastFrameTime = now
      const direction = edgePan.current
      if (direction.lengthSq() > 0 && !canEdgePan(bundle)) direction.set(0, 0)
      if (direction.lengthSq() > 0) {
        const worldPerPixel = (camera.right - camera.left) / (camera.zoom * Math.max(mount.clientWidth, 1))
        const distance = EDGE_PAN_SPEED * elapsed * worldPerPixel
        cameraRight.setFromMatrixColumn(camera.matrix, 0)
        cameraUp.setFromMatrixColumn(camera.matrix, 1)
        panOffset.addScaledVector(cameraRight, direction.x * distance)
        panOffset.addScaledVector(cameraUp, -direction.y * distance)
        applyCameraTransform()
      }
      if (!bundle.needsRender && !marker.visible) return
      bundle.needsRender = bundle.terrain?.loadVisible(camera, applyMovementColors) ?? false
      // 首批立即显示。静止加载时合并中间帧，相机移动和最后一批及时绘制。
      const viewChanged = camera.position.distanceToSquared(lastPosition) >= 1e-12 ||
        camera.zoom !== lastZoom || world.rotation.y !== lastYaw
      if (bundle.needsRender && direction.lengthSq() === 0 && !viewChanged) return
      lastPosition.copy(camera.position)
      lastZoom = camera.zoom
      lastYaw = world.rotation.y
      marker.rotation.y += 0.02
      const handles = regionHandlesRef.current
      // 目标点动画或高亮变化不影响边缘坐标，避免每帧重排全部标签。
      const coordinateLayer = coordinateLayerRef.current
      const tops = showCoordinatesRef.current && coordinateLayer ? topListRef.current : null
      const projectLabels = tops && (viewChanged || tops !== lastCoordinateTops)
      lastCoordinateTops = tops
      if ((regionBox.visible && handles) || projectLabels) {
        world.updateWorldMatrix(true, false)
        camera.updateWorldMatrix(true, false)
      }
      if (regionBox.visible && handles) {
        const width = mount.clientWidth
        const height = mount.clientHeight
        for (const button of handles.children) {
          if (!(button instanceof HTMLButtonElement)) continue
          const { cornerX, cornerY } = button.dataset
          cornerPoint.set(
            regionBox.position.x + Number(cornerX) * regionBox.scale.x / 2,
            regionBox.position.y + regionBox.scale.y / 2,
            regionBox.position.z + Number(cornerY) * regionBox.scale.z / 2,
          ).applyMatrix4(world.matrixWorld).project(camera)
          button.style.left = `${(cornerPoint.x + 1) * width / 2}px`
          button.style.top = `${(1 - cornerPoint.y) * height / 2}px`
          button.style.visibility = "visible"
        }
      }
      if (projectLabels && coordinateLayer) {
        const canvasWidth = mount.clientWidth
        const canvasHeight = mount.clientHeight
        const currentGrid = gridRef.current
        const gridRows = currentGrid.length
        const gridCols = gridRows > 0 ? currentGrid[0].length : 0
        const projectedByEdge = new Map<string, Array<{ index: number; element: HTMLElement; x: number; y: number }>>()
        const outside: HTMLElement[] = []
        for (const element of coordinateLayer.children) {
          if (!(element instanceof HTMLElement)) continue
          const index = Number(element.dataset.index)
          const axis = element.dataset.axis
          const edge = element.dataset.edge
          if (!Number.isInteger(index) || (axis !== "x" && axis !== "y") || !edge) continue

          let edgeKey: string
          if (axis === "x") {
            const farEdge = edge === "far"
            const row = farEdge ? gridRows - 1 : 0
            const z = farEdge ? gridRows / 2 + 0.65 : -gridRows / 2 - 0.65
            coordinatePoint.set(index + 0.5 - gridCols / 2, topListRef.current[row * gridCols + index] ?? 0, z)
            edgeKey = `x-${edge}`
          } else {
            const farEdge = edge === "far"
            const col = farEdge ? gridCols - 1 : 0
            const x = farEdge ? gridCols / 2 + 0.65 : -gridCols / 2 - 0.65
            coordinatePoint.set(x, topListRef.current[index * gridCols + col] ?? 0, index + 0.5 - gridRows / 2)
            edgeKey = `y-${edge}`
          }

          coordinatePoint.applyMatrix4(world.matrixWorld).project(camera)
          const visible = Math.abs(coordinatePoint.z) <= 1 &&
            Math.abs(coordinatePoint.x) <= 1 + 48 / canvasWidth && Math.abs(coordinatePoint.y) <= 1 + 24 / canvasHeight
          if (visible) {
            const x = ((coordinatePoint.x + 1) / 2) * canvasWidth
            const y = ((1 - coordinatePoint.y) / 2) * canvasHeight
            const entries = projectedByEdge.get(edgeKey) ?? []
            entries.push({ index, element, x, y })
            projectedByEdge.set(edgeKey, entries)
          } else outside.push(element)
        }
        // DOM 顺序已按边和序号排列。先读尺寸再统一写样式，隐藏时保留可测量宽度。
        for (const entries of projectedByEdge.values()) {
          const widestLabel = entries.reduce((width, entry) => Math.max(width, entry.element.offsetWidth), 0)
          const minSpacing = Math.max(20, widestLabel + 4)
          const crowded = entries.some((entry, index) => {
            const next = entries[index + 1]
            return next !== undefined && next.index === entry.index + 1 && Math.hypot(next.x - entry.x, next.y - entry.y) < minSpacing
          })
          if (crowded) {
            for (const entry of entries) outside.push(entry.element)
            entries.length = 0
          }
        }
        for (const element of outside) element.style.visibility = "hidden"
        for (const entries of projectedByEdge.values()) {
          for (const { element, x, y } of entries) {
            element.style.visibility = "visible"
            element.style.left = `${x}px`
            element.style.top = `${y}px`
          }
        }
      }
      renderer.render(scene, camera)
    }
    // 离屏预览由 capture 在素材就绪后绘制一次，避免加载时反复提交整图。
    if (!onPreviewCapture) frame = requestAnimationFrame(loop)

    return () => {
      refit.current = undefined
      cancelAnimationFrame(frame)
      resizeObserver.disconnect()
      mount.removeEventListener("wheel", onWheel)
      window.removeEventListener("pointerup", onRelease)
      window.removeEventListener("pointercancel", onCancel)
      disposed = true
      atlasTexture?.dispose()
      terrainOverrides.texture.value?.dispose()
      bundle.terrain?.dispose()
      if (bundle.overlay) {
        world.remove(bundle.overlay)
        bundle.overlay.geometry.dispose()
        bundle.overlay.dispose()
      }
      for (const material of bundle.materials) material.dispose()
      clearBuildingHighlights(bundle)
      for (const material of bundle.portraitMaterials.values()) disposePortraitMaterial(material)
      for (const visual of bundle.sprites.values()) disposeSpriteVisual(visual)
      bundle.sprites.clear()
      for (const geometry of [bakedBox, treeGeo, roofGeo, ringGeo, hoverGeo, regionEdges, marker.geometry]) {
        geometry.dispose()
      }
      renderer.dispose()
      if (renderer.domElement.parentElement === mount) mount.removeChild(renderer.domElement)
      bundleRef.current = null
    }
    // hasGrid 翻转时整体重建（挂载/卸载语义；grid 内容变化由地形 effect 处理）。
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [hasGrid])

  // 原地调整地图尺寸时容器可能没变，ResizeObserver 不会触发。
  useEffect(() => { refit.current?.() }, [rows, cols])

  // 编辑器状态更新会改变地形、实体或覆盖层。静止时跳过重复绘制。
  useEffect(() => {
    if (bundleRef.current) bundleRef.current.needsRender = true
  })

  return webglFailed
}
