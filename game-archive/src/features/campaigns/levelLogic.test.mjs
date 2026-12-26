// levelLogic.test.mjs — 关卡编排纯逻辑与传输客户端测试（Node 直跑，不依赖浏览器/server）。
// 覆盖：表单↔document 转换（inherit 省略/override 写入/校验错误 path）、
// 合成预览（compileLevelPreview/unitCountPreview/previewLevelError 深校验）、
// createCampaignsClient（请求形状、错误映射、409/400 透传、网络失败归一）。
// 运行：node src/features/campaigns/levelLogic.test.mjs

import test from "node:test"
import assert from "node:assert/strict"

import {
  CampaignApiError,
  compileLevelPreview,
  createCampaignsClient,
  emptyLevelForm,
  levelDocumentToForm,
  levelFormToDocument,
  previewLevelError,
  unitCountPreview,
} from "./levelLogic.mjs"

// 地图 fixture：3×3，水格 (0,2)，不可站单位。
const mapDocument = {
  name: "桥头",
  rows: [".f.", "...", "w.."],
  playerUnits: [{ class: "swordsman", x: 2, y: 0 }],
  enemyUnits: [{ class: "berserker", x: 2, y: 2 }],
}

function jsonResult(response, status = 200) {
  return new Response(JSON.stringify(response), { status, headers: { "Content-Type": "application/json" } })
}

function mockFetch(handler) {
  const calls = []
  const impl = async (url, init) => {
    const record = { url: String(url), init }
    calls.push(record)
    return handler(record)
  }
  impl.calls = calls
  return impl
}

// ---------------------------------------------------------------------------
// 表单 → document
// ---------------------------------------------------------------------------

test("全 inherit + 空字段的表单只产出 mapId", () => {
  const { document, error } = levelFormToDocument(emptyLevelForm("map-1"))
  assert.equal(error, undefined)
  assert.deepEqual(document, { mapId: "map-1" })
})

test("护送、首领和事件覆盖预览与表单往返保留自定义说明", () => {
  const battle_events = [{ id: "rain", trigger: { type: "turn", turn: 3 }, action: { type: "weather", weather: "rain" } }]
  const defeat = { protect: ["灰母"], escape: { zone: [1, 1, 2, 2] } }
  for (const victory of [
    { type: "reach_zone", zone: [0, 0, 1, 1], unit: "灰母", label: "山口" },
    { type: "boss_hp", fraction: 0.5, note: "半血时撤退" },
    { type: "defeat_boss", custom: { event: "old" } },
  ]) {
    const document = { mapId: "map-1", victory, defeat, battle_events }
    const form = levelDocumentToForm(document)
    assert.deepEqual(levelFormToDocument(form).document, document)
    const preview = compileLevelPreview(mapDocument, document)
    assert.deepEqual(preview.battle_events, battle_events)
    assert.deepEqual(preview.defeat, defeat)
    form.json.battle_events = "{}"
    assert.equal(levelFormToDocument(form).path, "level.battle_events")
  }
})

test("入队和剧情缺席、离队可往返，重复与错误时机不能保存", () => {
  const rule = { name: "弓手", when: "before_battle" }
  const document = { mapId: "map-1", recruits: [rule], absent: ["主角"], departures: ["精灵"] }
  const form = levelDocumentToForm(document)
  assert.deepEqual(levelFormToDocument(form).document, document)
  const map = { ...mapDocument, initialRoster: [{ class: "archer", name: "弓手" }] }
  const preview = compileLevelPreview(map, document)
  for (const key of ["recruits", "absent", "departures"]) assert.deepEqual(preview[key], document[key])
  for (const bad of [[rule, rule], [{ ...rule, when: "bad" }], [{ ...rule, source_level: "next" }]]) {
    form.json.recruits = JSON.stringify(bad)
    assert.match(levelFormToDocument(form).path, /^level\.recruits/)
  }
})

test("环境设置往返并在关卡预览中覆盖地图配置", () => {
  const form = { ...emptyLevelForm("map-1"), bgm: "bgm_battle_boss", weather: "rain", timeOfDay: "21" }
  const saved = levelFormToDocument(form)
  assert.deepEqual(saved.document, { mapId: "map-1", bgm: "bgm_battle_boss", weather: "rain", time_of_day: 21 })
  assert.equal(levelDocumentToForm(saved.document).timeOfDay, "21")
  const compiled = compileLevelPreview({ ...mapDocument, bgm: "bgm_default", weather: "snow", time_of_day: 8 }, saved.document)
  assert.deepEqual(
    { bgm: compiled.bgm, weather: compiled.weather, time_of_day: compiled.time_of_day },
    { bgm: "bgm_battle_boss", weather: "rain", time_of_day: 21 },
  )
  assert.equal(levelFormToDocument({ ...form, bgm: "../escape" }).path, "level.bgm")
  for (const weather of ["fog", "sandstorm"]) {
    const document = levelFormToDocument({ ...form, weather }).document
    assert.equal(levelDocumentToForm(document).weather, weather)
    assert.equal(compileLevelPreview(mapDocument, document).weather, weather)
  }
  assert.equal(levelFormToDocument({ ...form, weather: "storm" }).path, "level.weather")
  assert.equal(levelFormToDocument({ ...form, timeOfDay: "24" }).path, "level.time_of_day")
})

test("每轮小时数保留固定与小数，清空后恢复继承", () => {
  const map = { ...mapDocument, hours_per_turn: 1 }
  const form = emptyLevelForm("map-1")
  for (const hours of [0, 0.25]) {
    const { document } = levelFormToDocument({ ...form, hoursPerTurn: String(hours) })
    assert.equal(levelDocumentToForm(document).hoursPerTurn, String(hours))
    assert.equal(compileLevelPreview(map, document).hours_per_turn, hours)
  }
  assert.equal(compileLevelPreview(map, levelFormToDocument(form).document).hours_per_turn, 1)
  for (const hoursPerTurn of ["-0.25", "x", "Infinity"]) {
    assert.equal(levelFormToDocument({ ...form, hoursPerTurn }).path, "level.hours_per_turn")
  }
})

test("天气等级随关卡天气整体覆盖，旧关卡保留省略等级的写法", () => {
  const map = { ...mapDocument, weather: "fog", weather_level: 5 }
  const base = { mapId: "map-1" }
  assert.deepEqual(compileLevelPreview(map, base), map)
  for (const weather of ["clear", "rain", "snow", "fog", "sandstorm"]) {
    const legacy = { ...base, weather }
    assert.deepEqual(levelFormToDocument(levelDocumentToForm(legacy)).document, legacy)
    assert.equal("weather_level" in compileLevelPreview(map, legacy), false)
  }
  for (const weather of ["rain", "snow", "fog", "sandstorm"]) {
    const form = { ...emptyLevelForm(base.mapId), weather, weatherLevel: 2 }
    const saved = levelFormToDocument(form).document
    assert.deepEqual(saved, { ...base, weather, weather_level: 2 })
    assert.equal(levelDocumentToForm(saved).weatherLevel, 2)
    assert.equal(compileLevelPreview(map, saved).weather_level, 2)
  }
  for (const [weather, weatherLevel] of [["", 3], ["clear", 1], ["rain", 0], ["snow", 6], ["fog", 6], ["sandstorm", 1.5]]) {
    assert.equal(levelFormToDocument({ ...emptyLevelForm(base.mapId), weather, weatherLevel }).path, "level.weather_level")
  }
  assert.equal(map.weather_level, 5)
})

test("mapId 缺失报错并定位 path", () => {
  const result = levelFormToDocument(emptyLevelForm("  "))
  assert.equal(result.error, "请选择关卡使用的地图。")
  assert.equal(result.path, "level.mapId")
})

test("lockMapRevision 关闭时省略 mapRevision，非法修订报错", () => {
  const follow = levelFormToDocument({ ...emptyLevelForm("map-1"), lockMapRevision: false, mapRevision: 3 })
  assert.equal(follow.document.mapRevision, undefined)

  const bad = levelFormToDocument({ ...emptyLevelForm("map-1"), lockMapRevision: true, mapRevision: 0 })
  assert.equal(bad.path, "level.mapRevision")

  const locked = levelFormToDocument({ ...emptyLevelForm("map-1"), lockMapRevision: true, mapRevision: 3 })
  assert.equal(locked.document.mapRevision, 3)
})

test("name 空串省略，超长报错", () => {
  const empty = levelFormToDocument({ ...emptyLevelForm("map-1"), name: "  " })
  assert.equal(empty.document.name, undefined)

  const tooLong = levelFormToDocument({ ...emptyLevelForm("map-1"), name: "长".repeat(81) })
  assert.equal(tooLong.error, "关卡名不能超过 80 个字符。")
  assert.equal(tooLong.path, "level.name")
})

test("published 发布标记：默认省略、勾选写入、读取还原", () => {
  assert.equal(emptyLevelForm("map-1").published, false)
  assert.equal(levelFormToDocument(emptyLevelForm("map-1")).document.published, undefined)
  assert.equal(levelFormToDocument({ ...emptyLevelForm("map-1"), published: true }).document.published, true)
  // 非真值一律视为未发布（false / 非布尔都不写入）。
  assert.equal(levelFormToDocument({ ...emptyLevelForm("map-1"), published: "yes" }).document.published, undefined)
  assert.equal(levelDocumentToForm({ mapId: "map-1" }).published, false)
  assert.equal(levelDocumentToForm({ mapId: "map-1", published: true }).published, true)
  assert.equal(levelDocumentToForm({ mapId: "map-1", published: false }).published, false)
})

test("override 的 side 整体替换，inherit 的 side 不出现在 units", () => {
  const form = emptyLevelForm("map-1")
  form.sides.enemyUnits = {
    mode: "override",
    units: [
      { class: "berserker", x: 0, y: 0 },
      { class: "archer", x: 1, y: 1 },
    ],
  }
  const { document } = levelFormToDocument(form)
  assert.deepEqual(document.units, {
    enemyUnits: [
      { class: "berserker", x: 0, y: 0 },
      { class: "archer", x: 1, y: 1 },
    ],
  })
})

test("单位校验错误带精确 path", () => {
  const form = emptyLevelForm("map-1")
  form.sides.playerUnits = { mode: "override", units: [{ class: " ", x: 0, y: 0 }] }
  assert.equal(levelFormToDocument(form).path, "level.units.playerUnits[0].class")

  form.sides.playerUnits = { mode: "override", units: [{ class: "swordsman", x: 0.5, y: 0 }] }
  assert.equal(levelFormToDocument(form).path, "level.units.playerUnits[0]")
})

test("victory 三型：rout / seize / defend_turns", () => {
  const form = emptyLevelForm("map-1")
  form.victoryMode = "override"
  form.victory.type = "seize"
  form.victory.cell = { x: 2, y: 1 }
  assert.deepEqual(levelFormToDocument(form).document.victory, { type: "seize", cell: [2, 1] })

  form.victory.type = "defend_turns"
  form.victory.turns = 6
  assert.deepEqual(levelFormToDocument(form).document.victory, { type: "defend_turns", turns: 6 })

  form.victory.type = "rout"
  assert.deepEqual(levelFormToDocument(form).document.victory, { type: "rout" })

  form.victory.type = "defend_turns"
  form.victory.turns = 0
  assert.equal(levelFormToDocument(form).path, "level.victory.turns")
})

test("JSON 域：空串省略、非法 JSON 与类型不符报错、合法值透传", () => {
  const form = emptyLevelForm("map-1")
  form.json.defeat = '{"turns":10}'
  form.json.reinforcements = "[1, 2]"
  const { document } = levelFormToDocument(form)
  assert.deepEqual(document.defeat, { turns: 10 })
  assert.deepEqual(document.reinforcements, [1, 2])
  assert.equal(document.dialogues, undefined)

  form.json.dialogues = "not-json"
  const badJson = levelFormToDocument(form)
  assert.match(badJson.error, /JSON/)
  assert.equal(badJson.path, "level.dialogues")

  form.json.dialogues = '{"a":1}'
  const badKind = levelFormToDocument(form)
  assert.match(badKind.error, /数组/)
  assert.equal(badKind.path, "level.dialogues")
})

test("rewards：全空省略整块，归一化补默认值", () => {
  const form = emptyLevelForm("map-1")
  assert.equal(levelFormToDocument(form).document.rewards, undefined)

  form.rewards.first_clear.gold = "120"
  form.rewards.first_clear.loot = [
    { id: "gold-pouch", count: 1, weight: 2 },
    { id: "herb", count: 2, weight: 0.5 },
  ]
  const { document } = levelFormToDocument(form)
  assert.deepEqual(document.rewards, {
    first_clear: {
      gold: 120,
      items: [],
      loot_table: [
        { id: "gold-pouch", count: 1, weight: 2 },
        { id: "herb", count: 2, weight: 0.5 },
      ],
      loot_rolls: 1,
    },
  })
})

test("rewards 占位空行（空 id + 默认数量）被忽略而非报错", () => {
  const form = emptyLevelForm("map-1")
  form.rewards.repeat.items = [{ id: "", count: 1 }]
  const { document } = levelFormToDocument(form)
  assert.equal(document.rewards, undefined)
})

test("rewards 校验：gold/items/loot/rolls 的错误路径", () => {
  const form = emptyLevelForm("map-1")
  form.rewards.repeat.gold = "-1"
  assert.equal(levelFormToDocument(form).path, "level.rewards.repeat.gold")

  form.rewards.repeat.gold = "5"
  form.rewards.repeat.items = [{ id: "", count: 2 }]
  assert.equal(levelFormToDocument(form).path, "level.rewards.repeat.items[0].id")

  form.rewards.repeat.items = []
  form.rewards.repeat.loot = [
    { id: "a", count: 1, weight: 1 },
    { id: "a", count: 1, weight: 1 },
  ]
  assert.equal(levelFormToDocument(form).path, "level.rewards.repeat.loot_table[1].id")

  form.rewards.repeat.loot = [{ id: "a", count: 1, weight: 0 }]
  assert.equal(levelFormToDocument(form).path, "level.rewards.repeat.loot_table[0].weight")

  form.rewards.repeat.loot = [{ id: "a", count: 1, weight: 1 }]
  form.rewards.repeat.lootRolls = "-2"
  assert.equal(levelFormToDocument(form).path, "level.rewards.repeat.loot_rolls")
})

// ---------------------------------------------------------------------------
// document → 表单（往返）
// ---------------------------------------------------------------------------

test("levelDocumentToForm 往返保留全部覆盖信息", () => {
  const document = {
    mapId: "map-9",
    mapRevision: 4,
    name: "第二章·夜袭",
    units: { playerUnits: [{ class: "swordsman", x: 1, y: 1 }] },
    victory: { type: "seize", cell: [2, 0], label: "纯白祭坛", custom: { event: "ch09_mid_truth" } },
    defeat: { turns: 12 },
    unlock: ["stage-3"],
    rewards: { first_clear: { gold: 200, items: [], loot_table: [], loot_rolls: 0 } },
  }
  const form = levelDocumentToForm(document)
  assert.equal(form.mapId, "map-9")
  assert.equal(form.lockMapRevision, true)
  assert.equal(form.mapRevision, 4)
  assert.equal(form.name, "第二章·夜袭")
  assert.equal(form.sides.playerUnits.mode, "override")
  assert.deepEqual(form.sides.playerUnits.units, [{ class: "swordsman", x: 1, y: 1 }])
  assert.equal(form.sides.enemyUnits.mode, "inherit")
  assert.equal(form.victoryMode, "override")
  assert.equal(form.victory.type, "seize")
  assert.deepEqual(form.victory.cell, { x: 2, y: 0 })
  assert.equal(form.victory.label, "纯白祭坛")
  assert.equal(form.json.defeat, "{\n  \"turns\": 12\n}")
  assert.equal(form.json.unlock, "[\n  \"stage-3\"\n]")
  assert.deepEqual(form.rewards.first_clear, { gold: "200", items: [], loot: [], lootRolls: "0" })

  const round = levelFormToDocument(form)
  assert.equal(round.error, undefined)
  assert.deepEqual(round.document, document)
})

test("levelDocumentToForm 对残缺输入保守回退", () => {
  const empty = levelDocumentToForm(null)
  assert.equal(empty.mapId, "")
  assert.equal(empty.lockMapRevision, false)
  assert.equal(empty.victoryMode, "inherit")

  const partial = levelDocumentToForm({ mapId: "map-1", victory: { type: "defend_turns" } })
  assert.equal(partial.victory.type, "defend_turns")
  assert.equal(partial.victory.turns, 5)
})

// ---------------------------------------------------------------------------
// 合成预览与深校验
// ---------------------------------------------------------------------------

test("compileLevelPreview：出现即覆盖、缺失即继承", () => {
  const level = {
    name: "新名",
    units: { playerUnits: [{ class: "archer", x: 0, y: 0 }] },
    victory: { type: "rout" },
  }
  const compiled = compileLevelPreview(mapDocument, level)
  assert.equal(compiled.name, "新名")
  assert.deepEqual(compiled.playerUnits, [{ class: "archer", x: 0, y: 0 }])
  assert.deepEqual(compiled.enemyUnits, [{ class: "berserker", x: 2, y: 2 }])
  assert.deepEqual(compiled.victory, { type: "rout" })
  assert.deepEqual(compiled.rows, mapDocument.rows)
})

test("unitCountPreview 反映覆盖后的数量", () => {
  const level = { units: { playerUnits: [{ class: "archer", x: 0, y: 0 }, { class: "archer", x: 1, y: 0 }] } }
  assert.deepEqual(unitCountPreview(mapDocument, level), { playerUnits: 2, enemyUnits: 1 })
})

test("previewLevelError：合法关卡通过，水格单位被共享校验拒绝", () => {
  assert.equal(previewLevelError(mapDocument, { mapId: "map-1" }), null)

  const bad = previewLevelError(mapDocument, {
    units: { playerUnits: [{ class: "swordsman", x: 0, y: 2 }] },
  })
  assert.ok(bad)
  assert.match(bad.error, /water/)
  assert.equal(bad.path, "playerUnits[0]")
})

// ---------------------------------------------------------------------------
// createCampaignsClient
// ---------------------------------------------------------------------------

test("listLevels：GET 形状与响应解包", async () => {
  const fetchImpl = mockFetch(() =>
    jsonResult({ levels: [{ id: "lv-1", name: "A", mapId: "m1", revision: 3, updatedAt: "t" }] }),
  )
  const client = createCampaignsClient({ baseUrl: "http://api.test", fetchImpl })
  const payload = await client.listLevels("prj 1")
  assert.equal(fetchImpl.calls[0].url, "http://api.test/api/v1/projects/prj%201/levels")
  assert.equal(fetchImpl.calls[0].init, undefined)
  assert.equal(payload.levels[0].id, "lv-1")

  const bad = mockFetch(() => jsonResult({ nope: true }))
  await assert.rejects(createCampaignsClient({ fetchImpl: bad }).listLevels("p"), (error) => {
    assert.ok(error instanceof CampaignApiError)
    assert.match(error.message, /关卡列表/)
    return true
  })
})

test("createLevel：POST body 只含 document，201 信封返回", async () => {
  const fetchImpl = mockFetch(() =>
    jsonResult({ id: "lv-2", revision: 1, updatedAt: "t", document: { mapId: "m1" } }, 201),
  )
  const client = createCampaignsClient({ fetchImpl })
  const envelope = await client.createLevel("p", { mapId: "m1" })
  assert.equal(envelope.id, "lv-2")

  const call = fetchImpl.calls[0]
  assert.equal(call.init.method, "POST")
  assert.deepEqual(JSON.parse(call.init.body), { document: { mapId: "m1" } })
  assert.equal(call.init.headers["Content-Type"], "application/json")
})

test("getLevel：404 错误体映射为 CampaignApiError", async () => {
  const fetchImpl = mockFetch(() => jsonResult({ error: "找不到关卡。" }, 404))
  await assert.rejects(createCampaignsClient({ fetchImpl }).getLevel("p", "lv-x"), (error) => {
    assert.ok(error instanceof CampaignApiError)
    assert.equal(error.status, 404)
    assert.equal(error.message, "找不到关卡。")
    return true
  })
})

test("saveLevel：PUT body 含 revision 与 document，409 透传服务端 revision", async () => {
  const fetchImpl = mockFetch(() =>
    jsonResult({ error: "地图已更新，请刷新后重试。", revision: 7 }, 409),
  )
  await assert.rejects(
    createCampaignsClient({ fetchImpl }).saveLevel("p", "lv-1", 5, { mapId: "m1" }),
    (error) => {
      assert.equal(error.status, 409)
      assert.equal(error.revision, 7)
      const call = fetchImpl.calls[0]
      assert.equal(call.init.method, "PUT")
      assert.deepEqual(JSON.parse(call.init.body), { revision: 5, document: { mapId: "m1" } })
      return true
    },
  )
})

test("saveLevel：400 校验错误透传 path", async () => {
  const fetchImpl = mockFetch(() => jsonResult({ error: "rewards.first_clear.gold 必须是非负整数。", path: "level.rewards.first_clear.gold" }, 400))
  await assert.rejects(
    createCampaignsClient({ fetchImpl }).saveLevel("p", "lv-1", 1, { mapId: "m1" }),
    (error) => {
      assert.equal(error.status, 400)
      assert.equal(error.path, "level.rewards.first_clear.gold")
      return true
    },
  )
})

test("listMaps 与 getMapDocument", async () => {
  const fetchImpl = mockFetch((call) =>
    call.url.endsWith("/maps")
      ? jsonResult({ maps: [{ id: "m1", name: "桥头", revision: 2, updatedAt: "t" }] })
      : jsonResult({ id: "m1", revision: 2, updatedAt: "t", document: mapDocument }),
  )
  const client = createCampaignsClient({ fetchImpl })
  const maps = await client.listMaps("p")
  assert.equal(maps.maps[0].name, "桥头")
  const envelope = await client.getMapDocument("p", "m1")
  assert.deepEqual(envelope.document.rows, mapDocument.rows)
  assert.equal(fetchImpl.calls[1].url.endsWith("/maps/m1"), true)
})

test("publishCampaign：POST levelIds，返回发布信封", async () => {
  const fetchImpl = mockFetch(() =>
    jsonResult({
      version: "v3",
      release: { kind: "campaign", levels: [], createdAt: "t", manifest: "/api/v1/catalog/p/releases/v3/manifest" },
      manifest: { version: 1, levels: [] },
      validation: { ok: true, requires: {} },
    }),
  )
  const client = createCampaignsClient({ fetchImpl })
  const result = await client.publishCampaign("p", ["lv-1", "lv-2"])
  assert.equal(result.version, "v3")
  const call = fetchImpl.calls[0]
  assert.equal(call.init.method, "POST")
  assert.deepEqual(JSON.parse(call.init.body), { levelIds: ["lv-1", "lv-2"] })
  assert.equal(call.url.endsWith("/campaign-releases"), true)
})

test("publishCampaign：空列表客户端即拒绝；响应缺 version 视为无效", async () => {
  const client = createCampaignsClient({ fetchImpl: mockFetch(() => jsonResult({})) })
  await assert.rejects(client.publishCampaign("p", []), (error) => {
    assert.equal(error.status, 0)
    assert.match(error.message, /至少/)
    return true
  })

  const noVersion = createCampaignsClient({ fetchImpl: mockFetch(() => jsonResult({ release: {} })) })
  await assert.rejects(noVersion.publishCampaign("p", ["lv-1"]), (error) => {
    assert.match(error.message, /发布结果/)
    return true
  })
})

test("网络失败归一为 status 0，非 JSON 错误体回退通用文案", async () => {
  const offline = createCampaignsClient({
    fetchImpl: async () => {
      throw new TypeError("fetch failed")
    },
  })
  await assert.rejects(offline.listLevels("p"), (error) => {
    assert.ok(error instanceof CampaignApiError)
    assert.equal(error.status, 0)
    assert.match(error.message, /网络/)
    return true
  })

  const html = createCampaignsClient({
    fetchImpl: async () => new Response("<html>502</html>", { status: 502 }),
  })
  await assert.rejects(html.listLevels("p"), (error) => {
    assert.equal(error.status, 502)
    assert.equal(error.message, "请求失败。")
    return true
  })
})

test("createCampaignsClient 缺少 fetch 实现时抛 TypeError", () => {
  assert.throws(() => createCampaignsClient({ fetchImpl: null }), TypeError)
})

test("场景设置往返，预览保留主角与场景 NPC 且不改变战斗底稿", () => {
  const doc = { mapId: "town", mapType: "scene", isDefault: true, published: true }
  const form = levelDocumentToForm(doc)
  assert.deepEqual(levelFormToDocument(form).document, doc)
  assert.equal(previewLevelError(mapDocument, doc), null)
  const preview = compileLevelPreview(mapDocument, doc)
  assert.deepEqual(preview.npcUnits, mapDocument.enemyUnits)
  assert.deepEqual(preview.enemyUnits, [])
  assert.equal(mapDocument.enemyUnits.length, 1)
  assert.equal(levelDocumentToForm({ mapId: "old" }).mapType, "battle")
})

test("自定义场景 ID 随关卡往返，恢复默认时移除引用", () => {
  const doc = { mapId: "grove", backdrop: "custom_stage" }
  const form = levelDocumentToForm(doc)
  assert.equal(levelFormToDocument(form).document.backdrop, doc.backdrop)
  assert.equal(compileLevelPreview(mapDocument, doc).backdrop, doc.backdrop)
  form.backdrop = ""
  assert.equal(levelFormToDocument(form).document.backdrop, undefined)
})

test("测试地图仅战斗关卡可选，关闭后不写入", () => {
  const doc = { mapId: "map-1", testMap: true }
  const form = levelDocumentToForm(doc)
  assert.deepEqual(levelFormToDocument(form).document, doc)
  assert.equal(levelFormToDocument({ ...form, mapType: "scene" }).document.testMap, undefined)
  assert.equal(levelFormToDocument({ ...form, testMap: false }).document.testMap, undefined)
})
