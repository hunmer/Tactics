// 从暖石阶镇四向图量取的结构配方。尺寸以格为单位，原点在未旋转占地的底面中心。
import { readFile, writeFile, mkdir } from "node:fs/promises"
import { execFileSync } from "node:child_process"
import { createHash } from "node:crypto"
import { join } from "node:path"
import { GAME_ROOT, REPO_ROOT, BUILTIN_CONTENT_ROOT } from "../game-paths.mjs"

const plugin = new URL("../game_data/plugins/parametric-topdown-pixel-architecture/", import.meta.url)
for (const name of ["util","catalog","materials","geometry","glb"]) await import(new URL("js/"+name+".js",plugin))
const { TB } = globalThis
const recipe = JSON.parse(await readFile(new URL("samples/amber_steps_town/recipe.json",plugin)))
const paint = {
  limestone:"b2a58d", cream:"e1c7a4", timber:"633d2c", oak:"a86b37", dark:"392d2a",
  slate:"455573", copper:"529289", terracotta:"b75732", wine:"883948", shakes:"806047",
  indigo:"605c97", brass:"d3983e", window:"ffd887", glass:"4787a4", water:"458da1", foam:"b6f3ed",
}
const cache = new Map()
function texture(role) {
  if (cache.has(role)) return cache.get(role)
  const rgb = Buffer.from(paint[role],"hex")
  const pixels = Buffer.alloc(32*32*3)
  for (let j=0;j<32;j++) for (let i=0;i<32;i++) {
    let t=1+((i*7+j*13+i*j)%9-4)*.013
    const x=(i+Math.floor(j/4)%2*4)%8, y=j%4
    if (["slate","terracotta","wine","shakes","copper","limestone"].includes(role)) {
      t*=y===3 || !x ? .62 : y===0 ? 1.14 : 1
      t*=1-(Math.floor(i/8)+Math.floor(j/4)*3)%5*.027
    } else if (["timber","oak"].includes(role)) t*=i%5===0?.71:1
    for(let c=0;c<3;c++) pixels[3*(j*32+i)+c]=Math.min(255,Math.round(rgb[c]*t))
  }
  const png=execFileSync("ffmpeg",["-v","error","-f","rawvideo","-pix_fmt","rgb24","-s","32x32","-i","pipe:0","-frames:v","1","-f","image2pipe","-c:v","png","pipe:1"],{input:pixels})
  cache.set(role,png)
  return png
}

function build(kind,p) {
  const b=new TB.MeshBuilder()
  b.setFootprint(...p.size)
  const {width:w,depth:d,wall:h,rise:r}=p
  const box=(role,x,y,z,dx,dy,dz,t=1)=>b.box([x,y,z],[dx,dy,dz],role,[t,t,t])
  const beam=(a,c,size=.085,role="timber")=>b.beam(a,c,size,role)
  const signs=[-1,1]
  function drum(role,x,y,z,radius,height,n=12,top=radius) {
    const ring=(dy,rr)=>Array.from({length:n},(_,i)=>[x+rr*Math.cos(i*2*Math.PI/n),dy,z+rr*Math.sin(i*2*Math.PI/n)])
    const low=ring(y,radius), high=ring(y+height,top)
    for(let i=0;i<n;i++) {
      const j=(i+1)%n
      b.face([low[i],high[i],high[j],low[j]],role)
    }
    b.face(high.reverse(),role)
    b.face(low,role)
  }
  // 双坡主体沿 Z 延伸。两片屋面都有封边和檐底，屋顶 UV 随尺寸重复。
  function gable(x,y,z,width,depth,rise,roof,gableWall="cream",over=.14) {
    const a=width/2, l=depth/2, span=a+over, end=l+over
    const ridge=y+rise, lip=y-over*rise/a
    for(const s of signs) {
      const endFace=[[x-a,y,z+s*l],[x+a,y,z+s*l],[x,ridge,z+s*l]]
      b.face(s>0?endFace:endFace.reverse(),gableWall)
      const corners=[[x,ridge,z-s*end],[x,ridge,z+s*end],[x+s*span,lip,z+s*end],[x+s*span,lip,z-s*end]]
      const lower=corners.map(([i,j,k])=>[i,j-.095,k])
      b.polygon(corners,[[0,0],[end,0],[end,span*.6],[0,span*.6]],roof)
      for(let i=0;i<4;i++) {
        const j=(i+1)%4
        b.face([corners[i],lower[i],lower[j],corners[j]],"timber")
      }
      b.face(lower.reverse(),"timber")
      for(const side of signs) beam([x,ridge,z+s*end],[x+side*span,lip,z+s*end],.083)
    }
    box("dark",x,ridge,z,.13,.12,2*end+.06)
  }
  function panel(side,x,y,z,width,height,role="window") {
    const panelBox=(id,offset,u,v,sx,sy,thickness)=>{
      const a=side==="x"
      box(id,x+(a?offset:u),y+v,z+(a?u:offset),a?thickness:sx,sy,a?sx:thickness)
    }
    panelBox("dark",.015,0,0,width+.1,height+.1,.07)
    panelBox(role,.065,0,0,width,height,.05)
    if(role!=="oak") {
      panelBox("timber",.1,0,0,.038,height,.04)
      panelBox("timber",.1,0,.06,width,.04,.04)
      panelBox("oak",.1,0,-height/2-.04,width+.18,.08,.16)
    } else {
      panelBox("brass",.113,width*.31,0,.065,.07,.06)
      for(const v of signs) panelBox("dark",.097,-width*.32,v*height*.34,width*.32,.05,.04)
    }
  }
  function barrel(x,z,s) {
    drum("oak",x,0,z,s,s*2.45)
    for(const t of [.22,1.15,2.1]) drum("dark",x,s*t,z,s*1.04,.045)
  }
  function counter(x,z,dx,dz) {
    box("oak",x,.29,z,dx,.58,dz)
    for(const y of [.08,.56]) box("timber",x,y,z,dx+.04,.075,dz+.04)
    for(let i=-1;i<=1;i++) {
      const a=x+i*dx*.31, c=z+i*dz*.31
      drum(i?"terracotta":"brass",a,.6,c,.11,.19,8,.075)
    }
  }
  if (kind==="trough") {
    box("limestone",0,.06,0,w,.12,d)
    for(const s of signs) {
      box("limestone",s*(w-p.rim)/2,h/2,0,p.rim,h,d)
      box("limestone",0,h/2,s*(d-p.rim)/2,w-2*p.rim,h,p.rim)
    }
    box("water",0,h-.085,0,w-2*p.rim,.04,d-2*p.rim)
    box("limestone",0,h,-d/2+.12,.34,.5,.29)
    box("brass",0,h+.12,-d/2+.32,.085,.085,.33)
    box("foam",0,h,-d/2+.46,.05,.28,.05)
  } else if(kind==="stall" || kind==="depot") {
    const stall=kind==="stall", x=stall?-.26:0
    for(const i of signs) for(const j of signs) box("timber",x+i*(w/2-.065),h/2,j*(d/2-.065),.115,h,.115)
    if (stall) {
      counter(x,.1,w,.49)
      for(let i=0;i<p.barrels;i++) barrel(.71,(i-.5)*.49,.22)
    } else {
      box("oak",0,h/2,-d/2,w,h,.1)
      for(const s of signs) {
        box("timber",s*w/2,h/2,-d*.18,.12,h,d*.64)
        box("oak",s*w/2,h,0,.16,.16,d)
        beam([s*w/2,.72,d/2],[s*(w/2-.56),h,d/2],.12)
      }
      for(let i=0;i<p.crates;i++) {
        const a=i%3*.7-.7,y=.32+Math.floor(i/3)*.64
        box("oak",a,y,0,.63,.62,.6)
        for(const s of signs) box("timber",a,y+s*.25,.31,.63,.068,.05)
        beam([a-.25,y-.22,.31],[a+.25,y+.22,.31],.047)
      }
      barrel(.87,.98,.255)
    }
    gable(x,h,0,w,d,r,p.roof,stall?"indigo":"oak",stall?.055:.11)
  } else {
    const shop=kind==="shop", inn=kind==="inn", church=kind==="chapel", bakery=kind==="bakery"
    const x=shop?-.35:inn?-.19:church?.28:0, z=bakery?-.28:0
    const right=x+w/2, front=z+d/2
    box("limestone",x,.12,z,w+.075,.24,d+.075,.84)
    box("limestone",x,h/2,z,w,h,d)
    if(inn || shop) {
      box("cream",x,h*.75,z,w+.025,h*.5,d+.025)
      for(const y of [h/2,h-.065]) box("timber",x,y,z,w+.12,.14,d+.12)
    }
    for(const i of signs) for(const j of signs) box(church?"limestone":"timber",x+i*(w/2-.035),h/2,z+j*(d/2-.035),.14,h,.14)
    gable(x,h,z,w,d,r,p.roof,church?"limestone":"cream")
    if(!church) {
      box("timber",x,h+r*.44,front+.02,.09,r*.87,.09)
      box("timber",x,h,front+.02,w+.08,.115,.11)
      box("limestone",x-w*.31,h+r*.48,z-d*.26,.36,r+.42,.38)
      box("dark",x-w*.31,h+r*.98+.22,z-d*.26,.43,.13,.46)
    }
    if(inn) {
      panel("x",right,.64,0,.76,1.25,"oak")
      for(const s of signs) {
        panel("x",right,.8,s*1.11,.42,.60)
        panel("z",x+s*.55,.8,front,.49,.62)
        panel("z",x+s*.55,2.19,front,.46,.62)
        box("timber",right+p.balcony-.06,1.02,s*(d/2-.12),.12,2.04,.12)
      }
      box("oak",right+p.balcony/2,h/2,0,p.balcony,.16,d)
      box("timber",right+p.balcony,h/2+.5,0,.085,.09,d)
      for(let i=0;i<=15;i++) box("timber",right+p.balcony,h/2+.25,(i/15-.5)*d,.05,.48,.05)
      for(const j of [-1,0,1]) panel("x",right,h*.75,j*1.02,.49,.75)
      for(let i=0;i<p.dormers;i++) {
        const c=((i+.5)/p.dormers-.5)*d
        box("timber",right-.24,h+.18,c,.55,.5,.52)
        box("slate",right-.25,h+.46,c,.78,.10,.71)
        panel("x",right+.04,h+.22,c,.26,.3)
      }
      box("oak",right+.32,1.05,-1.43,.44,.29,.09)
    } else if(church) {
      const a=-.78,c=.62,t=p.tower,q=p.belfry
      box("limestone",a,(q-.82)/2,c,t,q-.82,t)
      for(const y of [.16,1.6,q-.84,q]) box("limestone",a,y,c,t+.16,.14,t+.16,.8)
      for(const i of signs) for(const j of signs) box("limestone",a+i*(t/2-.09),q-.42,c+j*(t/2-.09),.18,.88,.18)
      drum("brass",a,q-.65,c,.31,.13)
      drum("brass",a,q-.52,c,.27,.46,12,.135)
      const corners=[[-1,-1],[-1,1],[1,1],[1,-1]].map(([i,j])=>[a+i*(t/2+.1),q+.065,c+j*(t/2+.1)])
      for(let i=0;i<4;i++) b.face([corners[i],corners[(i+1)%4],[a,q+p.spire,c]],"copper")
      box("brass",a,q+p.spire,c,.06,.34,.06)
      panel("z",a,.65,c+t/2,.63,1.26,"oak")
      for(const s of [-1,0,1]) panel("x",right,.95,s*.72,.32,.91,"glass")
      panel("z",x+.3,1.05,front,.4,.74,"glass")
      box("brass",x,h+r+.16,front,.065,.6,.066)
      box("brass",x,h+r+.22,front,.34,.06,.066)
    } else if (bakery) {
      panel("x",right,.65,z+.63,.64,1.25,"oak")
      panel("x",right,.9,z-.48,.96,.66)
      counter(right+.14,z-.48,.34,1.13)
      drum("cream",-.43,0,front+.18,p.oven,.69,12,.41)
      drum("terracotta",-.43,.69,front+.18,.42,.37,12,.17)
      box("dark",-.43,.37,front+.63,.46,.42,.06)
      box("window",-.43,.32,front+.67,.30,.19,.05)
      box("terracotta",-.43,1.21,front+.13,.32,1.64,.31)
      box("timber",-.43,2.01,front+.13,.4,.11,.38)
    } else {
      panel("z",x-.33,.63,front,.67,1.25,"oak")
      panel("z",x,2.12,front,.84,.72)
      for(const j of signs) panel("x",right,2.08,.66*j,.45,.62)
      for(let i=0;i<5;i++) box("limestone",x,h+.095+i*.2,front+.08,w-i*.39,.21,.17)
      for(let i=0;i<p.stripes;i++) {
        const c=((i+.5)/p.stripes-.5)*d
        b.beam([right,1.47,c],[right+p.awning,1.07,c],.08,i%2?"cream":"brass",d/p.stripes)
        box(i%2?"cream":"brass",right+p.awning,1.02,c,.065,.2,d/p.stripes)
      }
      counter(right+.42,0,.51,d*.88)
    }
    for(const i of signs) {
      box("timber",x+i*w*.25,.91,z-d/2-.02,.48,.72,.08)
      box("oak",x-w/2-.03,.86,z+i*d*.24,.09,.68,.45)
    }
  }
  const mesh=b.finish()
  mesh.entrance=p.entrance
  return mesh
}

for(const [kind,params] of Object.entries(recipe.buildings)) {
  const id="amber_"+kind
  const source=await readFile(join(BUILTIN_CONTENT_ROOT,"buildings",id,"sheet.png")).catch(e=>{
    if(e.code!=="ENOENT")throw e
    return readFile(join(REPO_ROOT,"tactical_maps",recipe.id,"buildings/sheets_2048x512",id+"_sheet.png"))
  })
  const mesh=build(kind,params)
  const tiles=Object.fromEntries(Object.keys(mesh.roles).map(role=>[role,role]))
  const glb=await TB.exportGlb(mesh,tiles,texture,{assetId:id,params,sheetSha256:createHash("sha256").update(source).digest("hex")})
  const dir=join(GAME_ROOT,"assets/buildings",id)
  await mkdir(dir,{recursive:true})
  await writeFile(join(dir,"model.glb"),glb)
  console.log(id,mesh.triangles/3,mesh.footprint)
}
