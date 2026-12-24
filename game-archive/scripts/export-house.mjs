// 从仓库内原配方重建样板。FFmpeg 仅负责 PNG 编解码。
import { execFileSync } from "node:child_process"
import { createHash } from "node:crypto"
import { readFile, writeFile } from "node:fs/promises"
import { join } from "node:path"
import { BUILTIN_CONTENT_ROOT, GAME_ROOT } from "../game-paths.mjs"

const plugin = new URL("../game_data/plugins/parametric-topdown-pixel-architecture/js/", import.meta.url)
for (const name of ["util", "catalog", "atlases", "materials", "geometry", "glb"]) {
	await import(new URL(name + ".js", plugin))
}
const { TB } = globalThis
const hash = bytes => createHash("sha256").update(bytes).digest("hex")
const directory = join(GAME_ROOT, "assets/buildings/spacious_house")
const source = await readFile(join(directory, "recipe.json"))
const recipe = JSON.parse(source)
const mesh = TB.buildBuilding(recipe.profile)
const atlas = TB.BUILTIN_ASSETS.atlases.find(a => a.id === recipe.style.geometry)
const png = Buffer.from(atlas.data.split(",")[1], "base64")
function convert(input, args) {
	return execFileSync("ffmpeg", ["-v", "error", ...args, "pipe:1"], { input, maxBuffer: 8 * 1024 ** 2 })
}
const pixels = convert(png, ["-i", "pipe:0", "-pix_fmt", "rgba", "-f", "rawvideo"])
const sources = TB.atlasSources(TB.makeAtlas(new Uint8ClampedArray(pixels), atlas.size))
const tiles = TB.buildTiles(sources, recipe.profile)
const bytes = await TB.exportGlb(mesh, tiles, ({ data, w, h }) => convert(data, [
	"-f", "rawvideo", "-pix_fmt", "rgba", "-s", w + "x" + h, "-i", "pipe:0", "-f", "image2pipe", "-c:v", "png"
]), {
	profile: recipe.profile, recipeSha256: hash(source),
	sheetSha256: hash(await readFile(join(BUILTIN_CONTENT_ROOT, "buildings/spacious_house/sheet.webp"))),
	substituteAtlas: atlas.id, atlasSha256: hash(png),
	geometrySha256: hash(await readFile(new URL("geometry.js", plugin)))
})
await writeFile(join(BUILTIN_CONTENT_ROOT, "buildings/spacious_house/model.glb"), bytes)
console.log("spacious_house", mesh.footprint, Object.keys(mesh.roles), hash(bytes))
