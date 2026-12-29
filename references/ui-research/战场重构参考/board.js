'use strict'
const $=id=>document.getElementById(id)
const highlight=(id,match)=>document.querySelectorAll('#'+id+' button').forEach(b=>b.setAttribute('aria-pressed',String(match(b))))
const descriptions={
 opening:'默认开场俯角约 67°。角色背后还是同一块地表，难辨哪里是坡顶。',
 attack:'现版交战第 179 帧。看最下方的盾卫和蛙嘴。若从中心等比放大，首先要重新检查的是两者的重叠。',
 slope:'暂停检查机位，无法用正常操作切换。远丘的轮廓很明显，但三只蛙和三名盾卫分别挤在了一起。'
}
for(const b of document.querySelectorAll('#shots button'))b.onclick=()=>{
 const id=b.dataset.p
 $('shot').src=$('shotLink').href='../草原缓坡/'+id+'.png'
 $('why').textContent=descriptions[id]
 highlight('shots',x=>x===b)
}
preparePlate().then(actors=>{
 const input=$('width')
 function refresh(){
   const w=Number(input.value),m=drawSize($('ruler'),actors,w)
   $('metrics').textContent=w.toFixed(2)+' 宽 × '+m.height.toFixed(2)+' 高'
   highlight('buttons',x=>Number(x.dataset.w)===w)
 }
 for(const b of document.querySelectorAll('#buttons button'))b.onclick=()=>{input.value=b.dataset.w;refresh()}
 input.oninput=refresh
 refresh()
}).catch(()=>{$('metrics').textContent='请检查同目录的 pose.js 和 scale.js'})
const guides=[
 '比例依据及色彩辅助。先看蛙和人的身高差，再比对同一片草原的明暗分层。仅参考同框关系，不沿用手游的横排战斗界面。',
 '体量主参考。看小队靠近大体型目标时，怎样让脸、落脚和中间的空隙同时可见。',
 '环境辅助。看卡通俯视角怎样表现纵深。探索图只用于近远层次，按实际编队占地决定取景。',
 '站位主参考。看侧向分件角色在斜俯视下怎样相互避开。只取位置关系，继续使用实时指挥。',
 '接敌辅助。前两张看小队靠近大怪时的空隙，最后一张用来判断镜头靠得太近会丢掉什么。',
 '地形辅助。部队作战、探索和近战分开看。取开阔地的坡脊节奏，场景保持晴钟河谷的绿草。',
 '坡面辅助。看接战区、断续草坎与远山怎么分开。低视角适合检查，无法直接覆盖小队指挥。',
 '坡向辅助。地形依靠一条连续的长坡、侧向投影和远处边缘变淡来交代。大队交战时用它检查阵线与地势的关系。'
]
const providers=['LDPlayer','Malavida','Uptodown']
let visible=plates,active=0
function populate(group){
 visible=plates.filter(p=>group.includes(p.key[0]))
 const gallery=$('gallery')
 gallery.replaceChildren()
 for(const letter of group){
   const items=visible.filter(p=>p.key[0]===letter)
   const section=document.createElement('div');section.className='set'
   const first=items[0]
   section.innerHTML='<h3><span>'+letter+'</span>'+first.name+'　·　'+first.topic+'</h3><p>'+guides[letter.charCodeAt(0)-65]+'</p><div class="tiles"></div>'
   gallery.append(section)
   for(const p of items){
     const card=document.createElement('article')
     const source=letter==='A'?providers[Number(p.key[1])-1]:'Steam 商店'
     card.innerHTML='<button class="photo" aria-label="查看 '+p.title+'"><img loading="lazy" src="'+p.file+'" alt="'+p.title+'"><span>'+p.key+'</span></button>'+
      '<div><h3>'+p.title+'</h3><p>'+p.note+'</p></div><div class="meta"><i>'+source+'</i><a href="'+p.source+'" target="_blank" rel="noopener">来源页</a><a href="'+p.file+'" target="_blank">原图 ↗</a></div>'
     card.querySelector('button').onclick=()=>{show(visible.indexOf(p));$('modal').showModal()}
     section.querySelector('.tiles').append(card)
   }
 }
}
function show(i){
 active=(i+visible.length)%visible.length
 const p=visible[active]
 $('modalTitle').textContent=p.key+'  /  '+p.name+'　'+p.title
 $('big').src=$('original').href=p.file
 $('big').alt=p.title
 $('detail').textContent=p.note
 $('source').href=p.source
}
for(const b of document.querySelectorAll('#filters button'))b.onclick=()=>{
 highlight('filters',x=>x===b);populate(b.dataset.group)
}
$('prev').onclick=()=>show(active-1)
$('next').onclick=()=>show(active+1)
$('dismiss').onclick=()=>$('modal').close()
$('modal').onkeydown=e=>{if(e.key==='ArrowLeft'||e.key==='ArrowRight'){e.preventDefault();show(active+(e.key==='ArrowLeft'?-1:1))}}
populate('ABCDEFGH')
