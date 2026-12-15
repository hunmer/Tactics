(function () {
"use strict";
const TB = globalThis.TB;
const align = size => (size + 3) & ~3;

// 同一份角色网格用于网页和离线导出。PNG 编码由宿主提供，不依赖 DOM 或 Node。
TB.exportGlb = async function (mesh, tiles, encodePng, extras = {}) {
	const primitives = [];
	const doc = {
		asset: { version: "2.0", generator: "Tactics / Topdown Building Studio 1.2" },
		scene: 0, scenes: [{ nodes: [0] }], nodes: [{ name: "Building", mesh: 0 }],
		meshes: [{ primitives, extras: { ...extras, footprint: mesh.footprint, entrance: mesh.entrance || "+Z", up: "+Y" } }],
		extensionsUsed: ["KHR_materials_unlit"],
		samplers: [{ magFilter: 9728, minFilter: 9728, wrapS: 10497, wrapT: 10497 }],
		materials: [], textures: [], images: [], accessors: [], bufferViews: [], buffers: []
	};
	const chunks = [];
	let length = 0;
	function append(array) {
		const index = chunks.length;
		chunks.push(new Uint8Array(array.buffer, array.byteOffset, array.byteLength));
		doc.bufferViews.push({ buffer: 0, byteOffset: length, byteLength: array.byteLength });
		length += align(array.byteLength);
		return index;
	}
	function accessor(array, width, bounds = {}) {
		const scalar = width === 1;
		return doc.accessors.push({
			bufferView: append(array), componentType: scalar ? 5125 : 5126,
			type: scalar ? "SCALAR" : "VEC" + width, count: array.length / width, ...bounds
		}) - 1;
	}
	for (const [role, { pos, nrm, uv, tint }] of Object.entries(mesh.roles)) {
		if (!pos.length || pos.length % 9 || nrm.length !== pos.length || tint.length !== pos.length ||
			uv.length * 3 !== pos.length * 2 || ![pos, nrm, uv, tint].every(a => a.every(Number.isFinite))) {
			throw new Error("无效网格属性：" + role);
		}
		const min = [Infinity, Infinity, Infinity], max = [-Infinity, -Infinity, -Infinity];
		for (let i = 0; i < pos.length; i++) {
			min[i % 3] = Math.min(min[i % 3], pos[i]);
			max[i % 3] = Math.max(max[i % 3], pos[i]);
		}
		// MeshBuilder 按 Godot 顺时针写顶点，glTF 正面为逆时针。UV 和 PNG 都以左上为原点。
		const indices = new Uint32Array(pos.length / 3);
		for (let i = 0; i < indices.length; i += 3) indices.set([i, i + 2, i + 1], i);
		const material = doc.materials.length;
		const tile = tiles[role];
		if (!tile) throw new Error("缺少材质：" + role);
		doc.images.push({ name: role, mimeType: "image/png", bufferView: append(await encodePng(tile)) });
		doc.textures.push({ source: material, sampler: 0 });
		doc.materials.push({
			name: role, doubleSided: true, extensions: { KHR_materials_unlit: {} },
			pbrMetallicRoughness: { baseColorTexture: { index: material }, metallicFactor: 0 }
		});
		primitives.push({
			material, indices: accessor(indices, 1),
			attributes: {
				POSITION: accessor(pos, 3, { min, max }), NORMAL: accessor(nrm, 3),
				TEXCOORD_0: accessor(uv, 2), COLOR_0: accessor(tint, 3)
			}
		});
	}
	doc.buffers.push({ byteLength: length });
	const json = new TextEncoder().encode(JSON.stringify(doc));
	const bin = 20 + align(json.length);
	const bytes = new Uint8Array(bin + 8 + length);
	const header = new DataView(bytes.buffer);
	const u32 = (offset, value) => header.setUint32(offset, value, true);
	u32(0, 0x46546c67);
	u32(4, 2);
	u32(8, bytes.length);
	u32(12, align(json.length));
	u32(16, 0x4e4f534a);
	bytes.set(json, 20);
	bytes.fill(32, 20 + json.length, bin);
	u32(bin, length);
	u32(bin + 4, 0x004e4942);
	chunks.forEach((chunk, i) => bytes.set(chunk, bin + 8 + doc.bufferViews[i].byteOffset));
	return bytes;
};
})();
