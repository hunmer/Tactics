// 松风村几何样板。桥、车、粮堆、矮墙以一格为单位，+Y 朝上，原点为占地中心。
import { execFileSync } from "node:child_process"
import { createHash } from "node:crypto"
import { readFile, writeFile } from "node:fs/promises"
import { join } from "node:path"
import { BUILTIN_CONTENT_ROOT, GAME_ROOT } from "../game-paths.mjs"

const plugin = new URL("../game_data/plugins/parametric-topdown-pixel-architecture/", import.meta.url)
for (const name of ["util", "catalog", "materials", "geometry", "cedar", "glb"]) {
	await import(new URL("js/" + name + ".js", plugin))
}
const { TB } = globalThis
const cedar = JSON.parse(await readFile(new URL("samples/ch03_cedar_cottage/recipe.json", plugin)))
const slate = { ...cedar.profile.params, gableDoor: true, windowX: 0, pitch: 38.5, depth: 4.0 }
const colors = {
	masonry: "a89d89", cap: "cfc3ae", joint: "62594e", plank: "ae7445", frame: "714629",
	iron: "484952", grain: "e2bb77", roof: "607994", roof_edge: "33485d", accent: "788ba1",
}
const swatches = new Map()
function png(role) {
	if (!colors[role]) return Buffer.from(cedar.config.partOverrides[role].texture.split(",")[1], "base64")
	if (!swatches.has(role)) {
		const data = execFileSync("ffmpeg", ["-v","error","-f","rawvideo","-pix_fmt","rgb24","-s","1x1",
			"-i","pipe:0","-frames:v","1","-f","image2pipe","-c:v","png","pipe:1"], { input: Buffer.from(colors[role],"hex") })
		swatches.set(role, data)
	}
	return swatches.get(role)
}
function build(w, d, create) {
	const b = new TB.MeshBuilder()
	b.setFootprint(w, d)
	const box = (role,x,y,z,sx,sy,sz,t=1) => b.box([x,y,z],[sx,sy,sz],role,[t,t,t])
	create(box, b)
	return b.finish()
}

function wall() {
	return build(4, 1, box => {
		// 短边弯回原画左端，仍在 4×1 阻挡范围内。
		box("joint",0,0.24,0.26,3.96,0.48,0.43)
		box("joint",-1.76,0.24,-0.22,0.43,0.48,0.5)
		for (let row=0;row<3;row++) {
			const y = 0.09+row*0.18
			const count = row === 1 ? 7 : 8
			for (let i=0;i<count;i++) {
				box(row===2?"cap":"masonry",-2+(i+0.5)*4/count,y,0.26,4/count-0.014,0.166,0.47,1-(i+row)%3*0.07)
			}
			box(row===2?"cap":"masonry",-1.76,y,-0.24,0.47,0.166,0.50)
		}
	})
}

function crates() {
	return build(2, 2, (box,b) => {
		for (const [x,y,z] of [[-0.48,0,-0.48],[-0.48,0.82,-0.48],[-0.48,0,0.42],[0.42,0,-0.48]]) {
			box("plank",x,y+0.41,z,0.76,0.76,0.76)
			for (const s of [-1,1]) {
				for (const t of [-1,1]) {
					box("frame",x+s*0.37,y+0.41,z+t*0.37,0.08,0.82,0.08)
					box("frame",x,y+0.41+s*0.37,z+t*0.37,0.70,0.08,0.08)
					box("frame",x+t*0.37,y+0.41+s*0.37,z,0.08,0.08,0.70)
				}
				box("frame",x,y+0.41,z+s*0.384,0.035,0.70,0.02)
				box("frame",x+s*0.384,y+0.41,z,0.02,0.70,0.035)
			}
			b.beam([x-0.32,y+0.79,z-0.32],[x+0.32,y+0.79,z+0.32],0.06,"frame",0.04)
		}
		// 袋子用收口的八边形截面叠放。
		for (const [x,y,z] of [[0.26,0,0.49],[0.73,0,0.42],[0.44,0.34,0.51]]) {
			const ring = (r,h) => Array.from({length:8},(_,i) => {
				const a=(i+0.5)*Math.PI/4
				return [x+0.26*r*Math.cos(a),y+h,z+0.43*r*Math.sin(a)]
			})
			const rings = [ring(0.78,0),ring(1,0.15),ring(0.8,0.31),ring(0.46,0.36)]
			for (const [i,r] of rings.slice(1).entries()) for (let j=0;j<8;j++) {
				const k=(j+1)%8
				b.face([rings[i][j],r[j],r[k],rings[i][k]],"grain")
			}
			b.face(rings.at(-1).reverse(),"grain")
		}
	})
}

function wagon() {
	return build(3, 2, (box,b) => {
		box("frame",0,0.57,-0.15,1.48,0.2,1.68)
		for (const s of [-1,1]) {
			box("frame",s*0.47,0.48,0.85,0.1,0.1,1.08)
			box("frame",s*0.64,1.24,-0.15,0.09,1.18,0.09)
			for (let i=0;i<8;i++) box("iron",s*0.64,1.24,-0.89+i*1.48/7,0.056,1.18,0.056)
			for (let i=1;i<6;i++) box("iron",-0.64+i*1.28/6,1.24,-0.15+s*0.74,0.056,1.18,0.056)
			box("iron",0,0.42,-0.15+s*0.57,1.96,0.1,0.1)
			for (const side of [-1,1]) {
				const x=side*0.88, z=-0.15+s*0.57
				const rim = i => [x,0.42+0.37*Math.sin(i*Math.PI/6),z+0.37*Math.cos(i*Math.PI/6)]
				for (let i=0;i<12;i++) {
					b.beam(rim(i),rim(i+1),0.105,"frame",0.13)
					if (i%2===0) b.beam([x,0.42,z],rim(i),0.059,"plank")
				}
				box("frame",x,0.42,z,0.24,0.19,0.19)
			}
		}
		box("frame",0,1.84,-0.15,1.48,0.15,1.68)
		for (let i=0;i<5;i++) box("plank",(i-2)*0.26,1.93,-0.15,0.247,0.06,1.52,1-i%2*0.09)
	})
}

function bridge() {
	return build(5, 4, (box,b) => {
		// 两排可行走格保持原地表高度。薄面板盖住旧路面，拱脚向水面下延伸。
		box("joint",0,-0.065,0,5,0.13,2.84)
		for (let i=0;i<10;i++) for(let j=0;j<5;j++) {
			box("masonry",i*0.5-2.25,0.001,(j-2)*0.5,0.486,0.022,0.488,1-(i+j)%3*0.055)
		}
		for (const s of [-1,1]) {
			const z=s*1.42
			for (const x of [-2,2]) box("masonry",x,-0.37,z,1,0.8,0.5)
			for (let i=0;i<12;i++) {
				const x=-1.5+i/4, y=t=>-0.52+0.47*Math.sqrt(Math.max(0,1-(t/1.5)**2))
				b.beam([x,y(x),z],[x+0.25,y(x+0.25),z],0.44,"masonry",0.17)
			}
			for (let i=0;i<10;i++) {
				const x=i*0.5-2.25, h=(i===0||i===9) ? 0.56 : 0.37
				box("masonry",x,h/2,z,0.489,h,0.40,1-i%2*0.1)
				box("cap",x,h+0.055,z,0.494,0.11,0.46)
			}
		}
	})
}
for (const [id, mesh] of Object.entries({
	ch03_slate_cottage: TB.Cedar.build(slate),
	ch03_village_stone_bridge: bridge(),
	ch03_iron_cage_wagon: wagon(),
	ch03_plaza_grain_crates: crates(),
	ch03_low_fieldstone_wall: wall(),
})) {
	const source = await readFile(join(BUILTIN_CONTENT_ROOT,"buildings",id,"sheet.webp"))
	const tiles = Object.fromEntries(Object.keys(mesh.roles).map(role=>[role,role]))
	const glb = await TB.exportGlb(mesh,tiles,png,{
		assetId:id, sheetSha256:createHash("sha256").update(source).digest("hex"),
		...(id==="ch03_slate_cottage" ? {params:slate} : {}),
	})
	await writeFile(join(GAME_ROOT,"assets/buildings",id,"model.glb"),glb)
	console.log(id,mesh.footprint,mesh.triangles/3,"triangles")
}
