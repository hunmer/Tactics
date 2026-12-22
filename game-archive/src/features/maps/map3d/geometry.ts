import * as THREE from "three"
import { BLOCK_LAYOUT_MAX_Z } from "../../../../shared/battlefield.mjs"
import { CAMERA_PITCH_3D as PITCH, LEVEL_HEIGHT_3D } from "../isoProjection.mjs"

export const YAW = Math.PI / 4
export const PITCH_COS = Math.cos(PITCH)
export const PITCH_SIN = Math.sin(PITCH)
export const UP_AXIS = new THREE.Vector3(0, 1, 0)

export function fitMapCamera(
  camera: THREE.OrthographicCamera, basePosition: THREE.Vector3,
  rows: number, cols: number, aspect: number, fixedPreview: boolean,
) {
  const diag = Math.max(cols + rows, 6)
  const heightMargin = (BLOCK_LAYOUT_MAX_Z + 2) * LEVEL_HEIGHT_3D
  // 正交投影中距离只影响裁剪。给旋转、聚焦到对角及最高地形留出整张图的深度。
  const depth = diag + heightMargin
  basePosition.setLength(Math.max(60, depth))
  camera.far = basePosition.length() + depth
  const halfH = Math.max(
    diag * 0.27 + 3.5,
    diag * 0.42 / aspect,
    fixedPreview ? diag / (2 * Math.SQRT2) * PITCH_SIN + heightMargin * PITCH_COS : 0,
  )
  camera.left = -halfH * aspect
  camera.right = halfH * aspect
  camera.top = halfH
  camera.bottom = -halfH
}

export function cellKeyOf(x: number, y: number): string {
  return `${x},${y}`
}

/** 烘焙面色的单位盒（几何底部在 y=0）：顶面 1.0、+X 0.72、+Z 0.58，其余 0.5。 */
export function createBakedBoxGeometry(): THREE.BoxGeometry {
  const geometry = new THREE.BoxGeometry(1, 1, 1)
  geometry.translate(0, 0.5, 0)
  const faceShade = [0.72, 0.72, 1.0, 0.5, 0.58, 0.58]
  const colors = new Float32Array(geometry.attributes.position.count * 3)
  for (let face = 0; face < 6; face += 1) {
    const shade = faceShade[face]
    for (let vertex = 0; vertex < 4; vertex += 1) {
      const index = (face * 4 + vertex) * 3
      colors[index] = shade
      colors[index + 1] = shade
      colors[index + 2] = shade
    }
  }
  geometry.setAttribute("color", new THREE.BufferAttribute(colors, 3))
  return geometry
}

export function dragProjection(rotation: number, pixelsPerUnit: number) {
  const cos = Math.cos(rotation - YAW) * pixelsPerUnit
  const sin = Math.sin(rotation - YAW) * pixelsPerUnit
  return {
    xAxis: { x: cos, y: -sin * PITCH_SIN },
    depthAxis: { x: sin, y: cos * PITCH_SIN },
    pixelsPerLevel: pixelsPerUnit * LEVEL_HEIGHT_3D * PITCH_COS,
  }
}
