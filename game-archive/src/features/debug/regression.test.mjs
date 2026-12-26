import test from "node:test"
import assert from "node:assert/strict"
import { executeTest, needsReview, previewResult, regressionPlan, runRegression, withEvidence } from "./regression.ts"

const targets = ["autoBattle", "autoBattle", "portals", "branches", "live", "diff", "media", "world", "outcome"]
  .map((kind, i) => ({ kind, key: kind + i, label: "目标" + i }))
const plan = regressionPlan(targets, "quick", "autoBattle1", 0)
const signal = new AbortController().signal
const label = target => target.label
const snapshot = async item => ({ label: item.detail, dataUrl: "image" })

test("快速回归使用所选 AI 与种子 0，全部阵容逐个加入，除去不可用项和手动演示", () => {
  assert.deepEqual(plan.map(item => item.target.kind), ["portals", "branches", "media", "live", "diff", "autoBattle"])
  assert.deepEqual(plan.at(-1), { target: targets[1], options: { seed: 0 } })
  assert.deepEqual(regressionPlan(targets, "all", undefined, 42).slice(-2).map(item => item.target), targets.slice(0, 2))
  assert.equal(regressionPlan(targets, "checks").length, 5)
  assert.equal(regressionPlan(targets.filter(t => !["live", "diff", "autoBattle"].includes(t.kind)), "quick").length, 3)
})

test("批量串行执行，失败、差异和缺报告都保留截图，后续测试继续", async () => {
  let busy = false
  const sdk = { async run({ kind }, token) {
    assert.equal(busy, false)
    busy = true
    token.throwIfAborted()
    await Promise.resolve()
    busy = false
    if (kind === "branches") throw new Error("断线")
    if (kind === "live") return { version: "live", levelCount: 2 }
    if (kind === "media") return undefined
    return { summary: kind, issues: kind === "diff" ? 2 : 0, details: [kind] }
  } }
  const progress = []
  const result = await runRegression(plan, { sdk, signal, revision: 2, label, snapshot }, signal, runs => progress.push(runs.length))
  assert.deepEqual(progress, [0, 1, 2, 3, 4, 5, 6])
  assert.deepEqual(result.runs.map(item => item.status), ["完成", "失败", "失败", "校验通过", "需核对", "完成"])
  assert.deepEqual(result.runs.filter(needsReview).map(i => i.screenshot.label), ["断线", "检查没有返回报告。", "diff"])
  assert.equal(result.stopped, false)
  for (const run of result.runs) assert.equal(Boolean(run.screenshot), needsReview(run))
})

test("停止等待当前项结束，导出能区分已停止和执行失败，切档会终止任务", async () => {
  const stop = new AbortController()
  const sdk = { run() { stop.abort(); return { summary: "已检查", issues: 0, details: [] } } }
  const result = await runRegression(plan, { sdk, signal, revision: 2, label }, stop.signal, () => {})
  assert.equal(result.stopped, true)
  assert.equal(result.runs.length, 1)
  assert.equal(result.runs[0].status, "完成")
  await assert.rejects(executeTest(plan[0], { sdk, signal: AbortSignal.abort(), label }), { name: "AbortError" })
  await assert.rejects(runRegression([{ target: targets.at(-1), options: {} }], { sdk }, signal, () => {}), /手动演示/)
})

test("预览使用独立截图 ID，真实失败画面优先，无法截图不吞掉原始错误", async () => {
  const ids = []
  const watched = []
  const sdk = { run(_target, _signal, _options, id) { ids.push(id) } }
  const context = { sdk, signal, label, watch: id => watched.push(id) }
  const manual = { target: targets.at(-1), options: { outcome: "block" } }
  await executeTest(manual, context)
  const item = await executeTest(manual, { ...context, snapshot })
  assert.equal(ids[0], undefined)
  assert.match(ids[1], /^[a-f0-9-]{36}$/)
  assert.deepEqual(watched, [ids[1]])
  assert.equal(item.status, "已启动")
  assert.equal(previewResult(item, { status: "closed" }).screenshot, undefined)
  const failed = previewResult(item, { status: "failed", error: "剧场加载失败", dataUrl: "png" })
  assert.equal((await withEvidence(failed, snapshot)).screenshot.dataUrl, "png")
  const blank = previewResult(item, { status: "failed", error: "无预览", captureError: "没有窗口" })
  const result = await withEvidence(blank, async () => { throw Error("截图失败") })
  assert.equal(result.status, "失败")
  assert.equal(result.detail, "无预览")
  assert.equal(result.captureError, "没有窗口 · 截图失败")
})
