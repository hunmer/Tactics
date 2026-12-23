// 双钟河市的参数化模板。民居由楼层、屋脊方向、挑檐和四面门窗清单拼出，其余为城防、摊位与街道设施。
// 单位为格。民居按原画地面线标定，城防与护栏按占地标定。
(function () {
"use strict"
const TB = globalThis.TB
// 河市原画比小镇柔和，只改颜色，零件与像素排布共用。
const paint = { ...TB.Amber.paint,
  cream:"dccfaa", timber:"6b4630", oak:"99693c", dark:"43352f", slate:"587591", terracotta:"bd623b", wine:"8f4155",
  glass:"475a69", limestone:"b5a88c", rose:"b9524f", water:"5f9fc0", foam:"c4ecf5", iron:"474d57", canvas:"e2d5b4",
}
const sides = { "+z":0, "+x":1, "-z":2, "-x":3 }

// 在当前零件坐标上再旋转、平移一次，画完恢复。
function place(b,turn,at,draw) {
  const before=b.xf
  b.xf=TB.xfMul(before,TB.xf(TB.basisRotY(turn),at))
  draw()
  b.xf=before
}
function pyramid(b,role,x,y,z,half,rise,flare=0,long=half) {
  const edge=Math.min(.09,half*.15), k=long/half
  const ring=(r,h)=>[[-r,r],[r,r],[r,-r],[-r,-r]].map(([i,j])=>[x+i,h,z+j*k])
  const low=ring(half,y), mid=ring(half*.62,y+rise*(flare?.24:.38)), top=[x,y+rise,z]
  for(let i=0;i<4;i++) {
    const j=(i+1)%4
    b.face([low[i],low[j],mid[j],mid[i]],role)
    b.face([mid[i],mid[j],top],role)
    b.beam(low[i],mid[i],edge,"dark")
    b.beam(mid[i],top,edge,"dark")
  }
  b.face(low.slice().reverse(),"timber")
}
// 半圆拱，朝向 +Z 的平面。返回拱券外缘用于门洞。
function archRing(b,role,x,y,z,r,thick,depth,n=8,flat=1) {
  const at=(i,q)=>[x+q*Math.cos(Math.PI*i/n),y+q*flat*Math.sin(Math.PI*i/n),z]
  for(let i=0;i<n;i++) b.beam(at(i-.06,r+thick/2),at(i+1.06,r+thick/2),thick,role,depth)
}
// 拱洞上方的整片墙，两面与拱腹封闭。
function archWall(b,role,x,spring,top,half,r,depth,n=10,flat=1) {
  const points=[]
  for(let i=0;i<=n;i++) points.push([x-r*Math.cos(Math.PI*i/n),spring+r*flat*Math.sin(Math.PI*i/n)])
  for(const s of [-1,1]) for(let i=0;i<n;i++) {
    const [p,q]=[points[i],points[i+1]]
    const f=[[p[0],p[1],s*depth/2],[q[0],q[1],s*depth/2],[q[0],top,s*depth/2],[p[0],top,s*depth/2]]
    b.face(s>0?f:f.reverse(),role)
  }
  for(let i=0;i<n;i++) {
    const [p,q]=[points[i],points[i+1]]
    b.face([[p[0],p[1],-depth/2],[q[0],q[1],-depth/2],[q[0],q[1],depth/2],[p[0],p[1],depth/2]],role)
  }
  for(const s of [-1,1]) if(half>r) b.box([x+s*(half+r)/2,(spring+top)/2,0],[half-r,top-spring,depth],role)
}
function crate(k,x,y,z,s,fill) {
  k.box("oak",x,y+s/2,z,s*.94,s*.96,s*.94)
  for(const i of k.signs) {
    for(const j of k.signs) {
      k.box("timber",x+i*s*.45,y+s/2,z+j*s*.45,s*.12,s,s*.12)
      k.box("timber",x,y+s*(.5+i*.44),z+j*s*.45,s,s*.12,s*.12)
      k.box("timber",x+j*s*.45,y+s*(.5+i*.44),z,s*.12,s*.12,s)
    }
    k.beam([x-s*.36,y+s*.12,z+i*s*.475],[x+s*.36,y+s*.88,z+i*s*.475],s*.09)
    k.beam([x+i*s*.475,y+s*.12,z+s*.36],[x+i*s*.475,y+s*.88,z-s*.36],s*.09)
  }
  if(fill) k.box(fill,x,y+s,z,s*.76,s*.12,s*.76)
}
function wheel(b,x,y,z,r,rim="iron") {
  const at=(i,q=r)=>[x+q*Math.cos(i*Math.PI/6),y+q*Math.sin(i*Math.PI/6),z]
  for(let i=0;i<12;i++) {
    b.beam(at(i-.05),at(i+1.05),r*.13,rim,r*.16)
    if(i%2===0) b.beam([x,y,z],at(i),r*.08,"oak")
  }
  b.box([x,y,z],[r*.28,r*.28,r*.3],"timber")
}
function lantern(k,x,y,z,s) {
  k.drum("iron",x,y,z,s*.5,s*.12,6)
  k.drum("window",x,y+s*.12,z,s*.38,s*.72,6,s*.5)
  k.drum("iron",x,y+s*.84,z,s*.62,s*.38,6,s*.12)
}
function crenels(k,role,length,z,y,step,size,height,depth) {
  const n=Math.max(2,Math.round(length/step))
  for(let i=0;i<n;i++) k.box(role,((i+.5)/n-.5)*length,y+height/2,z,length/n*size,height,depth,1-i%3*.03)
}

// 清单里的一项：[类型, 横向位置, 中心高, 宽, 高]。横向以站在墙外看为准，右侧为正。
function opening(k,b,[type,u,y,w,h]) {
  const {box,beam,signs}=k
  if(type==="awning" || type==="planks") {
    const n=Math.round(w/.42), out=type==="awning"?1.05:.8
    for(let i=0;i<n;i++) {
      const x=u+((i+.5)/n-.5)*w
      const role=type==="planks"?"oak":i%2?"cream":"rose"
      b.beam([x,y,0],[x,y-h,out],.07,role,w/n*(type==="planks"?.94:1))
      if(type==="awning") box(role,x,y-h-.13,out,w/n,.28,.06)
    }
    for(const s of signs) beam([u+s*(w/2-.1),y-h-.55,.02],[u+s*(w/2-.1),y-h,out-.05],.08)
    return
  }
  if(type==="arch") {
    const r=w/2, spring=h-r
    box("oak",u,spring/2,.05,w,spring,.1)
    const fan=[]
    for(let i=0;i<=8;i++) fan.push([u+r*Math.cos(Math.PI*i/8),spring+r*Math.sin(Math.PI*i/8),.1])
    b.face(fan,"oak")
    for(const s of signs) box("granite",u+s*(r+.13),spring/2,.06,.27,spring,.2)
    archRing(b,"granite",u,spring,.06,r,.27,.2)
    for(const v of [.3,.72]) box("iron",u,h*v,.12,w*.8,.07,.04)
    box("brass",u+r*.55,h*.45,.14,.1,.1,.07)
    box("granite",u,.09,.38,w+.5,.18,.62)
    return
  }
  const door=type==="door"
  box("timber",u,y,.03,w+.2,h+.2,.12)
  box(door?"oak":type==="shop"?"dark":"glass",u,y,.08,w,h,.08)
  if(door) {
    box("brass",u+w*.32,y,.14,.1,.1,.06)
    box("granite",u,.08,.4,w+.5,.17,.62)
  } else if(type==="shop") {
    box("oak",u,y-h/2-.08,.22,w+.3,.12,.44)
    for(let i=0;i<4;i++) box(["terracotta","brass","ware","rose"][i],u+(i/3-.5)*w*.72,y-h/2+.1,.24,.24,.24,.22)
  } else {
    const n=w>1.4?3:2
    for(let i=1;i<n;i++) box("timber",u+(i/n-.5)*w,y,.13,.06,h,.05)
    box("timber",u,y+.08,.13,w,.06,.05)
    box("oak",u,y-h/2-.1,.16,w+.3,.1,.22)
    if(type==="shutter") for(const s of signs) {
      box("oak",u+s*(w/2+.27),y,.1,.42,h+.08,.1)
      for(const v of [-1,0,1]) box("timber",u+s*(w/2+.27),y+v*h*.34,.16,.42,.05,.03)
    }
  }
}
function frame(k,width,lo,hi,style) {
  const {box,beam,signs}=k
  for(const y of [lo+.09,hi-.1]) box("timber",0,y,.03,width+.1,.21,.13)
  for(const s of signs) box("timber",s*(width/2-.1),(lo+hi)/2,.03,.24,hi-lo,.13)
  if(style!=="full") return
  const n=Math.max(2,Math.round(width/1.55))
  for(let i=1;i<n;i++) box("timber",(i/n-.5)*width,(lo+hi)/2,.02,.15,hi-lo,.1)
  for(const s of signs) beam([s*(width/2-.15),lo+.15,.03],[s*(width/2-width/n*.72),hi-.2,.03],.14)
}

function house(k,b,p) {
  const {width:w,depth:d,wall:h,floor:f,rise:r,jetty:j,over}=p
  const {box,beam,signs}=k
  box("granite",0,.32,0,w+.16,.64,d+.16)
  box("cream",0,f/2+.1,0,w,f+.2,d)
  box("cream",0,(f+h)/2,0,w+2*j,h-f,d+2*j)
  const alongX=p.ridge==="x"
  const [gw,gd]=alongX?[d+2*j,w+2*j]:[w+2*j,d+2*j]
  place(b,alongX?Math.PI/2:0,[0,0,0],()=>{
    k.gable(0,h,0,gw,gd,r,p.roof,"cream",over,1.5)
    // 山墙木架压在三角面外。
    for(const s of signs) {
      const z=s*(gd/2+.03)
      box("timber",0,h+.02,z,gw,.2,.12)
      if(p.frame==="full") {
        box("timber",0,h+r*.74,z,.15,r*.46,.1)
        box("timber",0,h+r*.5,z,gw*.5,.15,.1)
        for(const t of signs) beam([t*gw*.36,h+.08,z],[t*gw*.17,h+r*.5,z],.14)
      }
    }
    for(const c of p.dormers||[]) {
      // [屋面侧, 沿屋脊位置]。老虎窗从屋面中段伸出，自带小双坡。
      const [s,at]=c, x=s*gw*.33, y=h+r*(1-Math.abs(x)/(gw/2))
      place(b,s*Math.PI/2,[x,0,at],()=>{
        box("cream",0,y+.1,-.15,1.3,1.6,1.5)
        k.gable(0,y+.88,-.5,1.3,2.2,.85,p.roof,"cream",.2)
        place(b,0,[0,0,.6],()=>opening(k,b,["window",0,y+.35,.68,.85]))
      })
    }
  })
  for(const s of signs) for(const t of signs) box("timber",s*(w/2-.06),f/2,t*(d/2-.06),.3,f,.3)
  for(const [name,i] of Object.entries(sides)) {
    const width=i%2?d:w, out=i%2?w/2:d/2
    place(b,i*Math.PI/2,[0,0,0],()=>{
      place(b,0,[0,0,out+j],()=>frame(k,width+2*j,f,h,p.frame))
      if(j>.05) for(let n=0;n<=5;n++) box("timber",(n/5-.5)*(width-.3),f-.12,out+j*.4,.16,.22,j+.2)
      for(const item of p.openings[name]||[]) {
        const upper=item[2]>f && !["awning","planks"].includes(item[0])
        place(b,0,[0,0,out+(upper && item[2]<h?j:upper?j+.05:0)],()=>opening(k,b,item))
      }
    })
  }
  const [cx,cz,top,size,role]=p.chimney
  const from=h+r*.2
  box(role,cx,(top+from)/2,cz,size,top-from,size)
  box("granite",cx,top,cz,size+.24,.24,size+.24)
  box("dark",cx,top+.13,cz,size*.5,.05,size*.5)
}

const kinds = {
  house,
  fish(k,b,p) {
    const {width:w,depth:d,wall:h,rise:r}=p, {box,beam,signs}=k
    box("oak",0,.06,0,w,.12,d)
    for(const i of signs) for(const t of signs) box("timber",i*(w/2-.12),h/2,t*(d/2-.12),.26,h,.26)
    box("oak",-w/2+.08,h/2,0,.12,h,d-.3)
    box("oak",-w*.2,h/2,d/2-.08,w*.55,h,.12)
    box("oak",0,h/2,-d/2+.08,w-.2,h,.12)
    place(b,0,[-w*.22,0,d/2],()=>opening(k,b,["window",0,h*.55,.8,.85]))
    box("timber",w/2-.1,h-.12,0,.22,.24,d)
    for(const t of signs) beam([w/2-.1,h-1,t*(d/2-.2)],[w/2-.1,h-.12,t*(d/2-1)],.15)
    k.gable(0,h,0,w,d,r,p.roof,"oak",.4,1.6)
    for(const [z,l] of [[d*.22,1.9],[-d*.22,1.5]]) {
      box("oak",w*.3,.6,z,1,1.1,l)
      box("timber",w*.3,1.18,z,1.1,.09,l+.1)
      for(let i=0;i<4;i++) box("ware",w*.3,1.28,z+(i/3-.5)*l*.7,.62,.13,.2)
    }
    crate(k,-w*.32,0,d/2+.62,.85,"ware")
    crate(k,w/2+.55,0,-d*.24,.85,"ware")
    for(const [x,z] of [[w*.18,d/2+.45],[w/2+.45,d*.42]]) { k.drum("oak",x,0,z,.38,.62,10,.46); k.drum("ware",x,.6,z,.38,.13,10,.2) }
    k.barrel(w/2+.3,-d*.46,.4)
  },
  tower(k,b,p) {
    const {width:w,wall:h,gallery:g,rise:r}=p, {box,beam,signs}=k, o=w/2+.4
    box("limestone",0,.45,0,w+.45,.9,w+.45,.86)
    box("limestone",0,h/2,0,w,h,w)
    for(const i of signs) for(const t of signs) {
      for(let y=1.2;y<h-.4;y+=.9) box("granite",i*(w/2-.18),y,t*(w/2-.18),.46,.46,.46)
      box("timber",i*(o-.12),h+g/2,t*(o-.12),.26,g,.26)
    }
    box("oak",0,h+.1,0,2*o,.24,2*o)
    for(let i=0;i<4;i++) place(b,i*Math.PI/2,[0,0,0],()=>{
      box("oak",0,h+.72,o-.08,2*o,1.05,.12)
      for(const y of [h+.25,h+1.26,h+g-.1]) box("timber",0,y,o-.06,2*o+.06,.18,.2)
      for(let n=1;n<4;n++) box("timber",(n/4-.5)*2*o,h+g/2,o-.1,.16,g,.16)
      for(let n=0;n<6;n++) beam([(n/5-.5)*(w-.3),h-.6,w/2],[(n/5-.5)*(w-.3),h,o-.1],.18)
      place(b,0,[0,0,w/2],()=>{ box("granite",0,h*.72,.03,.66,1.5,.12); box("dark",0,h*.72,.08,.34,1.15,.08) })
    })
    place(b,Math.PI/2,[0,0,0],()=>place(b,0,[0,0,w/2+.12],()=>opening(k,b,["arch",0,0,1.35,2.5])))
    pyramid(b,p.roof,0,h+g,0,o+.45,r,1)
    beam([w/2,h*.62,-w*.38],[w/2+.75,h*.62,-w*.38],.09,"iron")
    lantern(k,w/2+.7,h*.62-.75,-w*.38,.5)
  },
  bastion(k,b,p) {
    const {width:w,wall:h,rise:r}=p, {box}=k, o=w/2+.24
    box("limestone",0,.4,0,w+.24,.8,w+.24,.86)
    box("limestone",0,h/2,0,w,h,w)
    box("limestone",0,h,0,2*o,.8,2*o,.95)
    for(let i=0;i<4;i++) place(b,i*Math.PI/2,[0,0,0],()=>{
      for(let n=0;n<7;n++) box("granite",(n/6-.5)*(w-.3),h-.6,w/2+.1,.24,.44,.26)
      for(const s of k.signs) {
        box("limestone",s*(o-.32),h+.8,o-.16,.64,.85,.32)
        box("granite",s*w*.23,h*.6,w/2,.62,1.5,.12)
        box("window",s*w*.23,h*.6,w/2+.05,.34,1.15,.08)
        box("dark",s*w*.23,h*.25,w/2+.01,.22,.95,.06)
      }
      for(const u of [-.5,.5]) box("limestone",u*w*.32,h+.8,o-.16,.62,.85,.32)
    })
    box("limestone",0,h+.44,0,w-.35,.12,w-.35,.7)
    pyramid(b,p.roof,0,h+.5,0,w/2-.42,r)
    k.drum("iron",0,h+.45+r,0,.07,.75,6,.02)
  },
  // 门楼两塔各占外侧两列，中间四列是完整通道。
  gate(k,b,p) {
    const {width:w,depth:d,tower:t,wall:h,rise:r,passage:c}=p, {box,signs}=k, x=w/2-t/2
    for(const s of signs) {
      box("limestone",s*x,.4,0,t+.05,.8,d,.86)
      box("limestone",s*x,h/2,0,t,h,d-.35)
      box("granite",s*x,h*.62,0,t+.14,.26,d-.2)
      box("timber",s*x,h-.1,0,t+.2,.3,d-.1)
      for(const e of signs) place(b,e>0?0:Math.PI,[s*x,0,0],()=>{
        box("granite",0,h*.78,d/2-.18,.74,1.65,.14); box("window",0,h*.78,d/2-.1,.42,1.25,.08)
        box("dark",0,h*.4,d/2-.18,.24,.95,.06)
        k.beam([0,h*.38+1.1,d/2-.2],[0,h*.38+1.1,d/2+.35],.09,"iron")
        lantern(k,0,h*.38+.45,d/2+.3,.42)
      })
      pyramid(b,p.roof,s*x,h,0,t/2+.42,r,1,d/2+.25)
    }
    const half=c/2, spring=p.spring, top=h*.66
    archWall(b,"limestone",0,spring,top,half,half-.12,d*.62)
    for(const e of signs) {
      archRing(b,"granite",0,spring,e*d*.31,half-.12,.32,.22)
      crenels(k,"limestone",c,e*(d*.31-.14),top,.72,.62,.75,.3)
    }
    place(b,Math.PI/2,[0,0,0],()=>k.gable(0,top,0,d*.44,c-.05,.9,p.roof,"limestone",.05))
    // 收起的铁栅只露出下缘，通行高度不受影响。
    for(let i=-4;i<=4;i++) box("iron",i*half/5,spring+half*.62,0,.09,half*.95*Math.sqrt(1-(i/5.2)**2),.09)
    box("iron",0,spring+half*.5,0,c*.8,.09,.12)
  },
  wall(k,b,p) {
    const {width:w,depth:d,wall:h}=p, {box,signs}=k, body=d*.8
    if(p.opening) {
      const o=p.opening/2, spring=p.spring
      for(const s of signs) box("limestone",s*(w/2+o)/2,h/2,0,w/2-o,h,body)
      for(const s of signs) box("limestone",s*(w/2+o)/2,h*.06,0,w/2-o,h*.12,d*.94,.86)
      archWall(b,"limestone",0,spring,h,o,o,body,14,p.flat)
      for(const s of signs) archRing(b,"granite",0,spring,s*body/2,o,.16,.06,14,p.flat)
      for(let i=-9;i<=9;i++) {
        const y=spring+o*p.flat*Math.sqrt(1-(i/10)**2)
        box("iron",i*o/10,y-p.bars/2,0,.05,p.bars,.05)
      }
      box("iron",0,spring+o*p.flat-p.bars*.6,0,o*1.5,.05,.06)
    } else {
      box("limestone",0,h/2,0,w,h,body)
      box("limestone",0,h*.06,0,w,h*.12,d*.94,.86)
    }
    box("limestone",0,h,0,w,h*.1,d,.95)
    for(const s of signs) {
      crenels(k,"limestone",w,s*(d/2-.08),h*1.04,1,.6,h*.16,.17)
      for(let i=0;i<16;i++) box("granite",((i+.5)/16-.5)*w,h*.915,s*d*.42,.16,h*.07,.1)
      place(b,s>0?0:Math.PI,[0,0,s*body/2],()=>{
        for(const u of p.slits) { box("granite",u,h*.63,.005,.3,h*.19,.05); box("dark",u,h*.63,.02,.15,h*.14,.05) }
        for(const u of p.buttress||[]) { box("limestone",u,h*.3,.05,.42,h*.6,.16); box("granite",u,h*.61,.04,.46,h*.05,.17); box("granite",u,h*.06,.06,.54,h*.12,.2) }
        if(p.banner) {
          const y=h*.84, a=p.banner/2, l=h*.42
          box("timber",0,y,.09,p.banner+.24,.05,.05)
          b.face([[-a,y,.09],[-a,y-l,.09],[0,y-l*.82,.09],[a,y-l,.09],[a,y,.09]],"banner")
          b.beam([-a,y,.1],[-a,y-l,.1],.04,"brass"); b.beam([a,y,.1],[a,y-l,.1],.04,"brass")
        }
      })
    }
  },
  booth(k,b,p) {
    const {width:w,depth:d,wall:h,rise:r}=p, {box,signs}=k, a=w/2+.12, l=d/2+.14
    for(const i of signs) for(const t of signs) box("timber",i*(w/2-.05),h/2,t*(d/2-.05),.11,h,.11)
    for(const t of signs) { box("timber",0,h,t*(d/2-.05),w,.09,.09); box("timber",0,h+r*.45,t*(d/2-.05),.07,r*.9,.07) }
    for(const s of signs) for(let i=0;i<p.stripes;i++) {
      const lo=-l+2*l*i/p.stripes, hi=-l+2*l*(i+1)/p.stripes, role=i%2?"canvas":"rose"
      const e=h-r*.12, f=[[0,h+r,hi],[s*a,e,hi],[s*a,e,lo],[0,h+r,lo]]
      b.face(s>0?f:f.reverse(),role)
      box(role,s*a,e-.08,(lo+hi)/2,.035,.19,hi-lo)
    }
    box("oak",w/2-.18,.38,0,.46,.76,d-.2)
    box("timber",w/2-.18,.79,0,.54,.06,d-.1)
    for(const [i,role] of ["rose","brass","ware"].entries()) {
      box("oak",w/2-.18,.88,(i-1)*d*.3,.36,.13,.4)
      box(role,w/2-.18,.96,(i-1)*d*.3,.29,.08,.33)
    }
    for(const y of [.35,.72,1.05]) box("oak",-w/2+.24,y,-d*.12,.38,.05,d*.5)
    for(const t of signs) box("timber",-w/2+.24,.55,-d*.12+t*d*.25,.4,1.1,.05)
    for(let i=0;i<4;i++) box(["rose","banner","brass","ware"][i],-w/2+.26,.46+(i%2)*.37,-d*.12+(i/3-.5)*d*.36,.22,.18,.18)
    crate(k,-w*.28,0,d/2+.34,.5,"brass")
  },
  fountain(k,b,p) {
    const {radius:r,wall:h}=p
    const turn=(role,y,rad,height,top)=>place(b,Math.PI/8,[0,0,0],()=>k.drum(role,0,y,0,rad,height,8,top))
    place(b,Math.PI/8,[0,0,0],()=>{
      const at=(i,q,y)=>[q*Math.cos(i*Math.PI/4),y,q*Math.sin(i*Math.PI/4)]
      for(let i=0;i<8;i++) {
        const j=i+1, o=r, n=r-.5
        b.face([at(i,o,h),at(j,o,h),at(j,o,0),at(i,o,0)],"granite")
        b.face([at(i,o,h),at(i,n,h),at(j,n,h),at(j,o,h)],"granite",[1.12,1.12,1.12])
        b.face([at(j,n,0),at(j,n,h),at(i,n,h),at(i,n,0)],"granite",[.7,.7,.7])
        b.beam(at(i,o,h*.86),at(j,o,h*.86),.16,"granite",.16)
      }
    })
    turn("water",.05,r-.48,h*.62)
    turn("granite",0,.75,1.3,.5)
    turn("granite",1.3,.55,.75,p.bowl)
    turn("water",2.05,p.bowl*.86,.05)
    turn("granite",2.05,.34,.95,.26)
    turn("granite",3,.3,.5,p.bowl*.52)
    turn("water",3.5,p.bowl*.44,.05)
    k.drum("foam",0,3.5,0,.17,.75,8,.26)
    for(let i=0;i<8;i++) {
      const a=(i+.5)*Math.PI/4, c=Math.cos(a), s=Math.sin(a)
      b.beam([c*p.bowl,2.02,s*p.bowl],[c*p.bowl*1.1,h*.66,s*p.bowl*1.1],.11,"foam",.06)
      if(i%2) b.beam([c*p.bowl*.52,3.48,s*p.bowl*.52],[c*p.bowl*.6,2.1,s*p.bowl*.6],.08,"foam",.05)
    }
  },
  well(k,b,p) {
    const {radius:r,wall:h,post:t,rise}=p, {box,beam,signs}=k, n=12
    const at=(i,q,y)=>[q*Math.cos(i*Math.PI*2/n),y,q*Math.sin(i*Math.PI*2/n)]
    for(let i=0;i<n;i++) {
      b.face([at(i,r,h),at(i+1,r,h),at(i+1,r,0),at(i,r,0)],"granite")
      b.face([at(i,r+.05,h),at(i,r*.7,h),at(i+1,r*.7,h),at(i+1,r+.05,h)],"granite",[1.15,1.15,1.15])
      b.face([at(i+1,r*.7,0),at(i+1,r*.7,h),at(i,r*.7,h),at(i,r*.7,0)],"granite",[.5,.5,.5])
    }
    k.drum("water",0,.1,0,r*.7,h*.3,n)
    for(const s of signs) {
      box("timber",s*r,t/2,0,.2,t,.2)
      for(const e of signs) beam([s*r,t-.55,0],[s*r,t-.02,e*.5],.09)
    }
    beam([-r-.05,t-.55,0],[r+.4,t-.55,0],.1)
    beam([r+.38,t-.55,0],[r+.38,t-.9,0],.06,"iron")
    beam([r+.36,t-.9,0],[r+.62,t-.9,0],.08,"oak")
    beam([0,t-.55,0],[0,1.45,0],.04,"rope")
    k.drum("oak",0,1.1,0,.15,.32,8,.19)
    place(b,Math.PI/2,[0,0,0],()=>k.gable(0,t-.25,0,1.3,2*r-.1,rise,p.roof,"timber",.14))
  },
  lamp(k,b,p) {
    const h=p.wall
    k.drum("iron",0,0,0,.17,.1,8); k.drum("iron",0,.1,0,.12,.5,8,.09); k.drum("iron",0,.6,0,.1,.08,8)
    k.drum("iron",0,.68,0,.045,h-1.35,6)
    k.beam([0,h*.65,-.48],[0,h*.65,.48],.05,"iron")
    for(const s of k.signs) { k.box("iron",0,h*.65,s*.49,.09,.09,.09); k.beam([0,h*.57,s*.05],[0,h*.65,s*.3],.035,"iron") }
    lantern(k,0,h-.68,0,.42)
    k.drum("iron",0,h-.19,0,.05,.18,6,.01)
  },
  guide(k,b,p) {
    const h=p.wall, {box,beam}=k
    box("granite",0,.07,0,.6,.14,.6); box("granite",0,.38,0,.4,.5,.4); box("granite",0,.67,0,.46,.1,.46)
    box("timber",0,(h+.6)/2,0,.2,h-.6,.2)
    pyramid(b,"oak",0,h-.02,0,.14,.2)
    const board=(turn,y)=>place(b,turn,[0,y,0],()=>{
      const f=[[.1,-.13],[.72,-.13],[.88,0],[.72,.13],[.1,.13]]
      b.face(f.map(([x,v])=>[x,v,.05]),"oak"); b.face(f.map(([x,v])=>[x,v,-.05]).reverse(),"oak")
      box("timber",.4,.14,0,.64,.025,.11); box("timber",.4,-.14,0,.64,.025,.11)
    })
    board(-Math.PI/2,h*.62); board(Math.PI/2,h*.86)
    beam([0,h*.8,0],[.55,h*.8,0],.05,"iron"); beam([0,h*.68,0],[.4,h*.8,0],.04,"iron")
    lantern(k,.52,h*.8-.48,0,.34)
  },
  bench(k,b,p) {
    const {width:w,depth:d,seat:s,wall:h}=p, {box,beam,signs}=k
    for(let i=0;i<3;i++) {
      box("oak",(i-1)*w*.3+.08,s,0,w*.27,.07,d,1-i*.04)
      box("oak",-w*.42-i*.05,s+.2+i*(h-s-.2)/2.4,0,.06,(h-s)*.25,d,1-i*.04)
    }
    for(const t of signs) {
      const z=t*d*.38
      beam([w*.38,0,z],[w*.3,s-.03,z],.1,"iron"); beam([-w*.38,0,z],[-w*.34,s,z],.1,"iron")
      beam([-w*.4,s-.05,z],[-w*.62,h,z],.09,"iron"); beam([-w*.36,s-.08,z],[w*.4,s-.08,z],.08,"iron")
    }
  },
  wagon(k,b,p) {
    const {width:w,depth:d,wheel:r,side:h}=p, {box,beam,signs}=k, y=r*.95
    box("timber",0,y,0,w,.14,d)
    for(const t of signs) {
      b.beam([-w/2,y+h/2,t*d/2],[w/2,y+h/2,t*d/2],.1,"oak",h)
      for(let i=0;i<4;i++) box("timber",(i/3-.5)*(w-.1),y+h/2,t*(d/2+.06),.13,h+.12,.09)
      beam([w/2-.6,y-.12,t*d*.36],[w/2+p.shaft,y-.5,t*d*.36],.13)
      wheel(b,-w*.08,r,t*(d/2+.26),r)
    }
    for(const s of signs) box("oak",s*w/2,y+h/2,0,.1,h,d)
    beam([-w*.08,r,-d/2-.26],[-w*.08,r,d/2+.26],.13)
    crate(k,-w*.3,y+h*.45,-d*.2,.75)
    const goods=["canvas","rose","banner","rope","canvas","rose"]
    goods.forEach((role,i)=>box(role,-w*.02+(i%3)*w*.18,y+h*.75,(i<3?-1:1)*d*.23,w*.16,h*.62,d*.4))
    k.drum("canvas",-w*.33,y+.1,d*.24,.36,h,8,.3); k.drum("canvas",-w*.33,y+h+.1,d*.24,.16,.24,8,.22)
  },
  cargo(k,b,p) {
    const s=p.crate, g=s*.54
    crate(k,-g,0,g,s); crate(k,g,0,-g,s); crate(k,-g,0,-g,s); crate(k,-g*.45,s,-g*.45,s)
    k.barrel(g*1.02,g*1.02,s*.44)
    for(let i=0;i<3;i++) {
      const at=n=>[-g+.27*Math.cos(n*Math.PI/4),s+.05+i*.06,g*1.2+.24*Math.sin(n*Math.PI/4)]
      for(let n=0;n<8;n++) k.beam(at(n),at(n+1),.065,"rope")
    }
  },
  crane(k,b,p) {
    const {width:w,depth:d,mast:m,reach}=p, {box,beam,signs}=k, y=.42, tip=[reach,p.tip,0]
    for(let i=0;i<7;i++) box("oak",((i+.5)/7-.5)*w,y,0,w/7*.95,.14,d,1-i%2*.07)
    for(const i of [-1,0,1]) for(const t of signs) box("timber",i*(w/2-.2),y/2,t*(d/2-.2),.24,y,.24)
    for(const t of signs) {
      box("timber",.35,y+m/2,t*.5,.3,m,.3)
      beam([1.05,y,t*.5],[.4,y+1.2,t*.5],.17); beam([-.35,y,t*.5],[.3,y+1.2,t*.5],.17)
      wheel(b,-1,y+1.2,t*.55,1.05,"oak")
      beam([-1.6,y,t*.85],[-1,y+1.25,t*.85],.15); beam([-.4,y,t*.85],[-1,y+1.25,t*.85],.15)
    }
    beam([-1,y+1.2,-.9],[-1,y+1.2,.9],.6,"rope")
    beam([.2,y+m*.62,0],tip,.26); beam([.35,y+m*.3,0],[reach*.58,y+m*.62+(p.tip-y-m*.62)*.52,0],.18)
    box("timber",.35,y+m-.3,0,.24,.24,1.2)
    beam([-1,y+1.6,0],[.35,y+m,0],.05,"rope"); beam([.35,y+m,0],tip,.05,"rope")
    wheel(b,tip[0],tip[1],0,.24)
    beam(tip,[reach,p.load+1.45,0],.05,"rope")
    for(const i of signs) for(const t of signs) beam([reach,p.load+1.5,0],[reach+i*.4,p.load+1,t*.4],.04,"rope")
    crate(k,reach,p.load,0,1)
  },
  rail(k,b,p) {
    const {width:w,wall:h}=p, {box,signs}=k
    box("granite",0,.12,0,w,.24,.42); box("granite",0,h*.8,0,w,.16,.38,1.1)
    for(const s of signs) { box("granite",s*(w/2-.25),h/2,0,.44,h,.5); box("granite",s*(w/2-.25),h,0,.5,.18,.58,1.12) }
    const n=p.balusters
    for(let i=0;i<n;i++) { const x=((i+.5)/n-.5)*(w-1.1); k.drum("granite",x,.24,0,.11,h*.28,6,.07); k.drum("granite",x,.24+h*.28,0,.07,h*.24,6,.11) }
  },
  // 桥面与角色桥上脚点同高，桥身下半截沉入河岸，占地外不加构件。
  arch(k,b,p) {
    const {width:w,depth:d,deck:y,wall:h}=p, {box,signs}=k
    box("cobble",0,y-.1,0,w-.8,.2,d)
    for(let i=0;i<d*2;i++) box("cobble",0,y+.004,(i+.5)/2-d/2,w-1,.012,.46,1-i%3*.06)
    for(const s of signs) {
      const x=s*(w/2-.4), n=10
      const arc=t=>y+h*(.55+.45*Math.sin(Math.PI*t))
      for(let i=0;i<n;i++) {
        const z=t=>(t-.5)*(d-1), a=i/n, c=(i+1)/n, mid=(arc(a)+arc(c))/2
        box("granite",x,(mid-.7)/2,z((a+c)/2),.5,mid+.7,(d-1)/n,1-i%2*.05)
        b.beam([x,arc(a),z(a)],[x,arc(c),z(c)],.64,"granite",.18)
      }
      for(const t of signs) { box("granite",x,(y+h*.8-.7)/2,t*(d/2-.4),.8,y+h*.8+.7,.8); box("granite",x,y+h*.84,t*(d/2-.4),.92,.24,.92,1.12) }
      // 侧面的浅拱饰线示意桥洞，实际河道仍由地形决定。
      place(b,s*Math.PI/2,[s*w/2-s*.13,0,0],()=>archRing(b,"limestone",0,-.7,0,d*.32,.3,.1,10,.38))
    }
  },
  pier(k,b,p) {
    const {width:w,depth:d,deck:y}=p, {box,signs}=k, n=p.planks
    for(let i=0;i<n;i++) box("oak",0,y,((i+.5)/n-.5)*d,w,.14,d/n*.93,1-i%3*.06)
    for(const s of signs) {
      box("timber",s*(w/2-.3),y-.2,0,.25,.26,d)
      for(const t of [-1,0,1]) { k.drum("timber",s*(w/2-.02),-.5,t*(d/2-.3),.24,y+1.2,8); k.drum("oak",s*(w/2-.02),y+.68,t*(d/2-.3),.24,.04,8) }
      for(let i=0;i<2;i++) k.drum("rope",s*(w/2-.02),y+.3+i*.1,s*(d/2-.3),.3,.08,8)
    }
  },
  boat(k,b,p) {
    const {width:w,depth:d,wall:h,rise:r}=p, {box,beam}=k, n=9
    // 船尾平直、船头收尖上翘，横截面按同一条曲线内收。
    const beamAt=t=>d/2*(t<.35?.72+.28*Math.sin(t/.35*Math.PI/2):Math.max(.03,Math.cos((t-.35)/.65*Math.PI/2)**.72))
    const top=t=>h+r*Math.abs(t-.35)**2.2*2.4
    const at=(t,s,q)=>q?[(t-.5)*w,top(t),s*beamAt(t)]:[(t-.5)*w*.93,-.35+(t>.8?(t-.8)*1.6:0),s*beamAt(t)*.72]
    for(let i=0;i<n;i++) {
      const u=i/n, v=(i+1)/n
      for(const s of k.signs) {
        const f=[at(u,s,0),at(v,s,0),at(v,s,1),at(u,s,1)]
        b.face(s>0?f:f.reverse(),"oak")
        beam(at(u,s,1),at(v,s,1),.17)
        const mid=(a,c)=>a.map((q,j)=>(q+c[j])/2+(j===2?s*.05:0))
        beam(mid(at(u,s,0),at(u,s,1)),mid(at(v,s,0),at(v,s,1)),.07)
      }
      b.face([at(u,-1,0),at(v,-1,0),at(v,1,0),at(u,1,0)].map(q=>[q[0],q[1]+.3,q[2]*1.15]),"oak")
    }
    b.face([at(0,-1,0),at(0,1,0),at(0,1,1),at(0,-1,1)],"oak")
    beam(at(1,0,0),[w/2+.1,top(1)+.35,0],.28)
    for(const t of [.14,.42,.68]) box("oak",(t-.5)*w,h*.72,0,t<.2?w*.16:.5,.12,beamAt(t)*1.75)
    for(const [x,z] of [[-.24,.45],[-.24,-.45],[-.15,.45],[-.15,-.45]]) place(b,0,[x*w,.3,z],()=>k.barrel(0,0,.42))
    for(const s of k.signs) {
      beam([w*.1,h+.25,s*.5],[-w*.12,h+.3,s*(d/2+1.3)],.1,"oak")
      b.beam([-w*.12,h+.3,s*(d/2+1.3)],[-w*.17,h+.28,s*(d/2+1.75)],.34,"oak",.07)
    }
    for(let i=0;i<8;i++) { const q=j=>[w*.3+.36*Math.cos(j*Math.PI/4),h*.8,.36*Math.sin(j*Math.PI/4)]; beam(q(i),q(i+1),.1,"rope") }
  },
}

class CityBuilder extends TB.MeshBuilder {
  constructor(grain) { super(); this.grain=grain }
  // 细长木件的木纹顺着长边。
  face(points,role,tint) {
    const len=(a,b)=>Math.hypot(...points[a].map((v,i)=>v-points[b][i]))
    if((role==="oak" || role==="timber") && points.length===4 && len(0,1)>2.5*len(1,2)) points=[...points.slice(1),points[0]]
    super.face(points,role,tint)
  }
  // grain 是纹理密度。小件和按占地放大的城墙需要更细的砖缝与木纹。
  polygon(points,uvs,role,tint) {
    super.polygon(points,uvs.map(([u,v])=>[u*this.grain,v*this.grain]),role,tint)
  }
}
function build(kind,p) {
  if(!p || !names[kind]) throw new Error("未知的河市建筑："+kind)
  const b=new CityBuilder(p.grain||1)
  b.setFootprint(...p.size)
  // fit 把整件等比缩放到原画标尺，配方里的各项尺寸仍可独立修改。
  const f=p.fit||1
  b.xf=TB.xf(TB.basis([f,0,0],[0,f,0],[0,0,f]),[0,0,0])
  kinds[p.type||kind](TB.Amber.kit(b),b,p)
  const mesh=b.finish()
  mesh.entrance=p.entrance||"+Z"
  return mesh
}
const names = { wine:"酒红商宅", twins:"双户联排", clay:"陶瓦民居", slate:"蓝瓦民居", fish:"鱼铺", tower:"望楼", gate:"南门楼", bastion:"城墙角楼",
  wall:"城墙", flagwall:"旗帜城墙", sluice:"水闸", booth:"条纹摊位", well:"水井", fountain:"喷泉", lamp:"路灯", guide:"路牌", bench:"长椅",
  wagon:"货车", cargo:"货堆", crane:"码头吊机", rail:"河岸护栏", arch:"石拱桥", pier:"栈桥", boat:"货船" }
const labels = { fit:"整体比例", grain:"纹理密度", width:"宽", depth:"进深", floor:"底层高", wall:"墙高", rise:"屋顶高", jetty:"上层出挑", over:"屋檐外伸",
  ridge:"屋脊方向（x / z）", roof:"屋面颜料", frame:"木架（plain / full）", chimney:"烟囱 [x, z, 顶高, 边长, 颜料]", dormers:"老虎窗 [屋面侧, 位置]", openings:"四面门窗" }
let tileCache
// 网页预览用的纹理，与导出的 GLB 同源。
function tiles() {
  return tileCache ||= Object.fromEntries(Object.keys(paint).map(role=>{
    const data=TB.Amber.pixels(role,paint)
    return [role,{w:32,h:32,data,mips:TB.makeMips(data,32,32)}]
  }))
}
TB.AmberCity = { template:"amber-city", paint, build, tiles, names, labels, order:Object.keys(names) }
})()
