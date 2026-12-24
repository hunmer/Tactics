import {createRoot} from 'react-dom/client'
import './src/index.css'
import { SupportWorkspace } from './src/features/story/SupportWorkspace'
createRoot(document.getElementById('root')!).render(<SupportWorkspace projectId="test" registerExitGuard={()=>{}} onExitTo={()=>{}}/>)
setTimeout(()=>{
  const nodes=document.querySelectorAll('.react-flow__node')
  const edges=document.querySelectorAll('.react-flow__edgelabel-renderer button')
  const pics=Array.from(document.querySelectorAll('.react-flow__node img')).filter(el=>el.naturalWidth>0)
  document.body.setAttribute('data-check',[nodes.length,edges.length,pics.length].join('/'))
  const rects=Array.from(edges).map(e=>e.getBoundingClientRect())
  const overlaps=rects.filter((a,i)=>rects.slice(i+1).some(b=>a.left<b.right&&b.left<a.right&&a.top<b.bottom&&b.top<a.bottom))
  document.body.setAttribute('data-check',[nodes.length,edges.length,pics.length,overlaps.length].join('/'))
  if(location.hash) edges[2]?.querySelector('span')?.dispatchEvent(new MouseEvent('click',{bubbles:true}))
},1100)
