// Temporary loopback server and throwaway Chromium context. Exercises Pages subpaths.
const { chromium } = require("playwright-core")
const { createServer } = require("node:http")
const { createReadStream, existsSync, statSync } = require("node:fs")
const { join, resolve } = require("node:path")

const root = resolve(__dirname, "../../.tmp/export/web-probe")
const firstRun = ['opening', 'LAUNCH 1', 'ATTACK false 0', 'ATTACK false 1',
  'ATTACK true 0', 'ATTACK true 1', 'SAVED']
const mime = { wasm: "application/wasm", html: "text/html", js: "application/javascript" }
let firstMapAttempts = 0
const server = createServer((request, response) => {
  const match = /^\/Tactics\/([a-z0-9_.-]*)$/i.exec(request.url)
  const name = match && (match[1] || "index.html")
  const file = name && join(root, name)
  if (name && name.startsWith("battle_ch01-") && ++firstMapAttempts === 1) {
    response.writeHead(503).end()
    return
  }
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

async function testLandscape(page) {
  const game = page.frame({name:'game'})
  for (const [width,height] of [[390,844],[844,390],[320,568],[1280,800]]) {
    await page.setViewportSize({width,height})
    await game.waitForFunction(([w,h]) => innerWidth === Math.max(w,h) && innerHeight === Math.min(w,h), [width,height])
    const target = await game.evaluate(() => {
      const r = document.querySelector('#play').getBoundingClientRect()
      window.hit = false
      document.querySelector('#play').addEventListener('click', e => {
        e.stopImmediatePropagation()
        window.hit = true
      }, {capture:true,once:true})
      return [r.x+r.width/2,r.y+r.height/2]
    })
    const [x,y] = target
    await page.mouse.click(...(height > width ? [width-y,x] : [x,y]))
    if (!await game.evaluate(() => window.hit)) throw Error('Missed play button at '+width+'x'+height)
  }
}

async function testFailures(page) {
  // Use a fresh document and shorten only the download timers.
  await page.evaluate(async () => {
    const delay = window.setTimeout.bind(window)
    window.setTimeout = (fn, ms) => delay(fn, ms === 15000 ? 30 : (ms >= 300000 ? ms : 1))
    let calls = 0
    window.fetch = (file,{signal}) => {
      calls++
      if (calls === 1) return new Promise((_,reject) => signal.addEventListener('abort',()=>reject(Error('stall'))))
      if (calls === 2) return Promise.resolve(new Response('b'))
      if (calls === 3) return Promise.resolve(new Response('a'))
      return Promise.reject(Error("offline"))
    }
    const pack = {file:'mock',bytes:1,sha256:'ca978112ca1bbdcafac231b39a23dc4da786eff8147c4e72b9807785afee48bb'}
    const bytes = await download(pack,'test')
    if (calls !== 3 || bytes[0] !== 97 || document.querySelector('progress').value !== 1) throw Error('Retry or progress failed')
    const state = window.loadSamplePack('mock','/mock.zip',1,pack.sha256,'test')
    for (let i=0; i<50 && !state.done; i++) await new Promise(resolve => delay(resolve,10))
    if (!state.done || !state.error.includes('offline') || calls !== 6) throw Error('Retries did not terminate')
  })
  console.log("Stall, bad digest, offline and bounded retries passed")
}

// Godot flushes user:// asynchronously. Inspect the primary file, never the backup.
async function waitForSave(page, ending) {
  let persisted = false
  for (let poll = 0; poll < 60 && !persisted; poll++) {
    await page.waitForTimeout(500)
    persisted = await page.evaluate(async ending => {
      const read = request => new Promise((resolve, reject) => {
        request.onsuccess = () => resolve(request.result)
        request.onerror = () => reject(request.error)
      })
      const db = await read(indexedDB.open("/userfs"))
      const store = db.transaction("FILE_DATA").objectStore("FILE_DATA")
      const [keys, entries] = await Promise.all([read(store.getAllKeys()), read(store.getAll())])
      db.close()
      if (!ending && !keys.some((key,i) => key.endsWith('/web_quality.cfg') &&
          new TextDecoder().decode(entries[i].contents).includes('quality="low"'))) return false
      return keys.some((key,i) => {
        if (!key.includes("campaign_saves") || !key.endsWith(".json") || !entries[i].contents) return false
        const data = JSON.parse(new TextDecoder().decode(entries[i].contents))
        return ending ? data.completed_levels?.length === 2 && data.story_cursor?.flow === "ch02"
              && data.story_cursor.stage === "after" && !data.attempt : !!data.attempt?.battle_record
      })
    }, ending)
  }
  if (!persisted) throw Error("Missing IndexedDB save, ending="+ending)
}

// Software rendering can take minutes in CI. Only the next expected milestone
// gets a new deadline. The last ATTACK and SAVED can arrive in the same frame.
function trackProbe(page, errors) {
  const seen = new Set()
  page.on('console', msg => {
    const match = /^WEB_PROBE (ATTACK (?:true|false) \d+|LAUNCH \d+|\w+)(?: |$)/.exec(msg.text())
    if (match) seen.add(match[1])
  })
  return async function waitFor(markers, timeout = 120000) {
    for (const marker of markers) {
      if (!seen.has(marker) && !errors.length) {
        try {
          await page.waitForEvent('console', {
            predicate: () => seen.has(marker) || errors.length > 0,
            timeout,
          })
        } catch (error) {
          throw Error('Waiting for WEB_PROBE '+marker+' after '+[...seen].join(', '), {cause:error})
        }
      }
      if (errors.length) throw Error(errors.join('\n'))
      seen.delete(marker)
    }
  }
}

async function test() {
  await new Promise(done => server.listen(0, "127.0.0.1", done))
  const browser = await chromium.launch({
    executablePath: process.env.CHROME,
    args: ["--enable-unsafe-swiftshader"],
  })
  try {
    const page = await browser.newPage({ viewport:{width:1280,height:800} })
    const errors = []
    const packs = []
    const cast = []
    const intro = ['cast_ch00', 'cast_ch00_ch01', 'cast_ch00_ch02']
    const first = ['cast_ch01', 'cast_ch01_ch02']
    function checkCast(expected) {
      if ([...cast].sort().join() !== expected.sort().join()) errors.push('Unexpected media packs '+cast)
    }
    let nextChapter = false
    let wardrobe = false
    page.on("console", msg => {
      const text = msg.text()
      if (text === 'WEB_PROBE NEXT') nextChapter = true
      if (text === 'WEB_PROBE WARDROBE') wardrobe = true
      const launch = /^WEB_PROBE LAUNCH (\d+) (\d+) (\d+)$/.exec(text)
      if (launch) {
        page.mouse.click(Number(launch[2]), Number(launch[3])).catch(e => errors.push(e.message))
      }
      if (text.includes("WEB_PROBE") || /ERROR:|WARNING:/.test(text)) console.log(text.slice(0,400))
      if (/ERROR:|WEB_PROBE FAIL|幕 BGM 资产缺失/.test(text)) errors.push(text)
    })
    page.on("pageerror", e => errors.push(e.message))
    page.on("response", r => {
      console.log(r.status(), r.url())
      const media = /\/(cast_[a-z0-9_]+)-[a-f0-9]+\.zip$/.exec(r.url())?.[1]
      if (media && r.ok()) cast.push(media)
      if (/\/ch00-[a-f0-9]+\.zip$/.test(r.url())) checkCast(intro)
      const pack = /\/(battle\w*|wardrobe)-[a-f0-9]+\.zip$/.exec(r.url())?.[1]
      if (pack && r.ok()) {
        if (pack === 'battle_ch02' && !nextChapter) errors.push("Second map fetched too early")
        if (pack === 'wardrobe' && !wardrobe) errors.push("Optional mounts fetched too early")
        packs.push(pack)
      }
      if (r.status() >= 400 && !(r.status() === 503 && pack === 'battle_ch01')) errors.push(r.url())
    })
    try {
      await page.goto("http://127.0.0.1:" + server.address().port + "/Tactics/")
      await testLandscape(page)
      await testFailures(page.frame({name:"game"}))
      await page.reload()
      const waitFor = trackProbe(page, errors)
      // This guard only reports loader failures. Each milestone owns its timeout.
      const game = page.frameLocator('iframe[name="game"]')
      const failedLoad = game.locator('#play',{hasText:'重新加载'}).waitFor({timeout:0}).then(async () => {
        throw Error(await game.locator('#status').innerText())
      })
      await page.frame({name:"game"}).evaluate(() => {
        window.stages = []
        new MutationObserver(() => {
          const status = document.querySelector('#status').textContent
          if (window.stages.at(-1) !== status) window.stages.push(status)
        }).observe(document.querySelector('#status'),{childList:true})
      })
      for (const marker of ["SAVED", "RESTORED"]) {
        if (marker === "RESTORED") {
          packs.length = 0
          cast.length = 0
          await page.reload()
          // A denied fullscreen request must not prevent restoring a saved game.
          await page.evaluate(() => {
            document.documentElement.requestFullscreen = () => Promise.reject(new TypeError("Denied"))
          })
        }
        await game.locator("#play").click()
        if (marker === "SAVED") {
          await page.waitForFunction(() => document.fullscreenElement === document.documentElement)
        }
        await Promise.race([waitFor(marker === 'SAVED' ? firstRun : ['resume', 'RESTORED']), failedLoad])
        checkCast([...(marker === 'SAVED' ? intro : ['cast_ch00_ch01']), ...first])
        if (errors.length) throw Error(errors.join("\n"))
        if (marker === "SAVED") {
          await page.waitForTimeout(2500)
          const fps = await page.evaluate(() => new Promise(resolve => {
            const start = performance.now()
            let frames = 0
            function tick() {
              frames++
              const elapsed = performance.now() - start
              if (elapsed > 9000) resolve(frames*1000/elapsed)
              else requestAnimationFrame(tick)
            }
            requestAnimationFrame(tick)
          }))
          console.log("Battle animation frames/s",fps.toFixed(2))
          const stages = await page.frame({name:"game"}).evaluate(() => window.stages)
          if (firstMapAttempts !== 2 || packs.join() !== 'battle_common,battle_ch01' ||
              !stages.some(s=>s.includes('重试')) || !stages.some(s=>s.includes('布置地形')) ||
              !stages.some(s=>s.includes('准备攻击特效'))) {
            throw Error('Missing retry or launch UI '+JSON.stringify(stages))
          }
          await page.keyboard.press('F8')
          await waitForSave(page, false)
        }
      }
      await Promise.race([waitFor(['NEXT', 'LAUNCH 2', 'CLEARED'], 180000), failedLoad])
      checkCast([...intro.slice(1), ...first, 'cast_ch02'])
      if (errors.length) throw Error(errors.join("\n"))
      if (packs.join() !== 'battle_common,battle_ch01,battle_ch02') throw Error('Unexpected battle packs '+packs)
      await waitForSave(page, true)
      console.log("Ending persisted")
      packs.length = 0
      cast.length = 0
      await page.reload()
      await game.locator("#play").click()
      await Promise.race([waitFor(['resume', 'WARDROBE', 'REPLAY']), failedLoad])
      checkCast(['cast_ch00_ch02','cast_ch01_ch02','cast_ch02'])
      if (errors.length) throw Error(errors.join("\n"))
      if (packs.join() !== 'battle_common,battle_ch02,wardrobe') throw Error('Unexpected replay packs '+packs)
    } finally {
      await page.screenshot({ path: resolve(root, "../../web-probe.png") })
    }
  } finally {
    await browser.close()
  }
}
test().catch(e => { console.error(e); process.exitCode=1 }).finally(() => server.close())
