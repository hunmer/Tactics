// node game-archive/scripts/fit-cedar.mjs [可选：LibTV 导出的原始 2048×2048 九宫格]
// 默认复用已拆好的材质和人工校准。传入九宫格时重新生成首版配方。
import { writeFileSync, unlinkSync } from "node:fs"
import { execFileSync } from "node:child_process"
import { createHash } from "node:crypto"
import { readFile, writeFile, mkdir } from "node:fs/promises"
import { join } from "node:path"
import { GAME_ROOT, REPO_ROOT, BUILTIN_CONTENT_ROOT } from "../game-paths.mjs"

const plugin = new URL("../game_data/plugins/parametric-topdown-pixel-architecture/", import.meta.url)
for (const name of ["util", "catalog", "materials", "geometry", "cedar", "view", "renderer", "glb"]) {
	await import(new URL("js/" + name + ".js", plugin))
}
const { TB } = globalThis
const id = "ch03_cedar_cottage"
const sample = new URL("samples/" + id + "/recipe.json", plugin)
const folder = join(GAME_ROOT, "assets/buildings", id)
const out = join(REPO_ROOT, ".tmp/cedar")
await mkdir(out, { recursive: true })
const hash = data => createHash("sha256").update(data).digest("hex")
function convert(input, args) {
	// 大图经 stdin/stdout 同时收发在 macOS 上可能阻塞。只用管道接收输出。
	const file = join(out,"input-" + process.pid)
	writeFileSync(file,input)
	try {
		return execFileSync("ffmpeg", ["-nostdin","-v","error",...args.map(v => v === "pipe:0" ? file : v),"pipe:1"],
			{ timeout:15000, killSignal:"SIGKILL", maxBuffer:24*1024**2 })
	} finally {
		unlinkSync(file)
	}
}
function decode(png, w, h) {
	const pixels = convert(png, ["-i", "pipe:0", "-pix_fmt", "rgba", "-f", "rawvideo"])
	if (pixels.length !== w*h*4 || png.readUInt32BE(16) !== w) throw Error("预期 PNG 尺寸 " + w + "×" + h)
	return pixels
}
const encode = ({data, width, height}) => convert(data, [
	"-f", "rawvideo", "-pix_fmt", "rgba", "-s", width+"x"+height, "-i", "pipe:0", "-f", "image2pipe", "-c:v", "png"
])
const sheet = await readFile(join(folder,"sheet.png"))
const rgba = decode(sheet,2048,512)
const frames = Array.from({ length:4 }, (_,i) => TB.cropRGBA(rgba,2048,i*512,0,512,512))

// 图集补不可见面。原图的可见平面用四角双线性采样，不把整张等距图投到墙上。
function parts(atlas) {
	const result = {}
	function samplePlane(role, image, stride, [tl,tr,br,bl], from, size=128) {
		const data = Buffer.alloc(size*size*4)
		for (let j=0;j<size;j++) for (let i=0;i<size;i++) {
			const u=(i+0.5)/size, v=(j+0.5)/size
			const [x,y] = [0,1].map(k => Math.floor((1-v)*(tl[k]*(1-u)+tr[k]*u)+v*(bl[k]*(1-u)+br[k]*u)))
			const src=(x+y*stride)*4
			if (!image[src+3]) throw Error(role + " 采到透明背景")
			data.set(image.subarray(src,src+4), (j*size+i)*4)
		}
		const png=encode({data,width:size,height:size})
		result[role]={texture:"data:image/png;base64,"+png.toString("base64"), textureFrom:from}
	}
	const rect=(role,x,y,w,h) => samplePlane(role,atlas,2048,[[x,y],[x+w,y],[x+w,y+h],[x,y+h]],"General Image 3 · 杉木屋拆图")
	rect("door",110,687,470,676)
	rect("window",829,829,390,373)
	rect("wood",1370,688,668,664)
	rect("trim",6,1370,668,665)
	rect("roof_edge",686,1371,666,328)
	rect("accent",1372,1371,666,110)
	samplePlane("roof",frames[0],512,[[136,189],[397,58],[481,189],[219,318]],"原图 0 · 屋面",256)
	samplePlane("stone",frames[1],512,[[49,287],[295,409],[295,464],[49,342]],"原图 1 · 背侧石基")
	rect("wall",687,5,673,565)
	return result
}
if (process.argv[2]) {
	const atlas = await readFile(process.argv[2])
	const points = TB.Cedar.annotations()
	const { params, view } = TB.Cedar.fit(points)
	const profile = {style:"forest",typeId:"house",kind:0,categoryId:"residential",shapeSeed:60421,detailSeed:101,appearanceSeed:101,params}
	const calibration = {sourceSha256:hash(sheet), primary:0, points, labels:TB.Cedar.labels, mirrored:false,
		atlasSha256:hash(atlas), model:"General Image 3", project:"317a84da26544f4388ba0569444e0fb0", node:"i-SJJZBkP4wY"}
	const config = {...profile,styleId:profile.style,look:0,view,render:{antialias:false,background:0},
		partOverrides:parts(decode(atlas,2048,2048)),calibration}
	await writeFile(sample, JSON.stringify({tool:"topdown-building-studio-web",toolVersion:"1.2",version:1,profile,config},null,2)+"\n")
}
const recipe = JSON.parse(await readFile(sample))
const {config} = recipe
if (config.calibration.sourceSha256 !== hash(sheet)) throw Error("原图已变化，需重新校准")
const mesh = TB.Cedar.build(config.params)
const view = TB.prepareView(mesh.bounds, config.view)
const textures = {}, tiles = {}
for (const role of Object.keys(mesh.roles)) {
	const png=Buffer.from(config.partOverrides[role].texture.split(",")[1],"base64")
	const w=png.readUInt32BE(16)
	const data=new Uint8ClampedArray(decode(png,w,w))
	textures[role]=png
	tiles[role]={w,h:w,data,mips:TB.makeMips(data,w,w),role}
}
const glb = await TB.exportGlb(mesh,tiles,tile=>textures[tile.role],{
	profile:recipe.profile, calibration:config.calibration,
	sheetSha256:hash(await readFile(join(BUILTIN_CONTENT_ROOT,"buildings",id,"sheet.webp"))),
	geometrySha256:hash(await readFile(new URL("js/cedar.js",plugin)))
})
const render = yaw => TB.renderFrame(mesh,tiles,view,yaw,config.render)
const projected = view.yaws.map(render)
const metrics = projected.map((frame,i) => TB.Cedar.metrics(mesh,view,i,frames[i],frame,config.calibration.points[i]))
const row = TB.composeSheet(projected)
await writeFile(join(out,"four.png"),encode(row))
const other = TB.composeSheet([22.5,67.5,112.5,157.5].map(render))
await writeFile(join(out,"angles.png"),encode(other))
await writeFile(join(out,"comparison.png"),encode({width:2048,height:1536,data:Buffer.concat([rgba,Buffer.from(row.data),Buffer.from(other.data)])}))
console.log({metrics, triangles:mesh.triangles/3, footprint:mesh.footprint, yaws:view.yaws})
if (metrics.some(m => m.iou<0.90 || m.meanPx>4)) throw Error("未通过四向轮廓 / 地基门槛")
await writeFile(join(BUILTIN_CONTENT_ROOT,"buildings",id,"model.glb"),glb)
