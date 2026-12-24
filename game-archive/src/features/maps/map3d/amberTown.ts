import * as THREE from "three"

// 直接使用 内置档案的模型。仅在贴图和实例匹配时替换，旧包仍可使用四向图。
const models = import.meta.glob<string>("../../../../game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/content/buildings/amber_*/model.glb", {
  query: "?url", import: "default", eager: true,
})
type Part = THREE.Mesh<THREE.BufferGeometry, THREE.MeshBasicMaterial>
export interface AmberModel {
  parts: Part[]
  size: [number, number]
}

export function disposeModel(model: AmberModel) {
  for (const { geometry, material } of model.parts) {
    geometry.dispose()
    material.map?.dispose()
    material.dispose()
  }
}

export async function loadAmberModel(assetId: string, sha?: string): Promise<AmberModel | undefined> {
  const url = models[`../../../../game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/content/buildings/${assetId}/model.glb`]
  if (!url || !sha) return
  const { GLTFLoader } = await import("three/examples/jsm/loaders/GLTFLoader.js")
  const gltf = await new GLTFLoader().loadAsync(url)
  const meta = gltf.parser.json.meshes[0].extras
  const parts: Part[] = []
  gltf.scene.traverse((node) => {
    if (node instanceof THREE.Mesh) parts.push(node as Part)
  })
  const model = { parts, size: meta.params.size }
  if (meta.assetId !== assetId || meta.sheetSha256 !== sha || !parts.length) {
    disposeModel(model)
    return
  }
  return model
}
