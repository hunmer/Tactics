import mounted from "../game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/content/weapons/mounted.json" with { type: "json" }
import test from "node:test"
import assert from "node:assert/strict"
import { bake, validateWeapon } from "./weapon.mjs"

const start = { x: 22, y: 45, rot: 175, scale: 0.8, flipX: false, flipY: false, visible: true, zOrder: "front" }
const end = { ...start, x: 42, rot: -175, zOrder: "behind" }
const track = bake({ interp: "linear", keyframes: { 2: start, 12: end }, masks: { 2: [[22, 45]] } })

test("握点插值走最短角度，两端持帧，遮挡层只在关键帧切换", () => {
  const frames = track.bakedFrames
  assert.equal(frames.length, 16)
  assert.deepEqual(frames[0], start)
  assert.deepEqual(frames[7], { ...start, x: 32, rot: 180 })
  assert.deepEqual(frames[15], end)
  assert.deepEqual(bake({ ...track, interp: "step" }).bakedFrames[11], start)
})

test("武器校验拒绝缺失的默认轨迹、无效缩放和越界遮罩", () => {
  const weapon = { pivot: [5.5, 24], action: "swing", tracks: { swing: track } }
  assert.equal(validateWeapon(weapon), null)
  assert.equal(validateWeapon({ ...weapon, action: "missing" }).path, "weapon.action")
  for (const patch of [{ masks: { 16: [] } }, { masks: { 0: [[-1, 0]] } }, { bakedFrames: [] },
    { keyframes: { 1: { ...start, scale: 0 } } }]) {
    assert.equal(validateWeapon({ ...weapon, tracks: { swing: { ...track, ...patch } } }).path, "weapon.tracks.swing")
  }
})

test("声画绑定允许静音，拒绝未知素材、越界帧和无效音量", () => {
  const weapon = { pivot: [6, 26], action: "swing", tracks: { swing: track } }
  const cue = { effect: "slash-sword", sound: "starlight", frame: 8, soundFrame: 7, volume: 80, scale: 100, x: 0, y: 0 }
  assert.equal(validateWeapon({ ...weapon, cue }), null)
  assert.equal(validateWeapon({ ...weapon, cue: { ...cue, sound: "", effect: "" } }), null)
  for (const patch of [{ effect: "../other" }, { sound: "absent" }, { soundFrame: 16 }, { frame: -1 }, { volume: 101 }])
    assert.equal(validateWeapon({ ...weapon, cue: { ...cue, ...patch } }).path, "weapon.cue")
})

test("骑乘轨迹共存，修改战马刺枪不影响徒步和飞龙", () => {
  const weapon = { pivot: [4, 28], action: "thrust", tracks: { thrust: track, ...mounted } }
  assert.equal(validateWeapon(weapon), null)
  const copy = JSON.parse(JSON.stringify(weapon))
  copy.tracks.horse_lance.keyframes[5].x += 1
  copy.tracks.horse_lance = bake(copy.tracks.horse_lance)
  assert.notDeepEqual(copy.tracks.horse_lance.bakedFrames, mounted.horse_lance.bakedFrames)
  assert.deepEqual(copy.tracks.wyvern_lance, mounted.wyvern_lance)
  assert.deepEqual(copy.tracks[copy.action], track)
  assert.deepEqual(bake(mounted.horse_sword), mounted.horse_sword)
})
