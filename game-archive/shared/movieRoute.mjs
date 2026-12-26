// 对齐 Godot story_flow_preview_data.gd。路线只记录可播放节点，节点 ID 与幕 ID、选项 ID 各自独立。
const text = (value, fallback = "") => typeof value === "string" && value.trim() ? value : fallback
const invalid = error => ({ starts: [], steps: new Map(), error })

function connect(step, steps, outgoing) {
  const pending = [...outgoing.get(step.id)]
  const seen = new Set()
  // 先处理直连，再按连线顺序穿过章节和地图。多条路径指向同一目标时第一条生效。
  for (const { to, label } of pending) {
    if (seen.has(to)) continue
    seen.add(to)
    const target = steps.get(to)
    if (!target) {
      for (const edge of outgoing.get(to)) pending.push({ to: edge.to, label: label || edge.label })
      continue
    }
    step.next.push({ id: to, label })
  }
}

export function movieRouteGraph(flow, chapters = []) {
  if (!Array.isArray(flow?.nodes) || !Array.isArray(flow.edges)) return invalid("流程缺少节点或连线。")
  const scenes = new Map()
  for (const chapter of chapters) {
    for (const scene of chapter.scenes) if (!scenes.has(scene.id)) scenes.set(scene.id, scene)
  }
  const steps = new Map()
  const outgoing = new Map()
  for (const node of flow.nodes) {
    const id = text(node?.id)
    if (!id || outgoing.has(id) || !["scene", "video", "chapter", "map"].includes(node.kind)) {
      return invalid("流程包含无效或重复的节点。")
    }
    outgoing.set(id, [])
    if (node.kind === "chapter" || node.kind === "map") continue
    const refId = text(node.refId, id)
    const label = node.kind === "video" ? "视频：" + refId : text(scenes.get(refId)?.title, refId)
    steps.set(id, { id, kind: node.kind, refId, label, next: [] })
  }
  if (!steps.size) return invalid("流程中没有可播放的对话或视频。")
  for (const edge of flow.edges) {
    if (!outgoing.has(edge?.from) || !outgoing.has(edge?.to)) return invalid("流程连线指向不存在的节点。")
    outgoing.get(edge.from).push({ to: edge.to, label: text(edge.label) })
  }

  const ordered = [...steps.values()]
  const incoming = new Set()
  if (!flow.choose_ending) {
    for (const step of ordered) {
      connect(step, steps, outgoing)
      for (const next of step.next) incoming.add(next.id)
    }
    if (!incoming.size) {
      for (let i = 1; i < ordered.length; i++) {
        const { id } = ordered[i]
        ordered[i - 1].next.push({ id, label: "" })
        incoming.add(id)
      }
    }
  }

  // 与 next_for 一致，顺播也能沿用字幕中的选项名。
  for (const step of ordered) {
    const choices = step.kind === "scene" ? scenes.get(step.refId)?.choices : undefined
    for (const option of step.next) {
      if (option.label) continue
      const target = steps.get(option.id)
      const choice = target.kind === "scene" && choices?.find(item => item.nextScene === target.refId)
      option.label = text(choice?.label, text(choice?.id, target.label))
    }
  }

  const starts = []
  const reached = new Set()
  function addStart({ id, label }) {
    starts.push({ id, label })
    const pending = [id]
    for (const current of pending) {
      if (reached.has(current)) continue
      reached.add(current)
      for (const next of steps.get(current).next) pending.push(next.id)
    }
  }
  for (const step of ordered) if (!incoming.has(step.id)) addStart(step)
  // 封闭回环没有入度为零的节点，Godot 按添加顺序再为未覆盖的区域补起点。
  for (const step of ordered) if (!reached.has(step.id)) addStart(step)
  return { starts, steps }
}

// 编辑时仅需提交选中的前缀，余下沿各分支第一项展开。收到完整录制请求时不能补选。
function walk(graph, preferred, strict) {
  const route = []
  const choices = []
  const fail = error => ({ route, choices, error })
  if (graph.error) return fail(graph.error)
  const seen = new Set()
  let options = graph.starts
  while (options.length) {
    const index = route.length
    if (options.length > 1) choices.push({ index, options })
    const selected = options.find(option => option.id === preferred[index])
    if (strict && !selected) {
      if (index === preferred.length) return fail("录制路线提前结束，请选择完整的分支。")
      return fail(index ? `录制路线第 ${index + 1} 步与上一步不相连。` : "录制路线须从流程起点开始。")
    }
    const id = (selected ?? options[0]).id
    route.push(id)
    if (seen.has(id)) return fail("录制路线存在循环，请更换分支。")
    seen.add(id)
    options = graph.steps.get(id).next
  }
  if (strict && route.length !== preferred.length) return fail("录制路线在终点后仍有多余步骤。")
  return { route, choices }
}

export function selectMovieRoute(graph, preferredIds = []) {
  return walk(graph, preferredIds, false)
}

export function movieRouteError(graph, route) {
  if (!Array.isArray(route) || !route.length) return "请选择完整的录制路线。"
  return walk(graph, route, true).error
}
