from pathlib import Path
from PIL import Image
d=next(Path("game-archive/game_data/projects").glob("*/content/characters/riding"))
out=Image.new("RGB",(640,640),"#ff00ff")
for j,n in enumerate(['horse','horse02','horse03','horse08','horse09']):
 im=Image.open(d/(n+'.webp'))
 for i in range(5):
  tile=im.crop((0,384*i,128,384*i+128))
  out.paste(tile,(128*i,128*j),tile)
out.save("outputs/horse-idle-v01/skins.png")
