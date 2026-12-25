// Temporary loopback server and throwaway Chromium context. Exercises Pages subpaths.
const { chromium } = require("playwright-core")
const { createServer } = require("node:http")
const { createReadStream, existsSync, statSync } = require("node:fs")
const { join, resolve } = require("node:path")

const root = resolve(__dirname, "../../.tmp/export/web-probe")
const mime = { wasm: "application/wasm", html: "text/html", js: "application/javascript" }
const server = createServer((request, response) => {
  const match = /^\/Tactics\/([a-z0-9_.-]*)$/i.exec(request.url)
  const name = match && (match[1] || "index.html")
  const file = name && join(root, name)
  if (!file || !existsSync(file) || !statSync(file).isFile()) {
    response.writeHead(404).end()
    return
  }
  response.writeHead(200, {
    "Content-Type": mime[name.split(".").pop()] || "application/octet-stream",
    "Content-Length": statSync(file).size,
  })
  createReadStream(file).pipe(response)
})

async function test() {
  await new Promise(done => server.listen(0, "127.0.0.1", done))
  const browser = await chromium.launch({
    executablePath: process.env.CHROME,
    args: ["--enable-unsafe-swiftshader"],
  })
  try {
    const page = await browser.newPage({ viewport:{width:1280,height:800} })
    const errors = []
    page.on("console", msg => {
      const text = msg.text()
      if (text.includes("WEB_PROBE") || /ERROR:|WARNING:/.test(text)) console.log(text.slice(0,400))
      if (/ERROR:|WEB_PROBE FAIL/.test(text)) errors.push(text)
    })
    page.on("pageerror", e => errors.push(e.message))
    page.on("response", r => {
      console.log(r.status(), r.url())
      if (r.status() >= 400) errors.push(r.url())
    })
    try {
      await page.goto("http://127.0.0.1:" + server.address().port + "/Tactics/")
      for (const marker of ["SAVED", "RESTORED"]) {
        if (marker === "RESTORED") await page.reload()
        const ready = page.waitForEvent("console", {
          predicate: m => m.text().includes("WEB_PROBE " + marker) || errors.length > 0,
          timeout: 120000,
        })
        await page.click("#play")
        await ready
        if (errors.length) throw Error(errors.join("\n"))
        if (marker === "SAVED") {
          // Reload only after the asynchronous user:// filesystem sync actually completed.
          let persisted = false
          for (let poll = 0; poll < 60 && !persisted; poll++) {
            await page.waitForTimeout(500)
            persisted = await page.evaluate(async () => {
              const read = request => new Promise((resolve, reject) => {
                request.onsuccess = () => resolve(request.result)
                request.onerror = () => reject(request.error)
              })
              const db = await read(indexedDB.open("/userfs"))
              const store = db.transaction("FILE_DATA").objectStore("FILE_DATA")
              const [keys, entries] = await Promise.all([read(store.getAllKeys()), read(store.getAll())])
              db.close()
              return keys.some((key,i) => {
                if (!key.includes("campaign_saves") || !key.endsWith(".json") || !entries[i].contents) return false
                const data = JSON.parse(new TextDecoder().decode(entries[i].contents))
                return !!data.attempt?.battle_record
              })
            })
          }
          if (!persisted) throw Error("No saved battle in IndexedDB")
        }
      }
    } finally {
      await page.screenshot({ path: resolve(root, "../../web-probe.png") })
    }
  } finally {
    await browser.close()
  }
}
test().catch(e => { console.error(e); process.exitCode=1 }).finally(() => server.close())
