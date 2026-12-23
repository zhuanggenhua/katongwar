// Red Reaper: procedural emissive material, evaluated from the presentation clock.
// Canvas coordinates are normalized by height, so aspect ratio never flattens a ring.
(() => {
  'use strict';
  const vertex=`#version 300 es
  void main(){
    vec2 p=vec2((gl_VertexID<<1)&2,gl_VertexID&2);
    gl_Position=vec4(p*2.-1.,0.,1.);
  }`;
  const pixel=`#version 300 es
  precision highp float;
  uniform vec2 size,anchor;
  uniform float tick,side,unitScale;
  uniform vec2 moon; // presentation clock, frames since the current flash
  uniform int mode;
  out vec4 frag;
  float hash(vec2 p){
    vec3 q=fract(p.xyx*vec3(.1031,.1030,.0973));
    q+=dot(q,q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
  }
  float noise(vec2 p){
    vec2 a=floor(p),b=fract(p);
    b=b*b*(3.-2.*b);
    return mix(mix(hash(a),hash(a+vec2(1.,0.)),b.x),
               mix(hash(a+vec2(0.,1.)),hash(a+1.),b.x),b.y);
  }
  float plume(vec2 p){
    float x=0.,a=.54;
    for(int i=0;i<4;++i){
      x+=a*noise(p);p=mat2(1.56,-1.35,1.35,1.56)*p+3.2;a*=.48;
    }
    return x;
  }
  float edge(float d,float w){return 1.-smoothstep(w*.75,w+.0018,abs(d));}
  // Sample a rotating Cartesian domain. Its values match across the negative X axis.
  vec2 swirl(vec2 p,float angle){
    float c=cos(angle),s=sin(angle);
    return mat2(c,s,-s,c)*p;
  }
  vec3 fire(vec2 p,float t){
    float r=length(p),a=atan(p.y,p.x);
    vec2 uv=swirl(p*6.,r*2.-t*.042)+vec2(0.,-t*.22);
    float n=plume(uv);
    float radius=.06+.72*smoothstep(6.,48.,t);
    float d=r-radius+.054*(n-.5);
    float f=plume(swirl(p*16.,d*4.-t*.023)+vec2(d*23.,t*.12));
    float filament=abs(d+.017*sin(a*7.+t*.32)+.023*(f-.5));
    float hot=exp(-abs(d)*18.)*(.24+1.8*f*f)+edge(filament,.004)*f;
    float column=exp(-abs(p.x+.07*(n-.5))*9.)*(.42+.84*n);
    float sparks=pow(max(0.,noise(swirl(p*76.,-t*.006)+vec2(r*6.,-t*.4))),12.);
    return vec3(1.,.038,.119)*(hot+column+sparks*.72)+
      vec3(1.,.54,.67)*pow(hot,3.)*.49;
  }
  vec3 blade(vec2 p,float t){
    float u=clamp((t-285.)/66.,0.,1.);
    vec2 q=mat2(.92,.392,-.392,.92)*p;
    float sweep=smoothstep(282.,289.,t);
    float taper=1.-smoothstep(.48,1.75,abs(q.x));
    float fiber=noise(vec2(q.x*3.-t*.26,q.y*360.));
    float n=plume(vec2(q.x*2.-t*.13,q.y*62.));
    float width=(.005+.112*pow(1.-u,2.))*taper;
    float d=q.y+.004*(n-.5);
    float mask=smoothstep(-1.6,-.12,sweep*3.4-1.5-q.x);
    float heat=exp(-abs(d)/(width+.024)*1.8);
    float crust=edge(d,width*(.65+n*.65))*(.75+fiber*.35);
    float ink=edge(d,width*(.13+.16*fiber));
    // Narrow pressure ridges shear into short, uneven strands away from the core.
    float cuts=noise(vec2(q.x*2.4-u*4.,q.y*135.));
    float gouge=abs(d)-width*(.45+.77*cuts);
    float splinters=edge(gouge,width*.075)*smoothstep(.26,.81,fiber);
    ink=max(ink,splinters);
    float split=edge(d+width*.57,width*.042)*smoothstep(.32,.65,n);
    float shard=edge(abs(d)-width*(1.+fiber*.85),.002)*smoothstep(.28,.74,n);
    vec3 col=vec3(1.,.032,.038)*(heat*1.75+crust+shard)
            +vec3(1.,.94,.89)*(ink+split+.62*shard)
            +vec3(.8,.27,.11)*pow(heat,3.);
    float angle=atan(p.y,p.x);
    float spin=angle+(t-285.)*.022;
    float rim=length(p*vec2(1.4,.78))-.32-u*.37-.034*sin(spin*2.);
    float streak=edge(rim,.025*(1.-u)*pow(abs(cos(spin)),3.));
    col+=vec3(.94,.012,.024)*streak*smoothstep(.15,.81,abs(cos(spin)));
    return col*mask*(1.-smoothstep(324.,355.,t));
  }
  float hairline(vec2 q,float offset,float width,float seed,float t){
    float v=abs(q.y-offset);
    float light=noise(vec2(q.x*1.85-.046*t,seed));
    float pen=max(fwidth(q.y)*.5,.0005);
    float ridge=1.-smoothstep(max(0.,width-pen),width+pen,v);
    return (ridge+.35*exp(-v*127.))*(.15+.99*light);
  }
  // Local burst, leading tracer and trailing ion strands travel together.
  vec3 moonPulse(vec2 p,float age){
    if(age>=10.)return vec3(0.);
    vec2 q=vec2(dot(p,vec2(-.747,.665)),dot(p,vec2(.665,.747)))*unitScale;
    float u=q.x;
    float tip=23.+age*19.;
    float trail=1.-smoothstep(4.,10.,age);
    float flare=1.-smoothstep(1.,6.,age);
    float rim=plume(vec2(u*.085-age*.51,q.y*.22));
    float w=(.8+rim*.52)*(.8+11.*flare)*(1.-smoothstep(5.,tip,u));
    float d=abs(q.y+.8*(rim-.5));
    float gate=smoothstep(-3.+max(age-3.,0.)*9.,6.+max(age-3.,0.)*9.,u)*(1.-smoothstep(tip-4.,tip+1.,u));
    float jet=gate*exp(-d/(w+.15))*trail;
    float front=exp(-length(vec2((u-tip)*.118,d*.41)))*trail;
    float halo=exp(-length(q*vec2(.098,.102)))*flare;
    float fan=0.;
    for(int i=0;i<7;i++){
      float seed=hash(vec2(float(i),9.));
      float lateral=abs(q.y-u*(seed-.5)*.68);
      float spark=u-(tip*(.24+.73*seed));
      fan+=exp(-lateral/(.28+seed*.71)-.117*abs(spark));
    }
    float wake=gate*exp(-d*.062)*(.35+.84*rim)*trail;
    vec3 ice=vec3(.12,.61,1.)*(wake*1.23+halo+front);
    return ice+vec3(.83,.97,1.)*(2.6*jet+halo*1.7+gate*fan*trail+front);
  }
  float moonRush(vec2 p,float clock){
    vec2 q=vec2(dot(p,vec2(-.707,.707)),dot(p,vec2(.707,.707)));
    float band=floor(q.y*10.);
    float seed=hash(vec2(band,31.));
    float center=fract(q.y*10.)-.12-.74*seed;
    float travel=fract((q.x-clock*(.024+.011*seed))*.48+seed*12.)-.5;
    float glint=exp(-abs(center)*max(42.,size.y*.145));
    return glint*exp(-abs(travel)*14.)*(.52+.78*seed);
  }
  void main(){
    vec2 p=(vec2(gl_FragCoord.x,size.y-gl_FragCoord.y)-anchor)/size.y;
    p.x*=side;
    float t=tick;
    vec3 c=vec3(0.);
    if(mode==0){
      c=fire(p,t)*smoothstep(3.,14.,t)*(1.-smoothstep(36.,64.,t));
    }else if(mode==1){
      // The low hook blooms on the target. Its diagonal wake continues out of
      // frame, while the separate transition lifts the shadows around 42.00.
      vec2 q=mat2(.7071,.7071,-.7071,.7071)*p;
      float burst=smoothstep(136.,141.,t);
      float open=smoothstep(138.,141.,t);
      float wash=smoothstep(144.,160.,t)*(1.-smoothstep(160.,173.,t));
      float fade=1.-smoothstep(176.,202.,t);
      float scale=clamp(213./unitScale,.5,1.45);
      float u=q.x;
      float smoke=plume(vec2(u*3.2-t*.06,q.y*13.));
      float fiber=noise(vec2(u*2.3-t*.07,q.y*245.));
      float width=mix(.032,.147,open)*scale*(.88+.19*smoke+.06*fiber);
      float d=abs(q.y+.014*(smoke-.5));
      float lead=1.-smoothstep(.9,1.72,u/max(.001,burst));
      float tail=smoothstep(-.15-1.03*open,-.03-.68*open,u);
      float flow=lead*tail;
      float center=exp(-pow(d/width,2.))*flow;
      float aura=exp(-pow(d/(width*3.1),2.))*flow;
      vec3 tint=mix(vec3(.35,.34,.35),vec3(1.,.45,.37),aura);
      tint=mix(tint,vec3(1.,.991,.89),pow(center,.82));
      tint+=vec3(.065,.022,.019)*smoke*aura;

      // Put the short pressure bloom at the base of the rising streak.
      vec2 foot=p+vec2(.132,-.132)*open*scale;
      float dust=plume(foot*vec2(8.,17.)+vec2(-t*.024,t*.08));
      float glow=exp(-length(foot*vec2(4.1,12.))/scale)*(.52+1.1*dust);
      float flare=exp(-length(foot*vec2(3.7,49.))/scale);
      tint=mix(tint,vec3(1.,.996,.977),min(1.,glow*1.31+flare*.52));
      tint+=vec3(.14,.069,.042)*smoothstep(.38,.78,dust)*glow;
      tint=mix(vec3(1.,.26,.1)+glow*vec3(.25,.54,.4),tint,open);

      // Broken parallel highlights with different widths and depths.
      vec2 track=q+vec2(0.,.026*(1.-open)-.00036*(t-141.));
      float glint=.86*hairline(track,-.699,.0018,2.,t)+hairline(track,-.596,.0009,4.,t)
                 +hairline(track,-.544,.0006,7.,t)*.44+hairline(track,-.499,.001,5.,t)
                 +hairline(track,-.473,.0025,1.,t)+hairline(track,-.18,.001,8.,t)
                 +hairline(track,-.127,.0026,3.,t)+hairline(track,.125,.0016,6.,t)
                 +hairline(track,.29,.0009,12.,t)+hairline(track,.332,.002,16.,t)
                 +hairline(track,.366,.0006,18.,t)*.47+hairline(track,.585,.0011,21.,t);
      tint+=vec3(1.,.92,.86)*glint*open*(.72+.28*flow);
      tint=mix(tint,vec3(1.,.988,.979),wash*.46);
      float alpha=burst*fade*max(open,clamp(2.*glow+center+aura*.5,0.,1.));
      frag=vec4(min(tint,vec3(1.))*alpha,alpha);
      return;
    }else if(mode==2){
      float a=abs(p.y),b=length(p);
      float flash=smoothstep(181.,202.,t)*(1.-smoothstep(0.,25.,moon.x));
      float n=noise(vec2(4.*p.x-.12*moon.x,p.y*250.));
      float line=exp(-a*66.)*(.65+.8*n)+edge(a,.002);
      c=smoothstep(185.,202.,t)*(vec3(.85,.024,.12)*(line*exp(-abs(p.x)*2.)+exp(-b*13.))+
        vec3(1.,.80,.84)*(exp(-b*42.)+line*.18))+vec3(.69,.78,.83)*flash;
      if(t>=202.){
        vec2 screen=vec2(gl_FragCoord.x-size.x*.5,size.y-gl_FragCoord.y)/size.y;
        screen.x*=side;
        c+=vec3(.56,.81,1.)*moonRush(screen,moon.x)*(1.-smoothstep(100.,200.,moon.x));
      }
    }else if(mode==6){
      // Opaque white core and transparent cyan falloff stay legible on the moon.
      vec3 ion=moonPulse(p,moon.y);
      frag=vec4(min(ion,vec3(1.)),min(1.,ion.b));
      return;
    }else if(mode==3){
      c=blade(p,t);
    }else if(mode==5){
      vec2 air=vec2(p.x+.17,p.y+.06);
      float wind=plume(vec2(air.x*3.-t*.032,air.y*8.)+plume(air*3.));
      c=vec3(.7,.22,.31)*exp(-length(air)*2.8)*(.46+.72*wind);
    }else{
      float r=length(p);
      float f=plume(swirl(p*4.2,-r*1.45-t*.012)+vec2(0.,t*.05));
      float n=plume(p*vec2(3.,5.)+f*2.+vec2(0.,t*.022));
      float firelight=smoothstep(.27,.8,n);
      float u=smoothstep(285.,324.,t);
      c=mix(vec3(.14,.002,.012),vec3(.95,.014,.025),firelight);
      c+=vec3(1.,.47,.28)*exp(-abs(p.y+.426*p.x)*4.)*(1.-u);
      c*=mix(1.,.15+.85*f,u);
    }
    float a=clamp(max(c.r,max(c.g,c.b)),0.,1.);
    frag=vec4(min(c,vec3(1.)),mode>=4?1.:a);
  }`;
  function create(){
    const canvas=document.createElement('canvas');
    const gl=canvas.getContext('webgl2',{alpha:true,premultipliedAlpha:true,antialias:false});
    if(!gl)throw Error('红色死神材质需要 WebGL2');
    const program=gl.createProgram();
    for(const [type,src] of [[gl.VERTEX_SHADER,vertex],[gl.FRAGMENT_SHADER,pixel]]){
      const shader=gl.createShader(type);
      gl.shaderSource(shader,src);gl.compileShader(shader);
      if(!gl.getShaderParameter(shader,gl.COMPILE_STATUS))throw Error(gl.getShaderInfoLog(shader));
      gl.attachShader(program,shader);gl.deleteShader(shader);
    }
    gl.linkProgram(program);
    if(!gl.getProgramParameter(program,gl.LINK_STATUS))throw Error(gl.getProgramInfoLog(program));
    gl.useProgram(program);
    const loc=Object.fromEntries(['size','anchor','tick','side','mode','unitScale','moon'].map(k=>[k,gl.getUniformLocation(program,k)]));
    return (ctx,shot,mode,at)=>{
      const {width:w,height:h}=ctx.canvas;
      const ratio=Math.min(1,960/w);
      const W=Math.ceil(w*ratio),H=Math.ceil(h*ratio);
      if(canvas.width!==W||canvas.height!==H){canvas.width=W;canvas.height=H;gl.viewport(0,0,W,H);}
      gl.uniform2f(loc.size,W,H);gl.uniform2f(loc.anchor,at[0]*W/w,at[1]*H/h);
      gl.uniform1f(loc.tick,shot.t);gl.uniform1f(loc.side,shot.sign);gl.uniform1i(loc.mode,mode);
      gl.uniform1f(loc.unitScale,h/Math.abs(shot.camera[3]));
      gl.uniform2f(loc.moon,shot.moon?.clock??0,shot.moon?.age??99);
      gl.drawArrays(gl.TRIANGLES,0,3);
      ctx.drawImage(canvas,0,0,w,h);
    };
  }
  let pass;
  globalThis.ReaperMaterial=(ctx,shot,mode,at=shot.contact)=>(pass??=create())(ctx,shot,mode,at);
})();
