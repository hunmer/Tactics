from pathlib import Path
import subprocess as sp,re
p='5cff8d85f25f4731bbfe88047e12b581'
s=Path('../README.md').read_text()
rows=[x.split('|') for x in Path('../cv00_world_conflict_opening.md').read_text().splitlines() if x.startswith('| **S')]
style=s.split('STYLE_PREFIX:\n')[1].split('\n')[0]
neg=s.split('NEGATIVE:\n')[1].split('\n')[0]
lengths=[7,8,7,7,6,7,7,7,6,6,4,3]
for j,(a,b) in enumerate([(0,2),(2,4),(4,6),(6,9),(9,12)]):
 name=f'S{a+1:02}-S{b:02}'
 t=0
 prompt=style+'\n原创战棋片头，精细手绘逐帧动画，真实重量、透视与多层视差，满幅无黑边。严格按秒剪辑。只生成拟音、环境声及指定普通话画外音，无背景音乐，无字幕、文字或标志，人物不开口。旁白为低沉沧桑男中音，帝王为威严粗粝男低音，圣座为温和冷峻老年男声。'
 if j in [1,3]:prompt+='帝王是黑发短须中年人类，黑铁板甲暗红斗篷；圣座白发象牙金法衣紫披肩。'
 if j>=3:prompt+='主角是金黄凌乱短发灰蓝眼青年，银白轻板甲深蓝单肩披布金飘带，旧剑系蓝丝带；挚友红褐中分短发银甲蓝罩袍。'
 for i in range(a,b):
  _,_,_,cam,v,vo,sfx,_=rows[i]
  if i==11:v='灰雪与零星暗红余烬吹过镜头，旋转落在暗黑斑驳金属底纹上，中间留空供后期叠加标题，末尾淡黑。'
  if i<5: v+=' 同步画外音'+vo.strip()
  fx=['纸张摩挲变风声','四次清鸣','铁甲齐鸣','罗盘嗡鸣，铁链拖曳','弩响、奔跑、怒吼','马嘶、盾击、箭雨','法术爆裂、金属碰撞','剑鸣、斧裂、水晶共鸣','风暴骤停','空旷风声和远钟一响','微风','灰烬掠过'][i]
  prompt+=f'\n{t}-{t+lengths[i]}秒 {cam} {v} 音效{fx}。'
  t+=lengths[i]
 prompt=prompt.replace('**','').replace('<br>',' ').replace('[','').replace(']','')+'\nNegative: '+neg
 Path(name+'.txt').write_text(prompt)
 cmd=['libtv','node','create',name,'-p',p,'-t','video','--x',str(650*j),'--prompt',prompt]
 for x in ['model=Seedance 2.6','modeType=text2video','resolution=1080p','ratio=16:9','enableSound=on',f'duration={t}','count=1']:cmd+=['-s',x]
 sp.run(cmd,stdout=open(name+'.json','w'),check=True)
