// 复用 parametric-topdown-pixel-architecture/js/util.js 的无压缩 ZIP 写入逻辑。
var CRC_TABLE = (function () {
	var table = new Uint32Array(256);
	for (var n = 0; n < 256; n++) {
		var c = n;
		for (var k = 0; k < 8; k++) c = (c & 1) ? (0xEDB88320 ^ (c >>> 1)) : (c >>> 1);
		table[n] = c >>> 0;
	}
	return table;
})();
function crc32(bytes) {
	var c = 0xFFFFFFFF;
	for (var i = 0; i < bytes.length; i++) c = CRC_TABLE[(c ^ bytes[i]) & 0xFF] ^ (c >>> 8);
	return (c ^ 0xFFFFFFFF) >>> 0;
}


/** files: [{name, data: Uint8Array}] → Uint8Array(zip) */
export function zip(files) {
	var encoder = new TextEncoder();
	var entries = files.map(function (f) {
		var name = encoder.encode(f.name);
		return { name: name, data: f.data, crc: crc32(f.data) };
	});
	var total = 22;
	entries.forEach(function (e) { total += 30 + e.name.length + e.data.length + 46 + e.name.length; });
	var out = new Uint8Array(total);
	var view = new DataView(out.buffer);
	var offset = 0;
	var central = [];
	function u16(v) { view.setUint16(offset, v, true); offset += 2; }
	function u32(v) { view.setUint32(offset, v >>> 0, true); offset += 4; }
	entries.forEach(function (e) {
		var start = offset;
		u32(0x04034b50); u16(20); u16(0x0800); u16(0); u16(0); u16(33);
		u32(e.crc); u32(e.data.length); u32(e.data.length);
		u16(e.name.length); u16(0);
		out.set(e.name, offset); offset += e.name.length;
		out.set(e.data, offset); offset += e.data.length;
		central.push({ header: start, entry: e });
	});
	var cdStart = offset;
	central.forEach(function (c) {
		var e = c.entry;
		u32(0x02014b50); u16(20); u16(20); u16(0x0800); u16(0); u16(0); u16(33);
		u32(e.crc); u32(e.data.length); u32(e.data.length);
		u16(e.name.length); u16(0); u16(0); u16(0); u16(0); u32(0); u32(c.header);
		out.set(e.name, offset); offset += e.name.length;
	});
	var cdSize = offset - cdStart;
	u32(0x06054b50); u16(0); u16(0); u16(entries.length); u16(entries.length);
	u32(cdSize); u32(cdStart); u16(0);
	return out.subarray(0, offset);
};
