import assert from "node:assert/strict"
import test from "node:test"
import { fileURLToPath } from "node:url"
import { createServer } from "vite"
import { Group, Mesh, MeshBasicMaterial, PlaneGeometry, Raycaster, Vector3 } from "three"

const root = fileURLToPath(new URL("../../../../", import.meta.url))
const vite = await createServer({
  root, configFile: false, resolve: { alias: { "@": root + "src" } },
  server: { middlewareMode: true, watch: null, hmr: false, ws: false },
  optimizeDeps: { noDiscovery: true },
})
const { batchScenery, updateBuildingHover, visibleSceneryHit } = await vite
  .ssrLoadModule("/src/features/maps/map3d/entityVisuals.ts").finally(() => vite.close())

test("同帧建筑合批后仍可逐栋拾取和高亮，高亮不序列化贴图数据", t => {
  const world = new Group()
  const buildingsGroup = new Group()
  const bundle = {
    buildingsGroup, buildingHighlightGroup: new Group(), buildingHighlights: new Map(), hoveredBuilding: null,
  }
  world.add(buildingsGroup, bundle.buildingHighlightGroup)
  const geometry = new PlaneGeometry()
  const material = new MeshBasicMaterial()
  const visual = {
    widthPx: 2, heightPx: 1, alpha: new Uint8Array([0, 255]),
    toJSON() { assert.fail("高亮不应深拷贝 visual") },
  }
  for (const x of [0, 2]) {
    const mesh = new Mesh(geometry, material)
    mesh.position.x = x
    mesh.userData = { cell: { instanceId: String(x) }, visual }
    buildingsGroup.add(mesh)
  }
  const dispose = batchScenery(world, buildingsGroup)
  t.after(() => { geometry.dispose(); material.dispose() })
  world.updateMatrixWorld(true)
  assert.equal(world.children.filter(node => node.isInstancedMesh).length, 1)
  assert.ok(buildingsGroup.children.every(mesh => !mesh.visible))
  function hit(x) {
    const ray = new Raycaster(new Vector3(x, 0, 1), new Vector3(0, 0, -1))
    return ray.intersectObjects(buildingsGroup.children).find(visibleSceneryHit)?.object
  }
  assert.equal(hit(1.75), undefined)
  const source = hit(2.25)
  assert.equal(source, buildingsGroup.children[1])
  updateBuildingHover(bundle, source.userData.cell)
  const highlight = bundle.buildingHighlights.get(source)
  assert.equal(highlight.geometry, geometry)
  assert.notEqual(highlight.material, material)
  assert.equal(highlight.visible, true)
  assert.deepEqual(highlight.position, source.position)
  updateBuildingHover(bundle, null)
  assert.equal(bundle.buildingHighlights.size, 0)
  dispose()
  assert.ok(!world.children.some(node => node.isInstancedMesh))
})
