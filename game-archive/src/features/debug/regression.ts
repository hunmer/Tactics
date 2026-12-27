import type { DebugOptions, DebugTarget, createGodotDebugSdk, PreviewState } from "./godotSdk"
import type { Run } from "./DebugReportDialog"

export type RegressionMode = "quick" | "all" | "checks"
export type TestCase = { target: DebugTarget; options: DebugOptions }
type Sdk = ReturnType<typeof createGodotDebugSdk>
const automatic = ["portals", "branches", "media", "live", "diff", "autoBattle"]
const errorText = (error: unknown) => error instanceof Error ? error.message : String(error)

// 已打开演示窗口不代表测试通过。回归只运行有断言或有明确结束条件的项目。
export function regressionPlan(targets: DebugTarget[], mode: RegressionMode, selected: string | undefined, seed: number): TestCase[] {
  const plan: TestCase[] = []
  for (const kind of automatic) {
    const choices = targets.filter(t => t.kind === kind)
    if (!choices.length) continue
    if (kind !== "autoBattle") {
      plan.push({ target: choices[0], options: {} })
    } else if (mode !== "checks") {
      const battles = mode === "all" ? choices : [choices.find(t => t.key === selected) ?? choices[0]]
      for (const target of battles) plan.push({ target, options: { seed } })
    }
  }
  return plan
}

export function needsReview(run: Run) {
  return run.status === "失败" || run.status === "需核对"
}

export type Execution = {
  sdk: Pick<Sdk, "run">
  signal: AbortSignal
  revision: number
  label: (target: DebugTarget, options: DebugOptions) => string
  snapshot?: (item: Run) => Promise<NonNullable<Run["screenshot"]>>
  watch?: (id: string, item: Run) => void
}

export async function withEvidence(item: Run, snapshot?: Execution["snapshot"]): Promise<Run> {
  if (!snapshot || !needsReview(item) || item.screenshot) return item
  try {
    return { ...item, screenshot: await snapshot(item) }
  } catch (error) {
    return { ...item, captureError: [item.captureError, errorText(error)].filter(Boolean).join(" · ") }
  }
}

export async function executeTest({ target, options }: TestCase, context: Execution): Promise<Run> {
  const { sdk, signal, revision, label, snapshot, watch } = context
  signal.throwIfAborted()
  const start = new Date()
  const entry = {
    key: target.key, kind: target.kind, revision, label: label(target, options), options,
    battleMap: target.kind === "autoBattle" ? target.mapId : undefined,
    startedAt: start.toISOString(), time: start.toLocaleTimeString("zh-CN", { hour12: false }),
    durationMs: 0,
  }
  const isCheck = automatic.includes(target.kind)
  let result: Run
  let id: string | undefined
  const timeout = AbortSignal.timeout(45000)
  try {
    if (!isCheck && target.kind !== "godotScene" && snapshot && watch) id = crypto.randomUUID()
    const report = await sdk.run(target, AbortSignal.any([signal, timeout]), options, id)
    if (report && "summary" in report) {
      result = { ...entry, status: report.issues ? "需核对" : "完成", detail: report.summary, report }
    } else if (report) {
      result = { ...entry, status: "校验通过", detail: `live 快照含 ${report.levelCount} 个关卡` }
    } else if (isCheck) {
      throw new Error("检查没有返回报告。")
    } else {
      const detail = options.editor ? "请在 Godot 编辑器中查看场景" : "请在 Godot 窗口查看演示"
      result = { ...entry, status: "已启动", detail }
    }
  } catch (error) {
    result = { ...entry, status: "失败", detail: timeout.aborted ? "检查超时，请重试。" : errorText(error) }
  }
  signal.throwIfAborted()
  result.durationMs = Math.max(0, Date.now() - start.getTime())
  if (id && result.status === "已启动") watch?.(id, result)
  return withEvidence(result, snapshot)
}

// 停止只阻止下一项启动，保留当前 Godot 进程的真实结论。
export async function runRegression(plan: TestCase[], context: Execution, stop: AbortSignal,
  progress: (done: Run[], current?: DebugTarget) => void) {
  const runs: Run[] = []
  for (const test of plan) {
    if (stop.aborted) break
    if (!automatic.includes(test.target.kind)) throw new Error("手动演示不能加入自动回归。")
    progress([...runs], test.target)
    runs.push(await executeTest(test, context))
    context.signal.throwIfAborted()
  }
  progress(runs)
  return { runs, stopped: runs.length < plan.length }
}

export function previewResult(item: Run, state: PreviewState): Run {
  if (state.status === "running") return item
  if (state.status === "closed") return { ...item, detail: "预览已关闭，未收到运行错误。" }
  return {
    ...item, status: "失败", detail: state.error || "Godot 预览运行失败。",
    durationMs: Math.max(0, Date.now() - Date.parse(item.startedAt)),
    captureError: state.captureError,
    screenshot: state.dataUrl ? { label: "Godot 失败现场", dataUrl: state.dataUrl } : undefined,
  }
}
