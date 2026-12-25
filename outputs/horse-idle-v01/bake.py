from pathlib import Path
import numpy as np, math,json,hashlib
from PIL import Image
work=Path(__file__).parent
d=next(Path("game-archive/game_data/projects").glob("*/content/characters/riding"))
src=Image.open(work/'stand.jpg').convert('RGB')
cat=d.parents[1]/'media_manifest.json'
data=json.loads(cat.read_text())
y,x=np.indices((128,128))
def clamp(t):return np.clip(t,0,1)
def load(n):return Image.open(d/(n+'.webp')).convert('RGBA')
head,body=map(load,['hero_head','hero_outfit'])
def poses(j,k,orig):
 a=np.asarray(src.crop(tuple(round(t*409.6) for t in (k,j,k+1,j+1)))).astype(int)
 r,g,b=a.transpose(2,0,1)
 m=(r-g<115)|(b-g<115)
 a[~m]=0
 a[:,:,0]=np.minimum(a[:,:,0],g+95)
 a[:,:,2]=np.minimum(a[:,:,2],g+75)
 im=Image.fromarray(np.dstack((a,m*255)).astype('uint8'))
 im=im.crop(im.getbbox())
 base=Image.new('RGBA',(128,128))
 left,top,right,bottom=orig.getbbox()
 w=right-left
 h=bottom-top
 im=im.resize((w,h),Image.Resampling.LANCZOS)
 im.putalpha(im.getchannel('A').point(lambda a:255 if a>=128 else 0))
 base.paste(im,(left,top))
 arr=np.array(base)
 # 鞍位固定。头颈绕肩部俯仰，尾尖延迟摆动，四蹄固定。
 if k==0:
  neck=clamp((98-y)/28)*clamp((20-abs(x-64))/8)
 elif k==4:
  neck=clamp((62-y)/24)
 else:
  neck=clamp((x-[0,62,70,65][k])/21)*clamp(([0,91,95,77][k]-y)/20)
 tail=clamp(([0,42,34,44,0][k]-x)/15)*clamp((y-66)/27)
 if k==4:tail=clamp((y-79)/29)*clamp((11-abs(x-64))/6)
 for i in range(12):
  t=math.tau*i/12
  pitch=[0,-1,-2,-2,-1,0,1,3,5,4,2,1][i]
  dy=neck*pitch - tail*(1-math.cos(t-0.45))*[0,3,4,4,0][k]
  dx=tail*np.sin(t-0.025*(y-80))*[0,3,4,4,6][k]+neck*math.sin(t)*[1,1,1,1,2][k]
  sy=np.rint(y-dy).clip(0,127).astype(int)
  sx=np.rint(x-dx).clip(0,127).astype(int)
  yield Image.fromarray(arr[sy,sx]),sy,sx
preview=[Image.new('RGBA',(640,640),'#545e62') for i in range(12)]
for j,n in enumerate(['horse','horse02','horse03','horse08','horse09']):
 old=load(n)
 atlas=Image.new('RGBA',(1536,3072))
 for k in range(5):
  def layer(row):return old.crop((0,384*k+128*row,128,384*k+128*row+128))
  front=np.array(layer(1))
  for i,(pose,sy,sx) in enumerate(poses(j,k,layer(0))):
   layers=[pose,Image.fromarray(front[sy,sx]),layer(2)]
   for row,part in enumerate(layers):
    atlas.paste(part,(i*128,k*384+128*row))
    if 0<k<4:atlas.paste(part.transpose(Image.Transpose.FLIP_LEFT_RIGHT),(i*128,(8-k)*384+128*row))
   rect=(0,128*k,128,128*k+128)
   rider=body.crop(rect)
   rider.alpha_composite(head.crop(rect),(0,[0,-1,-1,-1,-1,0,0,1,1,1,0,0][i]))
   for part in layers[1:]:rider.paste((0,0,0,0),(0,0,128,128),part)
   preview[i].alpha_composite(Image.alpha_composite(pose,rider),(128*k,128*j))
 for k in range(8):
  tiles=[atlas.crop((i*128,k*384,i*128+128,k*384+128)) for i in range(12)]
  assert len({tile.getbbox()[3] for tile in tiles})==1,(n,k)
  assert len({tile.tobytes() for tile in tiles})>=6
 path=d/(n+'_idle.webp')
 atlas.save(path,lossless=True,method=3)
 raw=path.read_bytes()
 name=path.relative_to(cat.parent).as_posix()
 data['files']=[e for e in data['files'] if e['path']!=name]
 data['files'].append(dict(path=name,sha256=hashlib.sha256(raw).hexdigest(),bytes=len(raw)))
preview[0].save(work/'mounted.png')
preview[0].save(work/'mounted.gif',save_all=True,append_images=preview[1:],duration=166,loop=0)
cat.write_text(json.dumps(data,ensure_ascii=False,indent=2)+'\n')
