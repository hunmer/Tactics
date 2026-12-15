// 单层双坡屋。默认门窗在 +X 长墙，石板屋的门在 +Z 山墙。
(function () {
"use strict";
const TB = globalThis.TB;
const mean = values => values.reduce((a, b) => a + b, 0) / values.length;
const rounded = n => Math.round(n * 1000) / 1000;
const clamp = TB.clamp;
const template = "cedar-gable";
const labels = ["左基角", "近基角", "右基角", "近石基顶", "近檐底", "近脊顶", "远脊顶", "门中心", "窗中心"];
// 512 px 单帧坐标，标到外轮廓。凹进去的门槛不参与台基角点。
function annotations() {
	return [
		[[44,383],[215,467],[467,343],[215,408],[220,321],[122,158],[372,32],[310,363],[394,268]],
		[[44,343],[297,467],[468,383],[297,408],[292,321],[390,158],[140,33]],
		[[44,383],[215,467],[467,343],[215,409],[220,322],[122,159],[372,33]],
		[[44,343],[297,467],[468,383],[297,409],[292,322],[390,159],[140,34],[142,324],[231,330]]
	];
}

// 原图没有物理单位，以长墙 6 m 定标。sin(俯角) = 等距边的垂直增量 / 水平增量。
function fit(points, primary = 0) {
	const long = mean(points.map(([l,n,r],i) => i % 2 ? n[0]-l[0] : r[0]-n[0]));
	const short = mean(points.map(([l,n,r],i) => i % 2 ? r[0]-n[0] : n[0]-l[0]));
	const sine = mean(points.map(([l,n,r]) => 2*n[1]-l[1]-r[1])) / (long+short);
	if (long < 64 || short < 64 || !(sine > 0 && sine < 0.95)) throw new Error("请检查四帧地基角的顺序和高度");
	const unit = long / 6, ppm = unit * Math.SQRT2, vertical = ppm * Math.sqrt(1-sine*sine);
	const anchor = mean(points.map(([l,,r]) => (l[1]+r[1])/2));
	const depth = short / unit;
	const eave = clamp(mean(points.map(([,n,,,e],i) => (i%2 ? -1 : 1)*(e[0]-n[0]))) / unit + 0.15, 0.1, 0.6);
	const base = mean(points.map(([,n,,b]) => n[1]-b[1])) / vertical;
	const top = (anchor + (3.15+depth/2+eave)*unit*sine - mean(points.map(p => p[4][1]))) / vertical;
	const ridge = (anchor - mean(points.map(p => (p[5][1]+p[6][1])/2))) / vertical;
	const pitch = Math.atan((ridge-top-0.31)/(depth/2+eave))*180/Math.PI;
	const front = points[primary];
	// +X 立面的门窗比木墙平面外凸，主视图决定两张画稿不一致时的取舍。
	const sign = primary === 0 ? -1 : 1;
	const x = index => (front[index][0]-256)/unit + sign*(depth/2+0.055);
	const height = index => (anchor+(depth/2+0.055+sign*x(index))*sine*unit-front[index][1])/vertical;
	const params = { template, width: 6, depth, eave, pitch, baseHeight: base, wallHeight: top-base,
		doorX: x(7), doorHeight: 2*(height(7)-0.09), windowX: x(8), sill: height(8)-0.52 };
	for (const key in params) if (typeof params[key] === "number") params[key] = rounded(params[key]);
	return { params, view: { pitch: rounded(Math.asin(sine)*180/Math.PI), baseYaw: 45,
		directions: 2, pixelSize: 3, projection: 0, scaleMode: 1, pixelsPerMeter: rounded(ppm),
		centerY: rounded((anchor-256)/vertical), reverse: true, padding: 0, fov: 50 } };
}

function build(p) {
	const b = new TB.MeshBuilder();
	b.xf = TB.xf(TB.basisRotY(Math.PI/2));
	const w = clamp(p.width,3,10), d = clamp(p.depth,2,10), a = w/2, z = d/2;
	const base = clamp(p.baseHeight,0.15,2), top = base + clamp(p.wallHeight,1,5);
	const span = z + clamp(p.eave,0.1,1), end = a + 0.15;
	const rise = span * Math.tan(TB.deg(clamp(p.pitch,15,50)));
	const ridge = top + rise;
	const quad = (vertices, role, u=1, v=1, tint) =>
		b.polygon(vertices, [[0,v],[u,v],[u,0],[0,0]], role, tint);
	// 立面的竖向纹理固定起止，水平方向按真实长度重复。
	function walls(y0,y1,x,r,role) {
		for (const s of [-1,1]) {
			quad([[-s*x,y0,s*r],[s*x,y0,s*r],[s*x,y1,s*r],[-s*x,y1,s*r]], role, x/3, 1, [0.82,0.82,0.82]);
			quad([[s*x,y0,s*r],[s*x,y0,-s*r],[s*x,y1,-s*r],[s*x,y1,s*r]], role, r/3);
		}
	}
	walls(0,base,a,z,"stone");
	quad([[-a,0,-z],[a,0,-z],[a,0,z],[-a,0,z]],"stone");
	quad([[-a,base,z],[a,base,z],[a,base,-z],[-a,base,-z]],"stone");
	const shoulder = top + (span-z+0.06)*rise/span;
	walls(base,shoulder,a-0.06,z-0.06,"wall");
	// 木构件单独展开，柱子沿竖纹，横梁沿长边。封住山墙与两侧伸檐下方。
	function timber(center, size, role="wood") {
		const [x,y,t]=center, [dx,dy,dz]=size.map(v=>v/2);
		for (const s of [-1,1]) {
			const tint = s===1 ? [0.84,0.81,0.78] : [0.93,0.92,0.91];
			quad([[x-s*dx,y-dy,t+s*dz],[x+s*dx,y-dy,t+s*dz],[x+s*dx,y+dy,t+s*dz],[x-s*dx,y+dy,t+s*dz]],role,dx,dy,tint);
			quad([[x+s*dx,y-dy,t+s*dz],[x+s*dx,y-dy,t-s*dz],[x+s*dx,y+dy,t-s*dz],[x+s*dx,y+dy,t+s*dz]],role,dz,dy,tint);
			quad([[x-dx,y+s*dy,t+s*dz],[x+dx,y+s*dy,t+s*dz],[x+dx,y+s*dy,t-s*dz],[x-dx,y+s*dy,t-s*dz]],role,dx,dz);
		}
	}
	for (const s of [-1,1]) {
		const x = s*(a-0.06);
		b.polygon([[x,shoulder,s*(z-0.06)],[x,shoulder,-s*(z-0.06)],[x,ridge,0]],
			[[0,1],[1,1],[0.5,0]],"trim");
		timber([s*(a-0.08),top+0.07,0],[0.18,0.26,d],"roof_edge");
		timber([s*(a-0.08),top+rise/2,0],[0.17,rise,0.22],"wood");
		timber([0,top+0.05,s*(z-0.075)],[w,0.24,0.18],"roof_edge");
		for (const t of [-1,1]) {
			timber([s*(a-0.17),(base+top)/2,t*(z-0.17)],[0.35,top-base,0.35],"wood");
			b.beam([s*(a-0.04),ridge-0.08,0],[s*(a-0.04),top-0.08,t*span],0.21,"wood",0.24);
		}

		// 七道瓦各有实厚和外伸边，平面反投影纹理按坡长分段。
		for (let i=0; i<7; i++) {
			const lo = i/7, hi = (i+1)/7;
			const y0 = ridge-rise*lo, y1 = ridge-rise*hi;
			const z0 = s*span*lo, z1 = s*span*hi;
			const outer = [[-s*end,y1+0.17,z1],[s*end,y1+0.17,z1],[s*end,y0+0.09,z0],[-s*end,y0+0.09,z0]];
			const inner = [[-s*end,y1,z1],[s*end,y1,z1],[s*end,y0,z0],[-s*end,y0,z0]];
			b.polygon(outer, [[0,hi],[1,hi],[1,lo],[0,lo]], "roof");
			quad(inner.slice().reverse(),"wood");
			for (let j=0;j<4;j++) {
				const k=(j+1)%4;
				quad([inner[j],inner[k],outer[k],outer[j]],"roof_edge",j%2 ? 0.2 : 3,0.15);
			}
		}
	}
	timber([0,ridge+0.085,0],[2*end,0.27,0.55],"accent");
	function panel(center, bottom, height, width, role) {
		const x = clamp(center, -a+width/2+0.2, a-width/2-0.2);
		const x0=x-width/2, x1=x+width/2, y=bottom+height, front=z+0.055;
		timber([x,bottom+height/2,z-0.01],[width,height,0.12],"wood");
		quad([[x0,bottom,front],[x1,bottom,front],[x1,y,front],[x0,y,front]],role);
	}
	const doorHeight = clamp(p.doorHeight,0.4,top-0.16);
	if (p.gableDoor) {
		const front = -a-0.055, y = 0.09+doorHeight;
		timber([-a+0.01,0.09+doorHeight/2,0],[0.12,doorHeight,1.22],"wood");
		quad([[front,0.09,-0.61],[front,0.09,0.61],[front,y,0.61],[front,y,-0.61]],"door");
	} else {
		panel(p.doorX,0.09,doorHeight,1.22,"door");
	}
	panel(p.windowX,clamp(p.sill,0.2,top-1.1),1.04,1.03,"window");
	b.setFootprint(d,w);
	const mesh = b.finish();
	mesh.entrance = p.gableDoor ? "+Z" : "+X";
	return mesh;
}

function metrics(mesh, view, i, source, frame, points) {
	let intersection=0, union=0;
	for (let j=3; j<frame.data.length; j+=4) {
		const a=source[j]>=128, b=frame.data[j]>=128;
		if (a && b) intersection++;
		if (a || b) union++;
	}
	const cam = TB.cameraFor(view,view.yaws[i]);
	const [x,z] = mesh.footprint.map(v => v/2);
	const corners = [[x,0,z],[x,0,-z],[-x,0,z],[-x,0,-z]].map(point => {
		const [u,v] = TB.applyDir(cam.R,TB.V.sub(point,view.center));
		return [256+u*view.ppm,256-v*view.ppm];
	}).sort((a,b) => b[1]-a[1]).slice(0,3).sort((a,b) => a[0]-b[0]);
	const errors = corners.map(([u,v],j) => Math.hypot(u-points[j][0],v-points[j][1]));
	return { iou: rounded(intersection/union), meanPx: rounded(mean(errors)), cornersPx: errors.map(rounded) };
}
TB.Cedar = { template, labels, annotations, fit, build, metrics };
})();
