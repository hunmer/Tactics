import assert from "node:assert/strict"
import test from "node:test"
import { movieRouteError, movieRouteGraph, selectMovieRoute } from "./movieRoute.mjs"

const node = (id, kind = "scene", refId = id) => ({ id, kind, refId })
const edge = (from, to, label) => ({ from, to, label })
const scene = (id, title, choices) => ({ id, title, choices })
const ids = options => options.map(item => item.id)

test("多入口与多处分支按选择生成完整路线，改选入口丢弃旧路线后缀", () => {
  const graph = movieRouteGraph({
    nodes: ["a", "b", "c", "d", "e", "end"].map(id => node(id)),
    edges: [edge("a", "c"), edge("a", "d"), edge("b", "d"), edge("d", "e"), edge("d", "end"), edge("e", "end")],
  })
  assert.deepEqual(ids(graph.starts), ["a", "b"])
  const first = selectMovieRoute(graph)
  assert.deepEqual(first.route, ["a", "c"])
  assert.deepEqual(first.choices.map(item => item.index), [0, 1])
  const second = selectMovieRoute(graph, ["a", "d"])
  assert.deepEqual(second.route, ["a", "d", "e", "end"])
  assert.deepEqual(second.choices.map(item => item.index), [0, 1, 2])
  assert.deepEqual(ids(second.choices[2].options), ["e", "end"])
  assert.deepEqual(selectMovieRoute(graph, ["b", "d", "end"]).route, ["b", "d", "end"])
  for (const route of [first.route, second.route, ["b", "d", "end"]]) assert.equal(movieRouteError(graph, route), undefined)
})

test("章节、地图按广度透传且不重复，优先首个非空连线标签，再用字幕选项和幕名", () => {
  const graph = movieRouteGraph({
    nodes: [node("a"), node("m", "map"), node("book", "chapter"), node("b"), node("c"), node("d"), node("e")],
    edges: [
      edge("a", "m", "穿过地图"), edge("a", "book"), edge("a", "d"), edge("a", "e"),
      edge("m", "b", "后续标签"), edge("m", "book"), edge("book", "m"), edge("book", "c", "经章节"),
      edge("m", "e", "重复边"),
    ],
  }, [{ scenes: [
    scene("a", "第一幕", [{ id: "choice", nextScene: "d", label: "选择丁" }]),
    scene("e", "第五幕"),
  ] }])
  assert.deepEqual(graph.starts, [{ id: "a", label: "第一幕" }])
  assert.deepEqual(graph.steps.get("a").next, [
    { id: "d", label: "选择丁" }, { id: "e", label: "第五幕" },
    { id: "b", label: "穿过地图" }, { id: "c", label: "经章节" },
  ])
  assert.equal(movieRouteError(graph, ["a", "b"]), undefined)
  assert.ok(movieRouteError(graph, ["a", "m", "b"]))
})

test("没有可播放连线则按添加顺序，choose_ending 的各幕独立", () => {
  const flow = {
    nodes: [node("v", "video", "开场.ogv"), node("map", "map"), node("s")],
    edges: [edge("v", "map")],
  }
  const graph = movieRouteGraph(flow)
  assert.deepEqual(graph.starts, [{ id: "v", label: "视频：开场.ogv" }])
  assert.deepEqual(selectMovieRoute(graph), { route: ["v", "s"], choices: [] })
  assert.ok(movieRouteError(graph, ["v"]))
  const next = movieRouteGraph({ nodes: [node("a"), node("b")], edges: [] }, [
    { scenes: [scene("a", "一", [{ id: "跳转", nextScene: "b" }])] },
  ])
  assert.deepEqual(next.steps.get("a").next, [{ id: "b", label: "跳转" }])
  const ending = movieRouteGraph({ ...flow, choose_ending: true, edges: [edge("v", "s")] })
  assert.deepEqual(ids(ending.starts), ["v", "s"])
  assert.equal(movieRouteError(ending, ["s"]), undefined)
  assert.ok(movieRouteError(ending, ["v", "s"]))
})

test("封闭区域增补入口，保留分支便于从循环改选到出口，服务端拒绝跳接、截断、重复和非法值", () => {
  const graph = movieRouteGraph({
    nodes: [node("loop"), node("back"), node("intro"), node("last")],
    edges: [edge("loop", "back"), edge("back", "loop"), edge("back", "last")],
  })
  assert.deepEqual(ids(graph.starts), ["intro", "loop"])
  const cycle = selectMovieRoute(graph, ["loop"])
  assert.match(cycle.error, /循环/)
  assert.deepEqual(cycle.choices.map(item => item.index), [0, 2])
  const fixed = selectMovieRoute(graph, ["loop", "back", "last"])
  assert.equal(fixed.error, undefined)
  assert.equal(movieRouteError(graph, fixed.route), undefined)
  for (const route of [undefined, null, "intro", {}, [], ["missing"], ["last"], ["loop"], ["loop", "last"],
    ["intro", "last"], ["loop", null], ["loop", "back", "loop", "back", "last"]]) {
    assert.ok(movieRouteError(graph, route), JSON.stringify(route))
  }
})

test("损坏的图给出明确错误，不回退顺播", () => {
  for (const flow of [
    {}, { nodes: [node("m", "map")], edges: [] }, { nodes: [node("a"), node("a")], edges: [] },
    { nodes: [node("a", "audio")], edges: [] }, { nodes: [node("a")], edges: [edge("a", "missing")] },
  ]) {
    const graph = movieRouteGraph(flow)
    assert.ok(graph.error)
    assert.equal(selectMovieRoute(graph).error, graph.error)
    assert.equal(movieRouteError(graph, ["a"]), graph.error)
  }
})
