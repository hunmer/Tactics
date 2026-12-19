import { zip } from "./zip.js"

const size = 256

function png(canvas) {
  return new Promise((resolve, reject) => {
    canvas.toBlob(blob => blob ? resolve(blob) : reject(new Error("PNG 编码失败")), "image/png")
  })
}

export async function download({ items, columns, total, merged, character, load, draw, progress }) {
  const tile = document.createElement("canvas")
  tile.width = tile.height = size
  const files = []
  const sheet = document.createElement("canvas")
  if (merged) {
    sheet.width = columns * size
    sheet.height = Math.ceil(total / columns) * size
  }
  let batch, layers, index = 0
  for (const [order, item] of items.entries()) {
    if (item.batch !== batch) {
      batch = item.batch
      layers = await load(batch)
    }
    for (let i = 0; i < item.frames.length; i++) {
      draw(i, tile, item, layers)
      if (merged) {
        sheet.getContext("2d").drawImage(tile, index % columns * size, Math.floor(index / columns) * size)
      } else {
        const dir = String(order + 1).padStart(2, "0") + "_" + item.id
        const name = dir + "/" + String(i + 1).padStart(3, "0") + ".png"
        files.push({ name, data: new Uint8Array(await (await png(tile)).arrayBuffer()) })
      }
      progress.textContent = "正在生成 " + (++index) + " / " + total
    }
  }
  const blob = merged ? await png(sheet) : new Blob([zip(files)], { type: "application/zip" })
  const link = document.createElement("a")
  link.href = URL.createObjectURL(blob)
  link.download = character + "_" + total + (merged ? "_frames_" + columns + "cols.png" : "_frames.zip")
  link.click()
  setTimeout(() => URL.revokeObjectURL(link.href), 30000)
}
