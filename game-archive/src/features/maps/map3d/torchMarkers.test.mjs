import assert from "node:assert/strict"
import test from "node:test"
import { Group, Texture, Matrix4, Vector3 } from "three"
import { readMapTorches, setMapTorch, lightPreset, LIGHT_STYLES, DEFAULT_TORCH_LIGHT } from "../torchBrush.mjs"
import { createTorchMarkers } from "./torchMarkers.mjs"

test("火把标记位于对应地形柱顶，不因亮度为零而消失，移除后清理对象", () => {
  const doc = setMapTorch({}, 1, 0, { ...DEFAULT_TORCH_LIGHT, light_energy: 0 })
  const torches = [...readMapTorches(doc), { x: -1, y: 1 }, { x: 1, y: 1 }]
  const markers = createTorchMarkers(torches, 2, 2, [0, 2, 0, NaN])
  assert.ok(markers)
  const world = new Group()
  world.add(markers.group)
  for (const [index, mesh] of markers.group.children.entries()) {
    assert.equal(mesh.count, 1)
    const matrix = new Matrix4()
    mesh.getMatrixAt(0, matrix)
    const position = new Vector3().setFromMatrixPosition(matrix)
    assert.equal(position.x, 0.5)
    assert.equal(position.z, -0.5)
    assert.ok(Math.abs(position.y - (index === 0 ? 2.18 : 2.46)) < 1e-6)
  }
  markers.dispose()
  assert.equal(world.children.length, 0)
  assert.equal(createTorchMarkers(readMapTorches(setMapTorch(doc, 1, 0, null)), 2, 2, [0, 2, 0, 0]), null)
})

test("九款灯具保存再载入后按图集帧预览，三档照明逐级增强", () => {
  let doc = {}
  for (let i = 1; i <= 9; i++) doc = setMapTorch(doc, i - 1, 0, lightPreset(i))
  const lamps = readMapTorches(JSON.parse(JSON.stringify(doc)))
  assert.equal(LIGHT_STYLES.length, 10)
  assert.deepEqual(lamps.map(lamp => lamp.light_energy), [0.8, 0.8, 0.8, 1.8, 1.8, 1.8, 3.2, 3.2, 3.2])
  const markers = createTorchMarkers(lamps, 9, 1, Array(9).fill(2), () => new Texture())
  assert.equal(markers.group.children.length, 9)
  for (const [i, sprite] of markers.group.children.entries()) {
    assert.equal(sprite.material.map.offset.x, (i + 1) / 10)
    assert.equal(sprite.position.y, 2)
  }
  markers.dispose()
})
