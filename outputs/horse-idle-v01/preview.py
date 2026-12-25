from pathlib import Path
from PIL import Image,ImageFilter,ImageChops
work=Path(__file__).parent
d=next(Path("game-archive/game_data/projects").glob("*/content/characters/riding"))
def load(n):return Image.open(d/(n+'.webp')).convert('RGBA')
head,body=map(load,['hero_head','hero_outfit'])
horse=load('horse_idle')
frames=[]
for i in range(12):
 f=Image.new('RGBA',(420,420),'#34424b')
 for k,cell in enumerate([7,8,5,2,1,0,3,6]):
  rect=(0,128*k,128,128*k+128)
  rider=body.crop(rect)
  rider.alpha_composite(head.crop(rect),(0,[0,-1,-1,-1,-1,0,0,1,1,1,0,0][i]))
  def part(j):return horse.crop((i*128,k*384+j*128,i*128+128,k*384+j*128+128))
  for j in (1,2):rider.paste((0,0,0,0),(0,0,128,128),part(j))
  pose=Image.alpha_composite(part(0),rider)
  pos=(cell%3*140+6,cell//3*140-5)
  f.alpha_composite(pose,pos)
  if k==2:
   mask=pose.getchannel('A').point(lambda a:255 if a else 0)
   gold=Image.new('RGBA',pose.size,'#ffdf48')
   gold.putalpha(ImageChops.subtract(mask.filter(ImageFilter.MaxFilter(5)),mask))
   f.alpha_composite(gold,(146,135))
   f.alpha_composite(pose,(146,135))
 frames.append(f.resize((840,840),Image.Resampling.NEAREST))
frames[0].save(work/'eight-directions.gif',save_all=True,append_images=frames[1:],duration=[170,160,170]*4,loop=0)
frames[8].resize((420,420)).save(work/'check.png')
