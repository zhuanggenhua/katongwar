"""ForestLegions workbench adapter. No game files are modified."""
import argparse, base64, json, urllib.request
from pathlib import Path
from playwright.sync_api import sync_playwright

p = argparse.ArgumentParser(description=__doc__)
p.add_argument("--project", type=Path, required=True)
p.add_argument("--output", type=Path, required=True)
p.add_argument("--port", type=int, default=8767)
p.add_argument("--browser", type=Path)
a = p.parse_args()
root = a.project.resolve(strict=True)
out = a.output.resolve()
if out.is_relative_to(root) or out.exists() or out.suffix != '.png' or out.with_suffix('.json').exists():
    raise SystemExit('Specify a new external PNG path')
host = f'http://127.0.0.1:{a.port}'
def check():
    with urllib.request.urlopen(host+'/api/status',timeout=4) as r:
        status=json.load(r)
    if (status.get('service')!='forest-legions-character-preview-v1' or
        Path(status['project']).resolve()!=root or status.get('building') or
        status.get('stale') or status.get('error')):
        raise SystemExit("Check preview server project and refresh the workbench first")
    return status["generatedAt"]
version=check()
source=(root/'tools/character_preview/viewer.js').read_text('utf-8-sig')
if source.count('new PreviewWorkbench();')!=1:
    raise SystemExit('Workbench changed, revalidate the adapter')
with sync_playwright() as pw:
    b=pw.chromium.launch(headless=True,executable_path=str(a.browser) if a.browser else None,
                         args=['--enable-unsafe-swiftshader'])
    tab=b.new_page()
    tab.route(host+'/export-only.html',lambda route:route.fulfill(body='<body></body>',content_type='text/html'))
    tab.goto(host+'/export-only.html')
    tab.add_script_tag(content=source.replace('new PreviewWorkbench();','Object.assign(window,{ClipStore,SnapshotRenderer});'))
    result=tab.evaluate("""async()=>{
      const m=await (await fetch('/data/manifest.json')).json();
      const info=m.characters.find(c=>c.id==='raiders').clips.find(c=>c.id==='Run');
      if(info.fps!==60||info.frameCount!==21||Math.abs(info.duration-1/3)>0.0001) throw Error('Run has changed');
      const store=new ClipStore(m), renderer=new SnapshotRenderer(), clip=await store.getClip(info);
      const sheet=document.createElement('canvas'), card=document.createElement('canvas');
      sheet.width=640;sheet.height=512;card.width=card.height=128;
      for(let i=0;i<20;i++){
        renderer.render(card,clip,i,store,{zoom:1/.78,character:true,weapon:true,shadow:false,body:true},null,[-64,-86,64,42]);
        const pixels=card.getContext('2d').getImageData(0,0,128,128).data;
        if(!pixels.some((v,j)=>j%4===3&&v>128))throw Error('Empty frame '+i);
        sheet.getContext('2d').drawImage(card,i%5*128,Math.floor(i/5)*128)
      }
      return {url:info.url,clip:info.id,fps:info.fps,duration:info.duration,frames:20,columns:5,rows:4,foot_y:101,png:sheet.toDataURL()}
    }""")
    b.close()
if version!=check(): raise SystemExit("The workbench changed during export")
out.parent.mkdir(parents=True,exist_ok=True)
out.write_bytes(base64.b64decode(result.pop('png').split(',')[1]))
out.with_suffix('.json').write_text(json.dumps(result,indent=2),encoding='utf8')
print(result)

