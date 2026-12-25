from pathlib import Path
import subprocess as sp,concurrent.futures
p='5cff8d85f25f4731bbfe88047e12b581'
def run(f):
 n=f.stem
 r=sp.run(['libtv','node',n,'-p',p,'-s','resolution=720p','--run'],stdout=open(n+'.result','w'))
 print(n,r.returncode,flush=True)
 if not r.returncode:sp.run(['libtv','download','-p',p,'-n',n,'--watermark','false','-o',n])
with concurrent.futures.ThreadPoolExecutor(3) as pool:list(pool.map(run,map(Path,['S01-S02','S03-S04','S07-S09','S10-S12'])))
