import { prepareMap } from "./mapPreparation"

self.onmessage = async (event: MessageEvent<Blob>) => {
  try {
    const result = prepareMap(JSON.parse(await event.data.text()))
    const { terrain } = result
    self.postMessage(result, { transfer: terrain ? [terrain.tops.buffer, terrain.empty.buffer] : [] })
  } catch (error) {
    // 异步解析异常也必须通知调用方，不能让打开地图的请求一直等待。
    self.postMessage({ error: String(error) })
  }
}
