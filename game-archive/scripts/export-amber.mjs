// 导出暖石阶镇与双钟河市的参数化模型。用法: node scripts/export-amber.mjs [amber_steps_town|amber_city] [建筑...]
import { readFile, writeFile, mkdir } from "node:fs/promises"
import { execFileSync } from "node:child_process"
import { createHash } from "node:crypto"
import { join } from "node:path"
import { GAME_ROOT, REPO_ROOT, BUILTIN_CONTENT_ROOT } from "../game-paths.mjs"

const plugin = new URL("../game_data/plugins/parametric-topdown-pixel-architecture/", import.meta.url)
for (const name of ["util","catalog","materials","geometry","glb","amber","amber-city"]) await import(new URL("js/"+name+".js",plugin))
const { TB } = globalThis
const cache = new Map()
function texture(role,palette) {
  const key = role+palette[role]
  if (!cache.has(key)) {
    const rgb = Buffer.from(TB.Amber.pixels(role,palette).filter((_,i)=>i%4!==3))
    cache.set(key,execFileSync("ffmpeg",["-v","error","-f","rawvideo","-pix_fmt","rgb24","-s","32x32","-i","pipe:0","-frames:v","1","-f","image2pipe","-c:v","png","pipe:1"],{input:rgb}))
  }
  return cache.get(key)
}

// 工作室先在临时目录生成单栋模型，再替换游戏文件。
const args = process.argv.slice(2)
const stage = args[0] === "--stage" ? args.splice(0,2)[1] : null
const [only,...kinds] = args
for (const town of ["amber_steps_town","amber_city"]) {
  if (only && only!==town) continue
  const recipe = JSON.parse(await readFile(stage ? join(stage,"recipe.json") : new URL(`samples/${town}/recipe.json`,plugin)))
  const city = town==="amber_city", prefix = city ? "ac_" : "amber_"
  for (const [kind,params] of Object.entries(recipe.buildings)) {
    if (kinds.length && !kinds.includes(kind)) continue
    const id = prefix+kind
    const source = await readFile(join(BUILTIN_CONTENT_ROOT,"buildings",id,"sheet.png")).catch(e=>{
      if (e.code!=="ENOENT") throw e
      return readFile(join(REPO_ROOT,"tactical_maps",recipe.id,"buildings/sheets_2048x512",id+"_sheet.png"))
    })
    const mesh = city ? TB.AmberCity.build(kind,params) : TB.Amber.build(kind,params)
    const tiles = Object.fromEntries(Object.keys(mesh.roles).map(role=>[role,role]))
    const glb = await TB.exportGlb(mesh,tiles,role=>texture(role,(city ? TB.AmberCity : TB.Amber).paint),{assetId:id,params,sheetSha256:createHash("sha256").update(source).digest("hex")})
    const dir = join(stage || GAME_ROOT,"assets/buildings",id)
    await mkdir(dir,{recursive:true})
    await writeFile(join(dir,"model.glb"),glb)
    console.log(id,mesh.triangles/3,Object.keys(mesh.roles).length,mesh.footprint,mesh.bounds.size.map(n=>+n.toFixed(2)))
  }
}
