// 只读《巨蛙Spine动作台》Swallow 第 0 帧。坐标、分件顺序和图片均取自原预览。
const meterPerUnit=.84*.14*.022*1.17*.87
const restWidth=1602
const duoWidth=restWidth*meterPerUnit
function readPoseImage(src){
 return new Promise((resolve,reject)=>{
   const im=new Image()
   im.onload=()=>resolve(im)
   im.onerror=reject
   im.src=src
 })
}
function silhouette(c){
 const w=c.width,h=c.height
 const pixels=c.getContext('2d').getImageData(0,0,w,h).data
 let x0=w,y0=h,x1=0,y1=0
 for(let y=0;y<h;y++)for(let x=0;x<w;x++){
   if(pixels[4*(y*w+x)+3]<=128) continue
   x0=Math.min(x,x0); y0=Math.min(y,y0); x1=Math.max(x,x1); y1=Math.max(y,y1)
 }
 if(x1<=x0||y1<=y0)throw Error('未读到角色轮廓')
 return {pic:c,mid:(x0+x1+1)/2,base:y1+1,w:x1-x0+1,h:y1-y0+1}
}
async function preparePlate(){
 const atlas=await readPoseImage(pose.atlas)
 const guards=Object.fromEntries(await Promise.all(Object.entries(pose.guardArt).map(async ([k,v])=>[k,await readPoseImage(v)])))
 const off=(w,h)=>{const c=document.createElement('canvas');c.width=w;c.height=h;return c}
 const fg=off(1900,1150),soldier=off(940,920)
 let c=fg.getContext('2d')
 c.translate(950,1000)
 for(const id of pose.order){
   const j=pose.slots.findIndex(([n])=>n===id)
   const [a,b,h,d,x,y,o,show]=pose.frog[j], [n,r]=pose.slots[j]
   if(n==='shade'||!show||o===0)continue
   c.save();c.transform(a,b,h,d,x,y);c.translate(r.x,-r.y);c.rotate(-(r.rotation||0)*Math.PI/180)
   c.globalAlpha=o
   c.drawImage(atlas,...pose.rect[n],-r.width/2,-r.height/2,r.width,r.height)
   c.restore()
 }
 c=soldier.getContext('2d');c.translate(2400,760)
 for(const [n,a,b,h,d,x,y,sx,sy,sw,sh,dx,dy,w,k,col,fh,fv] of pose.guard){
   if(n==='Shadow')continue
   c.save();c.transform(a,b,h,d,x,y);c.scale(fh?-1:1,fv?-1:1)
   c.globalAlpha=parseInt(col.slice(6),16)/255
   c.drawImage(guards[n+col.slice(0,6)],dx,dy,w,k)
   c.restore()
 }
 return {guard:silhouette(soldier),frog:silhouette(fg)}
}
function drawSize(canvas,actors,width){
 const {guard,frog}=actors
 const c=canvas.getContext('2d')
 const unit=116,foot=362,g=unit*meterPerUnit,f=unit*width/restWidth
 const baseline=foot-guard.h*g
 c.clearRect(0,0,canvas.width,canvas.height)
 c.fillStyle='#e9eee0'; c.fillRect(0,0,960,430)
 c.fillStyle='#d2ddc9';c.fillRect(0,foot,960,430-foot)
 c.lineWidth=1.5;c.strokeStyle='#6a836d';c.setLineDash([7,8])
 c.beginPath();c.moveTo(42,baseline);c.lineTo(925,baseline);c.stroke();c.setLineDash([])
 function place(a,x,s){
    c.drawImage(a.pic,x-a.mid*s,foot-a.base*s,a.pic.width*s,a.pic.height*s)
 }
 place(guard,175,g);place(frog,595,f)
 c.textAlign='center';c.font='bold 23px system-ui';c.fillStyle='#243e33'
 c.fillText('1.00 ×',175,405)
 c.fillText((frog.h*f/(guard.h*g)).toFixed(2)+' ×',595,405)
 c.lineWidth=2;c.strokeStyle='#4f7762'
 for(const [x,top] of [[63,baseline],[905,foot-frog.h*f]]){
   c.beginPath();c.moveTo(x,foot);c.lineTo(x,top);c.moveTo(x-7,top);c.lineTo(x+7,top);c.moveTo(x-7,foot);c.lineTo(x+7,foot);c.stroke()
 }
 return {height:frog.h*f/unit,ratio:frog.h*f/(guard.h*g)}
}
