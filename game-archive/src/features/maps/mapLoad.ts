import type { BlockLayoutLike } from "../../../shared/battlefield.mjs"
import { loadedInspections, terrainByGrid, type prepareMap } from "./mapPreparation"
import type { MapRecord } from "./types"

export async function readMapResponse(response: Response, signal?: AbortSignal): Promise<MapRecord> {
  const blob = await response.blob()
  signal?.throwIfAborted()
  // 224×224 的纯文本地形也有约 49 KiB。小文件直接解析，节省启动线程的开销。
  if (blob.size >= 48 * 1024 && typeof Worker !== "undefined") {
    let worker: Worker | undefined
    let abort: (() => void) | undefined
    try {
      const parser = new Worker(new URL("./mapLoad.worker.ts", import.meta.url), { type: "module" })
      worker = parser
      const result = await new Promise<ReturnType<typeof prepareMap>>((resolve, reject) => {
        abort = () => reject(signal?.reason)
        signal?.addEventListener("abort", abort, { once: true })
        parser.onmessage = event => event.data.error ? reject(new Error(event.data.error)) : resolve(event.data)
        parser.onerror = event => {
          event.preventDefault()
          reject(new Error(event.message))
        }
        parser.onmessageerror = reject
        parser.postMessage(blob)
      })
      const { record, inspect, terrain } = result
      const document = record.document as { block_layout?: BlockLayoutLike }
      loadedInspections.set(document, inspect)
      if (inspect.ok && terrain) terrainByGrid.set(inspect.grid, { layout: document.block_layout, index: terrain })
      return record
    } catch (error) {
      signal?.throwIfAborted()
      console.warn("地图后台解析不可用，切换为本地解析", error)
    } finally {
      if (abort) signal?.removeEventListener("abort", abort)
      worker?.terminate()
    }
  }
  const text = await blob.text()
  signal?.throwIfAborted()
  return JSON.parse(text)
}
