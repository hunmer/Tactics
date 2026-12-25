import test from "node:test"
import assert from "node:assert/strict"
import { readFile } from "node:fs/promises"
import { join } from "node:path"
import { createHash } from "node:crypto"
import { BUILTIN_CONTENT_ROOT } from "../game-paths.mjs"

const plugin = new URL("../game_data/plugins/parametric-topdown-pixel-architecture/", import.meta.url)
for (const name of ["util", "catalog", "materials", "geometry", "glb", "amber", "amber-city"]) {
	await import(new URL("js/" + name + ".js", plugin))
}
const { TB } = globalThis
function parse(bytes) {
	const b = Buffer.from(bytes)
	assert.equal(b.toString("ascii", 0, 4), "glTF")
	assert.equal(b.readUInt32LE(4), 2)
	assert.equal(b.readUInt32LE(8), b.length)
	const end = 20 + b.readUInt32LE(12)
	const doc = JSON.parse(b.toString("utf8", 20, end))
	assert.equal(end + 8 + doc.buffers[0].byteLength, b.length)
	function read(index) {
		const a = doc.accessors[index]
		const view = doc.bufferViews[a.bufferView]
		const ArrayType = a.componentType === 5125 ? Uint32Array : Float32Array
		return new ArrayType(b.buffer, b.byteOffset + end + 8 + view.byteOffset, view.byteLength / 4)
	}
	return { doc, read }
}

for (const [id, triangles, roles, side] of [["spacious_house", 768, 9, 8.24], ["medieval_watchtower", 1850, 8, 4.24]]) {
	test(id + " 顶点、材质、绕序与可编辑配方", async () => {
		const source = id === "spacious_house" ? await readFile(join(BUILTIN_CONTENT_ROOT, "buildings", id, "recipe.json")) : null
		// 瞭望塔仅用于网格回归测试，不依赖客户端留档。
		const profile = source ? JSON.parse(source).profile : {
		  "style": "castle_medieval",
		  "typeId": "watchtower",
		  "kind": 0,
		  "categoryId": "defense",
		  "shapeSeed": 60421,
		  "detailSeed": 101,
		  "appearanceSeed": 101,
		  "params": {
		    "width": 4,
		    "depth": 4,
		    "floors": 3,
		    "pitch": 32,
		    "eave": 0.55,
		    "windows": 2,
		    "roof": 0,
		    "porch": true,
		    "balcony": true,
		    "ornament": true,
		    "height": 8,
		    "bays": 3
		  }
		}
		const mesh = TB.buildBuilding(profile)
		assert.deepEqual(mesh.footprint, [side, side])
		assert.equal(mesh.bounds.min[1], 0)
		const tiles = Object.fromEntries(TB.PAINT_ROLES.map(role => [role, true]))
		// 只测属性时用同一张 1×1 PNG，样板另外检查实际导出的文件。
		const png = Buffer.from("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=", "base64")
		const encode = m => TB.exportGlb(m, tiles, () => png)
		const bytes = id === "spacious_house"
			? await readFile(join(BUILTIN_CONTENT_ROOT, "buildings/spacious_house/model.glb"))
			: await encode(mesh)
		const { doc, read } = parse(bytes)
		const { extras, primitives } = doc.meshes[0]
		if (id === "spacious_house") {
			const hash = data => createHash("sha256").update(data).digest("hex")
			assert.equal(extras.recipeSha256, hash(source))
			assert.equal(extras.sheetSha256, hash(await readFile(join(BUILTIN_CONTENT_ROOT, "buildings/spacious_house/sheet.webp"))))
			assert.equal(extras.substituteAtlas, "gothic")
			assert.equal(extras.geometrySha256, hash(await readFile(new URL("js/geometry.js", plugin))))
		}
		assert.deepEqual(extras.footprint, mesh.footprint)
		assert.equal(extras.entrance, "+Z")
		assert.equal(primitives.length, roles)
		assert.equal(doc.images.length, roles)
		assert.deepEqual(doc.samplers[0], { magFilter: 9728, minFilter: 9728, wrapS: 10497, wrapT: 10497 })
		let count = 0
		for (const { material, attributes, indices } of primitives) {
			const role = doc.materials[material].name
			const { pos, nrm, uv, tint } = mesh.roles[role]
			assert.deepEqual(read(attributes.POSITION), pos)
			assert.deepEqual(read(attributes.NORMAL), nrm)
			assert.deepEqual(read(attributes.TEXCOORD_0), uv)
			assert.deepEqual(read(attributes.COLOR_0), tint)
			const order = read(indices)
			const point = i => pos.subarray(i * 3, i * 3 + 3)
			for (let i = 0; i < order.length; i += 3) {
				const [a, b, c] = Array.from(order.subarray(i, i + 3), point)
				const normal = nrm.subarray(i * 3, i * 3 + 3)
				assert.ok(TB.V.dot(TB.V.cross(TB.V.sub(b, a), TB.V.sub(c, a)), normal) > 0)
				assert.ok(Math.abs(TB.V.len(normal) - 1) < 1e-5)
				count++
			}
			if (role === "door") {
				for (let i = 0; i < pos.length / 3; i++) {
					assert.ok(pos[3 * i + 2] > 0 && nrm[3 * i + 2] > 0)
					assert.equal(uv[2 * i], Number(pos[3 * i] > 0))
				}
			}
		}
		assert.equal(count, triangles)
		profile.params.width -= 1
		const changed = parse(await encode(TB.buildBuilding(profile)))
		assert.notEqual(changed.doc.meshes[0].extras.footprint[0], side)
		mesh.roles.roof.uv[0] = NaN
		await assert.rejects(encode(mesh), /无效网格属性/)
	})
}

test("杉木屋保留四向帧序、独立门窗、原图指纹与可编辑网格", async () => {
	for (const name of ["cedar", "view", "renderer", "pngmeta"]) await import(new URL("js/" + name + ".js", plugin))
	const recipe = JSON.parse(await readFile(new URL("samples/ch03_cedar_cottage/recipe.json",plugin)))
	const { params, view, calibration, partOverrides } = recipe.config
	const dir = join(BUILTIN_CONTENT_ROOT,"buildings/ch03_cedar_cottage")
	assert.equal(calibration.sourceSha256,createHash("sha256").update(await readFile(join(dir,"sheet.png"))).digest("hex"))
	assert.deepEqual(TB.Cedar.fit(calibration.points,calibration.primary),{params,view})
	assert.notEqual(TB.Cedar.fit(calibration.points,3).params.windowX,params.windowX)
	const mesh = TB.Cedar.build(params)
	const camera = TB.prepareView(mesh.bounds,view)
	assert.deepEqual(camera.yaws,[45,-45,-135,135])
	assert.equal(mesh.entrance,"+X")
	const { doc,read } = parse(await readFile(join(BUILTIN_CONTENT_ROOT,"buildings/ch03_cedar_cottage/model.glb")))
	assert.equal(doc.meshes[0].extras.entrance,mesh.entrance)
	assert.deepEqual(doc.meshes[0].extras.footprint,mesh.footprint)
	assert.deepEqual(doc.meshes[0].extras.profile.params,params)
	const tiles = {}
	for (const {attributes,material} of doc.meshes[0].primitives) {
		const role = doc.materials[material].name
		assert.ok(partOverrides[role].texture.startsWith("data:image/png;base64,"))
		assert.deepEqual(read(attributes.POSITION),mesh.roles[role].pos)
		tiles[role] = { w:1, h:1, data:Uint8Array.of(255,255,255,255) }
	}
	for (const [i,yaw] of [...camera.yaws,22.5,67.5].entries()) {
		const frame = TB.renderFrame(mesh,tiles,camera,yaw,{antialias:false})
		for (const role of ["window","door"]) assert.equal(frame.pick.includes(TB.PAINT_ROLES.indexOf(role)), i!==1 && i!==2)
		if (i<4) {
			const result=TB.Cedar.metrics(mesh,camera,i,frame.data,frame,calibration.points[i])
			assert.ok(result.meanPx<4)
		}
	}
	const changed=TB.Cedar.build({...params,windowX:0.5,pitch:32})
	assert.notDeepEqual(changed.roles.window.pos,mesh.roles.window.pos)
	assert.notDeepEqual(changed.roles.roof.pos,mesh.roles.roof.pos)
	assert.deepEqual(changed.roles.door.pos,mesh.roles.door.pos)
	const metadata=TB.pngMetaEntries(recipe).find(entry=>entry.keyword==="topdown:recipe")
	assert.deepEqual(JSON.parse(metadata.text).config.partOverrides,partOverrides)
})

test("松风村五种新模型与地图原图一致，石板屋门在山墙、窗在长墙", async () => {
	const footprints = {
		ch03_slate_cottage:[4,6], ch03_iron_cage_wagon:[3,2], ch03_plaza_grain_crates:[2,2],
		ch03_village_stone_bridge:[5,4], ch03_low_fieldstone_wall:[4,1],
	}
	for (const [id,size] of Object.entries(footprints)) {
		const {doc,read} = parse(await readFile(join(BUILTIN_CONTENT_ROOT,"buildings",id,"model.glb")))
		const {extras,primitives} = doc.meshes[0]
		const sheet = await readFile(join(BUILTIN_CONTENT_ROOT,"buildings",id,"sheet.webp"))
		assert.equal(extras.sheetSha256,createHash("sha256").update(sheet).digest("hex"))
		assert.deepEqual(extras.footprint,size)
		assert.equal(extras.assetId,id)
		for (const p of primitives) {
			const pos = read(p.attributes.POSITION)
			assert.ok(pos.length > 0 && pos.every(Number.isFinite))
			assert.ok(read(p.indices).every(index=>index*3 < pos.length))
			const role = doc.materials[p.material].name
			if (role==="door") assert.ok(pos.every((v,i)=>i%3!==2 || v>3))
			if (role==="window") assert.ok(pos.every((v,i)=>i%3!==0 || v>2))
		}
		if (id==="ch03_slate_cottage") {
			assert.equal(extras.entrance,"+Z")
			assert.ok(["door","window"].every(role=>doc.materials.some(m=>m.name===role)))
		}
	}
})

test("双钟河市 24 种模型与配方、地图原图一致，参数可编辑", async () => {
	const recipe = JSON.parse(await readFile(new URL("samples/amber_city/recipe.json",plugin)))
	const tiles = TB.AmberCity.tiles()
	assert.deepEqual(Object.keys(recipe.buildings).sort(),[...TB.AmberCity.order].sort())
	for (const [kind,params] of Object.entries(recipe.buildings)) {
		const id = "ac_"+kind, mesh = TB.AmberCity.build(kind,params)
		const {doc,read} = parse(await readFile(join(BUILTIN_CONTENT_ROOT,"buildings",id,"model.glb")))
		const {extras,primitives} = doc.meshes[0]
		const sheet = await readFile(join(BUILTIN_CONTENT_ROOT,"buildings",id,"sheet.png"))
		assert.equal(extras.sheetSha256,createHash("sha256").update(sheet).digest("hex"),id)
		assert.equal(extras.assetId,id)
		assert.deepEqual(extras.params,params,id+" 需重新导出")
		assert.deepEqual(extras.footprint,params.size)
		assert.equal(primitives.length,Object.keys(mesh.roles).length)
		for (const p of primitives) {
			const role = doc.materials[p.material].name
			assert.ok(tiles[role],role)
			assert.deepEqual(read(p.attributes.POSITION),mesh.roles[role].pos,id+" 需重新导出")
			assert.ok(mesh.roles[role].pos.every(Number.isFinite))
		}
	}
	const {wine,wall,gate} = recipe.buildings
	const width = w => TB.AmberCity.build("wall",{...wall,width:w}).bounds.size[0]
	assert.ok(Math.abs(width(8)-8)<1e-5 && Math.abs(width(10)-10)<1e-5,"墙长跟随参数，拼缝不外凸")
	assert.ok(TB.AmberCity.build("wine",{...wine,rise:5}).bounds.max[1]>TB.AmberCity.build("wine",wine).bounds.max[1])
	assert.equal(TB.AmberCity.build("wine",{...wine,openings:{}}).roles.glass,undefined)
	assert.throws(()=>TB.AmberCity.build("missing",wine))
	// 城门中间四列、角色身高内保持通畅。
	const {roles} = TB.AmberCity.build("gate",gate)
	for (const {pos} of Object.values(roles)) for (let i=0;i<pos.length;i+=3)
		assert.ok(Math.abs(pos[i])>1.7 || pos[i+1]>3,"城门通道被挡")
})
