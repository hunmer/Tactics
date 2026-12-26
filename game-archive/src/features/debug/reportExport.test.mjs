import assert from "node:assert/strict"
import test from "node:test"
import { isDebugPng, isDebugPngDataUrl } from "../../../shared/debugPng.mjs"
import { downloadReport, serializeReport } from "./reportExport.ts"

const png = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
const dataUrl = "data:image/png;base64," + png
const createdAt = "2026-12-26T08:00:00.000Z"
const run = {
  kind: "autoBattle", revision: 3, key: "battle:1", label: "第一章 · 雨夜", time: "16:00:00", startedAt: createdAt,
  durationMs: 370, options: { seed: 0 }, detail: "复现失败", status: "失败", screenshot: { dataUrl, label: "失败现场" },
}
const source = { projectId: "demo", title: "回归报告", createdAt, runs: [run], stopped: true, planned: 5 }

test("两种报告都保留进度、输入、全部明细与截图，预览启动单独统计", () => {
  const report = { summary: "僵持", issues: 1, details: Array.from({ length: 800 }, (_, i) => `第 ${i + 1} 步`) }
  const runs = [run, { ...run, screenshot: undefined, status: "需核对", detail: report.summary, report },
    { ...run, screenshot: undefined, status: "已启动", detail: "查看演示" }]
  const json = JSON.parse(serializeReport({ ...source, runs }, "json"))
  assert.deepEqual(json.runs, JSON.parse(JSON.stringify(runs)))
  assert.deepEqual(json.summary, { executed: 3, remaining: 2, completed: 0, launched: 1, review: 1, failed: 1 })
  const html = serializeReport({ ...source, runs }, "html")
  assert.match(html, /已停止 · 已执行 3 \/ 5 · 未执行 2/)
  assert.match(html, /seed&quot;:0/)
  assert.match(html, /第 800 步/)
  assert.ok(html.includes(`src="${dataUrl}"`))
  assert.equal(html.match(/<li>/g).length, 800)
})

test("离线 HTML 转义标题、属性和动态明细，不执行脚本或加载外部资源", () => {
  const unsafe = '"><script>alert(1)</script><img src="https://example.org">'
  const sample = { ...run, label: unsafe, detail: unsafe, options: { outcome: unsafe }, screenshot: { dataUrl, label: unsafe },
    captureError: unsafe, report: { summary: unsafe, issues: 1, details: [unsafe, "火&水"] } }
  const html = serializeReport({ ...source, title: unsafe, runs: [sample] }, "html")
  assert.doesNotMatch(html, /<script|src="https:|<link|<iframe/i)
  assert.match(html, /&quot;&gt;&lt;script&gt;/)
  assert.match(html, /火&amp;水/)
  assert.match(html, /default-src 'none'/)
  assert.equal(html.match(/<img /g).length, 1)
})

test("前后端共用 PNG 检查，拒绝非规范 Base64、损坏图片和其他 URL，两种格式均不保留非法截图", () => {
  const bytes = Buffer.from(png, "base64")
  assert.equal(isDebugPng(Buffer.concat([Buffer.alloc(3), bytes]).subarray(3)), true)
  assert.equal(isDebugPngDataUrl(dataUrl), true)
  bytes[42] ^= 1
  assert.equal(isDebugPng(bytes), false)
  for (const invalid of [
    "https://example.org/img.png", "javascript:alert(1)", "data:image/svg+xml;base64," + png,
    "data:image/png;base64," + bytes.toString("base64"), dataUrl.slice(0, -4), dataUrl + "\n", dataUrl + '" onerror="alert(1)',
  ]) {
    const sample = { ...source, runs: [{ ...run, screenshot: { dataUrl: invalid, label: "现场" } }] }
    assert.equal(isDebugPngDataUrl(invalid), false)
    assert.doesNotMatch(serializeReport(sample, "html"), /<img /)
    const [exported] = JSON.parse(serializeReport(sample, "json")).runs
    assert.equal(exported.screenshot, undefined)
    assert.match(exported.captureError, /PNG/)
    assert.equal(sample.runs[0].screenshot.dataUrl, invalid)
  }
})

test("点击导出生成 UTF-8 单文件并释放临时 URL", async t => {
  const link = { click: t.mock.fn() }
  globalThis.document = { createElement: () => link }
  t.after(() => { delete globalThis.document })
  const create = t.mock.method(URL, "createObjectURL", () => "blob:report")
  const revoke = t.mock.method(URL, "revokeObjectURL", () => {})
  t.mock.method(globalThis, "setTimeout", callback => callback())
  for (const format of ["html", "json"]) {
    downloadReport(source, format)
    assert.ok(link.download.endsWith("." + format))
    const [blob] = create.mock.calls.at(-1).arguments
    assert.equal(await blob.text(), serializeReport(source, format))
    assert.deepEqual(revoke.mock.calls.at(-1).arguments, ["blob:report"])
  }
  assert.equal(link.click.mock.callCount(), 2)
})
