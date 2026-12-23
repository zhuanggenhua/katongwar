// Red Reaper · analytic 3D petal trajectories and instanced, curled surfaces.
// Input positions are canvas pixels; depth is measured in viewport heights.
// No accumulated simulation state: seeking and mirroring use the same samples.
(() => {
  'use strict';
  const tau = 2 * Math.PI;
  const smooth = (a,b,t) => {
    const x=Math.min(1,Math.max(0,(t-a)/(b-a)));
    return x*x*(3-2*x);
  };
  const frac=x=>x-Math.floor(x);
  const random=i=>frac(Math.sin(i*173.157+5.942)*17349.163);
  const seeds=Array.from({length:480},(_,i)=>Array.from({length:8},(_,k)=>random(i*8+k)));
  const vertex=`#version 300 es
    precision highp float;
    layout(location=0) in vec2 param;
    layout(location=1) in vec4 centerSize;
    layout(location=2) in vec4 rotSeed;
    layout(location=3) in vec4 surface;
    uniform vec2 view;
    uniform float facing;
    out vec3 world;
    out vec2 uv;
    flat out vec4 material;
    mat2 spin(float t){
      float a=cos(t), b=sin(t);
      return mat2(a,b,-b,a);
    }
    void main(){
      float u=param.x, v=param.y, seed=rotSeed.w;
      // Flaring base, split rolled lip, asymmetrical lobes and central cup.
      float rim=smoothstep(.52,1.,v);
      float fold=u-.17*sin(seed*18.);
      float halfWidth=(.33+.15*seed)*pow(max(0.,sin(v*2.58)),.7)*(.67+.55*v);
      float x=u*halfWidth+.075*v*v*sin(seed*13.);
      float y=v-.48-rim*(.115*exp(-fold*fold*23.)+.17*u*u*u*u+.065*u*sin(seed*17.));
      float z=(.14+.14*seed)*u*u*v + .24*sin(3.14159*v)
              -.12*rim*cos(3.*u+seed*4.)+.11*u*v;
      vec3 p=vec3(x,y,z);
      p.yz=spin(rotSeed.x)*p.yz;
      p.xz=spin(rotSeed.y)*p.xz;
      p.xy=spin(rotSeed.z)*p.xy;
      p*=centerSize.w;
      world=centerSize.xyz+p;
      float distanceToEye=2.4-world.z;
      vec2 ndc=vec2(2.*view.y/view.x*facing,-2.)*world.xy*2.4;
      gl_Position=vec4(ndc,0.,distanceToEye);
      uv=param;material=surface;
    }`;
  const fragment=`#version 300 es
    precision highp float;
    in vec3 world;
    in vec2 uv;
    flat in vec4 material;
    out vec4 color;
    void main(){
      vec3 n=normalize(cross(dFdx(world),dFdy(world)));
      if(n.z<0.) n=-n;
      float tint=material.y, focus=material.z, wash=material.w;
      float u=uv.x,v=uv.y;
      float edge=min(1.-abs(u),min(v,1.-v)*2.);
      float diffuse=dot(n,normalize(vec3(-.42,-.7,.64)));
      float fresnel=pow(1.-abs(n.z),2.);
      float vein=u*(11.5+v*7.)+1.8*sin(3.5*v+4.*tint)+tint*9.;
      float grain=.035*sin(vein)*sin(vein*2.3)+.012*cos(5.4*vein);
      float hue=clamp(.21+.29*v+.17*tint+.30*diffuse+grain*(1.-focus),0.,1.);
      vec3 base=mix(vec3(.37,.002,.053),vec3(1.,.055,.059),smoothstep(.08,.75,hue));
      base+=vec3(.16,.125,.06)*smoothstep(.59,.99,hue);
      base+=vec3(.27,.125,.085)*(fresnel+.55*exp(-22.*edge))*(1.-focus);
      base=mix(base,vec3(1.,.154,.036),wash);
      float blur=mix(.022,.32,focus)*(1.-wash*.96);
      float opacity=material.x*smoothstep(0.,blur,edge);
      color=vec4(base*opacity,opacity);
    }`;

  // A local framebuffer avoids changing the sprite renderer's WebGL state.
  function makePass(){
    const canvas=document.createElement('canvas');
    const gl=canvas.getContext('webgl2',{alpha:true,premultipliedAlpha:true,antialias:true,depth:false});
    if(!gl)throw new Error('红色死神的空间花瓣需要 WebGL 2');
    const program=gl.createProgram();
    for(const [type,src] of [[gl.VERTEX_SHADER,vertex],[gl.FRAGMENT_SHADER,fragment]]){
      const shader=gl.createShader(type);
      gl.shaderSource(shader,src);gl.compileShader(shader);
      if(!gl.getShaderParameter(shader,gl.COMPILE_STATUS))throw Error(gl.getShaderInfoLog(shader));
      gl.attachShader(program,shader);gl.deleteShader(shader);
    }
    gl.linkProgram(program);
    if(!gl.getProgramParameter(program,gl.LINK_STATUS))throw Error(gl.getProgramInfoLog(program));
    gl.useProgram(program);
    const view=gl.getUniformLocation(program,'view'),face=gl.getUniformLocation(program,'facing');
    const verts=[],idx=[],nx=12,ny=9;
    for(let y=0;y<=ny;y++)for(let x=0;x<=nx;x++){
      verts.push(x*2/nx-1,y/ny);
      const i=y*(nx+1)+x;
      if(x<nx&&y<ny)idx.push(i,i+1,i+nx+1,i+nx+1,i+1,i+nx+2);
    }
    gl.bindBuffer(gl.ARRAY_BUFFER,gl.createBuffer());
    gl.bufferData(gl.ARRAY_BUFFER,new Float32Array(verts),gl.STATIC_DRAW);
    gl.enableVertexAttribArray(0);gl.vertexAttribPointer(0,2,gl.FLOAT,false,0,0);
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER,gl.createBuffer());
    gl.bufferData(gl.ELEMENT_ARRAY_BUFFER,new Uint16Array(idx),gl.STATIC_DRAW);
    gl.bindBuffer(gl.ARRAY_BUFFER,gl.createBuffer());
    for(let i=1;i<=3;i++){
      gl.enableVertexAttribArray(i);
      gl.vertexAttribPointer(i,4,gl.FLOAT,false,48,(i-1)*16);
      gl.vertexAttribDivisor(i,1);
    }
    gl.enable(gl.BLEND);gl.blendFunc(gl.ONE,gl.ONE_MINUS_SRC_ALPHA);
    return (ctx,w,h,sign,rows)=>{
      if(gl.isContextLost())throw Error('空间花瓣绘制上下文不可用');
      if(canvas.width!==w||canvas.height!==h){canvas.width=w;canvas.height=h;}
      gl.viewport(0,0,w,h);
      gl.clear(gl.COLOR_BUFFER_BIT);
      gl.uniform2f(view,w,h);gl.uniform1f(face,sign);
      gl.bufferData(gl.ARRAY_BUFFER,new Float32Array(rows.flat()),gl.STREAM_DRAW);
      gl.drawElementsInstanced(gl.TRIANGLES,idx.length,gl.UNSIGNED_SHORT,0,rows.length);
      ctx.save();ctx.resetTransform();ctx.globalCompositeOperation='source-over';
      ctx.globalAlpha=1;ctx.drawImage(canvas,0,0);ctx.restore();
    };
  }

  function batch(w,h,shot,front){
    const {t,sign,origin,contact}=shot;
    const rows=[];
    const ox=sign*(origin[0]-w/2)/h,oy=origin[1]/h-.5;
    const cx=sign*(contact[0]-w/2)/h,cy=contact[1]/h-.5;
    function add(index,x,y,z,size,angle,alpha,wash=0,roll=1){
      if((z>=0)!==front||alpha<=.001||size<.0001)return;
      const [,b,c,d,e,f,g,k]=seeds[index];
      const phase=t*(.045+.074*g)+b*tau;
      const defocus=smooth(.36,1.57,Math.abs(z));
      rows.push([x,y,z,size,roll*(phase*.83+c*tau),roll*(phase+f*tau),
        angle+d*tau+Math.sin(phase)*.49,k,alpha,e,defocus,wash]);
    }
    if(t>14 && t<64){
      const bloom=smooth(14,33,t), fade=1-smooth(37,64,t);
      for(let i=0;i<62;i++){
        const [a,b,c,d,e,f]=seeds[i];
        const angle=a*tau+.12*t+.52*bloom;
        const r=(.04+.25*bloom+.19*(1-fade))*(.75+b*.55);
        const z=r*Math.sin(angle);
        add(i,ox+Math.cos(angle)*r,oy-.12+(.7-c)*r+.085*Math.sin(angle+.7),
          z,(.005+.038*d*d)*(.5+e),angle,bloom*fade*(.4+.58*f));
      }
    }
    if(t>75&&t<116){
      for(let i=0;i<42;i++){
        const [a,b,c,d,e]=seeds[i];
        const age=(t-75-a*17)/23;
        if(age<=0||age>=1)continue;
        const travel=smooth(75,96,t-age*22);
        add(i,ox+(cx-ox)*travel-.22*age,oy-.39+travel*.37+(c-.5)*age*.44,
          (b-.5)*.58,(.01+d*.035)*(1-age*.65),age*4+e*tau,Math.sin(age*Math.PI));
      }
    }
    if(front&&t>136&&t<196){
      const scale=Math.abs(shot.camera[3])/h;
      const ax=sign*(shot.riseContact[0]-w/2)/h,ay=shot.riseContact[1]/h-.5;
      for(let i=0;i<95;i++){
        const [a,b,c,d,e,f]=seeds[i];
        const age=t-136-a*3;
        if(age<=0)continue;
        const u=1-Math.exp(-age*.29);
        const travel=(b*156-82)*u+age*.35, drift=(c-.5)*(18+u*39);
        add(i,ax+scale*(travel+drift),ay+scale*(-travel+drift+.004*age*age),
          d*.26,scale*(1.9+e*3.9),f*tau+u*3,smooth(0,3,age)*(1-smooth(175,196,t))
          *(.83-.43*smooth(144,160,t)*(1-smooth(160,173,t))));
      }
    }
    if(t>=202&&t<307){
      const clock=shot.moon?.clock??(t-202+131);
      const base=shot.moon?.origin??contact;
      const px=sign*(base[0]-w/2)/h,py=base[1]/h-.5;
      for(let i=0;i<96;i++){
        const [a,b,c,d,e,f]=seeds[i];
        const age=frac(a+clock*(.008+.01*d));
        const r=age*(.08+.25*b);
        add(i,px+Math.cos(c*tau+age)*r-.54*age*age,
          py+Math.sin(c*tau+age)*r*.7+.38*age*age,
          (e-.5)*age*.91,(.006+.021*f*f)*(1+.48*shot.push),age*4+clock*.075,
          Math.sin(age*Math.PI)*smooth(0,14,clock)*(1-smooth(276,285,t)));
      }
    }
    if(t>=285&&t<387){
      for(let i=0;i<195;i++){
        const [a,b,c,d,e,f,g]=seeds[i];
        const age=t-285-a*13;
        if(age<0)continue;
        const u=1-Math.exp(-age*.039), orbit=smooth(307,363,t);
        const angle=b*tau+orbit*2.45+age*.007;
        const radius=(.08+.87*c)*u, line=(d-.5)*u;
        const z=u*(f-.52)*1.34+orbit*(.26+.55*Math.sin(angle))+.08*(g-.5);
        const x=cx*(1-orbit)+line*(1-orbit)+radius*Math.cos(angle);
        const y=cy*(1-orbit)-line*.44*(1-orbit)+radius*Math.sin(angle)*(.14+.62*orbit);
        add(i,x,y,z,(.008+.031*e*e+orbit*.13*Math.pow(e,4))*u,
          angle+u*2.6,smooth(0,6,age)*(1-smooth(356,387,t)));
      }
    }
    if(front&&t>=342&&t<422){
      // A wind front rises from the lower left. Large lobes pass the camera
      // last and part again, exposing the landing through the thinning folds.
      for(let i=0;i<420;i++){
        const [a,b,c,d,e,f,g]=seeds[i];
        const tx=(a-.5)*w/h*1.33,ty=(b-.5)*1.5;
        const start=342+16*c+6*a+4*(1-b);
        const u=smooth(start,start+19,t);
        const exit=smooth(393+9*g,412+10*g,t);
        if(!u||exit>=1)continue;
        const rush=smooth(359,392,t);
        const z=.19+(.51+f*.85)*u+.14*rush+.09*exit;
        const inv=1-z/2.4;
        const whirl=(u-1)*1.45+exit*.55;
        const jitter=.05*Math.sin(t*.08+d*tau);
        const x=tx*Math.cos(whirl)-ty*Math.sin(whirl)-.62*(1-u)+exit*(1.8+a)+jitter;
        const y=tx*Math.sin(whirl)+ty*Math.cos(whirl)+.81*(1-u)-exit*(1.9-b)+jitter;
        const size=(.105+.22*e+.16*rush)*u;
        add(i,x*inv,y*inv,z,size,whirl*1.7+g*tau,
          smooth(.01,.41,u)*(1-smooth(.38,.98,exit)),smooth(374,391,t)*(1-smooth(393,409,t)),
          1-.75*u+.58*exit);
      }
    }
    return rows.sort((a,b)=>a[2]-b[2]);
  }
  let paint;
  globalThis.ReaperPetals={
    draw(ctx,shot,front){
      const {width:w,height:h}=ctx.canvas;
      if(!w||!h||shot.t<14||shot.t>=422)return;
      const rows=batch(w,h,shot,front);
      if(!rows.length)return;
      (paint??=makePass())(ctx,w,h,shot.sign,rows);
    }
  };
})();

